import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/config.dart';
import '../../core/text_limits.dart';
import '../../data/api/compose_api.dart';
import '../../data/models.dart';
import '../../data/session_repository.dart';

/// Mengelola satu sesi aktif: klarifikasi, finalisasi, revisi, dan pemulihan (WF-02, WF-03, WF-07).
///
/// Aturan penting:
/// - Hanya satu request aktif; aksi ganda saat loading diabaikan.
/// - Respons diterima hanya bila requestId dan revisi draf masih sama (respons lama diabaikan).
/// - Aksi yang gagal disimpan sebagai [PendingAction] agar bisa dicoba lagi, termasuk setelah restart.
class SessionController extends ChangeNotifier {
  SessionController({
    required SessionStore repository,
    required ComposeApi api,
    Uuid? uuid,
    DateTime Function()? clock,
  })  : _repo = repository,
        _api = api, // ignore: prefer_initializing_formals
        _uuid = uuid ?? const Uuid(),
        _clock = clock ?? DateTime.now;

  final SessionStore _repo;
  final ComposeApi _api;
  final Uuid _uuid;
  final DateTime Function() _clock;

  Session? _session;
  Session? get session => _session;

  bool _busy = false;
  bool get busy => _busy;
  bool _revising = false;

  ComposeIntent? _busyIntent;
  ComposeIntent? get busyIntent => _busyIntent;

  ApiException? _error;
  ApiException? get error => _error;

  DateTime? _errorAt;
  DateTime? get errorAt => _errorAt;

  bool _storageFailed = false;
  bool get storageFailed => _storageFailed;

  Object? _loadToken;
  bool get loading => _loadToken != null;

  String? _activeRequestId;
  bool _disposed = false;

  /// Turn aktif yang tampil di progres, termasuk pertanyaan yang sedang terlihat.
  int get visibleQuestionCount {
    final s = _session;
    if (s == null) return 0;
    return s.turns.length + (s.pendingQuestion != null ? 1 : 0);
  }

  // ---------------------------------------------------------------- lifecycle

  Future<Session> start({required String input, required Purpose purpose, required Depth depth}) async {
    final now = DateTime.now();
    final s = Session(
      id: _uuid.v4(),
      initialInput: input.trim(),
      purpose: purpose,
      depth: depth,
      status: SessionStatus.draft,
      revision: 0,
      createdAt: now,
      updatedAt: now,
    );
    await _repo.save(s, allowCreate: true);
    _session = s;
    _error = null;
    _errorAt = null;
    _notify();
    await _run(const PendingAction(intent: ComposeIntent.next));
    return _session ?? s;
  }

  Future<Session?> load(String id) async {
    _resetSession();
    final token = _loadToken = Object();
    _notify();
    try {
      final session = await _repo.get(id);
      if (_loadToken != token || _disposed) return null;
      final pending = session?.pendingAction;
      if (session != null && pending != null && !_canSendAction(pending)) {
        // Aksi lama yang ditolak tetap bisa diperbaiki di layar klarifikasi.
        return _session = session.copyWith(
          draftAnswer: session.draftAnswer ?? pending.activeAnswer,
          pendingAction: null,
        );
      }
      return _session = session;
    } catch (_) {
      if (_loadToken == token) _storageFailed = true;
      return null;
    } finally {
      if (_loadToken == token) {
        _loadToken = null;
        _notify();
      }
    }
  }

  void clear() {
    _resetSession();
    _notify();
  }

  void _resetSession() {
    _loadToken = null;
    _session = null;
    _error = null;
    _errorAt = null;
    _storageFailed = false;
    _busy = false;
    _busyIntent = null;
    _activeRequestId = null;
  }

  // ---------------------------------------------------------------- aksi klarifikasi

  Future<void> setDraftAnswer(String text) async {
    final s = _session;
    if (s == null || _revising) return;
    _session = s.copyWith(draftAnswer: text.isEmpty ? null : text);
    await _repo.patch(s.id, {'draft_answer': text.isEmpty ? null : text});
  }

  Future<void> answer(String text) {
    final t = text.trim();
    if (_session?.pendingQuestion == null) return Future.value();
    return _run(PendingAction(intent: ComposeIntent.next, activeAnswer: t, activeOutcome: TurnOutcome.answered));
  }

  Future<void> skip() {
    if (_session?.pendingQuestion == null) return Future.value();
    return _run(const PendingAction(intent: ComposeIntent.next, activeOutcome: TurnOutcome.skipped));
  }

  /// **Buat sekarang**: jawaban aktif yang terisi ikut dipakai; jika kosong dicatat sebagai dilewati.
  Future<void> finalizeNow() {
    final s = _session;
    if (s == null) return Future.value();
    if (s.pendingQuestion == null) return _run(const PendingAction(intent: ComposeIntent.finalize));
    final draft = s.draftAnswer?.trim() ?? '';
    return _run(PendingAction(
      intent: ComposeIntent.finalize,
      activeAnswer: draft.isEmpty ? null : draft,
      activeOutcome: draft.isEmpty ? TurnOutcome.skipped : TurnOutcome.answered,
    ));
  }

  /// Lanjutkan draf (setelah revisi atau dibuka dari riwayat) atau **Coba lagi** aksi tertunda.
  Future<void> resume() {
    final s = _session;
    if (s == null) return Future.value();
    return _run(s.pendingAction ?? const PendingAction(intent: ComposeIntent.next));
  }

  // ---------------------------------------------------------------- pengaturan & revisi

  /// Ubah kedalaman tanpa memicu request. Berlaku pada aksi berikutnya (UC-02).
  Future<bool> setDepth(Depth depth) async {
    final s = _session;
    if (s == null || _busy || _revising) return false;
    _session = s.copyWith(depth: depth);
    await _repo.patch(s.id, {'depth': depth.wire});
    _notify();
    return true;
  }

  /// Revisi jawaban lama: pertahankan turn sebelum titik revisi, buang turn setelahnya (UC-05).
  Future<bool> reviseAnswer(int position, String newAnswer) async {
    final s = _session;
    final t = newAnswer.trim();
    if (s == null || _busy || !isValidAnswer(t)) return false;
    final idx = s.turns.indexWhere((x) => x.position == position);
    if (idx < 0) return false;
    final old = s.turns[idx];
    final kept = [
      ...s.turns.take(idx),
      Turn(
        position: old.position,
        questionId: old.questionId,
        field: old.field,
        question: old.question,
        options: old.options,
        outcome: TurnOutcome.answered,
        answer: t,
      ),
    ];
    return _branch(s, s.copyWith(turns: kept));
  }

  /// Revisi input awal atau tujuan: semua turn turunan dibuang setelah konfirmasi di UI.
  Future<bool> reviseInput({String? input, Purpose? purpose}) async {
    final s = _session;
    if (s == null || _busy) return false;
    final text = (input ?? s.initialInput).trim();
    if (text.isEmpty || countChars(text) > AppConfig.maxInputChars) return false;
    return _branch(s, s.copyWith(
      initialInput: text,
      purpose: purpose ?? s.purpose,
      purposeResolved: null,
      turns: const [],
    ));
  }

  Future<bool> _branch(Session previous, Session next) async {
    if (_revising) return false;
    final revised = next.copyWith(
      revision: next.revision + 1,
      status: SessionStatus.draft,
      pendingQuestion: null,
      draftAnswer: null,
      generatedResult: null,
      editedPrompt: null,
      pendingAction: null,
    );
    _revising = true;
    try {
      if (!await _repo.save(revised) || !identical(_session, previous) || _disposed) return false;
    } catch (_) {
      return false;
    } finally {
      _revising = false;
    }
    _activeRequestId = null;
    _error = null;
    _errorAt = null;
    _storageFailed = false;
    _session = revised;
    _notify();
    return true;
  }

  Future<void> updateEditedPrompt(String text) async {
    final s = _session;
    if (s == null || s.generatedResult == null || _revising) return;
    final value = text == s.generatedResult!.prompt ? null : text;
    _session = s.copyWith(editedPrompt: value);
    await _repo.patch(s.id, {'edited_prompt': value});
    _notify();
  }

  void dismissError() {
    _error = null;
    _errorAt = null;
    _notify();
  }

  // ---------------------------------------------------------------- inti request

  static bool _canSendAction(PendingAction action) =>
      action.activeOutcome != TurnOutcome.answered || isValidAnswer(action.activeAnswer ?? '');

  Future<void> _run(PendingAction action) async {
    final s = _session;
    if (s == null || _busy || _revising || !_canSendAction(action)) return;
    // Kunci segera (sebelum await apa pun) agar ketukan ganda tidak lolos.
    final requestId = _uuid.v4();
    final revision = s.revision;
    _activeRequestId = requestId;
    _busy = true;
    _busyIntent = action.intent;
    _error = null;
    _errorAt = null;
    _storageFailed = false;

    final turns = [...s.turns];
    final q = s.pendingQuestion;
    if (q != null && action.activeOutcome != null) {
      final pos = turns.isEmpty ? 1 : turns.last.position + 1;
      turns.add(Turn(
        position: pos,
        questionId: q.id,
        field: q.field,
        question: q.text,
        options: q.options,
        outcome: action.activeOutcome!,
        answer: action.activeOutcome == TurnOutcome.answered ? action.activeAnswer : null,
      ));
    }

    final snapshot = s.copyWith(
      draftAnswer: action.activeAnswer ?? s.draftAnswer,
      pendingAction: action,
    );
    _session = snapshot;
    _notify();

    var saving = true;
    try {
      // Simpan snapshot aksi agar dapat diteruskan setelah gagal atau restart.
      final snapshotSaved = await _repo.save(snapshot);
      if (!_isCurrent(requestId, revision, s.id)) return;
      if (!snapshotSaved) {
        _session = null; // sesi sudah dihapus
        return;
      }

      saving = false;
      final res = await _api.compose(ComposeRequest(
        requestId: requestId,
        intent: action.intent,
        purpose: s.purpose,
        depth: s.depth,
        initialInput: s.initialInput,
        turns: turns,
      ));
      if (!_isCurrent(requestId, revision, s.id)) return;
      final hasQuestion = res.question != null;
      final hasResult = res.result != null;
      final mustFinalize = action.intent == ComposeIntent.finalize || turns.length >= s.depth.limit;
      if (res.requestId != requestId || hasQuestion == hasResult || (hasQuestion && mustFinalize)) {
        throw ApiException.badResponse;
      }
      final cur = _session!;
      final Session next;
      if (res.result != null) {
        next = cur.copyWith(
          turns: turns,
          purposeResolved: res.purposeResolved,
          status: SessionStatus.completed,
          pendingQuestion: null,
          draftAnswer: null,
          pendingAction: null,
          generatedResult: res.result,
          editedPrompt: null,
        );
      } else {
        next = cur.copyWith(
          turns: turns,
          purposeResolved: res.purposeResolved,
          status: SessionStatus.clarifying,
          pendingQuestion: res.question,
          draftAnswer: null,
          pendingAction: null,
        );
      }
      saving = true;
      final saved = await _repo.save(next);
      if (!_isCurrent(requestId, revision, s.id)) return;
      _session = saved ? next : null;
    } catch (e) {
      if (!_isCurrent(requestId, revision, s.id)) return;
      if (saving) {
        _storageFailed = true;
      } else {
        _error = e is ApiException
            ? e
            : const ApiException(ApiFailureKind.model, 'UNKNOWN', 'Terjadi kesalahan tak terduga.');
        _errorAt = _clock();
      }
    } finally {
      if (_activeRequestId == requestId) {
        _activeRequestId = null;
        _busy = false;
        _busyIntent = null;
        _notify();
      }
    }
  }

  bool _isCurrent(String requestId, int revision, String sessionId) {
    final cur = _session;
    return !_disposed &&
        _activeRequestId == requestId &&
        cur != null &&
        cur.id == sessionId &&
        cur.revision == revision;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
