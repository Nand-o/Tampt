import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tampt/data/db/tampt_database.dart';
import 'package:tampt/data/models.dart';
import 'package:tampt/data/session_repository.dart';
import 'package:tampt/features/session/session_controller.dart';

import 'support/fakes.dart';

const _answered = Turn(
  position: 1,
  questionId: 'q1',
  field: 'output_format',
  question: 'Mau belajar dengan cara apa?',
  options: ['Latihan', 'Ringkasan'],
  outcome: TurnOutcome.answered,
  answer: 'Latihan',
);

const _skipped = Turn(
  position: 2,
  questionId: 'q2',
  field: 'level',
  question: 'Sejauh mana kamu sudah memahami materinya?',
  options: ['Pemula', 'Lanjutan'],
  outcome: TurnOutcome.skipped,
);

Session _draft(String id) {
  final created = DateTime(2024, 1, 1);
  return Session(
    id: id,
    initialInput: 'Latihan graf',
    purpose: Purpose.learning,
    depth: Depth.deep,
    status: SessionStatus.draft,
    revision: 2,
    createdAt: created,
    updatedAt: created,
    turns: const [_answered, _skipped],
  );
}

void main() {
  setUpAll(sqfliteFfiInit);

  TamptDatabase? database;
  late String dbPath;
  late SessionRepository repository;

  Future<void> reopen() async {
    await database?.close();
    database = null;
    final opened = await TamptDatabase.open(
      factory: databaseFactoryFfi,
      path: dbPath,
      singleInstance: false,
    );
    database = opened;
    repository = SessionRepository(opened);
  }

  setUp(() async {
    final directory = await Directory.systemTemp.createTemp('tampt-qa-01-');
    dbPath = p.join(directory.path, TamptDatabase.fileName);
    addTearDown(() async {
      await database?.close();
      database = null;
      await databaseFactoryFfi.deleteDatabase(dbPath);
      await directory.delete();
    });
    await reopen();
  });

  test('aksi tertunda dilanjutkan sekali setelah membuka ulang file SQLite', () async {
    const active = Question(
      id: 'q3',
      field: 'scope',
      text: 'Apa fokus latihanmu?',
      options: ['Lintasan', 'Pohon'],
      outputRef: 'respons-sintetis-3',
    );
    const answer = 'Lintasan terpendek 😀';
    const action = PendingAction(
      intent: ComposeIntent.finalize,
      activeAnswer: answer,
      activeOutcome: TurnOutcome.answered,
    );
    final session = _draft('sesi-tertunda').copyWith(
      status: SessionStatus.clarifying,
      purposeResolved: ResolvedPurpose.learning,
      pendingQuestion: active,
      pendingAction: action,
      turns: const [_skipped, _answered],
    );
    expect(await repository.save(session, allowCreate: true), isTrue);
    const draftAnswer = '  Lintasan terpendek 😀\r\n';
    await repository.patch(session.id, {'draft_answer': draftAnswer});
    expect(await File(dbPath).exists(), isTrue);

    await reopen();
    final api = ScriptedApi(result);
    final controller = SessionController(repository: repository, api: api);
    addTearDown(controller.dispose);
    final restored = (await controller.load(session.id))!;
    expect(restored.status, SessionStatus.clarifying);
    expect(restored.purposeResolved, ResolvedPurpose.learning);
    expect(restored.revision, session.revision);
    expect(restored.createdAt, session.createdAt);
    expect(restored.pendingQuestion?.toJson(), active.toJson());
    expect(restored.pendingAction?.toJson(), action.toJson());
    expect(restored.draftAnswer, draftAnswer);
    expect(restored.turns.map((turn) => turn.toWire()), [
      _answered.toWire(),
      _skipped.toWire(),
    ]);
    expect(restored.turns.first.options, _answered.options);
    expect(restored.turns.last.options, _skipped.options);
    expect(api.requests, isEmpty);

    await controller.resume();
    expect(api.requests.single.intent, ComposeIntent.finalize);
    expect(api.requests.single.turns.map((turn) => turn.answer), [
      'Latihan',
      null,
      answer,
    ]);
    await reopen();
    final completed = (await repository.get(session.id))!;
    expect(completed.status, SessionStatus.completed);
    expect(completed.pendingAction, isNull);
    expect(completed.turns.map((turn) => turn.position), [1, 2, 3]);
    expect(completed.turns.last.answer, answer);
  });

  test('revisi sesi bertahan setelah file SQLite dibuka ulang', () async {
    final initial = _draft('sesi-revisi').copyWith(
      status: SessionStatus.completed,
      generatedResult: const ComposeResult(prompt: 'Prompt lama', readiness: Readiness.ready),
      editedPrompt: 'Prompt yang diedit',
    );
    await repository.save(initial, allowCreate: true);
    final api = ScriptedApi(question);
    final controller = SessionController(repository: repository, api: api);
    addTearDown(controller.dispose);
    await controller.load(initial.id);
    expect(await controller.reviseAnswer(1, 'Ringkasan graf'), isTrue);

    await reopen();
    final restarted = SessionController(repository: repository, api: api);
    addTearDown(restarted.dispose);
    final restored = (await restarted.load(initial.id))!;
    expect(restored.revision, initial.revision + 1);
    expect(restored.status, SessionStatus.draft);
    expect(restored.turns.single.answer, 'Ringkasan graf');
    expect(restored.generatedResult, isNull);
    expect(restored.editedPrompt, isNull);
    expect(api.requests, isEmpty);
    await restarted.resume();
    expect(api.requests.single.turns.single.answer, 'Ringkasan graf');
  });

  test('hasil asli dan edit verbatim bertahan dan riwayat mengikuti waktu perubahan', () async {
    const original = ComposeResult(
      prompt: 'Latihan graf\n[[TOPIK]]',
      readiness: Readiness.needsInput,
      unresolved: [
        Unresolved(field: 'topic', label: 'Topik', placeholder: '[[TOPIK]]'),
      ],
      refinements: ['Bentuk keluaran ditetapkan'],
      outputRef: 'respons-hasil-sintetis',
    );
    final edited = _draft('sesi-diedit').copyWith(
      status: SessionStatus.completed,
      generatedResult: original,
      updatedAt: DateTime(2024, 1, 1),
    );
    await repository.save(edited, allowCreate: true);
    final other = _draft('sesi-lain').copyWith(updatedAt: DateTime(2024, 1, 2));
    await repository.save(other, allowCreate: true);
    expect((await repository.list()).first.id, 'sesi-lain');

    const text = '  Latihan graf 😀\r\nLintasan  ';
    await repository.patch(edited.id, {'edited_prompt': text});
    await reopen();
    final sessions = await repository.list();
    expect(sessions.map((session) => session.id), ['sesi-diedit', 'sesi-lain']);
    final restored = sessions.first;
    expect(restored.currentPrompt, text);
    expect(restored.generatedResult?.toJson(), original.toJson());
    expect(restored.isEdited, isTrue);
    expect(restored.needsInput, isFalse);
    expect(restored.turns.map((turn) => turn.questionId), ['q1', 'q2']);
  });

  test(
    'gagal menulis turn membatalkan perubahan sesi dan turn sebelumnya',
    () async {
      final original = _draft('sesi-rollback');
      await repository.save(original, allowCreate: true);
      final incomplete = original.copyWith(
        initialInput: 'Draf revisi sintetis',
        revision: 3,
        turns: const [_skipped, _skipped],
      );

      await expectLater(
        repository.save(incomplete),
        throwsA(isA<DatabaseException>()),
      );
      await reopen();
      final restored = (await repository.get(original.id))!;
      expect(restored.initialInput, original.initialInput);
      expect(restored.revision, original.revision);
      expect(restored.turns.map((turn) => turn.toWire()), [
        _answered.toWire(),
        _skipped.toWire(),
      ]);
    },
  );

  test(
    'hapus satu, kaskade SQLite, dan hapus semua bertahan setelah buka ulang',
    () async {
      final deleted = _draft('sesi-1');
      for (final session in [deleted, _draft('sesi-2'), _draft('sesi-3')]) {
        await repository.save(session, allowCreate: true);
      }
      await repository.delete(deleted.id);

      await reopen();
      expect(
        (await repository.list()).map((session) => session.id),
        unorderedEquals(['sesi-2', 'sesi-3']),
      );
      expect(await repository.save(deleted), isFalse);
      expect(await repository.get(deleted.id), isNull);

      // Hapus langsung dari tabel induk untuk menguji kaskade bawaan SQLite.
      await database!.db.delete(
        'sessions',
        where: 'id = ?',
        whereArgs: ['sesi-2'],
      );
      final turns = await database!.db.query('turns');
      expect(turns.map((turn) => turn['session_id']), ['sesi-3', 'sesi-3']);
      await repository.deleteAll();

      await reopen();
      expect(await repository.list(), isEmpty);
      expect(await database!.db.query('turns'), isEmpty);
    },
  );
}
