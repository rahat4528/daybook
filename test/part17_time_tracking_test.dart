import 'dart:io';

import 'package:daybook/core/enums/core_enums.dart';
import 'package:daybook/core/enums/task_priority.dart';
import 'package:daybook/core/security/database_key_manager.dart';
import 'package:daybook/data/app_repository.dart';
import 'package:daybook/data/database/daybook_database.dart';
import 'package:daybook/data/database/encrypted_drift_state_store.dart';
import 'package:daybook/data/repositories/area_repository_port.dart';
import 'package:daybook/domain/models/daily_plan_block.dart';
import 'package:daybook/domain/models/life_area.dart';
import 'package:daybook/domain/models/task_item.dart';
import 'package:daybook/domain/models/time_entry.dart';
import 'package:daybook/domain/services/estimate_calibrator.dart';
import 'package:daybook/domain/services/planner_algorithm.dart';
import 'package:daybook/presentation/screens/time_tracking_screen.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as sq;

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  List<TaskItem> buildFixtureTasks({
    required int count,
    int estimatedMinutes = 30,
    String areaId = LifeArea.studyWorkId,
    String category = 'Study',
  }) {
    final base = DateTime(2026, 12, 1, 9, 0);
    return List.generate(
      count,
      (i) => TaskItem(
        id: 't_$i',
        title: 'Study Task $i',
        category: category,
        areaId: areaId,
        priority: TaskPriority.importantNotUrgent,
        estimatedMinutes: estimatedMinutes,
        status: TaskStatus.completed,
        completedAt: base.add(Duration(days: i)),
        createdAt: base.add(Duration(days: i)).subtract(const Duration(hours: 1)),
      ),
    );
  }

  List<TimeEntry> buildFixtureEntries({
    required int count,
    required int actualMinutes,
    String areaId = LifeArea.studyWorkId,
  }) {
    final base = DateTime(2026, 12, 1, 9, 0);
    return List.generate(
      count,
      (i) => TimeEntry(
        id: 'te_$i',
        taskId: 't_$i',
        areaId: areaId,
        category: 'Study',
        title: 'Study Task $i',
        startAt: base.add(Duration(days: i)),
        endAt: base.add(Duration(days: i, minutes: actualMinutes)),
        source: TimeEntrySource.timer,
      ),
    );
  }

  group('Part 17 — Estimate Calibration Math & MAPE Evaluation', () {
    test('median, shrinkage w=n/(n+5), min n=8 gate, and outlier clamping', () {
      expect(EstimateCalibrator.median([1.0, 2.0, 3.0]), 2.0);
      expect(EstimateCalibrator.median([1.0, 2.0, 3.0, 4.0]), 2.5);

      // 8 samples, ratio = 1.6 -> w = 8/13 ≈ 0.61538, factor = w*1.6 + (1-w)*1.0 ≈ 1.36923
      final calc8 = EstimateCalibrator.computeFactor(List.filled(8, 1.6));
      expect(calc8.weight, closeTo(8.0 / 13.0, 1e-6));
      expect(calc8.shrunkFactor, closeTo((8.0 / 13.0) * 1.6 + (5.0 / 13.0), 1e-6));

      // Extreme outlier clamped to 4.0
      final outlier = EstimateCalibrator.computeStats(
        tasks: buildFixtureTasks(count: 8, estimatedMinutes: 30),
        timeEntries: buildFixtureEntries(count: 8, actualMinutes: 600),
        areas: LifeArea.defaults(),
      );
      expect(outlier.single.shrunkFactor, lessThanOrEqualTo(4.0));
      expect(outlier.single.medianRatio, closeTo(4.0, 1e-6));

      // Minimum N = 8 gate: 7 samples produce NO suggestion.
      final stats7 = EstimateCalibrator.computeStats(
        tasks: buildFixtureTasks(count: 7, estimatedMinutes: 30),
        timeEntries: buildFixtureEntries(count: 7, actualMinutes: 48),
        areas: LifeArea.defaults(),
      );
      final targetTask = TaskItem(
        id: 't_new',
        title: 'Prepare Slides',
        category: 'Study',
        areaId: LifeArea.studyWorkId,
        priority: TaskPriority.importantNotUrgent,
        estimatedMinutes: 30,
        createdAt: DateTime(2026, 12, 29),
      );
      expect(stats7.single.meetsMinimumSamples, isFalse);
      expect(
        EstimateCalibrator.suggestForTask(
          task: targetTask,
          stats: stats7,
          areas: LifeArea.defaults(),
        ),
        isNull,
      );

      // 8 samples pass gate and emit readable EN + BN suggestions (~1.4x -> 41 min).
      final stats8 = EstimateCalibrator.computeStats(
        tasks: buildFixtureTasks(count: 8, estimatedMinutes: 30),
        timeEntries: buildFixtureEntries(count: 8, actualMinutes: 48),
        areas: LifeArea.defaults(),
      );
      final sugEn = EstimateCalibrator.suggestForTask(
        task: targetTask,
        stats: stats8,
        areas: LifeArea.defaults(),
        isBangla: false,
      );
      expect(sugEn, isNotNull);
      expect(sugEn!.suggestedMinutes, 41);
      expect(sugEn.formatMessage(isBangla: false), contains('Plan 41 min?'));

      final sugBn = EstimateCalibrator.suggestForTask(
        task: targetTask,
        stats: stats8,
        areas: LifeArea.defaults(),
        isBangla: true,
      );
      expect(sugBn!.formatMessage(isBangla: true), contains('41 মিনিট'));
    });

    test('MAPE evaluation reports notMeasured for <=8 samples and improves out-of-sample', () {
      final notEnough = EstimateCalibrator.evaluateMape(
        tasks: buildFixtureTasks(count: 8, estimatedMinutes: 30),
        timeEntries: buildFixtureEntries(count: 8, actualMinutes: 45),
        areas: LifeArea.defaults(),
      );
      expect(notEnough.isMeasured, isFalse);
      expect(notEnough.sampleSize, 0);

      final eval = EstimateCalibrator.evaluateMape(
        tasks: buildFixtureTasks(count: 14, estimatedMinutes: 30),
        timeEntries: buildFixtureEntries(count: 14, actualMinutes: 45),
        areas: LifeArea.defaults(),
      );
      expect(eval.isMeasured, isTrue);
      expect(eval.sampleSize, 6); // 14 - 8 prior
      expect(eval.mapeBeforePercent!, closeTo((15.0 / 45.0) * 100.0, 1e-4));
      expect(eval.mapeAfterPercent!, lessThan(eval.mapeBeforePercent!));
    });
  });

  group('Part 17 — Timers, Idle Prompt, Focus Hook, Planner Toggle & Balance', () {
    test('timer lifecycle, idle cutoff, and focus auto-entry work cleanly', () {
      final repo = AppRepository(
        stateStore: InMemoryAppStateStore(),
        seedDemoData: false,
      );
      final t1 = repo.taskService.addTask(
        title: 'Write Chapter 1',
        category: 'Study',
        areaId: LifeArea.studyWorkId,
        estimatedMinutes: 30,
      );
      final t2 = repo.taskService.addTask(
        title: 'Refactor Parser',
        category: 'Study',
        areaId: LifeArea.studyWorkId,
        estimatedMinutes: 30,
      );

      final start = DateTime(2026, 12, 29, 9, 0);
      repo.timeTrackingService.setIdleThresholdMinutes(30);
      repo.timeTrackingService.startTimer(t1, now: start);
      expect(repo.timeTrackingService.activeTimer?.taskId, t1.id);

      // Not idle at +20m, idle at +35m
      expect(
        repo.timeTrackingService.checkIdle(now: start.add(const Duration(minutes: 20))),
        isFalse,
      );
      expect(
        repo.timeTrackingService.checkIdle(now: start.add(const Duration(minutes: 35))),
        isTrue,
      );

      // Switching timer stops t1 safely without dropping tracked minutes
      repo.timeTrackingService.startTimer(t2, now: start.add(const Duration(minutes: 35)));
      expect(repo.timeTrackingService.entries.any((e) => e.taskId == t1.id), isTrue);
      expect(repo.timeTrackingService.activeTimer?.taskId, t2.id);

      // Stop t2 at idle cutoff
      final stopped = repo.timeTrackingService.stopTimerAtIdleCutoff();
      expect(stopped, isNotNull);
      expect(stopped!.idleFlagged, isTrue);
      expect(stopped.durationMinutes, 30);
      expect(repo.timeTrackingService.activeTimer, isNull);

      // Focus session auto-creates time entry via hook
      repo.focusService.configureSession(
        taskId: t1.id,
        taskTitle: t1.title,
        areaId: LifeArea.studyWorkId,
        targetMinutes: 25,
      );
      final session = repo.focusService.completeSession(entriesRepo: repo.entriesRepository);
      expect(
        repo.timeTrackingService.entries.any(
          (e) => e.id == 'te_focus_${session.id}' && e.source == TimeEntrySource.focus,
        ),
        isTrue,
      );

      // Real time_entries override task estimated_minutes in BalanceCalculator (Amendment B)
      repo.areaRepository.replaceAllAreas(LifeArea.defaults(now: start));
      repo.areaRepository.setTarget(AreaTarget(
        id: 'at_sw',
        areaId: LifeArea.studyWorkId,
        targetType: AreaTargetType.hoursPerWeek,
        targetValue: 5,
        effectiveFromWeek: '2026-12-27_d7',
        createdAt: start,
      ));
      repo.taskService.toggleTaskCompletion(t1.id, start);
      final report = repo.areaService.computeWeeklyReport(referenceDate: start);
      final spoke = report.spokes.singleWhere((s) => s.area.id == LifeArea.studyWorkId);
      expect(spoke.hasEstimatedHours, isFalse);
      expect(spoke.trackedMinutes, greaterThanOrEqualTo(65));
    });

    test('planner uses calibrated durations ONLY behind toggle and never mutates task silently', () {
      final repo = AppRepository(
        stateStore: InMemoryAppStateStore(),
        seedDemoData: false,
      );
      repo.areaRepository.replaceAllAreas(LifeArea.defaults());
      for (final t in buildFixtureTasks(count: 8, estimatedMinutes: 30)) {
        repo.taskService.insertTask(t);
      }
      for (final e in buildFixtureEntries(count: 8, actualMinutes: 48)) {
        repo.timeTrackingRepository.saveTimeEntry(e);
      }
      repo.timeTrackingService.refreshCalibration();

      final pending = repo.taskService.addTask(
        title: 'Pending Study Task',
        category: 'Study',
        areaId: LifeArea.studyWorkId,
        estimatedMinutes: 30,
      );

      // Toggle OFF -> raw 30m duration
      expect(repo.timeTrackingService.useCalibratedDurationsInPlanner, isFalse);
      final rawPlan = PlannerAlgorithm.fitTasksIntoDay(
        tasks: [pending],
        wakeHour: 9,
        wakeMinute: 0,
        sleepHour: 18,
        sleepMinute: 0,
        calibratedDurationsByTaskId: repo.timeTrackingService.activeCalibratedDurationsForPlanner(),
      );
      expect(rawPlan.blocks.single.durationMinutes, 30);

      // Toggle ON -> calibrated 41m duration, task.estimatedMinutes stays untouched (30)!
      repo.timeTrackingService.setUseCalibratedDurationsInPlanner(true);
      final calPlan = PlannerAlgorithm.fitTasksIntoDay(
        tasks: [pending],
        wakeHour: 9,
        wakeMinute: 0,
        sleepHour: 18,
        sleepMinute: 0,
        calibratedDurationsByTaskId: repo.timeTrackingService.activeCalibratedDurationsForPlanner(),
      );
      expect(calPlan.blocks.single.durationMinutes, 41);
      expect(
        repo.taskService.tasks.singleWhere((t) => t.id == pending.id).estimatedMinutes,
        30,
      );

      // Explicit applySuggestion updates the task estimate.
      final sug = repo.timeTrackingService.suggestionForTask(pending)!;
      expect(repo.timeTrackingService.applySuggestion(sug), isTrue);
      expect(
        repo.taskService.tasks.singleWhere((t) => t.id == pending.id).estimatedMinutes,
        41,
      );
    });
  });

  group('Part 17 — Encrypted DB v1->v2 Migration & Widget Smoke Tests', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('daybook_p17_test_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });
    });

    test('upgrades v1 encrypted DB to v2 and persists time_entries & calibration_stats', () async {
      final dbFile = File(p.join(tempDir.path, DayBookDatabase.databaseFileName));
      final key = DatabaseKeyManager.generateHexKey();

      // Seed a raw v1 encrypted DB using sqlite3mc directly.
      final rawDb = sq.sqlite3.open(dbFile.path);
      rawDb.execute("PRAGMA cipher = 'sqlcipher';");
      rawDb.execute('PRAGMA legacy = 4;');
      rawDb.execute(DatabaseKeyManager.formatPragmaKeySql(key));
      for (final stmt in DayBookDatabase.schemaV1Statements) {
        rawDb.execute(stmt);
      }
      rawDb.execute('PRAGMA user_version = 1;');
      rawDb.close();

      // Reopen via Drift DayBookDatabase (triggers onUpgrade 1 -> 2).
      final db = await DayBookDatabase.openEncryptedFile(file: dbFile, hexKey: key);
      addTearDown(() => db.close());

      final tables = await db
          .customSelect(
            "SELECT name FROM sqlite_master WHERE type = 'table' AND name IN ('time_entries', 'calibration_stats');",
          )
          .get();
      expect(tables.map((r) => r.read<String>('name')).toSet(), {
        'time_entries',
        'calibration_stats',
      });
      await db.close();

      // Full EncryptedDriftStateStore round-trip with Part 17 records + settings.
      final keyStore = InMemoryKeyStorage({DatabaseKeyManager.defaultKeyAlias: key});
      final store1 = EncryptedDriftStateStore(
        directoryOverride: tempDir,
        keyStorage: keyStore,
      );
      addTearDown(() => store1.close());
      final repo1 = AppRepository(stateStore: store1, seedDemoData: false);
      repo1.timeTrackingService.setIdleThresholdMinutes(60);
      repo1.timeTrackingService.setUseCalibratedDurationsInPlanner(true);
      repo1.timeTrackingService.setAreaWeeklyBudget(LifeArea.studyWorkId, 300);
      repo1.timeTrackingService.addManualEntry(
        title: 'Encrypted Deep Work',
        areaId: LifeArea.studyWorkId,
        startAt: DateTime(2026, 12, 29, 10, 0),
        endAt: DateTime(2026, 12, 29, 11, 15),
      );
      expect(await store1.saveAppState(repo1), isTrue);
      await store1.close();

      final store2 = EncryptedDriftStateStore(
        directoryOverride: tempDir,
        keyStorage: keyStore,
      );
      addTearDown(() => store2.close());
      final repo2 = AppRepository(stateStore: store2, seedDemoData: false);
      expect(await store2.loadAppState(repo2), StorageLoadStatus.loaded);
      expect(repo2.timeTrackingService.idleThresholdMinutes, 60);
      expect(repo2.timeTrackingService.useCalibratedDurationsInPlanner, isTrue);
      expect(repo2.timeTrackingService.areaWeeklyBudgets[LifeArea.studyWorkId], 300);
      expect(repo2.timeTrackingService.entries.single.durationMinutes, 75);
      await store2.close();
    });

    testWidgets('TimeTrackingScreen renders Timeline, Calibration (Not measured), and Audit tabs', (tester) async {
      final repo = AppRepository(
        stateStore: InMemoryAppStateStore(),
        seedDemoData: true,
      );
      repo.timeTrackingService.addManualEntry(
        title: 'Study OS Chapter',
        areaId: LifeArea.studyWorkId,
        startAt: DateTime.now().subtract(const Duration(minutes: 45)),
        endAt: DateTime.now(),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: TimeTrackingScreen(
            service: repo.timeTrackingService,
            planBlocks: const [
              DailyPlanBlock(
                id: 'pb_1',
                title: 'Study Block',
                startHour: 9,
                startMinute: 0,
                endHour: 10,
                endMinute: 0,
              ),
            ],
          ),
        ),
      );
      await tester.pump();
      expect(find.text('TIME & CALIBRATION'), findsOneWidget);
      expect(find.text('Where did my time go?'), findsOneWidget);
      expect(find.text('Study OS Chapter'), findsOneWidget);

      await tester.tap(find.text('Calibration'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Not measured'), findsOneWidget);

      await tester.tap(find.text('Audit'));
      await tester.pumpAndSettle();
      expect(find.text('WEEKLY TIME AUDIT'), findsOneWidget);
    });
  });
}
