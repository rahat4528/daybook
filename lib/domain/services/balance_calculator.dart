import 'dart:math';

import '../models/focus_session.dart';
import '../models/goal_item.dart';
import '../models/habit_item.dart';
import '../models/journal_entry.dart';
import '../models/life_area.dart';
import '../models/money_transaction.dart';
import '../models/rich_note.dart';
import '../models/task_item.dart';
import '../models/time_entry.dart';
import 'week_calendar.dart';

/// Pure deterministic Balance Index & weekly area aggregation calculator.
class BalanceCalculator {
  const BalanceCalculator._();

  /// Named neglect penalty weight (see ADR-0016).
  /// Stored inside every [AreaSnapshot] so future changes never rewrite history.
  static const double defaultLambda = 0.25;

  /// Computes `score_i = min(actual / target, 1.0)` for a targeted area.
  static double computeAreaScore({
    required double actual,
    required double target,
  }) {
    if (target <= 0) return 0.0;
    return (actual / target).clamp(0.0, 1.0);
  }

  /// Computes the Balance Index from targeted area scores:
  ///   `mean = sum(S) / k`
  ///   `minScore = min(S)`
  ///   `penalty = lambda * (mean - minScore)`
  ///   `index = clamp(mean - penalty, 0.0, 1.0)`
  ///
  /// Returns `null` for `balanceIndex` when [scores] is empty.
  static ({
    double? balanceIndex,
    double? meanScore,
    double? minScore,
    double penalty,
  }) computeBalanceIndex(
    List<double> scores, {
    double lambda = defaultLambda,
  }) {
    if (scores.isEmpty) {
      return (balanceIndex: null, meanScore: null, minScore: null, penalty: 0.0);
    }
    final bounded = scores.map((s) => s.clamp(0.0, 1.0)).toList();
    final mean = bounded.reduce((a, b) => a + b) / bounded.length;
    final minVal = bounded.reduce(min);
    final penalty = lambda * (mean - minVal);
    final index = (mean - penalty).clamp(0.0, 1.0);
    return (
      balanceIndex: index,
      meanScore: mean,
      minScore: minVal,
      penalty: penalty,
    );
  }

  /// Builds the full weekly Balance Wheel report including 4-week rolling average,
  /// per-spoke contributors, estimated-hour flags, inactivity days, and unassigned count.
  static AreaBalanceReport computeWeeklyReport({
    required DateTime referenceDate,
    required int weekStartDay,
    required List<LifeArea> areas,
    required Map<String, AreaTarget> activeTargets,
    required List<TaskItem> tasks,
    required List<HabitItem> habits,
    required List<HabitLog> habitLogs,
    required List<GoalItem> goals,
    required List<FocusSession> focusSessions,
    required List<MoneyTransaction> transactions,
    required List<RichNote> notes,
    required List<JournalEntry> entries,
    List<TimeEntry> timeEntries = const [],
    double lambda = defaultLambda,
  }) {
    final activeAreas = areas.where((a) => !a.isArchived).toList()
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    final activeAreaIds = activeAreas.map((a) => a.id).toSet();

    final weekStart = WeekCalendar.weekStartFor(referenceDate, weekStartDay);
    final weekEnd = WeekCalendar.weekEndFor(referenceDate, weekStartDay);
    final weekKey = WeekCalendar.weekKeyFor(referenceDate, weekStartDay);

    final habitAreaById = <String, String?>{
      for (final h in habits) h.id: h.areaId,
    };

    // Count unassigned items across all 6 taggable entity types (excluded from Balance Index).
    final unassignedCount = tasks.where((t) => t.areaId == null).length +
        habits.where((h) => h.areaId == null).length +
        goals.where((g) => g.areaId == null).length +
        focusSessions.where((f) => f.areaId == null).length +
        transactions.where((tx) => tx.areaId == null).length +
        notes.where((n) => n.areaId == null).length;

    // Precompute latest activity timestamp per area across full history.
    final lastEntryByArea = _computeLastEntryByArea(
      activeAreaIds: activeAreaIds,
      tasks: tasks,
      habitAreaById: habitAreaById,
      habitLogs: habitLogs,
      goals: goals,
      focusSessions: focusSessions,
      transactions: transactions,
      notes: notes,
      entries: entries,
      timeEntries: timeEntries,
    );

    final currentBuckets = _aggregateWindow(
      windowStart: weekStart,
      windowEnd: weekEnd,
      activeAreaIds: activeAreaIds,
      tasks: tasks,
      habitAreaById: habitAreaById,
      habits: habits,
      habitLogs: habitLogs,
      goals: goals,
      focusSessions: focusSessions,
      transactions: transactions,
      notes: notes,
      entries: entries,
      timeEntries: timeEntries,
    );

    // 4-week rolling average over the 4 full weeks strictly preceding the current week.
    final priorStarts = WeekCalendar.previousWeekStarts(weekStart, weekStartDay, 4);
    final priorBuckets = priorStarts.map((s) {
      final e = DateTime(s.year, s.month, s.day + 6, 23, 59, 59, 999);
      return _aggregateWindow(
        windowStart: s,
        windowEnd: e,
        activeAreaIds: activeAreaIds,
        tasks: tasks,
        habitAreaById: habitAreaById,
        habits: habits,
        habitLogs: habitLogs,
        goals: goals,
        focusSessions: focusSessions,
        transactions: transactions,
        notes: notes,
        entries: entries,
        timeEntries: timeEntries,
      );
    }).toList();

    final refDay = DateTime(referenceDate.year, referenceDate.month, referenceDate.day);
    final spokes = <AreaSpokeMetric>[];
    final targetedScores = <double>[];
    LifeArea? lowestArea;
    double? lowestScore;

    for (final area in activeAreas) {
      final bucket = currentBuckets[area.id] ?? _AreaWindowBucket.empty();
      final target = activeTargets[area.id];
      final hasTarget = target != null && target.targetValue > 0;

      final isHours = target?.targetType == AreaTargetType.hoursPerWeek;
      final actualValue = isHours
          ? (bucket.trackedMinutes + bucket.estimatedMinutes) / 60.0
          : bucket.contributors.length.toDouble();

      final score = hasTarget
          ? computeAreaScore(actual: actualValue, target: target.targetValue)
          : null;

      // 4-week average
      double priorActualSum = 0.0;
      double priorScoreSum = 0.0;
      for (final p in priorBuckets) {
        final pb = p[area.id] ?? _AreaWindowBucket.empty();
        final pActual = isHours
            ? (pb.trackedMinutes + pb.estimatedMinutes) / 60.0
            : pb.contributors.length.toDouble();
        priorActualSum += pActual;
        if (hasTarget) {
          priorScoreSum += computeAreaScore(actual: pActual, target: target.targetValue);
        }
      }
      final avgActual = priorActualSum / priorBuckets.length;
      final avgScore = hasTarget ? (priorScoreSum / priorBuckets.length) : null;

      final lastAt = lastEntryByArea[area.id];
      final daysInactive = lastAt == null
          ? null
          : max(0, refDay.difference(DateTime(lastAt.year, lastAt.month, lastAt.day)).inDays);

      if (score != null) {
        targetedScores.add(score);
        if (lowestScore == null || score < lowestScore) {
          lowestScore = score;
          lowestArea = area;
        }
      }

      spokes.add(
        AreaSpokeMetric(
          area: area,
          target: hasTarget ? target : null,
          actualValue: actualValue,
          trackedMinutes: bucket.trackedMinutes,
          estimatedMinutes: bucket.estimatedMinutes,
          hasEstimatedHours: isHours && bucket.estimatedMinutes > 0,
          score: score,
          fourWeekAvgScore: avgScore,
          fourWeekAvgActual: avgActual,
          contributorCount: bucket.contributors.length,
          contributors: List.unmodifiable(
            List<AreaContributor>.from(bucket.contributors)
              ..sort((a, b) => b.ts.compareTo(a.ts)),
          ),
          lastEntryAt: lastAt,
          daysSinceLastEntry: daysInactive,
        ),
      );
    }

    final balance = computeBalanceIndex(targetedScores, lambda: lambda);

    return AreaBalanceReport(
      weekKey: weekKey,
      weekStartDay: weekStartDay,
      weekStart: weekStart,
      weekEnd: weekEnd,
      lambdaWeight: lambda,
      balanceIndex: balance.balanceIndex,
      meanScore: balance.meanScore,
      minScore: balance.minScore,
      lowestArea: lowestArea,
      penalty: balance.penalty,
      unassignedCount: unassignedCount,
      spokes: spokes,
    );
  }

  static Map<String, _AreaWindowBucket> _aggregateWindow({
    required DateTime windowStart,
    required DateTime windowEnd,
    required Set<String> activeAreaIds,
    required List<TaskItem> tasks,
    required Map<String, String?> habitAreaById,
    required List<HabitItem> habits,
    required List<HabitLog> habitLogs,
    required List<GoalItem> goals,
    required List<FocusSession> focusSessions,
    required List<MoneyTransaction> transactions,
    required List<RichNote> notes,
    required List<JournalEntry> entries,
    List<TimeEntry> timeEntries = const [],
  }) {
    final buckets = <String, _AreaWindowBucket>{};
    final taskIdsWithFocus = <String>{};
    final seenFocusSessionIds = <String>{};
    final seenTaskIds = <String>{};
    final seenHabitLogKeys = <String>{};
    final seenTxIds = <String>{};
    final seenNoteIds = <String>{};

    _AreaWindowBucket bucketFor(String areaId) =>
        buckets.putIfAbsent(areaId, _AreaWindowBucket.empty);

    // 1. Focus sessions (real tracked minutes — take priority over task estimates).
    for (final session in focusSessions) {
      seenFocusSessionIds.add(session.id);
      if (session.taskId != null) {
        taskIdsWithFocus.add(session.taskId!);
      }
      final areaId = session.areaId;
      if (areaId == null || !activeAreaIds.contains(areaId)) continue;
      final ts = session.endedAt ?? session.startedAt;
      if (!WeekCalendar.isInWindow(ts, windowStart, windowEnd)) continue;

      final mins = session.actualMinutes > 0 ? session.actualMinutes : session.targetMinutes;
      final bucket = bucketFor(areaId);
      bucket.trackedMinutes += mins;
      bucket.contributors.add(
        AreaContributor(
          entityType: 'focus',
          entityId: session.id,
          title: session.taskTitle,
          ts: ts,
          minutes: mins,
          isEstimated: false,
        ),
      );
    }

    // 1b. Part 17 real time_entries (timer & manual; skip focus duplicates already counted).
    for (final te in timeEntries) {
      if (te.source == TimeEntrySource.focus &&
          seenFocusSessionIds.contains(te.id.replaceFirst('te_focus_', ''))) {
        continue;
      }
      if (te.taskId != null) {
        taskIdsWithFocus.add(te.taskId!);
      }
      final areaId = te.areaId;
      if (areaId == null || !activeAreaIds.contains(areaId)) continue;
      if (!WeekCalendar.isInWindow(te.startAt, windowStart, windowEnd)) continue;
      final mins = te.durationMinutes;
      if (mins <= 0) continue;

      final bucket = bucketFor(areaId);
      bucket.trackedMinutes += mins;
      bucket.contributors.add(
        AreaContributor(
          entityType: 'time_entry',
          entityId: te.id,
          title: te.title,
          ts: te.startAt,
          minutes: mins,
          isEstimated: false,
        ),
      );
    }

    // 2. Entry-logged focus sessions that carry area_id without a FocusSession object.
    for (final entry in entries) {
      if (entry.type != EntryType.focusSession) continue;
      final sessionId = entry.payload['sessionId'] as String? ?? entry.id;
      if (seenFocusSessionIds.contains(sessionId)) continue;
      final areaId = entry.payload['area_id'] as String?;
      if (areaId == null || !activeAreaIds.contains(areaId)) continue;
      if (!WeekCalendar.isInWindow(entry.ts, windowStart, windowEnd)) continue;

      final taskId = entry.payload['taskId'] as String?;
      if (taskId != null) taskIdsWithFocus.add(taskId);
      final mins = (entry.payload['actualMinutes'] ?? entry.payload['minutes'] ?? 0) as num;
      final bucket = bucketFor(areaId);
      bucket.trackedMinutes += mins.round();
      bucket.contributors.add(
        AreaContributor(
          entityType: 'focus',
          entityId: sessionId,
          title: (entry.payload['taskTitle'] as String?) ?? entry.displayText(),
          ts: entry.ts,
          minutes: mins.round(),
          isEstimated: false,
        ),
      );
    }

    // 3. Completed tasks (fallback to estimated_minutes ONLY when no focus session is linked).
    for (final task in tasks) {
      if (!task.isCompleted) continue;
      seenTaskIds.add(task.id);
      final areaId = task.areaId;
      if (areaId == null || !activeAreaIds.contains(areaId)) continue;
      final ts = task.completedAt ?? task.dueAt ?? task.createdAt;
      if (!WeekCalendar.isInWindow(ts, windowStart, windowEnd)) continue;

      final hasLinkedFocus = taskIdsWithFocus.contains(task.id);
      final bucket = bucketFor(areaId);
      if (!hasLinkedFocus && task.estimatedMinutes > 0) {
        bucket.estimatedMinutes += task.estimatedMinutes;
      }
      bucket.contributors.add(
        AreaContributor(
          entityType: 'task',
          entityId: task.id,
          title: task.title,
          ts: ts,
          minutes: hasLinkedFocus ? null : task.estimatedMinutes,
          isEstimated: !hasLinkedFocus,
        ),
      );
    }

    // 4. Habit logs (non-freeze completions).
    final habitById = {for (final h in habits) h.id: h};
    for (final log in habitLogs) {
      if (log.isFreezeConsumed) continue;
      seenHabitLogKeys.add('${log.habitId}_${log.dayKey}');
      final areaId = habitAreaById[log.habitId];
      if (areaId == null || !activeAreaIds.contains(areaId)) continue;
      if (!WeekCalendar.isInWindow(log.timestamp, windowStart, windowEnd)) continue;

      final habitName = habitById[log.habitId]?.name ?? log.habitId;
      bucketFor(areaId).contributors.add(
            AreaContributor(
              entityType: 'habit',
              entityId: log.id,
              title: habitName,
              ts: log.timestamp,
            ),
          );
    }

    // 5. Goals created within the window.
    for (final goal in goals) {
      final areaId = goal.areaId;
      if (areaId == null || !activeAreaIds.contains(areaId)) continue;
      if (!WeekCalendar.isInWindow(goal.createdAt, windowStart, windowEnd)) continue;

      bucketFor(areaId).contributors.add(
            AreaContributor(
              entityType: 'goal',
              entityId: goal.id,
              title: goal.title,
              ts: goal.createdAt,
            ),
          );
    }

    // 6. Financial transactions.
    for (final tx in transactions) {
      seenTxIds.add(tx.id);
      final areaId = tx.areaId;
      if (areaId == null || !activeAreaIds.contains(areaId)) continue;
      if (!WeekCalendar.isInWindow(tx.date, windowStart, windowEnd)) continue;

      final label = tx.notes.trim().isNotEmpty ? tx.notes : tx.category.label();
      bucketFor(areaId).contributors.add(
            AreaContributor(
              entityType: 'expense',
              entityId: tx.id,
              title: label,
              ts: tx.date,
            ),
          );
    }

    // 7. Notes.
    for (final note in notes) {
      seenNoteIds.add(note.id);
      final areaId = note.areaId;
      if (areaId == null || !activeAreaIds.contains(areaId)) continue;
      if (!WeekCalendar.isInWindow(note.updatedAt, windowStart, windowEnd)) continue;

      bucketFor(areaId).contributors.add(
            AreaContributor(
              entityType: 'note',
              entityId: note.id,
              title: note.title.trim().isNotEmpty ? note.title : note.body,
              ts: note.updatedAt,
            ),
          );
    }

    // 8. Standalone entries carrying payload['area_id'] not already represented above.
    for (final entry in entries) {
      if (entry.type == EntryType.focusSession) continue;
      if (entry.type == EntryType.quarterlyBalanceSnapshot) continue;
      final areaId = entry.payload['area_id'] as String?;
      if (areaId == null || !activeAreaIds.contains(areaId)) continue;
      if (!WeekCalendar.isInWindow(entry.ts, windowStart, windowEnd)) continue;

      final taskId = entry.payload['taskId'] as String?;
      final txId = entry.payload['transactionId'] as String?;
      final noteId = entry.payload['noteId'] as String?;
      final habitId = entry.payload['habitId'] as String?;
      if (taskId != null && seenTaskIds.contains(taskId)) continue;
      if (txId != null && seenTxIds.contains(txId)) continue;
      if (noteId != null && seenNoteIds.contains(noteId)) continue;
      if (habitId != null && seenHabitLogKeys.contains('${habitId}_${entry.dayKey}')) continue;

      bucketFor(areaId).contributors.add(
            AreaContributor(
              entityType: 'entry',
              entityId: entry.id,
              title: entry.displayText(),
              ts: entry.ts,
            ),
          );
    }

    return buckets;
  }

  static Map<String, DateTime> _computeLastEntryByArea({
    required Set<String> activeAreaIds,
    required List<TaskItem> tasks,
    required Map<String, String?> habitAreaById,
    required List<HabitLog> habitLogs,
    required List<GoalItem> goals,
    required List<FocusSession> focusSessions,
    required List<MoneyTransaction> transactions,
    required List<RichNote> notes,
    required List<JournalEntry> entries,
    List<TimeEntry> timeEntries = const [],
  }) {
    final latest = <String, DateTime>{};

    void record(String? areaId, DateTime ts) {
      if (areaId == null || !activeAreaIds.contains(areaId)) return;
      final existing = latest[areaId];
      if (existing == null || ts.isAfter(existing)) {
        latest[areaId] = ts;
      }
    }

    for (final t in tasks) {
      record(t.areaId, t.completedAt ?? t.createdAt);
    }
    for (final log in habitLogs) {
      if (!log.isFreezeConsumed) {
        record(habitAreaById[log.habitId], log.timestamp);
      }
    }
    for (final g in goals) {
      record(g.areaId, g.createdAt);
    }
    for (final f in focusSessions) {
      record(f.areaId, f.endedAt ?? f.startedAt);
    }
    for (final te in timeEntries) {
      record(te.areaId, te.endAt);
    }
    for (final tx in transactions) {
      record(tx.areaId, tx.date);
    }
    for (final n in notes) {
      record(n.areaId, n.updatedAt);
    }
    for (final e in entries) {
      if (e.type == EntryType.quarterlyBalanceSnapshot) continue;
      record(e.payload['area_id'] as String?, e.ts);
    }
    return latest;
  }
}

class _AreaWindowBucket {
  int trackedMinutes;
  int estimatedMinutes;
  final List<AreaContributor> contributors;

  _AreaWindowBucket({
    required this.trackedMinutes,
    required this.estimatedMinutes,
    required this.contributors,
  });

  factory _AreaWindowBucket.empty() => _AreaWindowBucket(
        trackedMinutes: 0,
        estimatedMinutes: 0,
        contributors: [],
      );
}
