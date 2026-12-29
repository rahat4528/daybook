import '../../data/repositories/area_repository_port.dart';
import '../../data/repositories/time_tracking_repository_port.dart';
import '../models/daily_plan_block.dart';
import '../models/focus_session.dart';
import '../models/task_item.dart';
import '../models/time_entry.dart';
import 'estimate_calibrator.dart';
import 'task_service.dart';
import 'week_calendar.dart';

/// Orchestrates Part 17 timers, manual logs, focus auto-entries, idle detection,
/// weekly time budgets, estimate calibration, and Day/Week Time Audit reports.
class TimeTrackingService {
  final TimeTrackingRepositoryPort repository;
  final TaskService taskService;
  final AreaRepositoryPort areaRepository;
  final void Function()? onChanged;

  TimeTrackingService({
    required this.repository,
    required this.taskService,
    required this.areaRepository,
    this.onChanged,
  });

  List<TimeEntry> get entries => repository.getTimeEntries();
  ActiveTimerState? get activeTimer => repository.activeTimer;
  int get idleThresholdMinutes => repository.idleThresholdMinutes;
  bool get useCalibratedDurationsInPlanner =>
      repository.useCalibratedDurationsInPlanner;
  List<CalibrationStat> get calibrationStats => repository.getCalibrationStats();
  Map<String, int> get areaWeeklyBudgets => repository.getAreaWeeklyBudgetsMinutes();

  void setIdleThresholdMinutes(int minutes) {
    repository.idleThresholdMinutes = minutes;
    onChanged?.call();
  }

  void setUseCalibratedDurationsInPlanner(bool enabled) {
    repository.useCalibratedDurationsInPlanner = enabled;
    onChanged?.call();
  }

  void setAreaWeeklyBudget(String areaId, int? minutes) {
    repository.setAreaWeeklyBudgetMinutes(areaId, minutes);
    onChanged?.call();
  }

  /// Starts a timer on [task]. If another timer is already running, stops and
  /// saves it first so no tracked minutes are silently dropped.
  void startTimer(TaskItem task, {DateTime? now}) {
    final ts = now ?? DateTime.now();
    if (repository.activeTimer != null) {
      if (repository.activeTimer!.taskId == task.id) return;
      stopTimer(now: ts);
    }
    repository.activeTimer = ActiveTimerState(
      taskId: task.id,
      areaId: task.areaId,
      category: task.category,
      title: task.title,
      startedAt: ts,
      lastConfirmedAt: ts,
    );
    onChanged?.call();
  }

  /// Stops the running timer and persists a real [TimeEntry].
  TimeEntry? stopTimer({DateTime? now, bool idleFlagged = false}) {
    final timer = repository.activeTimer;
    if (timer == null) return null;
    final endTs = now ?? DateTime.now();
    final safeEnd = endTs.isAfter(timer.startedAt)
        ? endTs
        : timer.startedAt.add(const Duration(minutes: 1));

    final entry = TimeEntry(
      id: 'te_timer_${timer.startedAt.microsecondsSinceEpoch}',
      taskId: timer.taskId,
      areaId: timer.areaId,
      category: timer.category,
      title: timer.title,
      startAt: timer.startedAt,
      endAt: safeEnd,
      source: TimeEntrySource.timer,
      idleFlagged: idleFlagged,
    );
    repository.activeTimer = null;
    repository.saveTimeEntry(entry);
    refreshCalibration(now: endTs);
    onChanged?.call();
    return entry;
  }

  /// Discards the running timer without creating a time entry.
  void discardTimer() {
    if (repository.activeTimer == null) return;
    repository.activeTimer = null;
    onChanged?.call();
  }

  /// Checks whether the running timer has exceeded `idleThresholdMinutes`
  /// since `lastConfirmedAt`. Marks `idlePromptShown` so UI prompts once per idle span.
  bool checkIdle({DateTime? now}) {
    final timer = repository.activeTimer;
    if (timer == null) return false;
    final ts = now ?? DateTime.now();
    final idleMins = ts.difference(timer.lastConfirmedAt).inMinutes;
    if (idleMins >= repository.idleThresholdMinutes) {
      if (!timer.idlePromptShown) {
        repository.activeTimer = timer.copyWith(idlePromptShown: true);
        onChanged?.call();
      }
      return true;
    }
    return false;
  }

  /// Confirms the user is still working and resets the idle timer window.
  void confirmStillWorking({DateTime? now}) {
    final timer = repository.activeTimer;
    if (timer == null) return;
    repository.activeTimer = timer.copyWith(
      lastConfirmedAt: now ?? DateTime.now(),
      idlePromptShown: false,
    );
    onChanged?.call();
  }

  /// Stops an idle timer at `lastConfirmedAt + idleThresholdMinutes` to avoid
  /// inflating task actual time with overnight forgot-to-stop timers.
  TimeEntry? stopTimerAtIdleCutoff() {
    final timer = repository.activeTimer;
    if (timer == null) return null;
    final cutoff = timer.lastConfirmedAt.add(
      Duration(minutes: repository.idleThresholdMinutes),
    );
    return stopTimer(now: cutoff, idleFlagged: true);
  }

  /// Auto-creates a [TimeEntry] from a completed [FocusSession] (idempotent by session id).
  TimeEntry recordFromFocusSession(FocusSession session, {String category = 'Focus'}) {
    final start = session.startedAt;
    final mins = session.actualMinutes > 0 ? session.actualMinutes : 1;
    final end = session.endedAt ?? start.add(Duration(minutes: mins));
    final entry = TimeEntry(
      id: 'te_focus_${session.id}',
      taskId: session.taskId,
      areaId: session.areaId,
      category: category,
      title: session.taskTitle,
      startAt: start,
      endAt: end.isAfter(start) ? end : start.add(Duration(minutes: mins)),
      source: TimeEntrySource.focus,
    );
    repository.saveTimeEntry(entry);
    refreshCalibration(now: end);
    onChanged?.call();
    return entry;
  }

  /// Manually records a tracked time interval.
  TimeEntry addManualEntry({
    String? taskId,
    String? areaId,
    String category = 'General',
    required String title,
    required DateTime startAt,
    required DateTime endAt,
    String notes = '',
  }) {
    if (!endAt.isAfter(startAt)) {
      throw ArgumentError('End time must be after start time.');
    }
    final entry = TimeEntry(
      id: 'te_manual_${DateTime.now().microsecondsSinceEpoch}',
      taskId: taskId,
      areaId: areaId,
      category: category,
      title: title.trim(),
      startAt: startAt,
      endAt: endAt,
      source: TimeEntrySource.manual,
      notes: notes.trim(),
    );
    repository.saveTimeEntry(entry);
    refreshCalibration(now: endAt);
    onChanged?.call();
    return entry;
  }

  void deleteEntry(String id) {
    repository.deleteTimeEntry(id);
    refreshCalibration();
    onChanged?.call();
  }

  /// Recomputes persisted calibration statistics from completed tasks + real time entries.
  List<CalibrationStat> refreshCalibration({bool isBangla = false, DateTime? now}) {
    final stats = EstimateCalibrator.computeStats(
      tasks: taskService.tasks,
      timeEntries: repository.getTimeEntries(),
      areas: areaRepository.getAreas(includeArchived: true),
      isBangla: isBangla,
      now: now,
    );
    repository.replaceAllCalibrationStats(stats);
    return stats;
  }

  CalibrationSuggestion? suggestionForTask(TaskItem task, {bool isBangla = false}) =>
      EstimateCalibrator.suggestForTask(
        task: task,
        stats: repository.getCalibrationStats(),
        areas: areaRepository.getAreas(includeArchived: true),
        isBangla: isBangla,
      );

  /// Returns calibrated task durations only when the planner toggle is enabled.
  Map<String, int>? activeCalibratedDurationsForPlanner() {
    if (!repository.useCalibratedDurationsInPlanner) return null;
    final map = EstimateCalibrator.calibratedDurationsForTasks(
      tasks: taskService.tasks,
      stats: repository.getCalibrationStats(),
      areas: areaRepository.getAreas(includeArchived: true),
    );
    return map.isEmpty ? null : map;
  }

  /// Out-of-sample MAPE evaluation (returns `isMeasured: false` if insufficient data).
  MapeEvaluationReport evaluateMape() => EstimateCalibrator.evaluateMape(
        tasks: taskService.tasks,
        timeEntries: repository.getTimeEntries(),
        areas: areaRepository.getAreas(includeArchived: true),
      );

  /// Applies a user-approved calibrated duration to a task explicitly (never silent).
  bool applySuggestion(CalibrationSuggestion suggestion) {
    final idx = taskService.tasks.indexWhere((t) => t.id == suggestion.taskId);
    if (idx == -1) return false;
    final task = taskService.tasks[idx];
    taskService.updateTask(task.copyWith(estimatedMinutes: suggestion.suggestedMinutes));
    onChanged?.call();
    return true;
  }

  /// Builds a Day or Week "Where did my time go" & Time Audit report grouped by area,
  /// overlaying planned [DailyPlanBlock]s against actual [TimeEntry] logs.
  TimeAuditReport buildTimeAuditReport({
    required DateTime referenceDate,
    required bool isWeekly,
    required List<DailyPlanBlock> planBlocks,
  }) {
    final weekStartDay = areaRepository.weekStartDay;
    final windowStart = isWeekly
        ? WeekCalendar.weekStartFor(referenceDate, weekStartDay)
        : DateTime(referenceDate.year, referenceDate.month, referenceDate.day);
    final windowEnd = isWeekly
        ? WeekCalendar.weekEndFor(referenceDate, weekStartDay)
        : DateTime(referenceDate.year, referenceDate.month, referenceDate.day, 23, 59, 59, 999);

    final areas = areaRepository.getAreas();
    final areaById = {for (final a in areas) a.id: a};
    final taskById = {for (final t in taskService.tasks) t.id: t};
    final budgets = repository.getAreaWeeklyBudgetsMinutes();

    final plannedByArea = <String?, int>{};
    int totalPlanned = 0;
    for (final block in planBlocks) {
      final mins = block.durationMinutes;
      totalPlanned += mins;
      final areaId = block.taskId != null ? taskById[block.taskId!]?.areaId : null;
      plannedByArea[areaId] = (plannedByArea[areaId] ?? 0) + mins;
    }

    final actualByArea = <String?, List<TimeEntry>>{};
    int totalActual = 0;
    int untaggedActual = 0;
    final taskIdsWithActual = <String>{};

    for (final entry in repository.getTimeEntries()) {
      if (!WeekCalendar.isInWindow(entry.startAt, windowStart, windowEnd)) continue;
      final mins = entry.durationMinutes;
      totalActual += mins;
      if (entry.taskId != null) taskIdsWithActual.add(entry.taskId!);
      final key = (entry.areaId != null && areaById.containsKey(entry.areaId))
          ? entry.areaId
          : null;
      if (key == null) untaggedActual += mins;
      actualByArea.putIfAbsent(key, () => []).add(entry);
    }

    int estimateOnlyTasks = 0;
    for (final task in taskService.tasks) {
      if (!task.isCompleted) continue;
      final ts = task.completedAt ?? task.dueAt ?? task.createdAt;
      if (!WeekCalendar.isInWindow(ts, windowStart, windowEnd)) continue;
      if (!taskIdsWithActual.contains(task.id)) estimateOnlyTasks++;
    }

    final keys = <String?>{
      ...areas.map((a) => a.id),
      ...plannedByArea.keys,
      ...actualByArea.keys,
    };

    final rows = <AreaTimeAuditRow>[];
    for (final areaId in keys) {
      final area = areaId != null ? areaById[areaId] : null;
      final entriesForArea = actualByArea[areaId] ?? const <TimeEntry>[];
      final actualMins = entriesForArea.fold<int>(0, (sum, e) => sum + e.durationMinutes);
      final plannedMins = plannedByArea[areaId] ?? 0;
      final budgetMins = (isWeekly && areaId != null) ? budgets[areaId] : null;
      if (actualMins == 0 && plannedMins == 0 && budgetMins == null) continue;

      rows.add(AreaTimeAuditRow(
        areaId: areaId,
        labelEn: area?.nameEn ?? 'Unassigned',
        labelBn: area?.nameBn ?? 'অনির্ধারিত',
        plannedMinutes: plannedMins,
        actualMinutes: actualMins,
        weeklyBudgetMinutes: budgetMins,
        entries: entriesForArea,
      ));
    }

    rows.sort((a, b) {
      final actualCmp = b.actualMinutes.compareTo(a.actualMinutes);
      if (actualCmp != 0) return actualCmp;
      return b.plannedMinutes.compareTo(a.plannedMinutes);
    });

    return TimeAuditReport(
      windowStart: windowStart,
      windowEnd: windowEnd,
      isWeekly: isWeekly,
      totalPlannedMinutes: totalPlanned,
      totalActualMinutes: totalActual,
      untaggedActualMinutes: untaggedActual,
      areaRows: rows,
      tasksCompletedWithEstimateOnly: estimateOnlyTasks,
    );
  }
}
