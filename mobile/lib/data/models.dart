import 'dart:convert';

/// Tujuan yang dipilih pengguna (nilai kontrak `purpose`).
enum Purpose {
  auto('auto', 'Otomatis'),
  learning('learning', 'Belajar'),
  writing('writing', 'Menulis'),
  coding('coding', 'Coding');

  const Purpose(this.wire, this.label);
  final String wire;
  final String label;

  static Purpose fromWire(String? v) => Purpose.values.firstWhere((p) => p.wire == v, orElse: () => auto);
}

/// Tujuan efektif hasil penentuan backend (`purposeResolved`).
enum ResolvedPurpose {
  learning('learning', 'Belajar'),
  writing('writing', 'Menulis'),
  coding('coding', 'Coding'),
  general('general', 'Umum');

  const ResolvedPurpose(this.wire, this.label);
  final String wire;
  final String label;

  static ResolvedPurpose? fromWire(String? v) {
    for (final p in values) {
      if (p.wire == v) return p;
    }
    return null;
  }
}

enum Depth {
  quick('quick', 'Cepat', 1, 'Satu pertanyaan paling berpengaruh bila perlu.'),
  balanced('balanced', 'Seimbang', 3, 'Prioritaskan konteks inti. Bawaan sesi baru.'),
  deep('deep', 'Mendalam', 5, 'Gali rincian tambahan, termasuk batasan dan kriteria hasil.');

  const Depth(this.wire, this.label, this.limit, this.description);
  final String wire;
  final String label;
  final int limit;
  final String description;

  static Depth fromWire(String? v) => Depth.values.firstWhere((d) => d.wire == v, orElse: () => balanced);
}

enum SessionStatus {
  draft('draft'),
  clarifying('clarifying'),
  completed('completed');

  const SessionStatus(this.wire);
  final String wire;
  static SessionStatus fromWire(String? v) =>
      SessionStatus.values.firstWhere((s) => s.wire == v, orElse: () => draft);
}

enum TurnOutcome { answered, skipped }

enum Readiness { ready, needsInput }

class Question {
  const Question({required this.id, required this.field, required this.text, this.options = const [], this.outputRef});

  final String id;
  final String field;
  final String text;
  final List<String> options;

  /// requestId respons yang menerbitkan pertanyaan, dipakai untuk pelaporan.
  final String? outputRef;

  factory Question.fromJson(Map<String, dynamic> j, {String? outputRef}) => Question(
        id: j['id'] as String,
        field: j['field'] as String,
        text: j['text'] as String,
        options: (j['options'] as List? ?? const []).cast<String>(),
        outputRef: outputRef ?? j['outputRef'] as String?,
      );

  Map<String, dynamic> toJson() =>
      {'id': id, 'field': field, 'text': text, 'options': options, if (outputRef != null) 'outputRef': outputRef};
}

class Turn {
  const Turn({
    required this.position,
    required this.questionId,
    required this.field,
    required this.question,
    required this.outcome,
    this.answer,
    this.options = const [],
  });

  final int position;
  final String questionId;
  final String field;
  final String question;
  final TurnOutcome outcome;
  final String? answer;

  /// Opsi yang dulu ditawarkan, agar revisi jawaban bisa memakai pilihan yang sama.
  final List<String> options;

  Map<String, dynamic> toWire() => {
        'questionId': questionId,
        'field': field,
        'question': question,
        'outcome': outcome.name,
        'answer': outcome == TurnOutcome.answered ? answer : null,
      };
}

final promptPlaceholderPattern = RegExp(r'\[\[([A-Z0-9_]+)\]\]');

class Unresolved {
  const Unresolved({required this.field, required this.label, required this.placeholder});
  final String field;
  final String label;
  final String placeholder;

  factory Unresolved.fromJson(Map<String, dynamic> j) =>
      Unresolved(field: j['field'] as String, label: j['label'] as String, placeholder: j['placeholder'] as String);
  Map<String, dynamic> toJson() => {'field': field, 'label': label, 'placeholder': placeholder};
}

class ComposeResult {
  const ComposeResult({
    required this.prompt,
    required this.readiness,
    this.unresolved = const [],
    this.refinements = const [],
    this.outputRef,
  });

  final String prompt;
  final Readiness readiness;
  final List<Unresolved> unresolved;
  final List<String> refinements;
  final String? outputRef;

  factory ComposeResult.fromJson(Map<String, dynamic> j, {String? outputRef}) => ComposeResult(
        prompt: j['prompt'] as String,
        readiness: j['readiness'] == 'needs_input' ? Readiness.needsInput : Readiness.ready,
        unresolved: (j['unresolved'] as List? ?? const [])
            .map((e) => Unresolved.fromJson((e as Map).cast<String, dynamic>()))
            .toList(),
        refinements: (j['refinements'] as List? ?? const []).cast<String>(),
        outputRef: outputRef ?? j['outputRef'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'prompt': prompt,
        'readiness': readiness == Readiness.needsInput ? 'needs_input' : 'ready',
        'unresolved': unresolved.map((u) => u.toJson()).toList(),
        'refinements': refinements,
        if (outputRef != null) 'outputRef': outputRef,
      };

  /// Isian yang terlihat di [text], dengan label asli jika masih cocok.
  List<Unresolved> visibleUnresolved(String text) {
    final known = {for (final item in unresolved) item.placeholder: item};
    final names = promptPlaceholderPattern.allMatches(text).map((match) => match.group(1)!).toSet();
    return [
      for (final name in names)
        known['[[$name]]'] ??
            Unresolved(field: name.toLowerCase(), label: name.replaceAll('_', ' '), placeholder: '[[$name]]'),
    ];
  }
}

enum ComposeIntent { next, finalize }

/// Snapshot aksi yang dapat diteruskan untuk **Coba lagi** setelah restart.
class PendingAction {
  const PendingAction({required this.intent, this.activeAnswer, this.activeOutcome});
  final ComposeIntent intent;

  /// Jawaban/lewati untuk pertanyaan aktif yang belum tersimpan sebagai turn.
  final String? activeAnswer;
  final TurnOutcome? activeOutcome;

  factory PendingAction.fromJson(Map<String, dynamic> j) => PendingAction(
        intent: j['intent'] == 'finalize' ? ComposeIntent.finalize : ComposeIntent.next,
        activeAnswer: j['activeAnswer'] as String?,
        activeOutcome: switch (j['activeOutcome']) {
          'answered' => TurnOutcome.answered,
          'skipped' => TurnOutcome.skipped,
          _ => null,
        },
      );

  Map<String, dynamic> toJson() => {
        'intent': intent.name,
        if (activeAnswer != null) 'activeAnswer': activeAnswer,
        if (activeOutcome != null) 'activeOutcome': activeOutcome!.name,
      };
}

class Session {
  const Session({
    required this.id,
    required this.initialInput,
    required this.purpose,
    required this.depth,
    required this.status,
    required this.revision,
    required this.createdAt,
    required this.updatedAt,
    this.purposeResolved,
    this.pendingQuestion,
    this.draftAnswer,
    this.pendingAction,
    this.generatedResult,
    this.editedPrompt,
    this.lastReportId,
    this.turns = const [],
  });

  final String id;
  final String initialInput;
  final Purpose purpose;
  final ResolvedPurpose? purposeResolved;
  final Depth depth;
  final SessionStatus status;
  final int revision;
  final Question? pendingQuestion;
  final String? draftAnswer;
  final PendingAction? pendingAction;
  final ComposeResult? generatedResult;
  final String? editedPrompt;
  final String? lastReportId;
  final DateTime createdAt;
  final DateTime updatedAt;
  final List<Turn> turns;

  bool get isEdited => editedPrompt != null && editedPrompt != generatedResult?.prompt;
  String get currentPrompt => editedPrompt ?? generatedResult?.prompt ?? '';

  /// Status tampilan hasil: memperhitungkan isian yang masih terlihat di editor.
  bool get needsInput {
    final r = generatedResult;
    if (r == null) return false;
    return currentPrompt.trim().isEmpty || r.visibleUnresolved(currentPrompt).isNotEmpty;
  }

  Session copyWith({
    String? initialInput,
    Purpose? purpose,
    Object? purposeResolved = _keep,
    Depth? depth,
    SessionStatus? status,
    int? revision,
    Object? pendingQuestion = _keep,
    Object? draftAnswer = _keep,
    Object? pendingAction = _keep,
    Object? generatedResult = _keep,
    Object? editedPrompt = _keep,
    String? lastReportId,
    DateTime? updatedAt,
    List<Turn>? turns,
  }) =>
      Session(
        id: id,
        initialInput: initialInput ?? this.initialInput,
        purpose: purpose ?? this.purpose,
        purposeResolved: identical(purposeResolved, _keep) ? this.purposeResolved : purposeResolved as ResolvedPurpose?,
        depth: depth ?? this.depth,
        status: status ?? this.status,
        revision: revision ?? this.revision,
        pendingQuestion: identical(pendingQuestion, _keep) ? this.pendingQuestion : pendingQuestion as Question?,
        draftAnswer: identical(draftAnswer, _keep) ? this.draftAnswer : draftAnswer as String?,
        pendingAction: identical(pendingAction, _keep) ? this.pendingAction : pendingAction as PendingAction?,
        generatedResult:
            identical(generatedResult, _keep) ? this.generatedResult : generatedResult as ComposeResult?,
        editedPrompt: identical(editedPrompt, _keep) ? this.editedPrompt : editedPrompt as String?,
        lastReportId: lastReportId ?? this.lastReportId,
        createdAt: createdAt,
        updatedAt: updatedAt ?? DateTime.now(),
        turns: turns ?? this.turns,
      );
}

const _keep = Object();

String? encodeJson(Object? o) => o == null ? null : jsonEncode(o);
Map<String, dynamic>? decodeJson(Object? s) =>
    s == null ? null : (jsonDecode(s as String) as Map).cast<String, dynamic>();
