import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import 'db/tampt_database.dart';
import 'models.dart';

/// Kontrak penyimpanan sesi lokal.
abstract interface class SessionStore {
  Future<List<Session>> list();
  Future<Session?> get(String id);

  /// Simpan sesi beserta seluruh turn aktifnya (cabang lama dibuang).
  /// Mengembalikan false bila sesi sudah dihapus (respons terlambat tidak menghidupkannya lagi).
  Future<bool> save(Session s, {bool allowCreate = false});

  /// Simpan kolom ringan seperti draft_answer, edited_prompt, depth, atau last_report_id.
  Future<void> patch(String id, Map<String, Object?> values);
  Future<void> delete(String id);
  Future<void> deleteAll();
}

/// Penyimpanan sesi SQLite. Setiap perubahan konteks dilakukan dalam satu transaksi.
class SessionRepository implements SessionStore {
  SessionRepository(this._database);
  final TamptDatabase _database;
  Database get _db => _database.db;

  @override
  Future<List<Session>> list() async {
    final rows = await _db.query('sessions', orderBy: 'updated_at DESC');
    final out = <Session>[];
    for (final r in rows) {
      out.add(_fromRow(r, await _turns(_db, r['id'] as String)));
    }
    return out;
  }

  @override
  Future<Session?> get(String id) async {
    final rows = await _db.query('sessions', where: 'id = ?', whereArgs: [id], limit: 1);
    if (rows.isEmpty) return null;
    return _fromRow(rows.first, await _turns(_db, id));
  }

  @override
  Future<bool> save(Session s, {bool allowCreate = false}) {
    return _db.transaction((txn) async {
      final exists = (await txn.query('sessions', columns: ['id'], where: 'id = ?', whereArgs: [s.id])).isNotEmpty;
      if (!exists && !allowCreate) return false;
      if (exists) {
        // Nomor laporan ditulis lewat patch dan bisa lebih baru dari snapshot sesi ini.
        await txn.update('sessions', _toRow(s), where: 'id = ?', whereArgs: [s.id]);
      } else {
        await txn.insert('sessions', {..._toRow(s), 'last_report_id': s.lastReportId});
      }
      await txn.delete('turns', where: 'session_id = ?', whereArgs: [s.id]);
      for (final t in s.turns) {
        await txn.insert('turns', {
          'session_id': s.id,
          'position': t.position,
          'question_id': t.questionId,
          'field': t.field,
          'question': t.question,
          'options': jsonEncode(t.options),
          'answer': t.answer,
          'outcome': t.outcome.name,
        });
      }
      return true;
    });
  }

  @override
  Future<void> patch(String id, Map<String, Object?> values) =>
      _db.update('sessions', {...values, 'updated_at': DateTime.now().millisecondsSinceEpoch},
          where: 'id = ?', whereArgs: [id]);

  @override
  Future<void> delete(String id) => _db.transaction((txn) async {
        await txn.delete('turns', where: 'session_id = ?', whereArgs: [id]);
        await txn.delete('sessions', where: 'id = ?', whereArgs: [id]);
      });

  @override
  Future<void> deleteAll() => _db.transaction((txn) async {
        await txn.delete('turns');
        await txn.delete('sessions');
      });

  static Future<List<Turn>> _turns(DatabaseExecutor db, String id) async {
    final rows = await db.query('turns', where: 'session_id = ?', whereArgs: [id], orderBy: 'position');
    return rows
        .map((r) => Turn(
              position: r['position'] as int,
              questionId: r['question_id'] as String,
              field: r['field'] as String,
              question: r['question'] as String,
              options: r['options'] == null ? const [] : (jsonDecode(r['options'] as String) as List).cast<String>(),
              answer: r['answer'] as String?,
              outcome: r['outcome'] == 'skipped' ? TurnOutcome.skipped : TurnOutcome.answered,
            ))
        .toList();
  }

  static Map<String, Object?> _toRow(Session s) => {
        'id': s.id,
        'initial_input': s.initialInput,
        'purpose': s.purpose.wire,
        'purpose_resolved': s.purposeResolved?.wire,
        'depth': s.depth.wire,
        'status': s.status.wire,
        'revision': s.revision,
        'pending_question': encodeJson(s.pendingQuestion?.toJson()),
        'draft_answer': s.draftAnswer,
        'pending_action': encodeJson(s.pendingAction?.toJson()),
        'generated_result': encodeJson(s.generatedResult?.toJson()),
        'edited_prompt': s.editedPrompt,
        'created_at': s.createdAt.millisecondsSinceEpoch,
        'updated_at': s.updatedAt.millisecondsSinceEpoch,
      };

  static Session _fromRow(Map<String, Object?> r, List<Turn> turns) {
    final q = decodeJson(r['pending_question']);
    final a = decodeJson(r['pending_action']);
    final g = decodeJson(r['generated_result']);
    return Session(
      id: r['id'] as String,
      initialInput: r['initial_input'] as String,
      purpose: Purpose.fromWire(r['purpose'] as String?),
      purposeResolved: ResolvedPurpose.fromWire(r['purpose_resolved'] as String?),
      depth: Depth.fromWire(r['depth'] as String?),
      status: SessionStatus.fromWire(r['status'] as String?),
      revision: r['revision'] as int,
      pendingQuestion: q == null ? null : Question.fromJson(q),
      draftAnswer: r['draft_answer'] as String?,
      pendingAction: a == null ? null : PendingAction.fromJson(a),
      generatedResult: g == null ? null : ComposeResult.fromJson(g),
      editedPrompt: r['edited_prompt'] as String?,
      lastReportId: r['last_report_id'] as String?,
      createdAt: DateTime.fromMillisecondsSinceEpoch(r['created_at'] as int),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(r['updated_at'] as int),
      turns: turns,
    );
  }
}
