import 'package:sqflite/sqflite.dart';

Future<Database> openStore({bool demo = false}) => openDatabase(
  demo ? 'farm-demo.db' : 'farm.db',
  version: 3,
  onConfigure: (db) async {
    await db.execute('PRAGMA foreign_keys=ON');
    await db.execute('PRAGMA busy_timeout=5000');
  },
  onUpgrade: migrate,
  onCreate: (db, v) => migrate(db, 0, v),
);
Future<void> migrate(Database db, int old, int version) async {
  if (old < 1) {
    await db.execute(
      '''CREATE TABLE local_questions(
local_id INTEGER PRIMARY KEY, submission_id TEXT NOT NULL UNIQUE, server_case_id TEXT UNIQUE,
farmer_id TEXT NOT NULL,crop_type TEXT NOT NULL,question_text TEXT NOT NULL,photo_path TEXT,
preferred_language TEXT NOT NULL,submission_status TEXT NOT NULL,ai_status TEXT NOT NULL,expert_status TEXT NOT NULL,
priority TEXT, requires_expert INTEGER NOT NULL DEFAULT 0,created_at TEXT NOT NULL,updated_at TEXT NOT NULL,
server_received_at TEXT,synced_at TEXT,retry_count INTEGER NOT NULL DEFAULT 0,last_error TEXT)''',
    );
    await db.execute('''CREATE TABLE local_responses(
response_id INTEGER PRIMARY KEY,local_question_id INTEGER NOT NULL REFERENCES local_questions(local_id),
server_response_id TEXT UNIQUE,response_type TEXT NOT NULL,response_text TEXT NOT NULL,response_language TEXT NOT NULL,
source_references TEXT,created_at TEXT NOT NULL,received_at TEXT NOT NULL,is_mock INTEGER NOT NULL,
UNIQUE(local_question_id,response_type))''');
    await db.execute(
      'CREATE TABLE sync_logs(log_id INTEGER PRIMARY KEY,submission_id TEXT NOT NULL,event_type TEXT NOT NULL,timestamp TEXT NOT NULL,error_message TEXT)',
    );
    await db.execute(
      'CREATE INDEX queue ON local_questions(submission_status,updated_at)',
    );
    await db.execute('CREATE INDEX recent ON local_questions(created_at)');
  }
  if (old < 2) {
    await db.execute('ALTER TABLE local_questions ADD COLUMN lease TEXT');
    await db.execute('ALTER TABLE local_questions ADD COLUMN retry_at TEXT');
    await db.execute(
      'CREATE TABLE demo_receipts(id TEXT PRIMARY KEY,received TEXT NOT NULL,urgent INTEGER NOT NULL)',
    );
  }
  if (old < 3 && version >= 3) {
    await db.execute(
      'CREATE TABLE installation(id INTEGER PRIMARY KEY CHECK(id=1), device_key TEXT NOT NULL)',
    );
  }
}
