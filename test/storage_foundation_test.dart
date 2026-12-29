import 'dart:convert';
import 'dart:io';

import 'package:daybook/core/enums/core_enums.dart';
import 'package:daybook/core/enums/task_priority.dart';
import 'package:daybook/core/security/database_key_manager.dart';
import 'package:daybook/data/app_repository.dart';
import 'package:daybook/data/database/daybook_database.dart';
import 'package:daybook/data/database/encrypted_drift_state_store.dart';
import 'package:daybook/data/database/local_storage_service.dart';
import 'package:daybook/data/repositories/area_repository_port.dart';
import 'package:daybook/domain/models/journal_entry.dart';
import 'package:daybook/domain/models/life_area.dart';
import 'package:daybook/domain/models/rich_note.dart';
import 'package:daybook/domain/models/task_item.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as sq;

void main() {
  setUpAll(() {
    // Each test opens its own isolated temp-dir DB file sequentially.
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  group('Storage Foundation — DatabaseKeyManager', () {
    test('generates valid 256-bit hex key and persists across reads', () async {
      final keyStore = InMemoryKeyStorage();
      final manager = DatabaseKeyManager(storage: keyStore);

      expect(await manager.hasKey(), isFalse);
      final k1 = await manager.getOrCreateKey();
      expect(DatabaseKeyManager.isValidHexKey(k1), isTrue);
      expect(k1.length, 64);
      expect(await manager.hasKey(), isTrue);

      final k2 = await manager.getOrCreateKey();
      expect(k2, k1);

      expect(
        DatabaseKeyManager.formatPragmaKeySql(k1),
        "PRAGMA key = \"x'$k1'\";",
      );
    });

    test('rejects malformed keys and fails closed without overwriting', () async {
      expect(DatabaseKeyManager.isValidHexKey('short'), isFalse);
      expect(DatabaseKeyManager.isValidHexKey('z' * 64), isFalse);
      expect(
        () => DatabaseKeyManager.formatPragmaKeySql("abc'; DROP TABLE x;--"),
        throwsArgumentError,
      );

      final keyStore = InMemoryKeyStorage({
        DatabaseKeyManager.defaultKeyAlias: 'corrupted-key-value',
      });
      final manager = DatabaseKeyManager(storage: keyStore);
      await expectLater(manager.getOrCreateKey(), throwsStateError);
      expect(
        await keyStore.read(DatabaseKeyManager.defaultKeyAlias),
        'corrupted-key-value',
      );
    });
  });

  group('Storage Foundation — SQLite3MultipleCiphers Encryption & FTS5', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('daybook_sf_test_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });
    });

    test('cipher is active, disk file has zero plaintext, and wrong/no key fails', () async {
      final dbFile = File(p.join(tempDir.path, 'secret_test.sqlite'));
      final key = DatabaseKeyManager.generateHexKey();
      final wrongKey = DatabaseKeyManager.generateHexKey();

      final db = await DayBookDatabase.openEncryptedFile(
        file: dbFile,
        hexKey: key,
      );
      var dbClosed = false;
      addTearDown(() async {
        if (!dbClosed) await db.close();
      });
      final cipherVer = await db.queryCipherVersion();
      expect(cipherVer, contains('sqlite3mc/'));
      expect(cipherVer, contains('sqlcipher'));

      const enSecret = 'SUPER_SECRET_DIARY_TOKEN_987654';
      const bnSecret = 'গোপন_ডায়েরি_নোট_ঢাকা';

      await db.customStatement(
        'INSERT INTO notes (id, title, body, day_key, area_id, raw_json) '
        'VALUES (?, ?, ?, ?, ?, ?);',
        [
          'n1',
          enSecret,
          bnSecret,
          '2026-12-29',
          null,
          jsonEncode({'id': 'n1', 'title': enSecret, 'body': bnSecret}),
        ],
      );
      await db.customStatement(
        'INSERT INTO entries (id, type, ts, day_key, search_text, raw_json) '
        'VALUES (?, ?, ?, ?, ?, ?);',
        [
          'e1',
          'manual_note',
          DateTime(2026, 12, 29, 9, 0).millisecondsSinceEpoch,
          '2026-12-29',
          '$enSecret $bnSecret',
          jsonEncode({'id': 'e1', 'note': bnSecret}),
        ],
      );
      await db.close();
      dbClosed = true;
      // Inspect raw bytes on disk (including WAL if present): zero plaintext allowed.
      final files = [
        dbFile,
        File('${dbFile.path}-wal'),
        File('${dbFile.path}-shm'),
      ];
      final enBytes = utf8.encode(enSecret);
      final bnBytes = utf8.encode(bnSecret);

      for (final f in files) {
        if (!await f.exists()) continue;
        final raw = await f.readAsBytes();
        expect(_containsBytes(raw, enBytes), isFalse,
            reason: 'Plaintext English leaked in ${p.basename(f.path)}');
        expect(_containsBytes(raw, bnBytes), isFalse,
            reason: 'Plaintext Bangla leaked in ${p.basename(f.path)}');
      }

      // Opening with raw unkeyed sqlite3 must fail.
      final rawConn = sq.sqlite3.open(dbFile.path);
      try {
        expect(
          () => rawConn.select('SELECT count(*) FROM sqlite_master;'),
          throwsA(isA<sq.SqliteException>()),
        );
      } finally {
        rawConn.close();
      }

      // Opening with a wrong key via DayBookDatabase must fail closed.
      await expectLater(
        DayBookDatabase.openEncryptedFile(file: dbFile, hexKey: wrongKey),
        throwsA(anything),
      );

      // Opening with the real key succeeds and reads both strings back.
      final reopened = await DayBookDatabase.openEncryptedFile(
        file: dbFile,
        hexKey: key,
      );
      final row = await reopened
          .customSelect("SELECT title, body FROM notes WHERE id = 'n1';")
          .getSingle();
      expect(row.read<String>('title'), enSecret);
      expect(row.read<String>('body'), bnSecret);
      await reopened.close();
    });

    test('FTS5 searches English & Bangla, syncs triggers, and escapes injection input', () async {
      final dbFile = File(p.join(tempDir.path, 'fts_test.sqlite'));
      final key = DatabaseKeyManager.generateHexKey();
      final db = await DayBookDatabase.openEncryptedFile(
        file: dbFile,
        hexKey: key,
      );
      var dbClosed = false;
      addTearDown(() async {
        if (!dbClosed) await db.close();
      });

      await db.customStatement(
        'INSERT INTO notes (id, title, body, day_key, area_id, raw_json) '
        'VALUES (?, ?, ?, ?, ?, ?);',
        ['n1', 'Compiler Midterm', 'Review LL(1) parser and বাংলা ব্যাকরণ', '2026-12-29', null, '{}'],
      );
      await db.customStatement(
        'INSERT INTO tasks (id, title, notes, status, due_at, area_id, raw_json) '
        'VALUES (?, ?, ?, ?, ?, ?, ?);',
        ['t1', 'Pay electricity bill', 'DESCO prepaid meter Dhaka', 0, null, null, '{}'],
      );
      await db.customStatement(
        'INSERT INTO entries (id, type, ts, day_key, search_text, raw_json) '
        'VALUES (?, ?, ?, ?, ?, ?);',
        ['e1', 'manual_note', 1700000000000, '2026-12-29', 'Morning coffee reflection ঢাকা', '{}'],
      );

      // English FTS5 hits
      final compilerHits = await db.search.search('compiler');
      expect(compilerHits.any((h) => h.entityType == 'note' && h.entityId == 'n1'), isTrue);
      expect(compilerHits.first.matchSource, 'fts5');

      final taskHits = await db.search.search('DESCO');
      expect(taskHits.any((h) => h.entityType == 'task' && h.entityId == 't1'), isTrue);

      // Bangla Unicode FTS5 hits
      final bnHits = await db.search.search('বাংলা');
      expect(bnHits.any((h) => h.entityType == 'note' && h.entityId == 'n1'), isTrue);

      final entryBnHits = await db.search.search('ঢাকা');
      expect(entryBnHits.any((h) => h.entityType == 'entry' && h.entityId == 'e1'), isTrue);

      // Special-char / FTS5 injection strings must not crash or leak unrelated rows.
      final nasty = await db.search.search('" OR 1=1 )(*^ NEAR:');
      expect(nasty, isEmpty);

      // UPDATE trigger sync
      await db.customStatement(
        "UPDATE notes SET body = 'Updated robotics notes' WHERE id = 'n1';",
      );
      expect(
        (await db.search.search('robotics')).any((h) => h.entityId == 'n1'),
        isTrue,
      );
      expect(
        (await db.search.search('parser')).any((h) => h.entityId == 'n1'),
        isFalse,
      );

      // DELETE trigger sync
      await db.customStatement("DELETE FROM tasks WHERE id = 't1';");
      expect(
        (await db.search.search('DESCO')).any((h) => h.entityId == 't1'),
        isFalse,
      );

      await db.close();
    });
  });

  group('Storage Foundation — EncryptedDriftStateStore & JSON Migration', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('daybook_store_test_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });
    });

    test('persists and reloads all repo state losslessly across restarts', () async {
      final keyStore = InMemoryKeyStorage();
      final store1 = EncryptedDriftStateStore(
        directoryOverride: tempDir,
        keyStorage: keyStore,
      );
      addTearDown(() => store1.close());

      final repo1 = AppRepository(stateStore: store1, seedDemoData: true);
      final now = DateTime(2026, 12, 29, 10, 30);
      repo1.isBangla = true;
      repo1.selectedCity = 'Chattogram';
      repo1.taskService.insertTask(TaskItem(
        id: 't_enc_1',
        title: 'Encrypted Task Test',
        notes: 'বাংলা টাস্ক নোট',
        category: 'Work',
        areaId: LifeArea.studyWorkId,
        priority: TaskPriority.urgentImportant,
        createdAt: now,
      ));
      repo1.addNote(RichNote(
        id: 'note_enc_1',
        title: 'Private Note',
        body: 'Encrypted body content',
        dayKey: '2026-12-29',
        areaId: LifeArea.growthId,
        createdAt: now,
        updatedAt: now,
      ));
      repo1.entriesRepository.insertEntry(JournalEntry(
        id: 'entry_enc_1',
        type: EntryType.manualNote,
        ts: now,
        dayKey: '2026-12-29',
        payload: {'note': 'Encrypted timeline entry'},
      ));

      expect(await store1.saveAppState(repo1), isTrue);
      await store1.close();

      // Reopen fresh repository with same KeyStoragePort.
      final store2 = EncryptedDriftStateStore(
        directoryOverride: tempDir,
        keyStorage: keyStore,
      );
      addTearDown(() => store2.close());
      final repo2 = AppRepository(stateStore: store2, seedDemoData: false);
      final status = await store2.loadAppState(repo2);
      expect(status, StorageLoadStatus.loaded);

      expect(repo2.isBangla, isTrue);
      expect(repo2.selectedCity, 'Chattogram');
      expect(
        repo2.taskService.tasks.any((t) => t.id == 't_enc_1' && t.notes == 'বাংলা টাস্ক নোট'),
        isTrue,
      );
      expect(
        repo2.notes.any((n) => n.id == 'note_enc_1' && n.body == 'Encrypted body content'),
        isTrue,
      );
      expect(
        repo2.entriesRepository.entries.any((e) => e.id == 'entry_enc_1'),
        isTrue,
      );
      expect(repo2.areaRepository.getAreas(includeArchived: true).length,
          repo1.areaRepository.getAreas(includeArchived: true).length);
      expect(repo2.modeRepository.getModes().length,
          repo1.modeRepository.getModes().length);

      // FTS5 search works over hydrated encrypted DB.
      final hits = await store2.searchService!.search('timeline');
      expect(hits.any((h) => h.entityId == 'entry_enc_1'), isTrue);

      await store2.close();
    });

    test('migrates legacy v1 JSON -> encrypted DB and shreds plaintext files', () async {
      final legacyFile = File(p.join(tempDir.path, LocalStorageService.stateFileName));
      final legacyBak = File(p.join(tempDir.path, LocalStorageService.backupFileName));
      final legacyTmp = File(p.join(tempDir.path, LocalStorageService.tempFileName));

      final v1Payload = {
        'version': 1,
        'settings': {
          'isBangla': false,
          'selectedCity': 'Sylhet',
          'wakeHour': 5,
          'wakeMinute': 45,
        },
        'tasks': [
          {
            'id': 'legacy_task_1',
            'title': 'LEGACY_PLAINTEXT_MARKER_TASK',
            'priority': TaskPriority.urgentImportant.index,
            'status': TaskStatus.pending.index,
            'estimatedMinutes': 30,
            'category': 'Work',
            'createdAt': '2026-12-20T08:00:00.000',
          },
        ],
        'entries': [
          {
            'id': 'legacy_entry_1',
            'type': 'manual_note',
            'ts': '2026-12-20T09:00:00.000',
            'day_key': '2026-12-20',
            'payload_json': jsonEncode({'note': 'Legacy diary record'}),
            'source': 'user',
          },
        ],
      };
      await legacyFile.writeAsString(jsonEncode(v1Payload), flush: true);
      await legacyBak.writeAsString('stale backup', flush: true);
      await legacyTmp.writeAsString('stale tmp', flush: true);

      final keyStore = InMemoryKeyStorage();
      final store = EncryptedDriftStateStore(
        directoryOverride: tempDir,
        keyStorage: keyStore,
      );
      addTearDown(() => store.close());
      final repo = AppRepository(stateStore: store, seedDemoData: false);

      final status = await store.loadAppState(repo);
      expect(status, StorageLoadStatus.migrated);
      expect(repo.selectedCity, 'Sylhet');
      expect(repo.wakeHour, 5);
      final migratedTask = repo.taskService.tasks.singleWhere((t) => t.id == 'legacy_task_1');
      // Real legacy untagged items MUST stay areaId == null (Amendment / Answer 3).
      expect(migratedTask.areaId, isNull);
      expect(repo.entriesRepository.entries.any((e) => e.id == 'legacy_entry_1'), isTrue);

      // Plaintext JSON, .bak, and .tmp MUST be deleted after verified migration.
      expect(await legacyFile.exists(), isFalse);
      expect(await legacyBak.exists(), isFalse);
      expect(await legacyTmp.exists(), isFalse);

      // Encrypted DB file must NOT contain the legacy marker in plaintext.
      final dbFile = File(p.join(tempDir.path, DayBookDatabase.databaseFileName));
      expect(await dbFile.exists(), isTrue);
      final rawBytes = await dbFile.readAsBytes();
      expect(_containsBytes(rawBytes, utf8.encode('LEGACY_PLAINTEXT_MARKER_TASK')), isFalse);

      await store.close();
    });

    test('fails safe on corrupted legacy JSON without deleting it', () async {
      final legacyFile = File(p.join(tempDir.path, LocalStorageService.stateFileName));
      await legacyFile.writeAsString('{broken-json!!!', flush: true);

      final store = EncryptedDriftStateStore(
        directoryOverride: tempDir,
        keyStorage: InMemoryKeyStorage(),
      );
      final repo = AppRepository(stateStore: store, seedDemoData: false);

      final status = await store.loadAppState(repo);
      expect(status, StorageLoadStatus.corrupted);
      expect(await legacyFile.exists(), isTrue);
      expect(await legacyFile.readAsString(), '{broken-json!!!');
      expect(
        await File(p.join(tempDir.path, LocalStorageService.backupFileName)).exists(),
        isTrue,
      );

      await store.close();
    });
  });
}

bool _containsBytes(List<int> haystack, List<int> needle) {
  if (needle.isEmpty || haystack.length < needle.length) return false;
  for (int i = 0; i <= haystack.length - needle.length; i++) {
    bool match = true;
    for (int j = 0; j < needle.length; j++) {
      if (haystack[i + j] != needle[j]) {
        match = false;
        break;
      }
    }
    if (match) return true;
  }
  return false;
}
