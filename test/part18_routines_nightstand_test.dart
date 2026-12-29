import 'dart:io';

import 'package:daybook/core/design/app_tokens.dart';
import 'package:daybook/core/security/database_key_manager.dart';
import 'package:daybook/data/app_repository.dart';
import 'package:daybook/data/database/daybook_database.dart';
import 'package:daybook/data/database/encrypted_drift_state_store.dart';
import 'package:daybook/data/repositories/area_repository_port.dart';
import 'package:daybook/data/repositories/mode_rule_repository_port.dart';
import 'package:daybook/domain/models/alarm_item.dart';
import 'package:daybook/domain/models/automation_rule.dart';
import 'package:daybook/domain/models/routine_models.dart';
import 'package:daybook/domain/models/task_item.dart';
import 'package:daybook/presentation/screens/nightstand_screen.dart';
import 'package:daybook/presentation/screens/routines_screen.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as sq;

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  group('Part 18 — Routine Player, Short Mode, Recovery & Streaks', () {
    test('seeds 4 starter templates and adaptive short version keeps only essential steps', () {
      final repo = AppRepository(stateStore: InMemoryAppStateStore(), seedDemoData: false);
      repo.routineService.ensureTemplatePackSeeded();

      final routines = repo.routineService.routines;
      expect(routines.length, 4);
      final morningSteps = repo.routineService.stepsFor('rt_morning');
      final essentialCount = morningSteps.where((s) => s.isEssential).length;
      expect(essentialCount, lessThan(morningSteps.length));

      final shortRun = repo.routineService.startRoutine('rt_morning', shortVersion: true);
      expect(shortRun, isNotNull);
      expect(shortRun!.shortVersion, isTrue);
      expect(shortRun.activeSteps.length, essentialCount);
      expect(shortRun.activeSteps.every((s) => s.isEssential), isTrue);
    });

    test('pause, resume, extend, skip, complete log step actuals and track streaks', () {
      final repo = AppRepository(stateStore: InMemoryAppStateStore(), seedDemoData: false);
      final t0 = DateTime(2026, 12, 28, 7, 0);
      repo.routineService.ensureTemplatePackSeeded(now: t0);

      final started = repo.routineService.startRoutine('rt_study', now: t0)!;
      expect(started.activeSteps.length, 3);

      // Pause after 25s
      final paused = repo.routineService.pause(now: t0.add(const Duration(seconds: 25)))!;
      expect(paused.status, RoutineRunStatus.paused);
      expect(paused.elapsedCurrentStepSeconds, 25);
      expect(paused.remainingStepSeconds, 95);

      // Time passing while paused must not drain step
      final resumed = repo.routineService.resume(now: t0.add(const Duration(seconds: 120)))!;
      expect(resumed.status, RoutineRunStatus.running);
      expect(resumed.remainingStepSeconds, 95);

      // Extend +60s and complete step 1
      final extended = repo.routineService.extendCurrentStep(60)!;
      expect(extended.remainingStepSeconds, 155);
      final afterStep1 = repo.routineService.completeCurrentStep(
        now: t0.add(const Duration(seconds: 150)),
      )!;
      expect(afterStep1.currentStepIndex, 1);
      expect(afterStep1.stepActuals.single.actualSeconds, 55);
      expect(afterStep1.stepActuals.single.skipped, isFalse);

      // Skip step 2, complete step 3
      final afterStep2 = repo.routineService.skipCurrentStep(
        now: t0.add(const Duration(seconds: 160)),
      )!;
      expect(afterStep2.stepActuals.last.skipped, isTrue);

      final done = repo.routineService.completeCurrentStep(
        now: t0.add(const Duration(seconds: 200)),
      )!;
      expect(done.status, RoutineRunStatus.completed);
      expect(done.stepActuals.length, 3);

      final study = repo.routineRepository.getRoutineById('rt_study')!;
      expect(study.currentStreak, 1);
      expect(study.longestStreak, 1);

      final logEntries = repo.entriesRepository.entries
          .where((e) => e.payload['action'] == 'routine_completed')
          .toList();
      expect(logEntries.length, 1);
      expect((logEntries.single.payload['steps_actual'] as List).length, 3);

      // Same-day repeat keeps streak at 1
      repo.routineService.startRoutine('rt_study', shortVersion: true, now: t0.add(const Duration(hours: 2)));
      repo.routineService.completeCurrentStep(now: t0.add(const Duration(hours: 2, minutes: 2)));
      repo.routineService.completeCurrentStep(now: t0.add(const Duration(hours: 2, minutes: 3)));
      expect(repo.routineRepository.getRoutineById('rt_study')!.currentStreak, 1);

      // Next-day completion increments streak to 2
      final nextDay = t0.add(const Duration(days: 1));
      repo.routineService.startRoutine('rt_study', shortVersion: true, now: nextDay);
      repo.routineService.completeCurrentStep(now: nextDay.add(const Duration(minutes: 2)));
      repo.routineService.completeCurrentStep(now: nextDay.add(const Duration(minutes: 3)));
      expect(repo.routineRepository.getRoutineById('rt_study')!.currentStreak, 2);
      expect(repo.routineRepository.getRoutineById('rt_study')!.longestStreak, 2);

      // Gap of 2 days resets streak to 1 while preserving longestStreak = 2
      final laterDay = t0.add(const Duration(days: 3));
      repo.routineService.startRoutine('rt_study', shortVersion: true, now: laterDay);
      repo.routineService.completeCurrentStep(now: laterDay.add(const Duration(minutes: 2)));
      repo.routineService.completeCurrentStep(now: laterDay.add(const Duration(minutes: 3)));
      expect(repo.routineRepository.getRoutineById('rt_study')!.currentStreak, 1);
      expect(repo.routineRepository.getRoutineById('rt_study')!.longestStreak, 2);
    });

    test('resumeAfterProcessDeath clamps elapsed time to current step without skipping routine', () {
      final repo = AppRepository(stateStore: InMemoryAppStateStore(), seedDemoData: false);
      final t0 = DateTime(2026, 12, 29, 6, 30);
      repo.routineService.ensureTemplatePackSeeded(now: t0);

      repo.routineService.startRoutine('rt_morning', now: t0);
      // App killed for 2 hours while on step 0 (60s duration)
      final recovered = repo.routineService.resumeAfterProcessDeath(
        t0.add(const Duration(hours: 2)),
      )!;
      expect(recovered.currentStepIndex, 0);
      expect(recovered.remainingStepSeconds, 0);
      expect(recovered.elapsedCurrentStepSeconds, 60);
      expect(recovered.status, RoutineRunStatus.running);
    });

    test('Part 16 start_routine automation invokes LiveRoutineRunner', () async {
      final repo = AppRepository(stateStore: InMemoryAppStateStore(), seedDemoData: false);
      final now = DateTime(2026, 12, 29, 6, 35);
      repo.routineService.ensureTemplatePackSeeded(now: now);
      expect(repo.ruleInterpreter.routineRunner.isAvailable, isTrue);

      repo.ruleRepository.saveRule(AutomationRule(
        id: 'rule_auto_morning',
        name: 'Start morning routine after alarm',
        trigger: const RuleTrigger(type: RuleTriggerType.alarmDismissed),
        actions: const [
          RuleAction(
            type: RuleActionType.startRoutine,
            params: {'routine_id': 'rt_morning'},
          ),
        ],
        cooldownMinutes: 5,
        maxRunsPerDay: 5,
        createdAt: now,
        updatedAt: now,
      ));

      final runs = await repo.ruleInterpreter.dispatchEvent(
        RuleEvent(
          eventId: 'evt_alarm_1',
          type: RuleTriggerType.alarmDismissed,
          timestamp: now,
        ),
        RuleEvaluationSnapshot(now: now),
      );
      expect(runs.single.status, RuleRunStatus.executed);
      expect(runs.single.actionsResult, contains('start_routine:rt_morning'));
      expect(repo.routineService.activeRun?.routineId, 'rt_morning');
      expect(repo.routineService.activeRun?.triggerSource, 'automation');
    });

    test('burnInOffsetForMinute shifts every minute within OLED bounds', () {
      final offsets = List.generate(
        60,
        (m) => NightstandSettings.burnInOffsetForMinute(m),
      );
      for (final o in offsets) {
        expect(o.dx.abs(), lessThanOrEqualTo(20.0001));
        expect(o.dy.abs(), lessThanOrEqualTo(28.0001));
      }
      expect(offsets[0] != offsets[1], isTrue);
      expect(offsets[10] != offsets[25], isTrue);
    });
  });

  group('Part 18 — Encrypted DB v5->v6 Upgrade & Widget Smoke Tests', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('daybook_p18_db_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });
    });

    test('upgrades v5 encrypted DB to v6 and round-trips routines, runs, and nightstand settings', () async {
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
      ]) {
        rawDb.execute(stmt);
      }
      rawDb.execute('PRAGMA user_version = 5;');
      rawDb.close();

      final db = await DayBookDatabase.openEncryptedFile(file: dbFile, hexKey: key);
      final tables = await db
          .customSelect("SELECT name FROM sqlite_master WHERE type = 'table';")
          .get();
      final names = tables.map((r) => r.read<String>('name')).toSet();
      expect(names, containsAll(['routines', 'routine_steps', 'routine_runs']));
      await db.close();

      final keyStore = InMemoryKeyStorage({DatabaseKeyManager.defaultKeyAlias: key});
      final store1 = EncryptedDriftStateStore(directoryOverride: tempDir, keyStorage: keyStore);
      addTearDown(() => store1.close());
      final repo1 = AppRepository(stateStore: store1, seedDemoData: false);
      repo1.routineService.ensureTemplatePackSeeded();
      repo1.routineService.startRoutine('rt_winddown', shortVersion: true);
      repo1.routineService.updateNightstandSettings(
        const NightstandSettings(brightness: 0.25, fadeOutMinutes: 45, sleepSoundscape: 'rain'),
      );
      expect(await store1.saveAppState(repo1), isTrue);
      await store1.close();

      final store2 = EncryptedDriftStateStore(directoryOverride: tempDir, keyStorage: keyStore);
      addTearDown(() => store2.close());
      final repo2 = AppRepository(stateStore: store2, seedDemoData: false);
      expect(await store2.loadAppState(repo2), StorageLoadStatus.loaded);
      expect(repo2.routineService.routines.length, 4);
      expect(repo2.routineService.activeRun?.routineId, 'rt_winddown');
      expect(repo2.routineService.activeRun?.shortVersion, isTrue);
      expect(repo2.routineService.nightstandSettings.brightness, 0.25);
      expect(repo2.routineService.nightstandSettings.fadeOutMinutes, 45);
      expect(repo2.routineService.nightstandSettings.sleepSoundscape, 'rain');
      await store2.close();
    });

    testWidgets('RoutinesScreen launches active player and NightstandScreen renders pure OLED clock', (tester) async {
      final repo = AppRepository(stateStore: InMemoryAppStateStore(), seedDemoData: false);
      repo.routineService.ensureTemplatePackSeeded();

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: RoutinesScreen(
            routineService: repo.routineService,
            alarms: const [AlarmItem(id: 'a1', hour: 6, minute: 30, label: 'Fajr Wake')],
            tasks: [TaskItem(id: 't1', title: 'Review Notes', createdAt: DateTime(2026, 12, 29))],
            dndController: NoOpDndController(),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Morning Launch'), findsOneWidget);
      await tester.tap(find.text('Start Full').first);
      await tester.pump();
      expect(find.byKey(const ValueKey('active_routine_player')), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: NightstandScreen(
            routineService: repo.routineService,
            alarms: const [AlarmItem(id: 'a1', hour: 6, minute: 30, label: 'Fajr Wake')],
            tasks: [TaskItem(id: 't1', title: 'Review Notes', createdAt: DateTime(2026, 12, 29))],
            dndController: NoOpDndController(),
            clockOverride: DateTime(2026, 12, 29, 23, 45),
          ),
        ),
      );
      await tester.pump();

      final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
      expect(scaffold.backgroundColor, AppColors.bg);
      expect(find.text('23:45'), findsOneWidget);
      expect(find.textContaining('Fajr Wake'), findsOneWidget);
      expect(find.textContaining('Review Notes'), findsOneWidget);
      expect(find.textContaining('audio assets not bundled yet'), findsOneWidget);
    });
  });
}
