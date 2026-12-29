import 'dart:io';

import 'package:daybook/core/security/database_key_manager.dart';
import 'package:daybook/data/app_repository.dart';
import 'package:daybook/data/database/daybook_database.dart';
import 'package:daybook/data/database/encrypted_drift_state_store.dart';
import 'package:daybook/data/repositories/area_repository_port.dart';
import 'package:daybook/domain/models/automation_rule.dart';
import 'package:daybook/domain/models/mode_model.dart';
import 'package:daybook/domain/models/place_models.dart';
import 'package:daybook/domain/services/place_service.dart';
import 'package:daybook/presentation/screens/places_screen.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as sq;

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  group('Part 20 — Saved Places, Geofence Cap, Part 16 Integration & Commute Learning', () {
    test('selectActiveGeofences prioritizes most-used places and caps strictly at 100', () {
      final repo = AppRepository(stateStore: InMemoryAppStateStore(), seedDemoData: false);
      for (int i = 0; i < 120; i++) {
        final pl = repo.placeService.addPlace(name: 'Place $i');
        repo.placeRepository.savePlace(pl.copyWith(visitCount: i));
      }
      final active = repo.placeService.selectActiveGeofences();
      expect(active.length, PlaceService.maxPlatformGeofences);
      expect(active.first.visitCount, 119);
      expect(active.last.visitCount, 20);
    });

    test('arrive/leave feeds entries, Part 16 rules, mode auto-switch, and commute learner', () async {
      final repo = AppRepository(stateStore: InMemoryAppStateStore(), seedDemoData: true);
      final home = repo.placeService.addPlace(name: 'Home', iconKey: PlaceIconKey.home);
      final campus = repo.placeService.addPlace(name: 'Campus', iconKey: PlaceIconKey.campus);

      // Register a Part 16 rule triggered by arriving at campus.
      repo.ruleRepository.saveRule(AutomationRule(
        id: 'r_campus_note',
        name: 'Campus arrival log',
        trigger: RuleTrigger(type: RuleTriggerType.placeArrive, params: {'place_id': campus.id}),
        actions: const [
          RuleAction(type: RuleActionType.logEntry, params: {'note': 'Switched to campus context'}),
        ],
        cooldownMinutes: 10,
        maxRunsPerDay: 5,
        createdAt: DateTime(2026, 12, 29),
        updatedAt: DateTime(2026, 12, 29),
      ));

      // Register a Part 16 place mode schedule (remembered autoAllow).
      repo.modeRepository.saveSchedule(ModeSchedule(
        id: 'ms_campus',
        modeId: 'mode_study',
        sourceType: ModeSwitchSourceType.place,
        placeId: campus.id,
        autoSwitchPolicy: AutoSwitchPolicy.autoAllow,
      ));

      final t0 = DateTime(2026, 12, 29, 8, 0);
      await repo.placeService.recordPlaceEvent(
        placeId: home.id,
        eventType: PlaceEventType.leave,
        timestamp: t0,
      );
      await repo.placeService.recordPlaceEvent(
        placeId: campus.id,
        eventType: PlaceEventType.arrive,
        timestamp: t0.add(const Duration(minutes: 32)),
      );
      // Second commute sample in same morning bucket (40m) -> median = 36m
      await repo.placeService.recordPlaceEvent(
        placeId: home.id,
        eventType: PlaceEventType.leave,
        timestamp: DateTime(2026, 12, 30, 8, 10),
      );
      await repo.placeService.recordPlaceEvent(
        placeId: campus.id,
        eventType: PlaceEventType.arrive,
        timestamp: DateTime(2026, 12, 30, 8, 50),
      );

      // Entries created & Part 16 rule fired & mode switched
      expect(
        repo.entriesRepository.entries.any((e) => e.payload['action'] == 'place_event'),
        isTrue,
      );
      expect(
        repo.ruleRepository.getRuleRuns(ruleId: 'r_campus_note').any(
              (r) => r.status == RuleRunStatus.executed,
            ),
        isTrue,
      );
      expect(repo.modeService.activeMode?.id, 'mode_study');

      // Commute stats learned (median of 32 and 40 = 36 min)
      final stat = repo.placeService.commuteStats.single;
      expect(stat.typicalMinutes, 36);
      expect(stat.sampleCount, 2);

      // Leave-now calculation with rain adjustment
      repo.placeService.setCommuteBuffers(bufferMinutes: 10, rainMinutes: 15);
      final deadline = DateTime(2026, 12, 31, 9, 0);
      final dry = repo.placeService.computeLeaveNow(
        stat: stat,
        arrivalDeadline: deadline,
        isRaining: false,
      );
      final wet = repo.placeService.computeLeaveNow(
        stat: stat,
        arrivalDeadline: deadline,
        isRaining: true,
      );
      expect(dry.totalMinutes, 46); // 36 + 10
      expect(wet.totalMinutes, 61); // 36 + 10 + 15
      expect(wet.leaveAt, DateTime(2026, 12, 31, 7, 59));

      // Per-day Day Map deletion removes only that day's place visits & matching entries
      final deleted = repo.placeService.deleteDayMapForDay('2026-12-29');
      expect(deleted, 2);
      expect(repo.placeRepository.getPlaceEvents(dayKey: '2026-12-29'), isEmpty);
      expect(repo.placeRepository.getPlaceEvents(dayKey: '2026-12-30').length, 2);
    });

    test('two-step prominent disclosure enforces order and supports independent denial', () {
      final repo = AppRepository(stateStore: InMemoryAppStateStore(), seedDemoData: false);

      // Cannot accept background before foreground disclosure.
      expect(repo.placeService.acceptBackgroundDisclosure(), isFalse);
      expect(repo.placeService.permissionLevel, LocationAccessLevel.notRequested);

      // Denying keeps Saved Places usable independently.
      repo.placeService.denyLocationPermission();
      expect(repo.placeService.permissionLevel, LocationAccessLevel.denied);
      final p = repo.placeService.addPlace(name: 'Mosque', iconKey: PlaceIconKey.mosque);
      expect(repo.placeService.places.single.id, p.id);

      // Two-step acceptance succeeds in order.
      repo.placeService.acceptForegroundDisclosure();
      expect(repo.placeService.permissionLevel, LocationAccessLevel.foregroundOnly);
      expect(repo.placeService.acceptBackgroundDisclosure(), isTrue);
      expect(repo.placeService.permissionLevel, LocationAccessLevel.backgroundGeofence);
    });
  });

  group('Part 20 — Encrypted DB v3->v4 Upgrade & Widget Smoke Test', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('daybook_p20_test_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });
    });

    test('upgrades v3 encrypted DB to v4 and persists places, place_events & commute_stats', () async {
      final dbFile = File(p.join(tempDir.path, DayBookDatabase.databaseFileName));
      final key = DatabaseKeyManager.generateHexKey();

      final rawDb = sq.sqlite3.open(dbFile.path);
      rawDb.execute("PRAGMA cipher = 'sqlcipher';");
      rawDb.execute('PRAGMA legacy = 4;');
      rawDb.execute(DatabaseKeyManager.formatPragmaKeySql(key));
      for (final stmt in DayBookDatabase.schemaV1Statements) {
        rawDb.execute(stmt);
      }
      for (final stmt in DayBookDatabase.schemaV2MigrationStatements) {
        rawDb.execute(stmt);
      }
      for (final stmt in DayBookDatabase.schemaV3MigrationStatements) {
        rawDb.execute(stmt);
      }
      rawDb.execute('PRAGMA user_version = 3;');
      rawDb.close();

      final db = await DayBookDatabase.openEncryptedFile(file: dbFile, hexKey: key);
      addTearDown(() => db.close());

      final tables = await db
          .customSelect(
            "SELECT name FROM sqlite_master WHERE type = 'table' AND name IN "
            "('places', 'place_events', 'commute_stats');",
          )
          .get();
      expect(tables.map((r) => r.read<String>('name')).toSet(), {
        'places',
        'place_events',
        'commute_stats',
      });
      await db.close();

      final keyStore = InMemoryKeyStorage({DatabaseKeyManager.defaultKeyAlias: key});
      final store1 = EncryptedDriftStateStore(directoryOverride: tempDir, keyStorage: keyStore);
      addTearDown(() => store1.close());
      final repo1 = AppRepository(stateStore: store1, seedDemoData: false);
      final home = repo1.placeService.addPlace(name: 'Home', iconKey: PlaceIconKey.home);
      repo1.placeService.setDayMapEnabled(true);
      await repo1.placeService.recordPlaceEvent(
        placeId: home.id,
        eventType: PlaceEventType.arrive,
        timestamp: DateTime(2026, 12, 29, 18, 0),
      );
      repo1.placeService.acceptForegroundDisclosure();
      expect(await store1.saveAppState(repo1), isTrue);
      await store1.close();

      final store2 = EncryptedDriftStateStore(directoryOverride: tempDir, keyStorage: keyStore);
      addTearDown(() => store2.close());
      final repo2 = AppRepository(stateStore: store2, seedDemoData: false);
      expect(await store2.loadAppState(repo2), StorageLoadStatus.loaded);
      expect(repo2.placeService.places.single.name, 'Home');
      expect(repo2.placeService.dayMapEnabled, isTrue);
      expect(repo2.placeService.foregroundDisclosureAccepted, isTrue);
      expect(repo2.placeRepository.getPlaceEvents().length, 1);
      await store2.close();
    });

    testWidgets('PlacesScreen renders all 4 tabs and prominent disclosure flow', (tester) async {
      final repo = AppRepository(stateStore: InMemoryAppStateStore(), seedDemoData: false);
      repo.placeService.addPlace(name: 'Home', iconKey: PlaceIconKey.home);

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: PlacesScreen(service: repo.placeService),
        ),
      );
      await tester.pump();
      expect(find.text('PLACES & CONTEXT'), findsOneWidget);
      expect(find.textContaining('Active geofences: 1 / 100'), findsOneWidget);

      await tester.tap(find.text('Commute'));
      await tester.pumpAndSettle();
      expect(find.text('Rain weather adjustment'), findsOneWidget);

      await tester.tap(find.text('Day Map'));
      await tester.pumpAndSettle();
      expect(find.text('Day Map (optional, on-device only)'), findsOneWidget);

      await tester.tap(find.text('Permissions'));
      await tester.pumpAndSettle();
      expect(find.text('PROMINENT DISCLOSURE (STEP 1 — FOREGROUND)'), findsOneWidget);
      expect(find.textContaining('NOT continuously track'), findsOneWidget);
    });
  });
}
