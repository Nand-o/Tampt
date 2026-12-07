import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tampt/data/db/tampt_database.dart';
import 'package:tampt/data/session_repository.dart';

void main() {
  test('WF-T09 · file v1 mempertahankan sesi dan turn saat dimigrasikan ke v2', () async {
    sqfliteFfiInit();
    final dir = await Directory.systemTemp.createTemp('tampt-v1-');
    addTearDown(() => dir.delete(recursive: true));
    final path = p.join(dir.path, TamptDatabase.fileName);
    // Bekukan skema lama supaya fixture tidak ikut berubah saat aplikasi bermigrasi.
    final legacy = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) async {
          await db.execute('''CREATE TABLE sessions (
          id TEXT PRIMARY KEY, initial_input TEXT NOT NULL, purpose TEXT NOT NULL,
          purpose_resolved TEXT, depth TEXT NOT NULL, status TEXT NOT NULL,
          revision INTEGER NOT NULL DEFAULT 0, pending_question TEXT, draft_answer TEXT,
          pending_action TEXT, generated_result TEXT, edited_prompt TEXT,
          created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL)''');
          await db.execute('''CREATE TABLE turns (
          session_id TEXT NOT NULL REFERENCES sessions(id) ON DELETE CASCADE,
          position INTEGER NOT NULL, question_id TEXT NOT NULL, field TEXT NOT NULL,
          question TEXT NOT NULL, options TEXT, answer TEXT, outcome TEXT NOT NULL,
          PRIMARY KEY (session_id, position))''');
          await db.execute('CREATE INDEX idx_sessions_updated ON sessions(updated_at DESC)');
        },
      ),
    );
    final result = {
      'id': 'hasil',
      'initial_input': 'Susun latihan graf',
      'purpose': 'learning',
      'depth': 'deep',
      'status': 'completed',
      'revision': 2,
      'created_at': 100,
      'updated_at': 200,
      'generated_result': '{"prompt":"Asli","readiness":"ready"}',
      'edited_prompt': '  Edit 😀\r\n',
    };
    await legacy.insert('sessions', result);
    await legacy.insert('sessions', {
      'id': 'draf',
      'initial_input': 'Latihan graf kedua',
      'purpose': 'auto',
      'depth': 'balanced',
      'status': 'clarifying',
      'created_at': 201,
      'updated_at': 202,
      'pending_question': '{"id":"q2","field":"level","text":"Tingkat apa?"}',
      'draft_answer': 'Pemula',
      'pending_action': '{"intent":"next","activeAnswer":"Pemula","activeOutcome":"answered"}',
    });
    await legacy.insert('turns', {
      'session_id': 'hasil',
      'position': 1,
      'question_id': 'q1',
      'field': 'format',
      'question': 'Format apa?',
      'options': '["Kuis"]',
      'answer': 'Kuis',
      'outcome': 'answered',
    });
    final sessionsBefore = await legacy.query('sessions', orderBy: 'id');
    final turnsBefore = await legacy.query('turns');
    expect(await legacy.getVersion(), 1);
    await legacy.close();

    Future<TamptDatabase> open() => TamptDatabase.open(factory: databaseFactoryFfi, path: path);
    final migrated = await open();
    try {
      expect(await migrated.db.getVersion(), 2);
      expect(await migrated.db.query('sessions', orderBy: 'id'), [
        for (final old in sessionsBefore) {...old, 'last_report_id': null},
      ]);
      expect(await migrated.db.query('turns'), turnsBefore);
      final repo = SessionRepository(migrated);
      final snapshot = (await repo.get('hasil'))!;
      expect(snapshot.currentPrompt, result['edited_prompt']);
      expect(snapshot.lastReportId, isNull);
      await repo.patch('hasil', {'last_report_id': 'RPT-pertama'});
      await repo.patch('hasil', {'last_report_id': 'RPT-terakhir'});
      // Penyimpanan snapshot yang dibaca sebelum laporan tidak menghapus referensi.
      await repo.save(snapshot);
    } finally {
      await migrated.close();
    }
    final reopened = await open();
    try {
      final repo = SessionRepository(reopened);
      expect((await repo.get('hasil'))!.lastReportId, 'RPT-terakhir');
      expect((await repo.get('draf'))!.lastReportId, isNull);
      expect((await repo.get('hasil'))!.turns.single.answer, 'Kuis');
    } finally {
      await reopened.close();
    }
  });
}
