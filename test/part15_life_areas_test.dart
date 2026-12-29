import 'dart:convert';
import 'dart:io';

import 'package:daybook/core/enums/core_enums.dart';
import 'package:daybook/data/app_repository.dart';
import 'package:daybook/data/database/local_storage_service.dart';
import 'package:daybook/data/database/tables.dart';
import 'package:daybook/data/repositories/area_repository_port.dart';
import 'package:daybook/data/repositories/entries_repository.dart';
import 'package:daybook/data/repositories/tasks_and_goals_repository.dart';
import 'package:daybook/domain/models/focus_session.dart';
import 'package:daybook/domain/models/goal_item.dart';
import 'package:daybook/domain/models/habit_item.dart';
import 'package:daybook/domain/models/journal_entry.dart';
import 'package:daybook/domain/models/life_area.dart';
import 'package:daybook/domain/models/money_transaction.dart';
import 'package:daybook/domain/models/rich_note.dart';
import 'package:daybook/domain/models/task_item.dart';
import 'package:daybook/domain/services/area_service.dart';
import 'package:daybook/domain/services/balance_calculator.dart';
import 'package:daybook/domain/services/focus_service.dart';
import 'package:daybook/domain/services/habit_service.dart';
import 'package:daybook/domain/services/money_service.dart';
import 'package:daybook/domain/services/task_service.dart';
import 'package:daybook/domain/services/week_calendar.dart';
import 'package:daybook/presentation/screens/areas_screen.dart';
import 'package:daybook/presentation/screens/book_screen.dart';
import 'package:daybook/presentation/screens/day_page_screen.dart';
import 'package:daybook/presentation/widgets/balance_wheel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

({
  AreaRepositoryPort repo,
  TaskService tasks,
  HabitService habits,
  TasksAndGoalsRepository goals,
  FocusService focus,
  MoneyService money,
  EntriesRepository entries,
  List<RichNote> notes,
  AreaService service,
}) _buildHarness({int weekStartDay = DateTime.sunday}) {
  final repo = InMemoryAreaRepository(weekStartDay: weekStartDay);
  repo.replaceAllAreas(LifeArea.defaults(now: DateTime(2026, 12, 1)));
  final tasks = TaskService();
  final habits = HabitService();
  final goals = TasksAndGoalsRepository();
  final focus = FocusService();
  final money = MoneyService();
  final entries = EntriesRepository();
  final notes = <RichNote>[];

  final service = AreaService(
    repository: repo,
    taskService: tasks,
    habitService: habits,
    tasksAndGoalsRepository: goals,
    focusService: focus,
    moneyService: money,
    entriesRepository: entries,
    notesReader: () => notes,
    noteAreaUpdater: (id, areaId) {
      final idx = notes.indexWhere((n) => n.id == id);
      if (idx != -1) {
        notes[idx] = areaId == null
            ? notes[idx].copyWith(clearAreaId: true)
            : notes[idx].copyWith(areaId: areaId);
      }
    },
  );
  return (
    repo: repo,
    tasks: tasks,
    habits: habits,
    goals: goals,
    focus: focus,
    money: money,
    entries: entries,
    notes: notes,
    service: service,
  );
}

void main() {
  group('Part 15 — WeekCalendar & Locale Defaults', () {
    test('intl resolves bn_BD and en_US to Sunday (7) and en_GB to Monday (1)', () async {
      expect(await WeekCalendar.resolveDefaultWeekStartDay('bn_BD'), DateTime.sunday);
      expect(await WeekCalendar.resolveDefaultWeekStartDay('bn'), DateTime.sunday);
      expect(await WeekCalendar.resolveDefaultWeekStartDay('en_US'), DateTime.sunday);
      expect(await WeekCalendar.resolveDefaultWeekStartDay('en_GB'), DateTime.monday);
      expect(WeekCalendar.defaultWeekStartDayFallback('ar_SA'), DateTime.saturday);
    });

    test('Every start day 1..7 produces exact 7-day window containing date', () {
      final sample = DateTime(2026, 12, 31, 23, 15);
      for (int startDay = 1; startDay <= 7; startDay++) {
        final start = WeekCalendar.weekStartFor(sample, startDay);
        final end = WeekCalendar.weekEndFor(sample, startDay);
        expect(start.weekday, startDay);
        expect(end.difference(start).inDays, 6);
        expect(WeekCalendar.isInWindow(sample, start, end), isTrue);

        // Next day outside window produces different key.
        final afterEnd = DateTime(end.year, end.month, end.day + 1, 0, 0);
        expect(
          WeekCalendar.weekKeyFor(afterEnd, startDay),
          isNot(WeekCalendar.weekKeyFor(sample, startDay)),
        );
      }
    });

    test('Year boundary groups Dec 2026 and Jan 2027 days into same week_key', () {
      // Sunday start (Bangladesh default): 2026-12-27 (Sun) .. 2027-01-02 (Sat)
      expect(
        WeekCalendar.weekKeyFor(DateTime(2026, 12, 27), DateTime.sunday),
        '2026-12-27_d7',
      );
      expect(
        WeekCalendar.weekKeyFor(DateTime(2026, 12, 31), DateTime.sunday),
        '2026-12-27_d7',
      );
      expect(
        WeekCalendar.weekKeyFor(DateTime(2027, 1, 2), DateTime.sunday),
        '2026-12-27_d7',
      );
      expect(
        WeekCalendar.weekKeyFor(DateTime(2027, 1, 3), DateTime.sunday),
        '2027-01-03_d7',
      );

      // Friday start: 2026-12-25 (Fri) .. 2026-12-31 (Thu) vs 2027-01-01 (Fri)
      expect(
        WeekCalendar.weekKeyFor(DateTime(2026, 12, 31), DateTime.friday),
        '2026-12-25_d5',
      );
      expect(
        WeekCalendar.weekKeyFor(DateTime(2027, 1, 1), DateTime.friday),
        '2027-01-01_d5',
      );

      // Quarter rollover
      expect(WeekCalendar.previousQuarterKey('2026-Q1'), '2025-Q4');
      expect(WeekCalendar.previousQuarterKey('2026-Q4'), '2026-Q3');
    });
  });

  group('Part 15 — Balance Formula, Monotonicity & Aggregates', () {
    test('defaultLambda is 0.25 and formula matches exact hand computation', () {
      expect(BalanceCalculator.defaultLambda, 0.25);

      // Equal scores => zero penalty
      final equal = BalanceCalculator.computeBalanceIndex([0.8, 0.8, 0.8]);
      expect(equal.penalty, closeTo(0.0, 1e-9));
      expect(equal.balanceIndex, closeTo(0.8, 1e-9));

      // Single area => zero penalty
      final single = BalanceCalculator.computeBalanceIndex([0.6]);
      expect(single.penalty, closeTo(0.0, 1e-9));
      expect(single.balanceIndex, closeTo(0.6, 1e-9));

      // Empty => null index
      final empty = BalanceCalculator.computeBalanceIndex([]);
      expect(empty.balanceIndex, isNull);

      // Neglected area: [1.0, 1.0, 1.0, 0.0]
      // mean = 0.75, min = 0.0, penalty = 0.25 * 0.75 = 0.1875, index = 0.5625
      final neglected = BalanceCalculator.computeBalanceIndex([1.0, 1.0, 1.0, 0.0]);
      expect(neglected.meanScore, closeTo(0.75, 1e-9));
      expect(neglected.minScore, closeTo(0.0, 1e-9));
      expect(neglected.penalty, closeTo(0.1875, 1e-9));
      expect(neglected.balanceIndex, closeTo(0.5625, 1e-9));

      // Clamping over-target actuals
      expect(BalanceCalculator.computeAreaScore(actual: 12, target: 4), 1.0);
    });

    test('BalanceIndex is monotonically non-decreasing in every component score', () {
      final baseCases = [
        [0.0, 0.0, 0.0],
        [0.1, 0.5, 0.9],
        [0.2, 0.2, 0.8, 1.0],
        [0.4, 0.6, 0.7, 0.8, 0.9],
        [1.0, 1.0, 1.0, 0.0],
      ];

      for (final vec in baseCases) {
        for (int i = 0; i < vec.length; i++) {
          final original = BalanceCalculator.computeBalanceIndex(vec).balanceIndex!;
          double prev = original;
          for (int step = 1; step <= 10; step++) {
            final raised = List<double>.from(vec);
            raised[i] = (vec[i] + step * 0.1).clamp(0.0, 1.0);
            final current = BalanceCalculator.computeBalanceIndex(raised).balanceIndex!;
            expect(current, greaterThanOrEqualTo(prev - 1e-12),
                reason: 'Raising index $i of $vec decreased BalanceIndex ($current < $prev)');
            prev = current;
          }
        }
      }
    });

    test('Weekly aggregates match fixture data across all 6 types without double counting', () {
      final h = _buildHarness(weekStartDay: DateTime.sunday);
      // Week: 2026-12-27 (Sun) .. 2027-01-02 (Sat)
      final refDate = DateTime(2026, 12, 29, 12, 0);

      // Targets: Study/Work = 2h/week, Health = 4 touches/week, Money = 2 touches/week, Family = 2 touches/week
      h.service.setTarget(
        areaId: LifeArea.studyWorkId,
        targetType: AreaTargetType.hoursPerWeek,
        targetValue: 2,
        referenceDate: refDate,
      );
      h.service.setTarget(
        areaId: LifeArea.healthId,
        targetType: AreaTargetType.touchesPerWeek,
        targetValue: 4,
        referenceDate: refDate,
      );
      h.service.setTarget(
        areaId: LifeArea.moneyId,
        targetType: AreaTargetType.touchesPerWeek,
        targetValue: 2,
        referenceDate: refDate,
      );
      h.service.setTarget(
        areaId: LifeArea.familyId,
        targetType: AreaTargetType.touchesPerWeek,
        targetValue: 2,
        referenceDate: refDate,
      );

      // Study/Work: 1 task WITH linked focus session (60m focus, 120m estimate -> MUST count 60m tracked, NOT 180m!)
      h.tasks.insertTask(TaskItem(
        id: 't_linked',
        title: 'Write parser',
        status: TaskStatus.completed,
        estimatedMinutes: 120,
        areaId: LifeArea.studyWorkId,
        createdAt: DateTime(2026, 12, 28, 9, 0),
        completedAt: DateTime(2026, 12, 28, 10, 0),
      ));
      h.focus.restoreSession(FocusSession(
        id: 'f_linked',
        taskId: 't_linked',
        taskTitle: 'Write parser',
        targetMinutes: 60,
        actualMinutes: 60,
        wasCompleted: true,
        dayKey: '2026-12-28',
        areaId: LifeArea.studyWorkId,
        startedAt: DateTime(2026, 12, 28, 9, 0),
        endedAt: DateTime(2026, 12, 28, 10, 0),
      ));

      // Study/Work: 1 completed task WITHOUT focus session -> counts 30m estimated, sets hasEstimatedHours=true
      h.tasks.insertTask(TaskItem(
        id: 't_est',
        title: 'Review lecture notes',
        status: TaskStatus.completed,
        estimatedMinutes: 30,
        areaId: LifeArea.studyWorkId,
        createdAt: DateTime(2026, 12, 29, 8, 0),
        completedAt: DateTime(2026, 12, 29, 8, 30),
      ));

      // Health: 1 habit (2 logs) + 1 goal created + 1 note = 4 touches (100%)
      h.habits.saveHabit(HabitItem(
        id: 'h_walk',
        name: 'Evening walk',
        nameBn: 'বিকেলের হাঁটা',
        areaId: LifeArea.healthId,
        createdAt: DateTime(2026, 12, 1),
      ));
      h.habits.restoreLog(HabitLog(
        id: 'hl_1',
        habitId: 'h_walk',
        dayKey: '2026-12-27',
        value: 1,
        timestamp: DateTime(2026, 12, 27, 18, 0),
      ));
      h.habits.restoreLog(HabitLog(
        id: 'hl_2',
        habitId: 'h_walk',
        dayKey: '2026-12-28',
        value: 1,
        timestamp: DateTime(2026, 12, 28, 18, 0),
      ));
      h.goals.addGoal(GoalItem(
        id: 'g_run',
        title: 'Run 5K',
        areaId: LifeArea.healthId,
        targetDate: DateTime(2027, 2, 1),
        createdAt: DateTime(2026, 12, 28, 7, 0),
      ));
      h.notes.add(RichNote(
        id: 'n_health',
        title: 'Checkup note',
        body: 'BP normal',
        dayKey: '2026-12-29',
        areaId: LifeArea.healthId,
        createdAt: DateTime(2026, 12, 29, 10, 0),
        updatedAt: DateTime(2026, 12, 29, 10, 0),
      ));

      // Money: 2 transactions in week (100%) + 1 prior week tx for 4-week avg (0.5 avg score!)
      h.money.recordTransaction(
        amountPaisa: 12000,
        type: TransactionType.expense,
        category: ExpenseCategory.food,
        date: DateTime(2026, 12, 27, 13, 0),
        areaId: LifeArea.moneyId,
      );
      h.money.recordTransaction(
        amountPaisa: 30000,
        type: TransactionType.expense,
        category: ExpenseCategory.transport,
        date: DateTime(2026, 12, 29, 9, 0),
        areaId: LifeArea.moneyId,
      );
      h.money.recordTransaction(
        amountPaisa: 15000,
        type: TransactionType.expense,
        category: ExpenseCategory.utilities,
        date: DateTime(2026, 12, 20, 12, 0), // 1 week ago: 1/2 = 0.5 -> 4w avg = 0.125
        areaId: LifeArea.moneyId,
      );
      h.money.recordTransaction(
        amountPaisa: 15000,
        type: TransactionType.expense,
        category: ExpenseCategory.utilities,
        date: DateTime(2026, 12, 13, 12, 0), // 2 weeks ago: 1/2 = 0.5 -> 4w avg = 0.25
        areaId: LifeArea.moneyId,
      );

      // 1 unassigned task -> excluded from Balance Index, counted in unassignedCount
      h.tasks.insertTask(TaskItem(
        id: 't_unassigned',
        title: 'Untagged chore',
        status: TaskStatus.completed,
        estimatedMinutes: 60,
        createdAt: DateTime(2026, 12, 28, 12, 0),
        completedAt: DateTime(2026, 12, 28, 13, 0),
      ));

      final report = h.service.computeWeeklyReport(referenceDate: refDate);
      expect(report.unassignedCount, 1);

      final study = report.spokes.firstWhere((s) => s.area.id == LifeArea.studyWorkId);
      expect(study.trackedMinutes, 60);
      expect(study.estimatedMinutes, 30);
      expect(study.hasEstimatedHours, isTrue);
      expect(study.actualValue, closeTo(1.5, 1e-9));
      expect(study.score, closeTo(0.75, 1e-9));
      expect(study.formattedActual(), contains('≈ estimated'));
      expect(study.semanticsLabel(), contains('≈ estimated'));
      expect(study.semanticsLabel(isBangla: true), contains('≈ আনুমানিক'));

      final health = report.spokes.firstWhere((s) => s.area.id == LifeArea.healthId);
      expect(health.actualValue, 4.0);
      expect(health.score, 1.0);

      final money = report.spokes.firstWhere((s) => s.area.id == LifeArea.moneyId);
      expect(money.actualValue, 2.0);
      expect(money.score, 1.0);
      expect(money.fourWeekAvgScore, closeTo(0.25, 1e-9));

      final family = report.spokes.firstWhere((s) => s.area.id == LifeArea.familyId);
      expect(family.score, 0.0);

      // Untargeted area (Fun) must NOT affect mean/min.
      // Targeted scores: [0.75, 1.0, 1.0, 0.0] => mean = 0.6875, min = 0.0, penalty = 0.171875, index = 0.515625
      expect(report.meanScore, closeTo(0.6875, 1e-9));
      expect(report.minScore, closeTo(0.0, 1e-9));
      expect(report.penalty, closeTo(0.171875, 1e-9));
      expect(report.balanceIndex, closeTo(0.515625, 1e-9));
      expect(report.lowestArea?.id, LifeArea.familyId);
    });
  });

  group('Part 15 — Area CRUD, Nudges, Snapshots & Backfill', () {
    test('Deleting a default area preserves tagged items by setting areaId = null', () {
      final h = _buildHarness();
      h.tasks.insertTask(TaskItem(
        id: 't1',
        title: 'Call family',
        areaId: LifeArea.familyId,
        createdAt: DateTime(2026, 12, 20),
      ));
      h.service.deleteArea(LifeArea.familyId);

      expect(h.service.getAreaById(LifeArea.familyId), isNull);
      expect(h.tasks.tasks.single.id, 't1');
      expect(h.tasks.tasks.single.areaId, isNull);
    });

    test('Neglect nudges are opt-in and capped at 2 per week across all areas', () {
      final h = _buildHarness(weekStartDay: DateTime.sunday);
      final now = DateTime(2026, 12, 29, 10, 0);

      // Seed 3 neglected areas (Family: 9d, Social: 12d, Faith: 15d)
      h.tasks.insertTask(TaskItem(
        id: 't_fam',
        title: 'Visit home',
        areaId: LifeArea.familyId,
        createdAt: DateTime(2026, 12, 20),
      ));
      h.tasks.insertTask(TaskItem(
        id: 't_soc',
        title: 'Meet friend',
        areaId: LifeArea.socialId,
        createdAt: DateTime(2026, 12, 17),
      ));
      h.tasks.insertTask(TaskItem(
        id: 't_fai',
        title: 'Read book',
        areaId: LifeArea.faithId,
        createdAt: DateTime(2026, 12, 14),
      ));

      // Default OFF => zero nudges
      expect(h.service.neglectNudgesEnabled, isFalse);
      expect(h.service.evaluateNeglectNudges(now: now), isEmpty);

      // Enable opt-in => max 2 nudges across ALL areas in same week
      h.service.setNeglectNudgesEnabled(true);
      final batch1 = h.service.evaluateNeglectNudges(now: now);
      expect(batch1.length, 2);
      expect(batch1.first.message, 'Faith has had no entries for 15 days.');
      expect(batch1[1].message, 'Social has had no entries for 12 days.');

      // Re-evaluating in same week yields 0 (cap enforced)
      expect(h.service.evaluateNeglectNudges(now: now), isEmpty);

      // Simulate user logging Faith in week 2; next week (Sunday 2027-01-03) resets weekly cap and nudges Family.
      h.tasks.insertTask(TaskItem(
        id: 't_fai_fresh',
        title: 'Morning prayer',
        areaId: LifeArea.faithId,
        createdAt: DateTime(2027, 1, 3, 6, 0),
      ));
      final nextWeek = h.service.evaluateNeglectNudges(now: DateTime(2027, 1, 3, 10, 0));
      expect(nextWeek.length, 2);
      expect(nextWeek.any((n) => n.area.id == LifeArea.familyId), isTrue);
    });

    test('Quarterly snapshot saves Book page, stores lambda_weight, and compares quarters', () {
      final h = _buildHarness();
      h.service.setTarget(
        areaId: LifeArea.healthId,
        targetType: AreaTargetType.touchesPerWeek,
        targetValue: 2,
        referenceDate: DateTime(2026, 9, 15),
      );
      h.tasks.insertTask(TaskItem(
        id: 't_q3',
        title: 'Run',
        status: TaskStatus.completed,
        areaId: LifeArea.healthId,
        createdAt: DateTime(2026, 9, 14),
        completedAt: DateTime(2026, 9, 14),
      ));
      final q3 = h.service.saveQuarterlySnapshot(referenceDate: DateTime(2026, 9, 15));
      expect(q3.quarterKey, '2026-Q3');
      expect(q3.lambdaWeight, BalanceCalculator.defaultLambda);
      expect(q3.balanceIndex, closeTo(0.5, 1e-9));

      // Q4 achieves 100%
      h.tasks.insertTask(TaskItem(
        id: 't_q4a',
        title: 'Swim',
        status: TaskStatus.completed,
        areaId: LifeArea.healthId,
        createdAt: DateTime(2026, 12, 28),
        completedAt: DateTime(2026, 12, 28),
      ));
      h.tasks.insertTask(TaskItem(
        id: 't_q4b',
        title: 'Bike',
        status: TaskStatus.completed,
        areaId: LifeArea.healthId,
        createdAt: DateTime(2026, 12, 29),
        completedAt: DateTime(2026, 12, 29),
      ));
      final q4 = h.service.saveQuarterlySnapshot(referenceDate: DateTime(2026, 12, 29));
      expect(q4.quarterKey, '2026-Q4');
      expect(q4.balanceIndex, closeTo(1.0, 1e-9));

      // Written as a Book page entry
      expect(
        h.entries.entries.any((e) => e.type == EntryType.quarterlyBalanceSnapshot),
        isTrue,
      );

      final cmp = h.service.compareWithPreviousQuarter('2026-Q4');
      expect(cmp.current?.balanceIndex, closeTo(1.0, 1e-9));
      expect(cmp.previous?.balanceIndex, closeTo(0.5, 1e-9));
      expect(cmp.delta, closeTo(0.5, 1e-9));
      // Stored lambda remains immutable
      expect(h.repo.getSnapshotForQuarter('2026-Q3')?.lambdaWeight, 0.25);
    });

    test('Backfill suggestions never mutate automatically and support edit + undo', () {
      final h = _buildHarness();
      h.tasks.insertTask(TaskItem(
        id: 't_b1',
        title: 'Ship sprint',
        category: 'Work',
        createdAt: DateTime(2026, 12, 28),
      ));
      h.money.recordTransaction(
        amountPaisa: 50000,
        type: TransactionType.expense,
        category: ExpenseCategory.food,
        date: DateTime(2026, 12, 28),
      );

      final suggestions = h.service.buildBackfillSuggestions();
      expect(suggestions.length, 2);
      expect(h.tasks.tasks.single.areaId, isNull);
      expect(h.money.transactions.single.areaId, isNull);

      // Edit first suggestion manually before bulk apply
      final edited = [
        suggestions[0].copyWith(selectedAreaId: LifeArea.growthId),
        suggestions[1],
      ];
      final token = h.service.applyBackfillSuggestions(edited);
      expect(h.tasks.tasks.single.areaId, LifeArea.growthId);
      expect(h.money.transactions.single.areaId, LifeArea.moneyId);

      // Undo restores exact prior state (null)
      h.service.undoBackfill(token);
      expect(h.tasks.tasks.single.areaId, isNull);
      expect(h.money.transactions.single.areaId, isNull);
    });
  });

  group('Part 15 — LocalStorageService v1 -> v2 Atomic Migration & Safety', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('daybook_part15_test_');
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('Schema registry includes Part 15 tables and migration DDL', () {
      final names = DayBookSchemaRegistry.allTables.map((t) => t.tableName).toSet();
      expect(names.containsAll(['areas', 'area_targets', 'area_snapshots', 'area_nudge_log']), isTrue);
      expect(DayBookSchemaRegistry.migrationV1ToV2Ddl.length, greaterThanOrEqualTo(15));
    });

    test('Migrates large v1 fixture atomically with .bak backup and keeps areaId null', () async {
      final v1Tasks = List.generate(
        150,
        (i) => {
          'id': 'v1_task_$i',
          'title': 'Legacy Task $i',
          'category': i.isEven ? 'Work' : 'Health',
          'priority': 1,
          'status': i % 3 == 0 ? 2 : 0,
          'recurrence': 0,
          'customDays': [],
          'estimatedMinutes': 30,
          'subtasks': [],
          'blockedByTaskIds': [],
          'tags': [],
          'isFrog': false,
          'createdAt': DateTime(2026, 11, 1, 10, 0).toIso8601String(),
        },
      );
      final v1Habits = List.generate(
        30,
        (i) => {
          'id': 'v1_habit_$i',
          'name': 'Habit $i',
          'nameBn': 'অভ্যাস $i',
          'createdAt': DateTime(2026, 10, 1).toIso8601String(),
        },
      );
      final v1Transactions = List.generate(
        60,
        (i) => {
          'id': 'v1_tx_$i',
          'amountPaisa': 10000 + i,
          'type': 'expense',
          'category': 'food',
          'account': 'cash',
          'notes': 'Item $i',
          'date': DateTime(2026, 11, 2).toIso8601String(),
          'dayKey': '2026-11-02',
        },
      );
      final v1Entries = List.generate(
        120,
        (i) => JournalEntry(
          id: 'v1_entry_$i',
          type: EntryType.manualNote,
          ts: DateTime(2026, 11, 2, 8, 0).add(Duration(minutes: i)),
          payload: {'note': 'Entry $i'},
          dayKey: '2026-11-02',
        ).toJson(),
      );

      final v1Json = jsonEncode({
        'version': 1,
        'settings': {'isBangla': true, 'selectedCity': 'Dhaka'},
        'tasks': v1Tasks,
        'habits': v1Habits,
        'transactions': v1Transactions,
        'entries': v1Entries,
      });

      final stateFile = File('${tempDir.path}/${LocalStorageService.stateFileName}');
      await stateFile.writeAsString(v1Json, flush: true);

      final store = LocalStorageService(directoryOverride: tempDir);
      final repo = AppRepository(stateStore: store, seedDemoData: false);
      final status = await store.loadAppState(repo);

      expect(status, StorageLoadStatus.migrated);

      // Backup exists and matches original v1 bytes exactly
      final bakFile = File('${tempDir.path}/${LocalStorageService.backupFileName}');
      expect(await bakFile.exists(), isTrue);
      expect(await bakFile.readAsString(), v1Json);

      // Active file bumped to version 2 and temp file cleaned up
      final tmpFile = File('${tempDir.path}/${LocalStorageService.tempFileName}');
      expect(await tmpFile.exists(), isFalse);
      final migratedMap = jsonDecode(await stateFile.readAsString()) as Map<String, dynamic>;
      expect(migratedMap['version'], LocalStorageService.currentSchemaVersion);

      // All records preserved with areaId = null (NO silent backfill!)
      expect(repo.taskService.tasks.length, 150);
      expect(repo.taskService.tasks.every((t) => t.areaId == null), isTrue);
      expect(repo.habitService.habits.length, 30);
      expect(repo.habitService.habits.every((hb) => hb.areaId == null), isTrue);
      expect(repo.moneyService.transactions.length, 60);
      expect(repo.moneyService.transactions.every((tx) => tx.areaId == null), isTrue);
      expect(repo.entriesRepository.entries.length, 120);
      expect(repo.areaRepository.getAreas().length, 8);
      expect(repo.areaRepository.weekStartDay, DateTime.sunday);
      expect(repo.areaRepository.neglectNudgesEnabled, isFalse);
      expect(repo.areaRepository.backfillReviewed, isFalse);
    });

    test('Corrupted JSON fails safe, keeps raw file and .bak backup intact', () async {
      const corrupted = '{not valid json [[[broken';
      final stateFile = File('${tempDir.path}/${LocalStorageService.stateFileName}');
      await stateFile.writeAsString(corrupted, flush: true);

      final store = LocalStorageService(directoryOverride: tempDir);
      final repo = AppRepository(stateStore: store, seedDemoData: false);
      await repo.loadPersistedData();

      expect(repo.lastStorageStatus, StorageLoadStatus.corrupted);
      // Corrupted file was NOT overwritten with demo data.
      expect(await stateFile.readAsString(), corrupted);
      // Backup was created preserving original bytes.
      final bakFile = File('${tempDir.path}/${LocalStorageService.backupFileName}');
      expect(await bakFile.exists(), isTrue);
      expect(await bakFile.readAsString(), corrupted);
    });
  });

  group('Part 15 — Widget & TalkBack Semantics Tests', () {
    testWidgets('BalanceWheel exposes TalkBack semantics per spoke incl. ≈ estimated', (tester) async {
      final h = _buildHarness();
      final refDate = DateTime(2026, 12, 29, 12, 0);
      h.service.setTarget(
        areaId: LifeArea.studyWorkId,
        targetType: AreaTargetType.hoursPerWeek,
        targetValue: 2,
        referenceDate: refDate,
      );
      h.tasks.insertTask(TaskItem(
        id: 't_sem',
        title: 'Essay draft',
        status: TaskStatus.completed,
        estimatedMinutes: 60,
        areaId: LifeArea.studyWorkId,
        createdAt: refDate,
        completedAt: refDate,
      ));

      final report = h.service.computeWeeklyReport(referenceDate: refDate);
      final semanticsHandle = tester.ensureSemantics();
      AreaSpokeMetric? tapped;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            backgroundColor: Colors.black,
            body: BalanceWheel(
              spokes: report.spokes,
              onSpokeTap: (s) => tapped = s,
            ),
          ),
        ),
      );

      final studySpokeFinder = find.bySemanticsLabel(RegExp(r'Study/Work: 1h \(≈ estimated\) of 2h \(50%\)'));
      expect(studySpokeFinder, findsOneWidget);

      final healthSpokeFinder = find.bySemanticsLabel(RegExp(r'Health: 0 entries, no target set'));
      expect(healthSpokeFinder, findsOneWidget);

      await tester.tap(find.text('Study/Work'));
      await tester.pump();
      expect(tapped?.area.id, LifeArea.studyWorkId);

      semanticsHandle.dispose();
    });

    testWidgets('AreasScreen renders Balance Index, Unassigned banner, formula sheet and list toggle', (tester) async {
      final h = _buildHarness();
      final refDate = DateTime(2026, 12, 29, 12, 0);
      h.service.setTarget(
        areaId: LifeArea.healthId,
        targetType: AreaTargetType.touchesPerWeek,
        targetValue: 2,
        referenceDate: refDate,
      );
      h.tasks.insertTask(TaskItem(
        id: 't_un',
        title: 'Untagged task',
        category: 'Work',
        createdAt: refDate,
      ));

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: AreasScreen(areaService: h.service, referenceDate: refDate),
        ),
      );

      expect(find.text('LIFE AREAS'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Unassigned: 1'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Unassigned: 1'), findsOneWidget);

      // Scroll back to top for Formula button
      await tester.drag(find.byType(ListView).first, const Offset(0, 600));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Formula'));
      // Open Formula Sheet
      await tester.tap(find.text('Formula'));
      await tester.pumpAndSettle();
      expect(find.text('Balance Index Formula'), findsOneWidget);
      expect(find.textContaining('λ = 0.25'), findsOneWidget);
      Navigator.of(tester.element(find.text('Balance Index Formula'))).pop();
      await tester.pumpAndSettle();

      // Switch to accessible List (TalkBack) view
      await tester.scrollUntilVisible(
        find.text('List (TalkBack)'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('List (TalkBack)'));
      await tester.pumpAndSettle();
      expect(find.byType(BalanceWheel), findsNothing);
      expect(find.text('Health'), findsWidgets);

      // Open backfill review sheet and apply, then tap UNDO in SnackBar
      await tester.scrollUntilVisible(
        find.text('Unassigned: 1'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Unassigned: 1'));
      await tester.pumpAndSettle();
      expect(find.text('Suggest areas for 1 untagged items'), findsOneWidget);
      await tester.tap(find.text('Apply All (1)'));
      await tester.pumpAndSettle();
      expect(h.tasks.tasks.single.areaId, LifeArea.studyWorkId);
      await tester.tap(find.text('UNDO'));
      await tester.pumpAndSettle();
      expect(h.tasks.tasks.single.areaId, isNull);
    });

    testWidgets('DayPageScreen and BookScreen filter entries by area_id', (tester) async {
      final h = _buildHarness();
      final day = DateTime(2026, 12, 29);
      h.entries.insertEntry(JournalEntry(
        id: 'e_health',
        type: EntryType.manualNote,
        ts: DateTime(2026, 12, 29, 9, 0),
        payload: {'note': 'Morning run log', 'area_id': LifeArea.healthId},
        dayKey: '2026-12-29',
      ));
      h.entries.insertEntry(JournalEntry(
        id: 'e_money',
        type: EntryType.manualNote,
        ts: DateTime(2026, 12, 29, 11, 0),
        payload: {'note': 'Electric bill paid', 'area_id': LifeArea.moneyId},
        dayKey: '2026-12-29',
      ));

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: DayPageScreen(
            repository: h.entries,
            areaService: h.service,
            initialDate: day,
          ),
        ),
      );
      expect(find.text('Morning run log'), findsOneWidget);
      expect(find.text('Electric bill paid'), findsOneWidget);

      await tester.tap(find.widgetWithText(ChoiceChip, 'Health'));
      await tester.pumpAndSettle();
      expect(find.text('Morning run log'), findsOneWidget);
      expect(find.text('Electric bill paid'), findsNothing);

      // BookScreen area filter
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: BookScreen(
            repository: h.entries,
            areaService: h.service,
          ),
        ),
      );
      await tester.tap(find.widgetWithText(ChoiceChip, 'Money'));
      await tester.pumpAndSettle();
      expect(find.text('2026-12-29 • Electric bill paid'), findsOneWidget);
      expect(find.text('2026-12-29 • Morning run log'), findsNothing);
    });
  });
}
