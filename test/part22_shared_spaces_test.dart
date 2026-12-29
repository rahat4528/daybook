import 'dart:io';

import 'package:daybook/core/security/database_key_manager.dart';
import 'package:daybook/data/app_repository.dart';
import 'package:daybook/data/database/daybook_database.dart';
import 'package:daybook/data/database/encrypted_drift_state_store.dart';
import 'package:daybook/data/repositories/area_repository_port.dart';
import 'package:daybook/domain/models/space_models.dart';
import 'package:daybook/presentation/screens/shared_spaces_screen.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as sq;

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  group('Part 22 — Safety Number, Encrypted DB v6->v7 & EXPERIMENTAL UI', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('daybook_p22_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });
    });

    test('computeSpaceSafetyNumber is symmetric and 60-digit grouped', () {
      final ab = computeSpaceSafetyNumber('pubA_key', 'pubB_key');
      final ba = computeSpaceSafetyNumber('pubB_key', 'pubA_key');
      expect(ab, ba);
      expect(ab.replaceAll(' ', '').length, 60);
    });

    test('upgrades v6 encrypted DB to v7 and round-trips spaces, envelopes, and quests', () async {
      final dbFile = File(p.join(tempDir.path, DayBookDatabase.databaseFileName));
      final key = DatabaseKeyManager.generateHexKey();

      final rawDb = sq.sqlite3.open(dbFile.path);
      rawDb.execute("PRAGMA cipher = 'sqlcipher';");
      rawDb.execute('PRAGMA legacy = 4;');
      rawDb.execute(DatabaseKeyManager.formatPragmaKeySql(key));
      for (final stmt in [
        ...DayBookDatabase.schemaV1Statements,
        ...DayBookDatabase.schemaV2MigrationStatements,
        ...DayBookDatabase.schemaV3MigrationStatements,
        ...DayBookDatabase.schemaV4MigrationStatements,
        ...DayBookDatabase.schemaV5MigrationStatements,
        ...DayBookDatabase.schemaV6MigrationStatements,
      ]) {
        rawDb.execute(stmt);
      }
      rawDb.execute('PRAGMA user_version = 6;');
      rawDb.close();

      final db = await DayBookDatabase.openEncryptedFile(file: dbFile, hexKey: key);
      final tables = await db
          .customSelect("SELECT name FROM sqlite_master WHERE type = 'table';")
          .get();
      expect(
        tables.map((r) => r.read<String>('name')).toSet(),
        containsAll(['spaces', 'space_members', 'space_items', 'quests', 'quest_members']),
      );
      await db.close();

      final keyStore = InMemoryKeyStorage({DatabaseKeyManager.defaultKeyAlias: key});
      final store1 = EncryptedDriftStateStore(directoryOverride: tempDir, keyStorage: keyStore);
      addTearDown(() => store1.close());
      final repo1 = AppRepository(stateStore: store1, seedDemoData: false);
      repo1.spaceRepository.sharedSpacesEnabled = true;
      repo1.spaceRepository.saveSpace(SharedSpace(
        id: 'sp1',
        label: 'Family Groceries',
        inviteCode: 'DB-4821',
        createdAt: DateTime(2026, 12, 30),
      ));
      repo1.spaceRepository.saveItem(const SpaceItemEnvelope(
        id: 'si1',
        spaceId: 'sp1',
        kind: SpaceItemKind.listItem,
        keyEpoch: 1,
        clientTimestamp: 100,
        ivBase64: 'iv==',
        ciphertextBase64: 'ct==',
        macTagBase64: 'tag==',
      ));
      repo1.spaceRepository.saveQuest(const SocialQuest(
        id: 'q1',
        spaceId: 'sp1',
        kind: QuestKind.noSpendWeek,
      ));
      repo1.spaceRepository.saveQuestMember(const QuestMemberStatus(
        id: 'qm1',
        questId: 'q1',
        userId: 'alice',
        streakCount: 4,
        completedToday: true,
      ));
      expect(await store1.saveAppState(repo1), isTrue);
      await store1.close();

      final store2 = EncryptedDriftStateStore(directoryOverride: tempDir, keyStorage: keyStore);
      addTearDown(() => store2.close());
      final repo2 = AppRepository(stateStore: store2, seedDemoData: false);
      expect(await store2.loadAppState(repo2), StorageLoadStatus.loaded);
      expect(repo2.spaceRepository.sharedSpacesEnabled, isTrue);
      expect(repo2.spaceRepository.getSpaces().single.label, 'Family Groceries');
      expect(repo2.spaceRepository.getItems(spaceId: 'sp1').single.ciphertextBase64, 'ct==');
      expect(repo2.spaceRepository.getQuestMembers(questId: 'q1').single.streakCount, 4);
      await store2.close();
    });

    testWidgets('SharedSpacesScreen flags EXPERIMENTAL and defaults OFF', (tester) async {
      final repo = AppRepository(stateStore: InMemoryAppStateStore(), seedDemoData: false);
      expect(repo.spaceRepository.sharedSpacesEnabled, isFalse);

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: SharedSpacesScreen(
            repository: repo.spaceRepository,
            onChanged: repo.notifyDataChanged,
          ),
        ),
      );
      await tester.pump();
      expect(find.text('EXPERIMENTAL'), findsOneWidget);
      expect(find.textContaining('removed members retain data they already decrypted'), findsOneWidget);
    });
  });
}
