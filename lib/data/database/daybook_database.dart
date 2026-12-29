import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:sqlite3/sqlite3.dart' as sq;

import '../../core/security/database_key_manager.dart' as km;

/// A single full-text search hit across `entries`, `notes`, or `tasks`.
class FtsSearchHit {
  final String entityType; // 'entry' | 'note' | 'task'
  final String entityId;
  final String dayKey;
  final String title;
  final String snippet;
  final double rank;
  final String matchSource; // 'fts5' | 'like_fallback'

  const FtsSearchHit({
    required this.entityType,
    required this.entityId,
    required this.dayKey,
    required this.title,
    required this.snippet,
    required this.rank,
    this.matchSource = 'fts5',
  });
}

/// Encrypted Drift database backed by SQLite3MultipleCiphers (`sqlite3mc`)
/// configured in SQLCipher 4 compatibility mode, with FTS5 search indexes.
///
/// Initialization security invariants:
/// 1. `PRAGMA cipher = 'sqlcipher'` and `PRAGMA legacy = 4` run FIRST.
/// 2. `PRAGMA key = "x'<64hex>'"` runs BEFORE any schema read/write or FTS5 call.
/// 3. `PRAGMA cipher_version` is verified non-empty (fails closed if unencrypted).
/// 4. A probe read executes immediately so wrong keys throw at open time.
/// 5. `PRAGMA foreign_keys = ON` and `PRAGMA secure_delete = ON` are enforced.
class DayBookDatabase extends GeneratedDatabase {
  static const int currentSchemaVersion = 7;
  static const String databaseFileName = 'daybook_encrypted.sqlite';

  String? _cipherVersion;

  String? get cipherVersion => _cipherVersion;

  DayBookDatabase._(super.executor);

  /// Opens an encrypted file-backed Drift database.
  static Future<DayBookDatabase> openEncryptedFile({
    required File file,
    required String hexKey,
    bool useSqlCipherCompat = true,
  }) async {
    final validKey = km.DatabaseKeyManager.validateHexKey(hexKey);
    if (!await file.parent.exists()) {
      await file.parent.create(recursive: true);
    }

    String? detectedCipher;
    final executor = NativeDatabase(
      file,
      setup: (rawDb) {
        detectedCipher = _configureEncryptedConnection(
          rawDb,
          validKey: validKey,
          enableWal: true,
          useSqlCipherCompat: useSqlCipherCompat,
        );
      },
    );

    final db = DayBookDatabase._(executor);
    // Trigger eager open + cipher verification + schema creation now.
    await db.customSelect('SELECT count(*) AS c FROM sqlite_master;').getSingle();
    db._cipherVersion = detectedCipher;
    return db;
  }

  /// Opens an in-memory Drift database exercising the same PRAGMA + FTS5 setup.
  /// Intended strictly for fast unit tests; disk-encryption tests MUST use [openEncryptedFile].
  static Future<DayBookDatabase> openInMemoryEncrypted({
    required String hexKey,
    bool useSqlCipherCompat = true,
  }) async {
    final validKey = km.DatabaseKeyManager.validateHexKey(hexKey);
    String? detectedCipher;
    final executor = NativeDatabase.memory(
      setup: (rawDb) {
        detectedCipher = _configureEncryptedConnection(
          rawDb,
          validKey: validKey,
          enableWal: false,
          useSqlCipherCompat: useSqlCipherCompat,
        );
      },
    );
    final db = DayBookDatabase._(executor);
    await db.customSelect('SELECT count(*) AS c FROM sqlite_master;').getSingle();
    db._cipherVersion = detectedCipher;
    return db;
  }

  static String _configureEncryptedConnection(
    sq.Database rawDb, {
    required String validKey,
    required bool enableWal,
    required bool useSqlCipherCompat,
  }) {
    if (useSqlCipherCompat) {
      // Configure SQLCipher 4 compatibility BEFORE setting the key.
      rawDb.execute("PRAGMA cipher = 'sqlcipher';");
      rawDb.execute('PRAGMA legacy = 4;');
    }

    // Must run BEFORE any query, pragma reading schema, or FTS5 init.
    rawDb.execute(km.DatabaseKeyManager.formatPragmaKeySql(validKey));

    // Fail closed if the underlying sqlite3 native binary lacks encryption.
    // SQLite3MultipleCiphers exposes `sqlite3mc_version()`; official SQLCipher exposes `PRAGMA cipher_version`.
    String version = '';
    try {
      final mcRows = rawDb.select('SELECT sqlite3mc_version() AS v;');
      if (mcRows.isNotEmpty) {
        final v = mcRows.first.values.first?.toString().trim() ?? '';
        if (v.isNotEmpty) {
          final activeCipher = rawDb.select('PRAGMA cipher;');
          final cipherName = activeCipher.isNotEmpty
              ? (activeCipher.first.values.first?.toString().trim() ?? '')
              : '';
          if (useSqlCipherCompat && cipherName.toLowerCase() != 'sqlcipher') {
            throw StateError(
              'Expected SQLCipher compatibility mode, got cipher "$cipherName".',
            );
          }
          version = 'sqlite3mc/$v ($cipherName)';
        }
      }
    } on sq.SqliteException {
      // Fallback check for official SQLCipher builds.
    }

    if (version.isEmpty) {
      final cipherRows = rawDb.select('PRAGMA cipher_version;');
      if (cipherRows.isNotEmpty) {
        final v = cipherRows.first.values.first?.toString().trim() ?? '';
        if (v.isNotEmpty) {
          version = 'sqlcipher/$v';
        }
      }
    }

    if (version.isEmpty) {
      throw StateError(
        'SQLite encryption library is inactive (neither sqlite3mc_version() nor '
        'PRAGMA cipher_version returned a value). Check hooks.user_defines.sqlite3.source = sqlite3mc.',
      );
    }

    // Probe sqlite_master immediately so wrong-key opens fail closed.
    rawDb.select('SELECT count(*) FROM sqlite_master;');

    rawDb.execute('PRAGMA foreign_keys = ON;');
    rawDb.execute('PRAGMA secure_delete = ON;');
    if (enableWal) {
      rawDb.execute('PRAGMA journal_mode = WAL;');
    }
    return version;
  }

  /// Reads the active encryption engine version string from the connection.
  Future<String> queryCipherVersion() async => cipherVersion ?? '';

  /// Reads the SQLite runtime version string.
  Future<String> querySqliteVersion() async {
    final row = await customSelect('SELECT sqlite_version() AS v;').getSingle();
    return row.read<String>('v');
  }

  /// Returns `storage_meta` value for [key], or `null` if absent.
  Future<String?> getMeta(String key) async {
    final rows = await customSelect(
      'SELECT value FROM storage_meta WHERE key = ?;',
      variables: [Variable.withString(key)],
    ).get();
    if (rows.isEmpty) return null;
    return rows.first.read<String>('value');
  }

  /// Upserts a `storage_meta` entry.
  Future<void> setMeta(String key, String value) => customStatement(
        'INSERT INTO storage_meta (key, value) VALUES (?, ?) '
        'ON CONFLICT(key) DO UPDATE SET value = excluded.value;',
        [key, value],
      );

  /// Queries row count for a known table name (validated against allowlist).
  Future<int> tableRowCount(String tableName) async {
    if (!managedTableNames.contains(tableName)) {
      throw ArgumentError.value(tableName, 'tableName', 'Unknown managed table.');
    }
    final row = await customSelect('SELECT COUNT(*) AS c FROM $tableName;').getSingle();
    return row.read<int>('c');
  }

  /// Builds a full-text search query service bound to this encrypted database.
  DayBookFtsSearchService get search => DayBookFtsSearchService(this);

  @override
  Iterable<TableInfo<Table, Object?>> get allTables => const [];

  @override
  int get schemaVersion => currentSchemaVersion;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          for (final stmt in schemaV1Statements) {
            await customStatement(stmt);
          }
          for (final stmt in schemaV2MigrationStatements) {
            await customStatement(stmt);
          }
          for (final stmt in schemaV3MigrationStatements) {
            await customStatement(stmt);
          }
          for (final stmt in schemaV4MigrationStatements) {
            await customStatement(stmt);
          }
          for (final stmt in schemaV5MigrationStatements) {
            await customStatement(stmt);
          }
          for (final stmt in schemaV6MigrationStatements) {
            await customStatement(stmt);
          }
          for (final stmt in schemaV7MigrationStatements) {
            await customStatement(stmt);
          }
        },
        onUpgrade: (m, from, to) async {
          if (from < 2) {
            for (final stmt in schemaV2MigrationStatements) {
              await customStatement(stmt);
            }
          }
          if (from < 3) {
            for (final stmt in schemaV3MigrationStatements) {
              await customStatement(stmt);
            }
          }
          if (from < 4) {
            for (final stmt in schemaV4MigrationStatements) {
              await customStatement(stmt);
            }
          }
          if (from < 5) {
            for (final stmt in schemaV5MigrationStatements) {
              await customStatement(stmt);
            }
          }
          if (from < 6) {
            for (final stmt in schemaV6MigrationStatements) {
              await customStatement(stmt);
            }
          }
          if (from < 7) {
            for (final stmt in schemaV7MigrationStatements) {
              await customStatement(stmt);
            }
          }
        },
      );

  static const Set<String> managedTableNames = {
    'storage_meta',
    'settings',
    'areas',
    'area_targets',
    'area_snapshots',
    'area_nudge_log',
    'modes',
    'mode_schedules',
    'rules',
    'rule_runs',
    'entries',
    'tasks',
    'goals',
    'alarms',
    'plan_blocks',
    'chat_messages',
    'memories',
    'habits',
    'habit_logs',
    'focus_sessions',
    'expenses',
    'dhar_records',
    'people',
    'notes',
    'courses',
    'exams',
    'assignments',
    'time_entries',
    'calibration_stats',
    'reviews',
    'review_answers',
    'chapters',
    'decisions',
    'decision_reviews',
    'places',
    'place_events',
    'commute_stats',
    'subscriptions',
    'packs',
    'medicine_schedules',
    'dose_logs',
    'warranties',
    'trips',
    'trip_items',
    'routines',
    'routine_steps',
    'routine_runs',
    'spaces',
    'space_members',
    'space_items',
    'quests',
    'quest_members',
  };

  /// Encrypted schema v6 -> v7 migration statements (Part 22: Shared Spaces & Quests).
  static const List<String> schemaV7MigrationStatements = [
    '''
CREATE TABLE IF NOT EXISTS spaces (
  id TEXT NOT NULL PRIMARY KEY,
  key_epoch INTEGER NOT NULL DEFAULT 1,
  raw_json TEXT NOT NULL
);''',
    '''
CREATE TABLE IF NOT EXISTS space_members (
  id TEXT NOT NULL PRIMARY KEY,
  space_id TEXT NOT NULL,
  user_id TEXT NOT NULL,
  role TEXT NOT NULL,
  raw_json TEXT NOT NULL
);''',
    'CREATE INDEX IF NOT EXISTS idx_space_members_space ON space_members(space_id);',
    '''
CREATE TABLE IF NOT EXISTS space_items (
  id TEXT NOT NULL PRIMARY KEY,
  space_id TEXT NOT NULL,
  key_epoch INTEGER NOT NULL,
  is_tombstone INTEGER NOT NULL DEFAULT 0,
  raw_json TEXT NOT NULL
);''',
    'CREATE INDEX IF NOT EXISTS idx_space_items_space ON space_items(space_id);',
    '''
CREATE TABLE IF NOT EXISTS quests (
  id TEXT NOT NULL PRIMARY KEY,
  space_id TEXT NOT NULL,
  kind TEXT NOT NULL,
  raw_json TEXT NOT NULL
);''',
    '''
CREATE TABLE IF NOT EXISTS quest_members (
  id TEXT NOT NULL PRIMARY KEY,
  quest_id TEXT NOT NULL,
  user_id TEXT NOT NULL,
  raw_json TEXT NOT NULL
);''',
    'CREATE INDEX IF NOT EXISTS idx_quest_members_quest ON quest_members(quest_id);',
  ];

  /// Encrypted schema v5 -> v6 migration statements (Part 18: Routine Player).
  static const List<String> schemaV6MigrationStatements = [
    '''
CREATE TABLE IF NOT EXISTS routines (
  id TEXT NOT NULL PRIMARY KEY,
  template_key TEXT NOT NULL DEFAULT 'custom',
  current_streak INTEGER NOT NULL DEFAULT 0,
  updated_at INTEGER NOT NULL,
  raw_json TEXT NOT NULL
);''',
    '''
CREATE TABLE IF NOT EXISTS routine_steps (
  id TEXT NOT NULL PRIMARY KEY,
  routine_id TEXT NOT NULL,
  sort_order INTEGER NOT NULL DEFAULT 0,
  raw_json TEXT NOT NULL
);''',
    'CREATE INDEX IF NOT EXISTS idx_routine_steps_routine ON routine_steps(routine_id, sort_order);',
    '''
CREATE TABLE IF NOT EXISTS routine_runs (
  id TEXT NOT NULL PRIMARY KEY,
  routine_id TEXT NOT NULL,
  status TEXT NOT NULL,
  started_at INTEGER NOT NULL,
  raw_json TEXT NOT NULL
);''',
    'CREATE INDEX IF NOT EXISTS idx_routine_runs_status ON routine_runs(status);',
    'CREATE INDEX IF NOT EXISTS idx_routine_runs_started ON routine_runs(started_at);',
  ];

  /// Encrypted schema v4 -> v5 migration statements (Part 21: Life Admin).
  /// Note: `vault_items` is intentionally isolated in `daybook_vault.sqlite`.
  static const List<String> schemaV5MigrationStatements = [
    '''
CREATE TABLE IF NOT EXISTS subscriptions (
  id TEXT NOT NULL PRIMARY KEY,
  next_renewal_ts INTEGER NOT NULL,
  raw_json TEXT NOT NULL
);''',
    '''
CREATE TABLE IF NOT EXISTS packs (
  id TEXT NOT NULL PRIMARY KEY,
  expiry_ts INTEGER NOT NULL,
  raw_json TEXT NOT NULL
);''',
    '''
CREATE TABLE IF NOT EXISTS medicine_schedules (
  id TEXT NOT NULL PRIMARY KEY,
  enabled INTEGER NOT NULL DEFAULT 1,
  raw_json TEXT NOT NULL
);''',
    '''
CREATE TABLE IF NOT EXISTS dose_logs (
  id TEXT NOT NULL PRIMARY KEY,
  schedule_id TEXT NOT NULL,
  logged_at INTEGER NOT NULL,
  raw_json TEXT NOT NULL
);''',
    'CREATE INDEX IF NOT EXISTS idx_dose_logs_sched ON dose_logs(schedule_id);',
    '''
CREATE TABLE IF NOT EXISTS warranties (
  id TEXT NOT NULL PRIMARY KEY,
  warranty_end_ts INTEGER NOT NULL,
  raw_json TEXT NOT NULL
);''',
    '''
CREATE TABLE IF NOT EXISTS trips (
  id TEXT NOT NULL PRIMARY KEY,
  start_date INTEGER NOT NULL,
  raw_json TEXT NOT NULL
);''',
    '''
CREATE TABLE IF NOT EXISTS trip_items (
  id TEXT NOT NULL PRIMARY KEY,
  trip_id TEXT NOT NULL,
  raw_json TEXT NOT NULL
);''',
    'CREATE INDEX IF NOT EXISTS idx_trip_items_trip ON trip_items(trip_id);',
  ];

  /// Encrypted schema v3 -> v4 migration statements (Part 20: Places & Smart Context).
  static const List<String> schemaV4MigrationStatements = [
    '''
CREATE TABLE IF NOT EXISTS places (
  id TEXT NOT NULL PRIMARY KEY,
  visit_count INTEGER NOT NULL DEFAULT 0,
  geofence_enabled INTEGER NOT NULL DEFAULT 1,
  raw_json TEXT NOT NULL
);''',
    '''
CREATE TABLE IF NOT EXISTS place_events (
  id TEXT NOT NULL PRIMARY KEY,
  place_id TEXT NOT NULL,
  day_key TEXT NOT NULL,
  ts INTEGER NOT NULL,
  raw_json TEXT NOT NULL
);''',
    'CREATE INDEX IF NOT EXISTS idx_place_events_day ON place_events(day_key);',
    'CREATE INDEX IF NOT EXISTS idx_place_events_place ON place_events(place_id);',
    '''
CREATE TABLE IF NOT EXISTS commute_stats (
  route_key TEXT NOT NULL PRIMARY KEY,
  sample_count INTEGER NOT NULL DEFAULT 0,
  typical_minutes INTEGER NOT NULL DEFAULT 0,
  raw_json TEXT NOT NULL
);''',
  ];

  /// Encrypted schema v2 -> v3 migration statements (Part 19: Reviews, Chapters, Decisions).
  static const List<String> schemaV3MigrationStatements = [
    '''
CREATE TABLE IF NOT EXISTS reviews (
  id TEXT NOT NULL PRIMARY KEY,
  period TEXT NOT NULL,
  period_key TEXT NOT NULL,
  created_at INTEGER NOT NULL,
  raw_json TEXT NOT NULL
);''',
    'CREATE INDEX IF NOT EXISTS idx_reviews_period ON reviews(period, period_key);',
    '''
CREATE TABLE IF NOT EXISTS review_answers (
  id TEXT NOT NULL PRIMARY KEY,
  review_id TEXT NOT NULL,
  prompt_key TEXT NOT NULL,
  raw_json TEXT NOT NULL
);''',
    'CREATE INDEX IF NOT EXISTS idx_review_answers_review ON review_answers(review_id);',
    '''
CREATE TABLE IF NOT EXISTS chapters (
  id TEXT NOT NULL PRIMARY KEY,
  start_date INTEGER NOT NULL,
  raw_json TEXT NOT NULL
);''',
    '''
CREATE TABLE IF NOT EXISTS decisions (
  id TEXT NOT NULL PRIMARY KEY,
  review_date INTEGER NOT NULL,
  area_id TEXT,
  raw_json TEXT NOT NULL
);''',
    'CREATE INDEX IF NOT EXISTS idx_decisions_review_date ON decisions(review_date);',
    '''
CREATE TABLE IF NOT EXISTS decision_reviews (
  id TEXT NOT NULL PRIMARY KEY,
  decision_id TEXT NOT NULL UNIQUE,
  reviewed_at INTEGER NOT NULL,
  raw_json TEXT NOT NULL
);''',
  ];

  /// Encrypted schema v1 -> v2 migration statements (Part 17: Time Tracking & Calibration).
  static const List<String> schemaV2MigrationStatements = [
    '''
CREATE TABLE IF NOT EXISTS time_entries (
  id TEXT NOT NULL PRIMARY KEY,
  task_id TEXT,
  area_id TEXT,
  start_ts INTEGER NOT NULL,
  end_ts INTEGER NOT NULL,
  source TEXT NOT NULL,
  raw_json TEXT NOT NULL
);''',
    'CREATE INDEX IF NOT EXISTS idx_time_entries_task ON time_entries(task_id);',
    'CREATE INDEX IF NOT EXISTS idx_time_entries_area ON time_entries(area_id);',
    'CREATE INDEX IF NOT EXISTS idx_time_entries_start ON time_entries(start_ts);',
    '''
CREATE TABLE IF NOT EXISTS calibration_stats (
  bucket_key TEXT NOT NULL PRIMARY KEY,
  sample_count INTEGER NOT NULL DEFAULT 0,
  shrunk_factor REAL NOT NULL DEFAULT 1.0,
  raw_json TEXT NOT NULL
);''',
  ];

  /// Complete v1 schema DDL for the encrypted Drift database, including FTS5
  /// virtual tables (`unicode61 remove_diacritics 0` to keep Bangla vowel signs)
  /// and automatic INSERT/UPDATE/DELETE synchronization triggers.
  static const List<String> schemaV1Statements = [
    '''
CREATE TABLE IF NOT EXISTS storage_meta (
  key TEXT NOT NULL PRIMARY KEY,
  value TEXT NOT NULL
);''',
    '''
CREATE TABLE IF NOT EXISTS settings (
  key TEXT NOT NULL PRIMARY KEY,
  value TEXT NOT NULL
);''',
    '''
CREATE TABLE IF NOT EXISTS areas (
  id TEXT NOT NULL PRIMARY KEY,
  sort_order INTEGER NOT NULL DEFAULT 0,
  is_archived INTEGER NOT NULL DEFAULT 0,
  raw_json TEXT NOT NULL
);''',
    '''
CREATE TABLE IF NOT EXISTS area_targets (
  id TEXT NOT NULL PRIMARY KEY,
  area_id TEXT NOT NULL,
  is_active INTEGER NOT NULL DEFAULT 1,
  raw_json TEXT NOT NULL
);''',
    'CREATE INDEX IF NOT EXISTS idx_area_targets_area ON area_targets(area_id);',
    '''
CREATE TABLE IF NOT EXISTS area_snapshots (
  id TEXT NOT NULL PRIMARY KEY,
  quarter_key TEXT NOT NULL UNIQUE,
  raw_json TEXT NOT NULL
);''',
    '''
CREATE TABLE IF NOT EXISTS area_nudge_log (
  id TEXT NOT NULL PRIMARY KEY,
  area_id TEXT NOT NULL,
  week_key TEXT NOT NULL,
  raw_json TEXT NOT NULL
);''',
    'CREATE INDEX IF NOT EXISTS idx_area_nudge_week ON area_nudge_log(week_key);',
    '''
CREATE TABLE IF NOT EXISTS modes (
  id TEXT NOT NULL PRIMARY KEY,
  is_active INTEGER NOT NULL DEFAULT 0,
  raw_json TEXT NOT NULL
);''',
    '''
CREATE TABLE IF NOT EXISTS mode_schedules (
  id TEXT NOT NULL PRIMARY KEY,
  mode_id TEXT NOT NULL,
  priority INTEGER NOT NULL DEFAULT 0,
  raw_json TEXT NOT NULL
);''',
    'CREATE INDEX IF NOT EXISTS idx_mode_schedules_mode ON mode_schedules(mode_id);',
    '''
CREATE TABLE IF NOT EXISTS rules (
  id TEXT NOT NULL PRIMARY KEY,
  enabled INTEGER NOT NULL DEFAULT 1,
  raw_json TEXT NOT NULL
);''',
    '''
CREATE TABLE IF NOT EXISTS rule_runs (
  id TEXT NOT NULL PRIMARY KEY,
  rule_id TEXT NOT NULL,
  day_key TEXT NOT NULL,
  ran_at INTEGER NOT NULL,
  raw_json TEXT NOT NULL
);''',
    'CREATE INDEX IF NOT EXISTS idx_rule_runs_rule_day ON rule_runs(rule_id, day_key);',
    '''
CREATE TABLE IF NOT EXISTS entries (
  id TEXT NOT NULL PRIMARY KEY,
  type TEXT NOT NULL,
  ts INTEGER NOT NULL,
  day_key TEXT NOT NULL,
  search_text TEXT NOT NULL,
  raw_json TEXT NOT NULL
);''',
    'CREATE INDEX IF NOT EXISTS idx_entries_day_key ON entries(day_key);',
    'CREATE INDEX IF NOT EXISTS idx_entries_ts ON entries(ts);',
    '''
CREATE TABLE IF NOT EXISTS tasks (
  id TEXT NOT NULL PRIMARY KEY,
  title TEXT NOT NULL,
  notes TEXT NOT NULL DEFAULT '',
  status INTEGER NOT NULL,
  due_at INTEGER,
  area_id TEXT,
  raw_json TEXT NOT NULL
);''',
    'CREATE INDEX IF NOT EXISTS idx_tasks_status ON tasks(status);',
    'CREATE INDEX IF NOT EXISTS idx_tasks_area_id ON tasks(area_id);',
    '''
CREATE TABLE IF NOT EXISTS goals (
  id TEXT NOT NULL PRIMARY KEY,
  area_id TEXT,
  raw_json TEXT NOT NULL
);''',
    '''
CREATE TABLE IF NOT EXISTS alarms (
  id TEXT NOT NULL PRIMARY KEY,
  is_enabled INTEGER NOT NULL DEFAULT 1,
  raw_json TEXT NOT NULL
);''',
    '''
CREATE TABLE IF NOT EXISTS plan_blocks (
  id TEXT NOT NULL PRIMARY KEY,
  start_minute INTEGER NOT NULL,
  raw_json TEXT NOT NULL
);''',
    '''
CREATE TABLE IF NOT EXISTS chat_messages (
  id TEXT NOT NULL PRIMARY KEY,
  ts INTEGER NOT NULL,
  raw_json TEXT NOT NULL
);''',
    '''
CREATE TABLE IF NOT EXISTS memories (
  id TEXT NOT NULL PRIMARY KEY,
  memory_key TEXT NOT NULL,
  raw_json TEXT NOT NULL
);''',
    '''
CREATE TABLE IF NOT EXISTS habits (
  id TEXT NOT NULL PRIMARY KEY,
  area_id TEXT,
  raw_json TEXT NOT NULL
);''',
    '''
CREATE TABLE IF NOT EXISTS habit_logs (
  id TEXT NOT NULL PRIMARY KEY,
  habit_id TEXT NOT NULL,
  day_key TEXT NOT NULL,
  raw_json TEXT NOT NULL
);''',
    'CREATE INDEX IF NOT EXISTS idx_habit_logs_habit_day ON habit_logs(habit_id, day_key);',
    '''
CREATE TABLE IF NOT EXISTS focus_sessions (
  id TEXT NOT NULL PRIMARY KEY,
  task_id TEXT,
  area_id TEXT,
  raw_json TEXT NOT NULL
);''',
    '''
CREATE TABLE IF NOT EXISTS expenses (
  id TEXT NOT NULL PRIMARY KEY,
  day_key TEXT NOT NULL,
  amount_paisa INTEGER NOT NULL,
  area_id TEXT,
  raw_json TEXT NOT NULL
);''',
    'CREATE INDEX IF NOT EXISTS idx_expenses_day_key ON expenses(day_key);',
    '''
CREATE TABLE IF NOT EXISTS dhar_records (
  id TEXT NOT NULL PRIMARY KEY,
  person_id TEXT NOT NULL,
  raw_json TEXT NOT NULL
);''',
    '''
CREATE TABLE IF NOT EXISTS people (
  id TEXT NOT NULL PRIMARY KEY,
  name TEXT NOT NULL,
  raw_json TEXT NOT NULL
);''',
    '''
CREATE TABLE IF NOT EXISTS notes (
  id TEXT NOT NULL PRIMARY KEY,
  title TEXT NOT NULL,
  body TEXT NOT NULL,
  day_key TEXT NOT NULL,
  area_id TEXT,
  raw_json TEXT NOT NULL
);''',
    'CREATE INDEX IF NOT EXISTS idx_notes_day_key ON notes(day_key);',
    'CREATE INDEX IF NOT EXISTS idx_notes_area_id ON notes(area_id);',
    '''
CREATE TABLE IF NOT EXISTS courses (
  id TEXT NOT NULL PRIMARY KEY,
  raw_json TEXT NOT NULL
);''',
    '''
CREATE TABLE IF NOT EXISTS exams (
  id TEXT NOT NULL PRIMARY KEY,
  course_id TEXT NOT NULL,
  raw_json TEXT NOT NULL
);''',
    '''
CREATE TABLE IF NOT EXISTS assignments (
  id TEXT NOT NULL PRIMARY KEY,
  course_id TEXT NOT NULL,
  raw_json TEXT NOT NULL
);''',
    // --- FTS5 virtual tables (preserve Bangla combining vowel signs) ---
    '''
CREATE VIRTUAL TABLE IF NOT EXISTS entries_fts USING fts5(
  entry_id UNINDEXED,
  day_key UNINDEXED,
  entry_type UNINDEXED,
  content,
  tokenize = 'unicode61 remove_diacritics 0'
);''',
    '''
CREATE VIRTUAL TABLE IF NOT EXISTS notes_fts USING fts5(
  note_id UNINDEXED,
  day_key UNINDEXED,
  title,
  body,
  tokenize = 'unicode61 remove_diacritics 0'
);''',
    '''
CREATE VIRTUAL TABLE IF NOT EXISTS tasks_fts USING fts5(
  task_id UNINDEXED,
  title,
  notes,
  tokenize = 'unicode61 remove_diacritics 0'
);''',
    // --- Sync triggers: entries -> entries_fts ---
    '''
CREATE TRIGGER IF NOT EXISTS trg_entries_ai AFTER INSERT ON entries BEGIN
  INSERT INTO entries_fts(entry_id, day_key, entry_type, content)
  VALUES (new.id, new.day_key, new.type, new.search_text);
END;''',
    '''
CREATE TRIGGER IF NOT EXISTS trg_entries_ad AFTER DELETE ON entries BEGIN
  DELETE FROM entries_fts WHERE entry_id = old.id;
END;''',
    '''
CREATE TRIGGER IF NOT EXISTS trg_entries_au AFTER UPDATE ON entries BEGIN
  DELETE FROM entries_fts WHERE entry_id = old.id;
  INSERT INTO entries_fts(entry_id, day_key, entry_type, content)
  VALUES (new.id, new.day_key, new.type, new.search_text);
END;''',
    // --- Sync triggers: notes -> notes_fts ---
    '''
CREATE TRIGGER IF NOT EXISTS trg_notes_ai AFTER INSERT ON notes BEGIN
  INSERT INTO notes_fts(note_id, day_key, title, body)
  VALUES (new.id, new.day_key, new.title, new.body);
END;''',
    '''
CREATE TRIGGER IF NOT EXISTS trg_notes_ad AFTER DELETE ON notes BEGIN
  DELETE FROM notes_fts WHERE note_id = old.id;
END;''',
    '''
CREATE TRIGGER IF NOT EXISTS trg_notes_au AFTER UPDATE ON notes BEGIN
  DELETE FROM notes_fts WHERE note_id = old.id;
  INSERT INTO notes_fts(note_id, day_key, title, body)
  VALUES (new.id, new.day_key, new.title, new.body);
END;''',
    // --- Sync triggers: tasks -> tasks_fts ---
    '''
CREATE TRIGGER IF NOT EXISTS trg_tasks_ai AFTER INSERT ON tasks BEGIN
  INSERT INTO tasks_fts(task_id, title, notes)
  VALUES (new.id, new.title, new.notes);
END;''',
    '''
CREATE TRIGGER IF NOT EXISTS trg_tasks_ad AFTER DELETE ON tasks BEGIN
  DELETE FROM tasks_fts WHERE task_id = old.id;
END;''',
    '''
CREATE TRIGGER IF NOT EXISTS trg_tasks_au AFTER UPDATE ON tasks BEGIN
  DELETE FROM tasks_fts WHERE task_id = old.id;
  INSERT INTO tasks_fts(task_id, title, notes)
  VALUES (new.id, new.title, new.notes);
END;''',
  ];
}

/// Safe full-text search service across encrypted `entries`, `notes`, and `tasks`.
class DayBookFtsSearchService {
  final DayBookDatabase _db;

  const DayBookFtsSearchService(this._db);

  /// Converts arbitrary user input into a safe FTS5 prefix MATCH expression.
  /// Returns `null` when no searchable tokens remain.
  static String? buildSafeMatchQuery(String rawInput) {
    final cleaned = rawInput
        .replaceAll(RegExp(r'["*^():;{}[\]\\/+~<>=-]'), ' ')
        .trim();
    if (cleaned.isEmpty) return null;

    final tokens = cleaned
        .split(RegExp(r'\s+'))
        .map((t) => t.trim())
        .where((t) => t.isNotEmpty)
        .map((t) => '"${t.replaceAll('"', '')}"*')
        .toList();
    if (tokens.isEmpty) return null;
    return tokens.join(' AND ');
  }

  /// Searches `entries_fts`, `notes_fts`, and `tasks_fts`.
  /// Falls back to parameterized `LIKE` only when FTS5 yields zero matches
  /// (for example infix Bangla conjunct substrings).
  Future<List<FtsSearchHit>> search(String rawQuery, {int limit = 50}) async {
    final trimmed = rawQuery.trim();
    if (trimmed.isEmpty || limit <= 0) return const [];

    final hits = <FtsSearchHit>[];
    final matchExpr = buildSafeMatchQuery(trimmed);

    if (matchExpr != null) {
      final entryRows = await _db.customSelect(
        'SELECT entry_id, day_key, entry_type, content, bm25(entries_fts) AS r '
        'FROM entries_fts WHERE entries_fts MATCH ? ORDER BY r LIMIT ?;',
        variables: [Variable.withString(matchExpr), Variable.withInt(limit)],
      ).get();
      for (final row in entryRows) {
        final content = row.read<String>('content');
        hits.add(FtsSearchHit(
          entityType: 'entry',
          entityId: row.read<String>('entry_id'),
          dayKey: row.read<String>('day_key'),
          title: row.read<String>('entry_type'),
          snippet: content,
          rank: row.read<double>('r'),
        ));
      }

      final noteRows = await _db.customSelect(
        'SELECT note_id, day_key, title, body, bm25(notes_fts) AS r '
        'FROM notes_fts WHERE notes_fts MATCH ? ORDER BY r LIMIT ?;',
        variables: [Variable.withString(matchExpr), Variable.withInt(limit)],
      ).get();
      for (final row in noteRows) {
        hits.add(FtsSearchHit(
          entityType: 'note',
          entityId: row.read<String>('note_id'),
          dayKey: row.read<String>('day_key'),
          title: row.read<String>('title'),
          snippet: row.read<String>('body'),
          rank: row.read<double>('r'),
        ));
      }

      final taskRows = await _db.customSelect(
        'SELECT task_id, title, notes, bm25(tasks_fts) AS r '
        'FROM tasks_fts WHERE tasks_fts MATCH ? ORDER BY r LIMIT ?;',
        variables: [Variable.withString(matchExpr), Variable.withInt(limit)],
      ).get();
      for (final row in taskRows) {
        hits.add(FtsSearchHit(
          entityType: 'task',
          entityId: row.read<String>('task_id'),
          dayKey: '',
          title: row.read<String>('title'),
          snippet: row.read<String>('notes'),
          rank: row.read<double>('r'),
        ));
      }
    }

    if (hits.isEmpty) {
      final likePattern = '%${_escapeLike(trimmed)}%';
      final noteFallback = await _db.customSelect(
        "SELECT id, day_key, title, body FROM notes "
        "WHERE title LIKE ? ESCAPE '\\' OR body LIKE ? ESCAPE '\\' LIMIT ?;",
        variables: [
          Variable.withString(likePattern),
          Variable.withString(likePattern),
          Variable.withInt(limit),
        ],
      ).get();
      for (final row in noteFallback) {
        hits.add(FtsSearchHit(
          entityType: 'note',
          entityId: row.read<String>('id'),
          dayKey: row.read<String>('day_key'),
          title: row.read<String>('title'),
          snippet: row.read<String>('body'),
          rank: 0.0,
          matchSource: 'like_fallback',
        ));
      }

      final entryFallback = await _db.customSelect(
        "SELECT id, day_key, type, search_text FROM entries "
        "WHERE search_text LIKE ? ESCAPE '\\' LIMIT ?;",
        variables: [
          Variable.withString(likePattern),
          Variable.withInt(limit),
        ],
      ).get();
      for (final row in entryFallback) {
        hits.add(FtsSearchHit(
          entityType: 'entry',
          entityId: row.read<String>('id'),
          dayKey: row.read<String>('day_key'),
          title: row.read<String>('type'),
          snippet: row.read<String>('search_text'),
          rank: 0.0,
          matchSource: 'like_fallback',
        ));
      }

      final taskFallback = await _db.customSelect(
        "SELECT id, title, notes FROM tasks "
        "WHERE title LIKE ? ESCAPE '\\' OR notes LIKE ? ESCAPE '\\' LIMIT ?;",
        variables: [
          Variable.withString(likePattern),
          Variable.withString(likePattern),
          Variable.withInt(limit),
        ],
      ).get();
      for (final row in taskFallback) {
        hits.add(FtsSearchHit(
          entityType: 'task',
          entityId: row.read<String>('id'),
          dayKey: '',
          title: row.read<String>('title'),
          snippet: row.read<String>('notes'),
          rank: 0.0,
          matchSource: 'like_fallback',
        ));
      }
    }

    hits.sort((a, b) => a.rank.compareTo(b.rank));
    if (hits.length > limit) {
      return hits.sublist(0, limit);
    }
    return hits;
  }

  static String _escapeLike(String input) => input
      .replaceAll('\\', '\\\\')
      .replaceAll('%', r'\%')
      .replaceAll('_', r'\_');
}
