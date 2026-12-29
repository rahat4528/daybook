import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/security/database_key_manager.dart';
import '../app_repository.dart';
import '../repositories/area_repository_port.dart';
import 'daybook_database.dart';
import 'local_storage_service.dart';

/// Encrypted Drift + SQLite3MultipleCiphers (`sqlite3mc`) state store implementing
/// [AppStateStorePort].
///
/// Features:
/// - 256-bit CSPRNG master key stored via [DatabaseKeyManager] / OS Keystore.
/// - Atomic ACID persistence of all active DayBook collections inside a single
///   SQLite transaction with FTS5 indexes kept in sync by triggers.
/// - Fail-safe one-time migration from legacy unencrypted JSON
///   (`daybook_state_v1.json`) into `daybook_encrypted.sqlite`, verifying
///   imported row counts before zero-overwriting and deleting plaintext `.json`,
///   `.bak`, and `.tmp` files.
class EncryptedDriftStateStore implements AppStateStorePort {
  static const String metaJsonMigratedKey = 'legacy_json_migrated_at';
  static const String metaLastSavedKey = 'last_saved_at';
  static const String metaSchemaOriginKey = 'legacy_json_source_version';

  final Directory? directoryOverride;
  final DatabaseKeyManager _keyManager;
  final String databaseFileName;

  DayBookDatabase? _db;
  Directory? _resolvedDir;
  Future<bool> _saveChain = Future<bool>.value(true);
  bool _closed = false;

  EncryptedDriftStateStore({
    this.directoryOverride,
    KeyStoragePort? keyStorage,
    DatabaseKeyManager? keyManager,
    this.databaseFileName = DayBookDatabase.databaseFileName,
  }) : _keyManager = keyManager ?? DatabaseKeyManager(storage: keyStorage);

  DayBookDatabase? get database => _db;
  DayBookFtsSearchService? get searchService => _db?.search;

  Future<Directory> _resolveDir() async {
    if (_resolvedDir != null) return _resolvedDir!;
    if (directoryOverride != null) {
      _resolvedDir = directoryOverride!;
      return _resolvedDir!;
    }
    try {
      _resolvedDir = await getApplicationDocumentsDirectory();
    } catch (_) {
      try {
        _resolvedDir = await getTemporaryDirectory();
      } catch (_) {
        _resolvedDir = Directory.current;
      }
    }
    return _resolvedDir!;
  }

  /// Ensures the encrypted database is opened and returns it.
  Future<DayBookDatabase> ensureOpen() async {
    if (_closed) {
      throw StateError('EncryptedDriftStateStore has already been closed.');
    }
    if (_db != null) return _db!;

    final dir = await _resolveDir();
    final dbFile = File(p.join(dir.path, databaseFileName));
    final key = await _keyManager.getOrCreateKey();
    _db = await DayBookDatabase.openEncryptedFile(
      file: dbFile,
      hexKey: key,
    );
    return _db!;
  }

  /// Closes the underlying Drift database connection cleanly.
  Future<void> close() async {
    _closed = true;
    final pending = _saveChain;
    try {
      await pending;
    } catch (_) {}
    final db = _db;
    _db = null;
    if (db != null) {
      await db.close();
    }
  }

  @override
  Future<StorageLoadStatus> loadAppState(covariant AppRepository repo) async {
    try {
      final dir = await _resolveDir();
      final db = await ensureOpen();

      final alreadyMigrated = await db.getMeta(metaJsonMigratedKey);
      final legacyJsonFile = File(p.join(dir.path, LocalStorageService.stateFileName));

      // 1. One-time migration from legacy unencrypted JSON -> encrypted SQLite.
      if (alreadyMigrated == null && await legacyJsonFile.exists()) {
        final legacy = await LocalStorageService.readAndMigrateLegacyJson(
          dir,
          writeBackMigratedJson: false,
        );
        if (legacy.status == StorageLoadStatus.corrupted || legacy.data == null) {
          // Fail safe: preserve corrupted JSON & .bak untouched.
          return StorageLoadStatus.corrupted;
        }

        final data = legacy.data!;
        final expectedCounts = _expectedCountsForMap(data);

        await _writeMapToDatabase(db, data, markSaved: true);
        await db.setMeta(metaSchemaOriginKey, '${legacy.sourceVersion ?? 1}');

        final verified = await _verifyImportedCounts(db, expectedCounts);
        if (!verified) {
          throw StateError(
            'Encrypted DB migration verification failed: imported row counts do not match source JSON.',
          );
        }

        await db.setMeta(metaJsonMigratedKey, DateTime.now().toIso8601String());
        LocalStorageService.hydrateRepoFromMap(repo, data);

        // Zero-overwrite and delete plaintext legacy files ONLY after verification.
        await _bestEffortShredAndDelete(legacyJsonFile);
        await _bestEffortShredAndDelete(
          File(p.join(dir.path, LocalStorageService.backupFileName)),
        );
        await _bestEffortShredAndDelete(
          File(p.join(dir.path, LocalStorageService.tempFileName)),
        );
        return StorageLoadStatus.migrated;
      }

      // 2. Normal encrypted load.
      final lastSaved = await db.getMeta(metaLastSavedKey);
      if (lastSaved == null) {
        return StorageLoadStatus.notFound;
      }

      final data = await _readMapFromDatabase(db);
      LocalStorageService.hydrateRepoFromMap(repo, data);
      return StorageLoadStatus.loaded;
    } catch (e) {
      debugPrint('[EncryptedDriftStateStore] Error loading state: $e');
      return StorageLoadStatus.corrupted;
    }
  }

  @override
  Future<bool> saveAppState(covariant AppRepository repo) {
    if (_closed) return Future<bool>.value(false);
    // Snapshot synchronously on the calling isolate turn so queued writes stay ordered.
    final snapshot = LocalStorageService.serializeRepoToMap(repo);
    _saveChain = _saveChain.then((_) => _persistSnapshot(snapshot));
    return _saveChain;
  }

  Future<bool> _persistSnapshot(Map<String, dynamic> snapshot) async {
    if (_closed) return false;
    try {
      final db = await ensureOpen();
      await _writeMapToDatabase(db, snapshot, markSaved: true);
      return true;
    } catch (e) {
      debugPrint('[EncryptedDriftStateStore] Error saving state: $e');
      return false;
    }
  }

  static Map<String, int> _expectedCountsForMap(Map<String, dynamic> data) {
    int len(String key) => (data[key] is List) ? (data[key] as List).length : 0;
    return {
      'areas': len('areas'),
      'area_targets': len('areaTargets'),
      'area_snapshots': len('areaSnapshots'),
      'area_nudge_log': len('areaNudgeLog'),
      'modes': len('modes'),
      'mode_schedules': len('modeSchedules'),
      'rules': len('rules'),
      'rule_runs': len('ruleRuns'),
      'entries': len('entries'),
      'tasks': len('tasks'),
      'goals': len('goals'),
      'alarms': len('alarms'),
      'plan_blocks': len('planBlocks'),
      'chat_messages': len('chatMessages'),
      'memories': len('memories'),
      'habits': len('habits'),
      'habit_logs': len('habitLogs'),
      'focus_sessions': len('focusSessions'),
      'expenses': len('transactions'),
      'dhar_records': len('dharRecords'),
      'people': len('people'),
      'notes': len('notes'),
      'courses': len('courses'),
      'exams': len('exams'),
      'assignments': len('assignments'),
      'time_entries': len('timeEntries'),
      'calibration_stats': len('calibrationStats'),
      'reviews': len('reviews'),
      'review_answers': len('reviewAnswers'),
      'chapters': len('chapters'),
      'decisions': len('decisions'),
      'decision_reviews': len('decisionReviews'),
      'places': len('places'),
      'place_events': len('placeEvents'),
      'commute_stats': len('commuteStats'),
      'subscriptions': len('subscriptions'),
      'packs': len('packs'),
      'medicine_schedules': len('medicineSchedules'),
      'dose_logs': len('doseLogs'),
      'warranties': len('warranties'),
      'trips': len('trips'),
      'trip_items': len('tripItems'),
      'routines': len('routines'),
      'routine_steps': len('routineSteps'),
      'routine_runs': len('routineRuns'),
      'spaces': len('spaces'),
      'space_members': len('spaceMembers'),
      'space_items': len('spaceItems'),
      'quests': len('quests'),
      'quest_members': len('questMembers'),
    };
  }

  static Future<bool> _verifyImportedCounts(
    DayBookDatabase db,
    Map<String, int> expected,
  ) async {
    for (final entry in expected.entries) {
      final actual = await db.tableRowCount(entry.key);
      if (actual != entry.value) {
        return false;
      }
    }
    return true;
  }

  /// Overwrites a plaintext file with zero bytes (`flush: true`) before deletion.
  ///
  /// NOTE (honest caveat): On NAND flash storage with wear leveling, overwriting
  /// cannot guarantee physical erasure of previous flash blocks (documented in
  /// `docs/threat-model.md`).
  static Future<void> _bestEffortShredAndDelete(File file) async {
    if (!await file.exists()) return;
    try {
      final length = await file.length();
      if (length > 0) {
        final sink = file.openWrite(mode: FileMode.write);
        const chunkSize = 8192;
        final zeros = Uint8List(chunkSize);
        int remaining = length;
        while (remaining > 0) {
          final writeLen = remaining < chunkSize ? remaining : chunkSize;
          sink.add(writeLen == chunkSize ? zeros : zeros.sublist(0, writeLen));
          remaining -= writeLen;
        }
        await sink.flush();
        await sink.close();
      }
      await file.delete();
    } catch (e) {
      debugPrint('[EncryptedDriftStateStore] Plaintext cleanup error: $e');
    }
  }

  Future<void> _writeMapToDatabase(
    DayBookDatabase db,
    Map<String, dynamic> data, {
    required bool markSaved,
  }) async {
    List<Map<String, dynamic>> listOfMaps(String key) {
      final raw = data[key];
      if (raw is! List) return const [];
      return raw
          .whereType<Map>()
          .map((m) => Map<String, dynamic>.from(m))
          .toList();
    }

    int parseEpochMs(dynamic raw) {
      if (raw is int) return raw;
      if (raw is String) {
        return DateTime.tryParse(raw)?.millisecondsSinceEpoch ?? 0;
      }
      return 0;
    }

    String buildEntrySearchText(Map<String, dynamic> e) {
      final buf = StringBuffer();
      dynamic payload = e['payload_json'] ?? e['payload'];
      if (payload is String && payload.trim().isNotEmpty) {
        try {
          payload = jsonDecode(payload);
        } catch (_) {
          buf.write(payload);
          buf.write(' ');
        }
      }
      if (payload is Map) {
        for (final v in payload.values) {
          if (v is String && v.trim().isNotEmpty) {
            buf.write(v);
            buf.write(' ');
          }
        }
      }
      final type = e['type']?.toString() ?? '';
      if (type.isNotEmpty) buf.write(type);
      return buf.toString().trim();
    }

    await db.transaction(() async {
      // Clear managed domain tables (triggers keep FTS5 indexes in sync cleanly).
      for (final table in const [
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
        'settings',
      ]) {
        await db.customStatement('DELETE FROM $table;');
      }

      // Settings (stored as JSON values per key)
      final settings = data['settings'];
      if (settings is Map) {
        for (final entry in settings.entries) {
          await db.customStatement(
            'INSERT INTO settings (key, value) VALUES (?, ?);',
            [entry.key.toString(), jsonEncode(entry.value)],
          );
        }
      }

      for (final a in listOfMaps('areas')) {
        await db.customStatement(
          'INSERT INTO areas (id, sort_order, is_archived, raw_json) VALUES (?, ?, ?, ?);',
          [
            a['id'].toString(),
            (a['sortOrder'] as num?)?.toInt() ?? 0,
            a['isArchived'] == true ? 1 : 0,
            jsonEncode(a),
          ],
        );
      }

      for (final t in listOfMaps('areaTargets')) {
        await db.customStatement(
          'INSERT INTO area_targets (id, area_id, is_active, raw_json) VALUES (?, ?, ?, ?);',
          [
            t['id'].toString(),
            t['areaId'].toString(),
            t['isActive'] == true ? 1 : 0,
            jsonEncode(t),
          ],
        );
      }

      for (final s in listOfMaps('areaSnapshots')) {
        await db.customStatement(
          'INSERT INTO area_snapshots (id, quarter_key, raw_json) VALUES (?, ?, ?);',
          [
            s['id'].toString(),
            s['quarterKey'].toString(),
            jsonEncode(s),
          ],
        );
      }

      for (final l in listOfMaps('areaNudgeLog')) {
        await db.customStatement(
          'INSERT INTO area_nudge_log (id, area_id, week_key, raw_json) VALUES (?, ?, ?, ?);',
          [
            l['id'].toString(),
            l['areaId'].toString(),
            l['weekKey'].toString(),
            jsonEncode(l),
          ],
        );
      }

      for (final m in listOfMaps('modes')) {
        await db.customStatement(
          'INSERT INTO modes (id, is_active, raw_json) VALUES (?, ?, ?);',
          [
            m['id'].toString(),
            m['isActive'] == true ? 1 : 0,
            jsonEncode(m),
          ],
        );
      }

      for (final ms in listOfMaps('modeSchedules')) {
        await db.customStatement(
          'INSERT INTO mode_schedules (id, mode_id, priority, raw_json) VALUES (?, ?, ?, ?);',
          [
            ms['id'].toString(),
            ms['modeId'].toString(),
            (ms['priority'] as num?)?.toInt() ?? 0,
            jsonEncode(ms),
          ],
        );
      }

      for (final r in listOfMaps('rules')) {
        await db.customStatement(
          'INSERT INTO rules (id, enabled, raw_json) VALUES (?, ?, ?);',
          [
            r['id'].toString(),
            r['enabled'] == true ? 1 : 0,
            jsonEncode(r),
          ],
        );
      }

      for (final rr in listOfMaps('ruleRuns')) {
        await db.customStatement(
          'INSERT INTO rule_runs (id, rule_id, day_key, ran_at, raw_json) VALUES (?, ?, ?, ?, ?);',
          [
            rr['id'].toString(),
            rr['ruleId'].toString(),
            rr['dayKey']?.toString() ?? '',
            parseEpochMs(rr['ranAt']),
            jsonEncode(rr),
          ],
        );
      }

      for (final e in listOfMaps('entries')) {
        await db.customStatement(
          'INSERT INTO entries (id, type, ts, day_key, search_text, raw_json) '
          'VALUES (?, ?, ?, ?, ?, ?);',
          [
            e['id'].toString(),
            e['type']?.toString() ?? 'manual_note',
            parseEpochMs(e['ts']),
            (e['day_key'] ?? e['dayKey'])?.toString() ?? '',
            buildEntrySearchText(e),
            jsonEncode(e),
          ],
        );
      }

      for (final t in listOfMaps('tasks')) {
        await db.customStatement(
          'INSERT INTO tasks (id, title, notes, status, due_at, area_id, raw_json) '
          'VALUES (?, ?, ?, ?, ?, ?, ?);',
          [
            t['id'].toString(),
            t['title']?.toString() ?? '',
            t['notes']?.toString() ?? '',
            (t['status'] is int) ? t['status'] as int : 0,
            t['dueAt'] == null ? null : parseEpochMs(t['dueAt']),
            t['areaId'] as String?,
            jsonEncode(t),
          ],
        );
      }

      for (final g in listOfMaps('goals')) {
        await db.customStatement(
          'INSERT INTO goals (id, area_id, raw_json) VALUES (?, ?, ?);',
          [g['id'].toString(), g['areaId'] as String?, jsonEncode(g)],
        );
      }

      for (final a in listOfMaps('alarms')) {
        await db.customStatement(
          'INSERT INTO alarms (id, is_enabled, raw_json) VALUES (?, ?, ?);',
          [
            a['id'].toString(),
            a['isEnabled'] == true ? 1 : 0,
            jsonEncode(a),
          ],
        );
      }

      for (final b in listOfMaps('planBlocks')) {
        final startH = (b['startHour'] as num?)?.toInt() ?? 0;
        final startM = (b['startMinute'] as num?)?.toInt() ?? 0;
        await db.customStatement(
          'INSERT INTO plan_blocks (id, start_minute, raw_json) VALUES (?, ?, ?);',
          [b['id'].toString(), startH * 60 + startM, jsonEncode(b)],
        );
      }

      for (final c in listOfMaps('chatMessages')) {
        await db.customStatement(
          'INSERT INTO chat_messages (id, ts, raw_json) VALUES (?, ?, ?);',
          [c['id'].toString(), parseEpochMs(c['timestamp']), jsonEncode(c)],
        );
      }

      for (final m in listOfMaps('memories')) {
        await db.customStatement(
          'INSERT INTO memories (id, memory_key, raw_json) VALUES (?, ?, ?);',
          [m['id'].toString(), m['key']?.toString() ?? '', jsonEncode(m)],
        );
      }

      for (final h in listOfMaps('habits')) {
        await db.customStatement(
          'INSERT INTO habits (id, area_id, raw_json) VALUES (?, ?, ?);',
          [h['id'].toString(), h['areaId'] as String?, jsonEncode(h)],
        );
      }

      for (final hl in listOfMaps('habitLogs')) {
        await db.customStatement(
          'INSERT INTO habit_logs (id, habit_id, day_key, raw_json) VALUES (?, ?, ?, ?);',
          [
            hl['id'].toString(),
            hl['habitId']?.toString() ?? '',
            hl['dayKey']?.toString() ?? '',
            jsonEncode(hl),
          ],
        );
      }

      for (final f in listOfMaps('focusSessions')) {
        await db.customStatement(
          'INSERT INTO focus_sessions (id, task_id, area_id, raw_json) VALUES (?, ?, ?, ?);',
          [
            f['id'].toString(),
            f['taskId'] as String?,
            f['areaId'] as String?,
            jsonEncode(f),
          ],
        );
      }

      for (final tx in listOfMaps('transactions')) {
        final dateStr = tx['date']?.toString() ?? '';
        final dayKey = dateStr.length >= 10 ? dateStr.substring(0, 10) : '';
        await db.customStatement(
          'INSERT INTO expenses (id, day_key, amount_paisa, area_id, raw_json) VALUES (?, ?, ?, ?, ?);',
          [
            tx['id'].toString(),
            dayKey,
            (tx['amountPaisa'] as num?)?.toInt() ?? 0,
            tx['areaId'] as String?,
            jsonEncode(tx),
          ],
        );
      }

      for (final dr in listOfMaps('dharRecords')) {
        await db.customStatement(
          'INSERT INTO dhar_records (id, person_id, raw_json) VALUES (?, ?, ?);',
          [dr['id'].toString(), dr['personId']?.toString() ?? '', jsonEncode(dr)],
        );
      }

      for (final pItem in listOfMaps('people')) {
        await db.customStatement(
          'INSERT INTO people (id, name, raw_json) VALUES (?, ?, ?);',
          [pItem['id'].toString(), pItem['name']?.toString() ?? '', jsonEncode(pItem)],
        );
      }

      for (final n in listOfMaps('notes')) {
        await db.customStatement(
          'INSERT INTO notes (id, title, body, day_key, area_id, raw_json) '
          'VALUES (?, ?, ?, ?, ?, ?);',
          [
            n['id'].toString(),
            n['title']?.toString() ?? '',
            n['body']?.toString() ?? '',
            n['dayKey']?.toString() ?? '',
            n['areaId'] as String?,
            jsonEncode(n),
          ],
        );
      }

      for (final c in listOfMaps('courses')) {
        await db.customStatement(
          'INSERT INTO courses (id, raw_json) VALUES (?, ?);',
          [c['id'].toString(), jsonEncode(c)],
        );
      }

      for (final ex in listOfMaps('exams')) {
        await db.customStatement(
          'INSERT INTO exams (id, course_id, raw_json) VALUES (?, ?, ?);',
          [ex['id'].toString(), ex['courseId']?.toString() ?? '', jsonEncode(ex)],
        );
      }

      for (final a in listOfMaps('assignments')) {
        await db.customStatement(
          'INSERT INTO assignments (id, course_id, raw_json) VALUES (?, ?, ?);',
          [a['id'].toString(), a['courseId']?.toString() ?? '', jsonEncode(a)],
        );
      }

      for (final te in listOfMaps('timeEntries')) {
        await db.customStatement(
          'INSERT INTO time_entries (id, task_id, area_id, start_ts, end_ts, source, raw_json) '
          'VALUES (?, ?, ?, ?, ?, ?, ?);',
          [
            te['id'].toString(),
            te['taskId'] as String?,
            te['areaId'] as String?,
            parseEpochMs(te['startAt']),
            parseEpochMs(te['endAt']),
            te['source']?.toString() ?? 'manual',
            jsonEncode(te),
          ],
        );
      }

      for (final cs in listOfMaps('calibrationStats')) {
        await db.customStatement(
          'INSERT INTO calibration_stats (bucket_key, sample_count, shrunk_factor, raw_json) '
          'VALUES (?, ?, ?, ?);',
          [
            cs['bucketKey'].toString(),
            (cs['sampleCount'] as num?)?.toInt() ?? 0,
            (cs['shrunkFactor'] as num?)?.toDouble() ?? 1.0,
            jsonEncode(cs),
          ],
        );
      }

      for (final r in listOfMaps('reviews')) {
        await db.customStatement(
          'INSERT INTO reviews (id, period, period_key, created_at, raw_json) '
          'VALUES (?, ?, ?, ?, ?);',
          [
            r['id'].toString(),
            r['period']?.toString() ?? 'weekly',
            r['periodKey']?.toString() ?? '',
            parseEpochMs(r['createdAt']),
            jsonEncode(r),
          ],
        );
      }

      for (final ra in listOfMaps('reviewAnswers')) {
        await db.customStatement(
          'INSERT INTO review_answers (id, review_id, prompt_key, raw_json) '
          'VALUES (?, ?, ?, ?);',
          [
            ra['id'].toString(),
            ra['reviewId']?.toString() ?? '',
            ra['promptKey']?.toString() ?? '',
            jsonEncode(ra),
          ],
        );
      }

      for (final ch in listOfMaps('chapters')) {
        await db.customStatement(
          'INSERT INTO chapters (id, start_date, raw_json) VALUES (?, ?, ?);',
          [ch['id'].toString(), parseEpochMs(ch['startDate']), jsonEncode(ch)],
        );
      }

      for (final d in listOfMaps('decisions')) {
        await db.customStatement(
          'INSERT INTO decisions (id, review_date, area_id, raw_json) VALUES (?, ?, ?, ?);',
          [
            d['id'].toString(),
            parseEpochMs(d['reviewDate']),
            d['areaId'] as String?,
            jsonEncode(d),
          ],
        );
      }

      for (final dr in listOfMaps('decisionReviews')) {
        await db.customStatement(
          'INSERT INTO decision_reviews (id, decision_id, reviewed_at, raw_json) '
          'VALUES (?, ?, ?, ?);',
          [
            dr['id'].toString(),
            dr['decisionId']?.toString() ?? '',
            parseEpochMs(dr['reviewedAt']),
            jsonEncode(dr),
          ],
        );
      }

      for (final pl in listOfMaps('places')) {
        await db.customStatement(
          'INSERT INTO places (id, visit_count, geofence_enabled, raw_json) '
          'VALUES (?, ?, ?, ?);',
          [
            pl['id'].toString(),
            (pl['visitCount'] as num?)?.toInt() ?? 0,
            pl['geofenceEnabled'] == false ? 0 : 1,
            jsonEncode(pl),
          ],
        );
      }

      for (final pe in listOfMaps('placeEvents')) {
        await db.customStatement(
          'INSERT INTO place_events (id, place_id, day_key, ts, raw_json) '
          'VALUES (?, ?, ?, ?, ?);',
          [
            pe['id'].toString(),
            pe['placeId']?.toString() ?? '',
            pe['dayKey']?.toString() ?? '',
            parseEpochMs(pe['ts']),
            jsonEncode(pe),
          ],
        );
      }

      for (final cs in listOfMaps('commuteStats')) {
        await db.customStatement(
          'INSERT INTO commute_stats (route_key, sample_count, typical_minutes, raw_json) '
          'VALUES (?, ?, ?, ?);',
          [
            cs['routeKey'].toString(),
            (cs['sampleCount'] as num?)?.toInt() ?? 0,
            (cs['typicalMinutes'] as num?)?.toInt() ?? 0,
            jsonEncode(cs),
          ],
        );
      }

      for (final s in listOfMaps('subscriptions')) {
        await db.customStatement(
          'INSERT INTO subscriptions (id, next_renewal_ts, raw_json) VALUES (?, ?, ?);',
          [s['id'].toString(), parseEpochMs(s['nextRenewalDate']), jsonEncode(s)],
        );
      }

      for (final pk in listOfMaps('packs')) {
        await db.customStatement(
          'INSERT INTO packs (id, expiry_ts, raw_json) VALUES (?, ?, ?);',
          [pk['id'].toString(), parseEpochMs(pk['expiryDate']), jsonEncode(pk)],
        );
      }

      for (final ms in listOfMaps('medicineSchedules')) {
        await db.customStatement(
          'INSERT INTO medicine_schedules (id, enabled, raw_json) VALUES (?, ?, ?);',
          [ms['id'].toString(), ms['enabled'] == false ? 0 : 1, jsonEncode(ms)],
        );
      }

      for (final dl in listOfMaps('doseLogs')) {
        await db.customStatement(
          'INSERT INTO dose_logs (id, schedule_id, logged_at, raw_json) VALUES (?, ?, ?, ?);',
          [
            dl['id'].toString(),
            dl['scheduleId']?.toString() ?? '',
            parseEpochMs(dl['loggedAt']),
            jsonEncode(dl),
          ],
        );
      }

      for (final w in listOfMaps('warranties')) {
        await db.customStatement(
          'INSERT INTO warranties (id, warranty_end_ts, raw_json) VALUES (?, ?, ?);',
          [w['id'].toString(), parseEpochMs(w['warrantyEndDate']), jsonEncode(w)],
        );
      }

      for (final tr in listOfMaps('trips')) {
        await db.customStatement(
          'INSERT INTO trips (id, start_date, raw_json) VALUES (?, ?, ?);',
          [tr['id'].toString(), parseEpochMs(tr['startDate']), jsonEncode(tr)],
        );
      }

      for (final ti in listOfMaps('tripItems')) {
        await db.customStatement(
          'INSERT INTO trip_items (id, trip_id, raw_json) VALUES (?, ?, ?);',
          [ti['id'].toString(), ti['tripId']?.toString() ?? '', jsonEncode(ti)],
        );
      }

      for (final rt in listOfMaps('routines')) {
        await db.customStatement(
          'INSERT INTO routines (id, template_key, current_streak, updated_at, raw_json) '
          'VALUES (?, ?, ?, ?, ?);',
          [
            rt['id'].toString(),
            rt['templateKey']?.toString() ?? 'custom',
            (rt['currentStreak'] as num?)?.toInt() ?? 0,
            parseEpochMs(rt['updatedAt']),
            jsonEncode(rt),
          ],
        );
      }

      for (final rs in listOfMaps('routineSteps')) {
        await db.customStatement(
          'INSERT INTO routine_steps (id, routine_id, sort_order, raw_json) '
          'VALUES (?, ?, ?, ?);',
          [
            rs['id'].toString(),
            rs['routineId']?.toString() ?? '',
            (rs['sortOrder'] as num?)?.toInt() ?? 0,
            jsonEncode(rs),
          ],
        );
      }

      for (final rr in listOfMaps('routineRuns')) {
        await db.customStatement(
          'INSERT INTO routine_runs (id, routine_id, status, started_at, raw_json) '
          'VALUES (?, ?, ?, ?, ?);',
          [
            rr['id'].toString(),
            rr['routineId']?.toString() ?? '',
            rr['status']?.toString() ?? 'paused',
            parseEpochMs(rr['startedAt']),
            jsonEncode(rr),
          ],
        );
      }

      for (final sp in listOfMaps('spaces')) {
        await db.customStatement(
          'INSERT INTO spaces (id, key_epoch, raw_json) VALUES (?, ?, ?);',
          [sp['id'].toString(), (sp['keyEpoch'] as num?)?.toInt() ?? 1, jsonEncode(sp)],
        );
      }
      for (final sm in listOfMaps('spaceMembers')) {
        await db.customStatement(
          'INSERT INTO space_members (id, space_id, user_id, role, raw_json) VALUES (?, ?, ?, ?, ?);',
          [
            sm['id'].toString(),
            sm['spaceId']?.toString() ?? '',
            sm['userId']?.toString() ?? '',
            sm['role']?.toString() ?? 'viewer',
            jsonEncode(sm),
          ],
        );
      }
      for (final si in listOfMaps('spaceItems')) {
        await db.customStatement(
          'INSERT INTO space_items (id, space_id, key_epoch, is_tombstone, raw_json) VALUES (?, ?, ?, ?, ?);',
          [
            si['id'].toString(),
            si['spaceId']?.toString() ?? '',
            (si['keyEpoch'] as num?)?.toInt() ?? 1,
            si['isTombstone'] == true ? 1 : 0,
            jsonEncode(si),
          ],
        );
      }
      for (final q in listOfMaps('quests')) {
        await db.customStatement(
          'INSERT INTO quests (id, space_id, kind, raw_json) VALUES (?, ?, ?, ?);',
          [
            q['id'].toString(),
            q['spaceId']?.toString() ?? '',
            q['kind']?.toString() ?? 'wake_7d',
            jsonEncode(q),
          ],
        );
      }
      for (final qm in listOfMaps('questMembers')) {
        await db.customStatement(
          'INSERT INTO quest_members (id, quest_id, user_id, raw_json) VALUES (?, ?, ?, ?);',
          [
            qm['id'].toString(),
            qm['questId']?.toString() ?? '',
            qm['userId']?.toString() ?? '',
            jsonEncode(qm),
          ],
        );
      }

      if (markSaved) {
        await db.setMeta(metaLastSavedKey, DateTime.now().toIso8601String());
      }
    });
  }

  Future<Map<String, dynamic>> _readMapFromDatabase(DayBookDatabase db) async {
    Future<List<Map<String, dynamic>>> readJsonList(
      String table, {
      String? orderBy,
    }) async {
      final sql = orderBy == null
          ? 'SELECT raw_json FROM $table;'
          : 'SELECT raw_json FROM $table ORDER BY $orderBy;';
      final rows = await db.customSelect(sql).get();
      return rows
          .map((r) =>
              Map<String, dynamic>.from(jsonDecode(r.read<String>('raw_json')) as Map))
          .toList();
    }

    final settingsRows =
        await db.customSelect('SELECT key, value FROM settings;').get();
    final settings = <String, dynamic>{};
    for (final row in settingsRows) {
      settings[row.read<String>('key')] = jsonDecode(row.read<String>('value'));
    }

    return {
      'version': LocalStorageService.currentSchemaVersion,
      'settings': settings,
      'areas': await readJsonList('areas', orderBy: 'sort_order ASC'),
      'areaTargets': await readJsonList('area_targets'),
      'areaSnapshots': await readJsonList('area_snapshots'),
      'areaNudgeLog': await readJsonList('area_nudge_log'),
      'modes': await readJsonList('modes'),
      'modeSchedules': await readJsonList('mode_schedules', orderBy: 'priority DESC'),
      'rules': await readJsonList('rules'),
      'ruleRuns': await readJsonList('rule_runs', orderBy: 'ran_at DESC'),
      'entries': await readJsonList('entries', orderBy: 'ts ASC'),
      'tasks': await readJsonList('tasks'),
      'goals': await readJsonList('goals'),
      'alarms': await readJsonList('alarms'),
      'planBlocks': await readJsonList('plan_blocks', orderBy: 'start_minute ASC'),
      'chatMessages': await readJsonList('chat_messages', orderBy: 'ts ASC'),
      'memories': await readJsonList('memories'),
      'habits': await readJsonList('habits'),
      'habitLogs': await readJsonList('habit_logs'),
      'focusSessions': await readJsonList('focus_sessions'),
      'transactions': await readJsonList('expenses'),
      'dharRecords': await readJsonList('dhar_records'),
      'people': await readJsonList('people'),
      'notes': await readJsonList('notes'),
      'courses': await readJsonList('courses'),
      'exams': await readJsonList('exams'),
      'assignments': await readJsonList('assignments'),
      'timeEntries': await readJsonList('time_entries', orderBy: 'start_ts DESC'),
      'calibrationStats': await readJsonList('calibration_stats'),
      'reviews': await readJsonList('reviews', orderBy: 'created_at DESC'),
      'reviewAnswers': await readJsonList('review_answers'),
      'chapters': await readJsonList('chapters', orderBy: 'start_date DESC'),
      'decisions': await readJsonList('decisions', orderBy: 'review_date ASC'),
      'decisionReviews': await readJsonList('decision_reviews', orderBy: 'reviewed_at DESC'),
      'places': await readJsonList('places', orderBy: 'visit_count DESC'),
      'placeEvents': await readJsonList('place_events', orderBy: 'ts DESC'),
      'commuteStats': await readJsonList('commute_stats', orderBy: 'sample_count DESC'),
      'subscriptions': await readJsonList('subscriptions', orderBy: 'next_renewal_ts ASC'),
      'packs': await readJsonList('packs', orderBy: 'expiry_ts ASC'),
      'medicineSchedules': await readJsonList('medicine_schedules'),
      'doseLogs': await readJsonList('dose_logs', orderBy: 'logged_at DESC'),
      'warranties': await readJsonList('warranties', orderBy: 'warranty_end_ts ASC'),
      'trips': await readJsonList('trips', orderBy: 'start_date ASC'),
      'tripItems': await readJsonList('trip_items'),
      'routines': await readJsonList('routines', orderBy: 'updated_at ASC'),
      'routineSteps': await readJsonList('routine_steps', orderBy: 'sort_order ASC'),
      'routineRuns': await readJsonList('routine_runs', orderBy: 'started_at DESC'),
      'spaces': await readJsonList('spaces'),
      'spaceMembers': await readJsonList('space_members'),
      'spaceItems': await readJsonList('space_items'),
      'quests': await readJsonList('quests'),
      'questMembers': await readJsonList('quest_members'),
    };
  }
}
