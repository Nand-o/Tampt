import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tampt/data/api/compose_api.dart';
import 'package:tampt/data/models.dart';
import 'package:tampt/data/session_repository.dart';
import 'package:tampt/features/session/session_controller.dart';

import 'support/fakes.dart';

class _ControlledSessionStore extends MemorySessionStore {
  bool failSave = false;
  Completer<void>? saveGate;

  @override
  Future<bool> save(Session session, {bool allowCreate = false}) async {
    if (failSave) throw StateError('Penyimpanan uji gagal');
    final gate = saveGate;
    if (gate != null) await gate.future;
    return super.save(session, allowCreate: allowCreate);
  }
}

void main() {
  late SessionRepository repo;
  late ScriptedApi api;
  late SessionController c;

  setUp(() async {
    repo = await memoryRepository();
    api = ScriptedApi(untilLimit);
    c = SessionController(repository: repo, api: api);
  });

  Future<void> startBalanced([String text = 'Bantu aku belajar JOIN']) =>
      c.start(input: text, purpose: Purpose.auto, depth: Depth.balanced);

  test('mulai sesi menyimpan draf dan menampilkan pertanyaan pertama', () async {
    await startBalanced();
    final s = c.session!;
    expect(s.status, SessionStatus.clarifying);
    expect(s.pendingQuestion!.id, 'q1');
    expect(s.purposeResolved, ResolvedPurpose.learning);
    expect((await repo.get(s.id))!.pendingQuestion!.id, 'q1');
    expect(api.requests.single.turns, isEmpty);
  });

  test('prompt lengkap langsung menjadi hasil dengan nol pertanyaan', () async {
    api.responder = (r) => result(r);
    await startBalanced();
    expect(c.session!.status, SessionStatus.completed);
    expect(c.session!.turns, isEmpty);
  });

  test('jawab dan lewati masuk hitungan sampai batas Seimbang', () async {
    await startBalanced();
    await c.answer('Latihan soal');
    await c.skip();
    expect(c.session!.turns.length, 2);
    expect(c.session!.turns[1].outcome, TurnOutcome.skipped);
    expect(c.visibleQuestionCount, 3);
    await c.answer('Pemula');
    expect(c.session!.status, SessionStatus.completed);
    expect(api.requests.last.turns.length, 3);
    expect(api.requests.last.turns.map((t) => t.position), [1, 2, 3]);
  });

  test('Buat sekarang memakai jawaban aktif yang sudah diketik', () async {
    await startBalanced();
    await c.setDraftAnswer('Ringkasan');
    await c.finalizeNow();
    final req = api.requests.last;
    expect(req.intent, ComposeIntent.finalize);
    expect(req.turns.single.answer, 'Ringkasan');
    expect(c.session!.status, SessionStatus.completed);
    expect(c.session!.turns.single.outcome, TurnOutcome.answered);
  });

  test('Buat sekarang dengan jawaban kosong dicatat sebagai dilewati', () async {
    await startBalanced();
    await c.setDraftAnswer('  \t\n ');
    await c.finalizeNow();
    expect(api.requests.last.turns.single.outcome, TurnOutcome.skipped);
    expect(api.requests.last.turns.single.answer, isNull);
  });

  for (final finalize in [false, true]) {
    test('${finalize ? 'Buat sekarang' : 'Lanjut'} menolak 601 code point sebelum mengirim', () async {
      await startBalanced();
      final valid = '${'x' * 596}😀👩‍💻';
      final tooLong = '${valid}x';

      Future<void> send(String text) async {
        if (finalize) {
          await c.setDraftAnswer(text);
          await c.finalizeNow();
        } else {
          await c.answer(text);
        }
      }

      await send(tooLong);
      expect(api.requests, hasLength(1));
      expect(c.session!.pendingQuestion!.id, 'q1');
      expect(c.session!.pendingAction, isNull);
      await send(' $valid ');
      expect(api.requests.last.turns.single.answer, valid);
    });
  }

  test('revisi jawaban memakai batas code point yang sama', () async {
    await startBalanced();
    await c.answer('Jawaban awal');
    final valid = '${'x' * 596}😀👩‍💻';

    expect(await c.reviseAnswer(1, ' \t\n '), isFalse);
    expect(await c.reviseAnswer(1, '${valid}x'), isFalse);
    expect(c.session!.turns.single.answer, 'Jawaban awal');
    expect(await c.reviseAnswer(1, ' $valid '), isTrue);
    expect(c.session!.turns.single.answer, valid);
    await c.resume();
    expect(api.requests.last.turns.single.answer, valid);
  });

  test('jawaban lama yang terlalu panjang dibuka lagi sebagai draf yang bisa diperbaiki', () async {
    await startBalanced();
    final stored = c.session!;
    final tooLong = 'x' * 601;
    await repo.save(stored.copyWith(pendingAction: PendingAction(
      intent: ComposeIntent.next,
      activeOutcome: TurnOutcome.answered,
      activeAnswer: tooLong,
    )));

    await c.load(stored.id);
    expect(c.session!.pendingQuestion!.id, 'q1');
    expect(c.session!.draftAnswer, tooLong);
    expect(c.session!.pendingAction, isNull);
    expect(api.requests, hasLength(1));
    await c.answer('x' * 600);
    expect((await repo.get(stored.id))!.turns.single.answer, 'x' * 600);
  });

  test('gagal mempertahankan pertanyaan, draf jawaban, dan aksi untuk coba lagi', () async {
    await startBalanced();
    api.responder = (_) => throw const ApiException(ApiFailureKind.offline, 'OFFLINE', 'x');
    await c.answer('Latihan soal');
    expect(c.error!.kind, ApiFailureKind.offline);
    expect(c.session!.turns, isEmpty);
    expect(c.session!.pendingQuestion!.id, 'q1');
    expect(c.session!.draftAnswer, 'Latihan soal');
    final failed = api.requests.last;

    // Restart aplikasi: aksi tertunda dibaca ulang dari SQLite.
    final restarted = SessionController(repository: repo, api: api);
    await restarted.load(c.session!.id);
    expect(restarted.session!.pendingAction!.activeAnswer, 'Latihan soal');

    api.responder = untilLimit;
    await restarted.resume();
    expect(restarted.session!.turns.single.answer, 'Latihan soal');
    expect(restarted.session!.pendingQuestion!.id, 'q2');
    final retry = api.requests.last;
    expect(retry.requestId, isNot(failed.requestId));
    expect(retry.toJson()..remove('requestId'), failed.toJson()..remove('requestId'));
    final saved = await repo.get(restarted.session!.id);
    expect(saved!.turns.single.answer, 'Latihan soal');
    expect(saved.pendingAction, isNull);
    final ids = api.requests.map((r) => r.requestId).toSet();
    expect(ids.length, api.requests.length, reason: 'retry memakai requestId baru');
  });

  test('aksi ganda saat loading hanya mengirim satu request', () async {
    await startBalanced();
    final sent = Completer<ComposeRequest>();
    final gate = Completer<ComposeResponse>();
    api.responder = (request) {
      sent.complete(request);
      return gate.future;
    };
    final f1 = c.answer('A');
    final f2 = c.answer('B');
    final f3 = c.skip();
    gate.complete(question(await sent.future));
    await Future.wait([f1, f2, f3]);
    expect(api.requests.length, 2);
    expect(c.session!.turns.single.answer, 'A');
  });

  test('respons dengan requestId salah ditolak dan snapshot jawaban bisa dicoba lagi', () async {
    await startBalanced();
    final sessionId = c.session!.id;
    api.responder = (request) => result(request, requestId: 'request-lain');

    await c.answer('Latihan soal');
    final failed = api.requests.last;
    expect(c.error?.code, 'BAD_RESPONSE');
    expect(c.session!.pendingQuestion!.id, 'q1');
    expect(c.session!.draftAnswer, 'Latihan soal');
    expect(c.session!.turns, isEmpty);
    final stored = (await repo.get(sessionId))!;
    expect(stored.pendingAction!.activeAnswer, 'Latihan soal');
    expect(stored.generatedResult, isNull);
    expect(stored.turns, isEmpty);

    api.responder = result;
    await c.resume();
    expect(api.requests.last.requestId, isNot(failed.requestId));
    expect(c.session!.turns.single.answer, 'Latihan soal');
    expect(c.session!.generatedResult, isNotNull);
  });

  test('respons pertanyaan saat finalisasi ditolak', () async {
    await startBalanced();
    api.responder = question;
    await c.finalizeNow();
    expect(c.error?.code, 'BAD_RESPONSE');
    expect(c.session!.pendingQuestion!.id, 'q1');
    expect(c.session!.pendingAction!.intent, ComposeIntent.finalize);
    expect(c.session!.turns, isEmpty);
  });

  test('gagal menyimpan aksi memberi error lokal dan retry mencatat jawaban sekali', () async {
    final store = _ControlledSessionStore();
    final controller = SessionController(repository: store, api: api);
    addTearDown(controller.dispose);
    final session = await controller.start(input: 'Latihan graf', purpose: Purpose.learning, depth: Depth.balanced);

    store.failSave = true;
    await controller.answer('Latihan soal');
    expect(controller.storageFailed, isTrue);
    expect(controller.error, isNull);
    expect(controller.session!.draftAnswer, 'Latihan soal');
    expect(controller.session!.pendingAction!.activeAnswer, 'Latihan soal');
    expect((await store.get(session.id))!.turns, isEmpty);
    expect(api.requests, hasLength(1));

    store.failSave = false;
    await controller.resume();
    expect(controller.storageFailed, isFalse);
    expect(api.requests, hasLength(2));
    expect(api.requests.last.turns.single.answer, 'Latihan soal');
    expect((await store.get(session.id))!.turns.single.answer, 'Latihan soal');
  });

  test('menunggu simpan lalu pindah sesi membatalkan pengiriman lama', () async {
    final store = _ControlledSessionStore();
    final controller = SessionController(repository: store, api: api);
    addTearDown(controller.dispose);
    final first = await controller.start(input: 'Latihan SQL', purpose: Purpose.learning, depth: Depth.balanced);
    final second = await controller.start(input: 'Latihan graf', purpose: Purpose.learning, depth: Depth.deep);
    await controller.load(first.id);

    final gate = store.saveGate = Completer<void>();
    final pending = controller.answer('Latihan soal');
    await controller.load(second.id);
    gate.complete();
    await pending;

    expect(api.requests, hasLength(2));
    expect(controller.session!.id, second.id);
    expect(controller.session!.turns, isEmpty);
  });

  test('menurunkan kedalaman tidak memicu request dan aksi berikutnya menyusun hasil', () async {
    await c.start(input: 'x', purpose: Purpose.auto, depth: Depth.deep);
    await c.answer('a');
    await c.answer('b');
    final before = api.requests.length;
    await c.setDepth(Depth.quick);
    expect(api.requests.length, before);
    expect(c.session!.turns.length, 2);
    await c.answer('c');
    expect(api.requests.last.depth, Depth.quick);
    expect(c.session!.status, SessionStatus.completed);
  });

  test('revisi jawaban membuang cabang setelahnya dan mengabaikan respons lama', () async {
    await c.start(input: 'x', purpose: Purpose.auto, depth: Depth.deep);
    await c.answer('ringkasan');
    await c.answer('pemula');
    expect(c.session!.turns.length, 2);

    final sent = Completer<ComposeRequest>();
    final gate = Completer<ComposeResponse>();
    api.responder = (request) {
      sent.complete(request);
      return gate.future;
    };
    final pending = c.answer('jawaban 3');
    // Revisi tidak diizinkan saat request berjalan.
    expect(await c.reviseAnswer(1, 'latihan'), isFalse);
    gate.complete(question(await sent.future));
    await pending;

    expect(await c.reviseAnswer(1, 'latihan'), isTrue);
    final s = c.session!;
    expect(s.turns.length, 1);
    expect(s.turns.single.answer, 'latihan');
    expect(s.status, SessionStatus.draft);
    expect(s.pendingQuestion, isNull);
    expect(s.pendingAction, isNull);
    expect(s.revision, 1);

    api.responder = untilLimit;
    await c.resume();
    expect(api.requests.last.turns.single.answer, 'latihan');
  });

  test('respons yang datang setelah revisi tidak mengisi cabang baru', () async {
    await startBalanced();
    await c.answer('Ringkasan');
    final sent = Completer<ComposeRequest>();
    final gate = Completer<ComposeResponse>();
    api.responder = (request) {
      sent.complete(request);
      return gate.future;
    };
    final pending = c.answer('Jawaban yang akan dibuang');
    final oldRequest = await sent.future;
    final s = c.session!;
    await c.load(s.id);
    expect(await c.reviseAnswer(1, 'Latihan'), isTrue);
    api.responder = untilLimit;
    await c.resume();
    gate.complete(result(oldRequest));
    await pending;
    expect(c.session!.revision, s.revision + 1);
    expect(c.session!.status, SessionStatus.clarifying);
    expect(c.session!.turns.single.answer, 'Latihan');
    expect((await repo.get(s.id))!.turns.single.answer, 'Latihan');
    expect(c.error, isNull);
  });

  test('revisi yang gagal disimpan mempertahankan cabang semula dan bisa dicoba ulang', () async {
    final store = _ControlledSessionStore();
    final controller = SessionController(repository: store, api: api);
    addTearDown(controller.dispose);
    await controller.start(input: 'Latihan graf', purpose: Purpose.learning, depth: Depth.balanced);
    await controller.answer('Ringkasan');
    final before = controller.session!;
    store.failSave = true;
    expect(await controller.reviseAnswer(1, 'Latihan'), isFalse);
    expect(controller.session, same(before));
    expect(await store.get(before.id), same(before));

    store.failSave = false;
    expect(await controller.reviseAnswer(1, 'Latihan'), isTrue);
    expect(controller.session!.turns.single.answer, 'Latihan');
    expect(api.requests, hasLength(2));
  });

  test('revisi input awal menghapus seluruh turn', () async {
    await startBalanced();
    await c.answer('a');
    await c.reviseInput(input: 'Bantu aku menulis email', purpose: Purpose.writing);
    expect(c.session!.turns, isEmpty);
    expect(c.session!.purpose, Purpose.writing);
    expect(c.session!.initialInput, 'Bantu aku menulis email');
  });

  for (final deleteAll in [false, true]) {
    test('respons terlambat tidak menghidupkan sesi setelah ${deleteAll ? 'hapus semua' : 'hapus satu'}', () async {
      await startBalanced();
      final id = c.session!.id;
      final sent = Completer<ComposeRequest>();
      final response = Completer<ComposeResponse>();
      api.responder = (request) {
        sent.complete(request);
        return response.future;
      };
      final pending = c.answer('A');
      final request = await sent.future;
      if (deleteAll) {
        await repo.deleteAll();
      } else {
        await repo.delete(id);
      }
      response.complete(result(request));
      await pending;
      expect(await repo.list(), isEmpty);
      expect(c.session, isNull);
    });
  }

  test('edit hasil disimpan dan status isian mengikuti teks editor', () async {
    api.responder = (r) => result(r,
        prompt: 'Ringkas:\n[[TEKS_SUMBER]]',
        unresolved: const [Unresolved(field: 'source_text', label: 'Teks', placeholder: '[[TEKS_SUMBER]]')]);
    await startBalanced();
    expect(c.session!.needsInput, isTrue);
    await c.updateEditedPrompt('Ringkas:\nIni teksnya');
    expect(c.session!.isEdited, isTrue);
    expect(c.session!.needsInput, isFalse);
    final reloaded = await repo.get(c.session!.id);
    expect(reloaded!.currentPrompt, 'Ringkas:\nIni teksnya');

    const edited = '[[TOPIK_BARU]] + [[TEKS_SUMBER]] + [[TOPIK_BARU]]';
    await c.updateEditedPrompt(edited);
    expect(c.session!.needsInput, isTrue);
    final visible = c.session!.generatedResult!.visibleUnresolved(edited);
    expect(visible.map((u) => u.placeholder), ['[[TOPIK_BARU]]', '[[TEKS_SUMBER]]']);
    expect(visible.last.label, 'Teks');

    await c.updateEditedPrompt('  \n');
    expect((await repo.get(c.session!.id))!.needsInput, isTrue);
  });

}
