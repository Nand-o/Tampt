import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Basis data lokal Tampt. Draf, turn, dan hasil hanya disimpan di perangkat.
class TamptDatabase {
  TamptDatabase._(this.db);
  final Database db;

  static const fileName = 'tampt.db';
  static const version = 2;

  static Future<TamptDatabase> open({DatabaseFactory? factory, String? path, bool singleInstance = true}) async {
    final f = factory ?? databaseFactory;
    final dbPath = path ?? p.join(await f.getDatabasesPath(), fileName);
    final db = await f.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: version,
        singleInstance: singleInstance,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: (db, v) => _migrate(db, 0, v),
        onUpgrade: _migrate,
      ),
    );
    return TamptDatabase._(db);
  }

  static Future<void> _migrate(Database db, int from, int to) async {
    if (from < 1) {
      await db.execute('''
        CREATE TABLE sessions (
          id TEXT PRIMARY KEY,
          initial_input TEXT NOT NULL,
          purpose TEXT NOT NULL,
          purpose_resolved TEXT,
          depth TEXT NOT NULL,
          status TEXT NOT NULL,
          revision INTEGER NOT NULL DEFAULT 0,
          pending_question TEXT,
          draft_answer TEXT,
          pending_action TEXT,
          generated_result TEXT,
          edited_prompt TEXT,
          created_at INTEGER NOT NULL,
          updated_at INTEGER NOT NULL
        )''');
      await db.execute('''
        CREATE TABLE turns (
          session_id TEXT NOT NULL REFERENCES sessions(id) ON DELETE CASCADE,
          position INTEGER NOT NULL,
          question_id TEXT NOT NULL,
          field TEXT NOT NULL,
          question TEXT NOT NULL,
          options TEXT,
          answer TEXT,
          outcome TEXT NOT NULL,
          PRIMARY KEY (session_id, position)
        )''');
      await db.execute('CREATE INDEX idx_sessions_updated ON sessions(updated_at DESC)');
    }
    if (from < 2 && to >= 2) {
      await db.execute('ALTER TABLE sessions ADD COLUMN last_report_id TEXT');
    }
  }

  Future<void> close() => db.close();
}
