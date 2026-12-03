import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tampt/data/db/tampt_database.dart';
import 'package:tampt/data/models.dart';
import 'package:tampt/data/session_repository.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  test(
    'hapus semua sesi dan turn tetap kosong setelah basis data dibuka ulang',
    () async {
      final directory = await Directory.systemTemp.createTemp('tampt-stab-01-');
      addTearDown(() => directory.delete(recursive: true));
      final dbPath = p.join(directory.path, TamptDatabase.fileName);
      final initial = await TamptDatabase.open(
        factory: databaseFactoryFfi,
        path: dbPath,
      );

      try {
        final repository = SessionRepository(initial);
        final now = DateTime(2026, 12, 3);
        for (final id in ['sesi-1', 'sesi-2']) {
          await repository.save(
            Session(
              id: id,
              initialInput: 'Latihan SQL',
              purpose: Purpose.auto,
              depth: Depth.balanced,
              status: SessionStatus.draft,
              revision: 0,
              createdAt: now,
              updatedAt: now,
              turns: const [
                Turn(
                  position: 1,
                  questionId: 'q1',
                  field: 'output_format',
                  question: 'Mau latihan seperti apa?',
                  options: [],
                  outcome: TurnOutcome.answered,
                  answer: 'Latihan soal',
                ),
              ],
            ),
            allowCreate: true,
          );
        }
        expect(await repository.list(), hasLength(2));
        expect(await initial.db.query('turns'), hasLength(2));
        await repository.delete('sesi-1');
        expect((await repository.list()).single.id, 'sesi-2');
        expect(
          (await initial.db.query('turns')).single['session_id'],
          'sesi-2',
        );
        await repository.deleteAll();
      } finally {
        await initial.close();
      }

      final reopened = await TamptDatabase.open(
        factory: databaseFactoryFfi,
        path: dbPath,
      );
      addTearDown(reopened.close);
      expect(await SessionRepository(reopened).list(), isEmpty);
      expect(await reopened.db.query('turns'), isEmpty);
    },
  );
}
