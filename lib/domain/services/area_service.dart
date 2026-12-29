import 'package:flutter/foundation.dart';

import '../../data/repositories/area_repository_port.dart';
import '../../data/repositories/entries_repository.dart';
import '../../data/repositories/tasks_and_goals_repository.dart';
import '../models/day_page.dart';
import '../models/journal_entry.dart';
import '../models/life_area.dart';
import 'balance_calculator.dart';
import 'focus_service.dart';
import 'habit_service.dart';
import 'money_service.dart';
import 'task_service.dart';
import 'week_calendar.dart';
import '../models/rich_note.dart';
import '../models/time_entry.dart';

/// Manages editable Life Areas, weekly targets, Balance Index reports,
/// opt-in neglect nudges (max 2/week), quarterly Book snapshots, and
/// non-destructive untagged-item backfill with undo.
///
/// Depends strictly on [AreaRepositoryPort] (never on `LocalStorageService` directly).
class AreaService extends ChangeNotifier {
  static const int maxNeglectNudgesPerWeek = 2;
  static int _idCounter = 0;

  final AreaRepositoryPort repository;
  final TaskService taskService;
  final HabitService habitService;
  final TasksAndGoalsRepository tasksAndGoalsRepository;
  final FocusService focusService;
  final MoneyService moneyService;
  final EntriesRepository entriesRepository;
  final List<RichNote> Function() notesReader;
  final void Function(String noteId, String? areaId) noteAreaUpdater;
  final List<TimeEntry> Function()? timeEntriesReader;
  final VoidCallback? onChanged;

  AreaService({
    required this.repository,
    required this.taskService,
    required this.habitService,
    required this.tasksAndGoalsRepository,
    required this.focusService,
    required this.moneyService,
    required this.entriesRepository,
    required this.notesReader,
    required this.noteAreaUpdater,
    this.timeEntriesReader,
    this.onChanged,
  });

  List<LifeArea> get areas => repository.getAreas(includeArchived: false);
  List<LifeArea> get allAreas => repository.getAreas(includeArchived: true);
  Map<String, AreaTarget> get activeTargets => repository.getActiveTargets();
  List<AreaSnapshot> get snapshots => repository.getSnapshots();
  int get weekStartDay => repository.weekStartDay;
  bool get neglectNudgesEnabled => repository.neglectNudgesEnabled;
  bool get backfillReviewed => repository.backfillReviewed;

  void _emit() {
    onChanged?.call();
    notifyListeners();
  }

  /// Seeds default areas ONLY when no areas exist yet.
  void ensureDefaultsSeeded({DateTime? now}) {
    if (repository.getAreas(includeArchived: true).isEmpty) {
      repository.replaceAllAreas(LifeArea.defaults(now: now));
      _emit();
    }
  }

  // --- SETTINGS ---

  void setWeekStartDay(int day) {
    repository.weekStartDay = day;
    _emit();
  }

  Future<void> applyLocaleDefaultWeekStart(String localeTag) async {
    final day = await WeekCalendar.resolveDefaultWeekStartDay(localeTag);
    repository.weekStartDay = day;
    _emit();
  }

  void setNeglectNudgesEnabled(bool enabled) {
    repository.neglectNudgesEnabled = enabled;
    _emit();
  }

  void markBackfillReviewed() {
    repository.backfillReviewed = true;
    _emit();
  }

  // --- AREA CRUD ---

  LifeArea? getAreaById(String? id) {
    if (id == null) return null;
    return repository.getAreaById(id);
  }

  LifeArea addArea({
    required String nameEn,
    required String nameBn,
    String iconKey = 'category_outlined',
    AreaLineStyle lineStyle = AreaLineStyle.solid,
    DateTime? now,
  }) {
    final ts = now ?? DateTime.now();
    final trimmedEn = nameEn.trim();
    if (trimmedEn.isEmpty) {
      throw ArgumentError('Area name cannot be empty.');
    }
    final existing = repository.getAreas(includeArchived: true);
    final nextOrder = existing.isEmpty
        ? 0
        : existing.map((a) => a.sortOrder).reduce((a, b) => a > b ? a : b) + 1;
    final area = LifeArea(
      id: 'area_${ts.microsecondsSinceEpoch}_${++_idCounter}',
      nameEn: trimmedEn,
      nameBn: nameBn.trim().isEmpty ? trimmedEn : nameBn.trim(),
      iconKey: iconKey,
      lineStyle: lineStyle,
      sortOrder: nextOrder,
      isDefault: false,
      createdAt: ts,
      updatedAt: ts,
    );
    repository.saveArea(area);
    _emit();
    return area;
  }

  void updateArea(LifeArea updated) {
    repository.saveArea(updated.copyWith(updatedAt: DateTime.now()));
    _emit();
  }

  void archiveArea(String areaId, {bool archived = true}) {
    final existing = repository.getAreaById(areaId);
    if (existing == null) return;
    repository.saveArea(existing.copyWith(isArchived: archived, updatedAt: DateTime.now()));
    _emit();
  }

  /// Deletes an area (default or custom) and unlinks all tagged items (`area_id = null`)
  /// so user history is never destroyed.
  void deleteArea(String areaId) {
    repository.deleteArea(areaId);

    for (final t in taskService.tasks.where((t) => t.areaId == areaId)) {
      taskService.updateTaskArea(t.id, null);
    }
    for (final h in habitService.habits.where((h) => h.areaId == areaId)) {
      habitService.updateHabitArea(h.id, null);
    }
    for (final g in tasksAndGoalsRepository.getGoals().where((g) => g.areaId == areaId)) {
      tasksAndGoalsRepository.updateGoalArea(g.id, null);
    }
    for (final s in focusService.sessions.where((s) => s.areaId == areaId)) {
      focusService.updateSessionArea(s.id, null);
    }
    for (final tx in moneyService.transactions.where((tx) => tx.areaId == areaId)) {
      moneyService.updateTransactionArea(tx.id, null);
    }
    for (final n in notesReader().where((n) => n.areaId == areaId)) {
      noteAreaUpdater(n.id, null);
    }
    _emit();
  }

  // --- TARGETS ---

  AreaTarget setTarget({
    required String areaId,
    required AreaTargetType targetType,
    required double targetValue,
    DateTime? referenceDate,
  }) {
    if (targetValue <= 0) {
      throw ArgumentError.value(targetValue, 'targetValue', 'Must be > 0.');
    }
    final now = referenceDate ?? DateTime.now();
    final target = AreaTarget(
      id: 'at_${now.microsecondsSinceEpoch}_${++_idCounter}',
      areaId: areaId,
      targetType: targetType,
      targetValue: targetValue,
      effectiveFromWeek: WeekCalendar.weekKeyFor(now, repository.weekStartDay),
      isActive: true,
      createdAt: now,
    );
    repository.setTarget(target);
    _emit();
    return target;
  }

  void clearTarget(String areaId) {
    repository.deactivateTarget(areaId);
    _emit();
  }

  // --- BALANCE REPORT ---

  AreaBalanceReport computeWeeklyReport({
    DateTime? referenceDate,
    double lambda = BalanceCalculator.defaultLambda,
  }) {
    return BalanceCalculator.computeWeeklyReport(
      referenceDate: referenceDate ?? DateTime.now(),
      weekStartDay: repository.weekStartDay,
      areas: repository.getAreas(includeArchived: true),
      activeTargets: repository.getActiveTargets(),
      tasks: taskService.tasks,
      habits: habitService.habits,
      habitLogs: habitService.allLogs,
      goals: tasksAndGoalsRepository.getGoals(),
      focusSessions: focusService.sessions,
      transactions: moneyService.transactions,
      notes: notesReader(),
      entries: entriesRepository.entries,
      timeEntries: timeEntriesReader?.call() ?? const [],
      lambda: lambda,
    );
  }

  // --- NEGLECT NUDGES (OPT-IN, MAX 2 / WEEK) ---

  /// Evaluates neglect nudges for the current week derived from `weekStartDay`.
  /// Strictly opt-in and capped at 2 nudges per week across ALL areas.
  List<({LifeArea area, int daysInactive, String message})> evaluateNeglectNudges({
    DateTime? now,
    int inactivityThresholdDays = 7,
    bool isBangla = false,
  }) {
    if (!repository.neglectNudgesEnabled) return const [];

    final refNow = now ?? DateTime.now();
    final weekKey = WeekCalendar.weekKeyFor(refNow, repository.weekStartDay);
    final sentThisWeek = repository.getNudgeLogsForWeek(weekKey);
    final remainingQuota = maxNeglectNudgesPerWeek - sentThisWeek.length;
    if (remainingQuota <= 0) return const [];

    final alreadyNudgedIds = sentThisWeek.map((r) => r.areaId).toSet();
    final report = computeWeeklyReport(referenceDate: refNow);

    final candidates = report.spokes
        .where((s) =>
            !alreadyNudgedIds.contains(s.area.id) &&
            s.daysSinceLastEntry != null &&
            s.daysSinceLastEntry! >= inactivityThresholdDays)
        .toList()
      ..sort((a, b) => (b.daysSinceLastEntry ?? 0).compareTo(a.daysSinceLastEntry ?? 0));

    final results = <({LifeArea area, int daysInactive, String message})>[];
    for (final spoke in candidates.take(remainingQuota)) {
      final days = spoke.daysSinceLastEntry!;
      final msg = isBangla
          ? '${spoke.area.nameBn}-এ গত $days দিন কোনো এন্ট্রি নেই।'
          : '${spoke.area.nameEn} has had no entries for $days days.';
      repository.addNudgeLog(
        AreaNudgeRecord(
          id: 'nudge_${refNow.microsecondsSinceEpoch}_${++_idCounter}',
          areaId: spoke.area.id,
          weekKey: weekKey,
          daysInactive: days,
          sentAt: refNow,
        ),
      );
      results.add((area: spoke.area, daysInactive: days, message: msg));
    }
    if (results.isNotEmpty) {
      _emit();
    }
    return results;
  }

  // --- QUARTERLY SNAPSHOT (BOOK PAGE + COMPARISON) ---

  AreaSnapshot saveQuarterlySnapshot({
    DateTime? referenceDate,
    bool isBangla = false,
  }) {
    final now = referenceDate ?? DateTime.now();
    final quarterKey = WeekCalendar.quarterKeyFor(now);
    final report = computeWeeklyReport(referenceDate: now);
    final entryId = 'entry_qsnap_$quarterKey';
    final dayKey = DayPageModel.formatDayKey(now);

    final snapshot = AreaSnapshot(
      id: 'snap_$quarterKey',
      quarterKey: quarterKey,
      balanceIndex: report.balanceIndex ?? 0.0,
      lambdaWeight: report.lambdaWeight,
      weekStartDay: report.weekStartDay,
      spokeMetrics: report.spokes.map((s) => s.toSummaryJson()).toList(),
      entryId: entryId,
      createdAt: now,
    );

    repository.saveSnapshot(snapshot);
    entriesRepository.insertEntry(
      JournalEntry(
        id: entryId,
        type: EntryType.quarterlyBalanceSnapshot,
        ts: now,
        dayKey: dayKey,
        source: 'life_areas',
        payload: {
          'quarter_key': quarterKey,
          'balance_index': snapshot.balanceIndex,
          'balance_index_percent': snapshot.balanceIndexPercent,
          'lambda_weight': snapshot.lambdaWeight,
          'week_start_day': snapshot.weekStartDay,
          'title': isBangla
              ? '$quarterKey ব্যালেন্স স্ন্যাপশট (${snapshot.balanceIndexPercent}/১০০)'
              : '$quarterKey Balance Wheel (${snapshot.balanceIndexPercent}/100)',
          'spokes': snapshot.spokeMetrics,
        },
      ),
    );
    _emit();
    return snapshot;
  }

  ({AreaSnapshot? current, AreaSnapshot? previous, double? delta}) compareWithPreviousQuarter(
    String quarterKey,
  ) {
    final current = repository.getSnapshotForQuarter(quarterKey);
    final prevKey = WeekCalendar.previousQuarterKey(quarterKey);
    final previous = repository.getSnapshotForQuarter(prevKey);
    final delta = (current != null && previous != null)
        ? current.balanceIndex - previous.balanceIndex
        : null;
    return (current: current, previous: previous, delta: delta);
  }

  // --- CATEGORY-BASED AREA SUGGESTION (PREFILL + ONE-TIME BACKFILL) ---

  /// Returns a suggested active `area_id` for a category string (never silently mutates existing items).
  String? suggestAreaIdForCategory(String category) {
    final lower = category.trim().toLowerCase();
    if (lower.isEmpty) return null;

    String? candidate;
    if (_matchesAny(lower, ['health', 'fitness', 'workout', 'exercise', 'wellness', 'medical', 'water', 'hydration', 'sleep', 'স্বাস্থ্য'])) {
      candidate = LifeArea.healthId;
    } else if (_matchesAny(lower, ['family', 'home', 'parent', 'ammu', 'abbu', 'spouse', 'kids', 'পরিবার'])) {
      candidate = LifeArea.familyId;
    } else if (_matchesAny(lower, ['work', 'study', 'academic', 'career', 'education', 'exam', 'course', 'assignment', 'deep focus', 'focus', 'coding', 'কাজ', 'পড়াশোনা'])) {
      candidate = LifeArea.studyWorkId;
    } else if (_matchesAny(lower, ['money', 'finance', 'utilities', 'rent', 'salary', 'freelance', 'shopping', 'dhar', 'food', 'transport', 'bill', 'টাকা', 'খরচ'])) {
      candidate = LifeArea.moneyId;
    } else if (_matchesAny(lower, ['social', 'friend', 'people', 'mentor', 'network', 'colleague', 'সামাজিক'])) {
      candidate = LifeArea.socialId;
    } else if (_matchesAny(lower, ['growth', 'reading', 'read', 'personal', 'journal', 'learning', 'skill', 'habit', 'উন্নতি'])) {
      candidate = LifeArea.growthId;
    } else if (_matchesAny(lower, ['faith', 'prayer', 'spiritual', 'mosque', 'ibadat', 'quran', 'ইবাদত'])) {
      candidate = LifeArea.faithId;
    } else if (_matchesAny(lower, ['fun', 'hobby', 'entertainment', 'game', 'rest', 'travel', 'movie', 'আনন্দ'])) {
      candidate = LifeArea.funId;
    }

    if (candidate == null) return null;
    final area = repository.getAreaById(candidate);
    if (area == null || area.isArchived) return null;
    return area.id;
  }

  static bool _matchesAny(String value, List<String> keywords) {
    for (final k in keywords) {
      if (value.contains(k)) return true;
    }
    return false;
  }

  /// Lists all untagged (`area_id == null`) items across the 6 taggable entity types
  /// for the one-time review sheet.
  List<AreaBackfillSuggestion> buildBackfillSuggestions() {
    final suggestions = <AreaBackfillSuggestion>[];

    for (final t in taskService.tasks.where((t) => t.areaId == null)) {
      final s = suggestAreaIdForCategory(t.category);
      suggestions.add(AreaBackfillSuggestion(
        entityType: 'task',
        entityId: t.id,
        title: t.title,
        category: t.category,
        suggestedAreaId: s,
        selectedAreaId: s,
      ));
    }
    for (final h in habitService.habits.where((h) => h.areaId == null)) {
      final s = suggestAreaIdForCategory(h.name);
      suggestions.add(AreaBackfillSuggestion(
        entityType: 'habit',
        entityId: h.id,
        title: h.name,
        category: h.unit,
        suggestedAreaId: s,
        selectedAreaId: s,
      ));
    }
    for (final g in tasksAndGoalsRepository.getGoals().where((g) => g.areaId == null)) {
      final s = suggestAreaIdForCategory(g.category);
      suggestions.add(AreaBackfillSuggestion(
        entityType: 'goal',
        entityId: g.id,
        title: g.title,
        category: g.category,
        suggestedAreaId: s,
        selectedAreaId: s,
      ));
    }
    for (final f in focusService.sessions.where((f) => f.areaId == null)) {
      final s = suggestAreaIdForCategory(f.taskTitle);
      suggestions.add(AreaBackfillSuggestion(
        entityType: 'focus',
        entityId: f.id,
        title: f.taskTitle,
        category: 'Focus',
        suggestedAreaId: s,
        selectedAreaId: s,
      ));
    }
    for (final tx in moneyService.transactions.where((tx) => tx.areaId == null)) {
      final s = suggestAreaIdForCategory(tx.category.name);
      suggestions.add(AreaBackfillSuggestion(
        entityType: 'expense',
        entityId: tx.id,
        title: tx.notes.trim().isNotEmpty ? tx.notes : tx.category.label(),
        category: tx.category.label(),
        suggestedAreaId: s,
        selectedAreaId: s,
      ));
    }
    for (final n in notesReader().where((n) => n.areaId == null)) {
      final s = suggestAreaIdForCategory(n.title.isNotEmpty ? n.title : 'Personal');
      suggestions.add(AreaBackfillSuggestion(
        entityType: 'note',
        entityId: n.id,
        title: n.title.isNotEmpty ? n.title : n.body,
        category: n.type.labelEn,
        suggestedAreaId: s,
        selectedAreaId: s,
      ));
    }

    return suggestions;
  }

  /// Bulk-applies user-reviewed backfill selections and returns an undo token.
  AreaBackfillUndoToken applyBackfillSuggestions(List<AreaBackfillSuggestion> suggestions) {
    final changes = <AreaBackfillChange>[];

    for (final item in suggestions) {
      if (item.selectedAreaId == null) continue;
      final prev = _readEntityArea(item.entityType, item.entityId);
      _writeEntityArea(item.entityType, item.entityId, item.selectedAreaId);
      changes.add(AreaBackfillChange(
        entityType: item.entityType,
        entityId: item.entityId,
        previousAreaId: prev,
        newAreaId: item.selectedAreaId,
      ));
    }
    repository.backfillReviewed = true;
    _emit();
    return AreaBackfillUndoToken(changes: changes, appliedAt: DateTime.now());
  }

  /// Undoes a previously applied backfill batch, restoring every item's prior `area_id`.
  void undoBackfill(AreaBackfillUndoToken token) {
    for (final change in token.changes) {
      _writeEntityArea(change.entityType, change.entityId, change.previousAreaId);
    }
    _emit();
  }

  String? _readEntityArea(String entityType, String entityId) {
    switch (entityType) {
      case 'task':
        return taskService.tasks.where((e) => e.id == entityId).firstOrNull?.areaId;
      case 'habit':
        return habitService.getHabit(entityId)?.areaId;
      case 'goal':
        return tasksAndGoalsRepository.getGoals().where((e) => e.id == entityId).firstOrNull?.areaId;
      case 'focus':
        return focusService.sessions.where((e) => e.id == entityId).firstOrNull?.areaId;
      case 'expense':
        return moneyService.transactions.where((e) => e.id == entityId).firstOrNull?.areaId;
      case 'note':
        return notesReader().where((e) => e.id == entityId).firstOrNull?.areaId;
      default:
        return null;
    }
  }

  void _writeEntityArea(String entityType, String entityId, String? areaId) {
    switch (entityType) {
      case 'task':
        taskService.updateTaskArea(entityId, areaId);
        break;
      case 'habit':
        habitService.updateHabitArea(entityId, areaId);
        break;
      case 'goal':
        tasksAndGoalsRepository.updateGoalArea(entityId, areaId);
        break;
      case 'focus':
        focusService.updateSessionArea(entityId, areaId);
        break;
      case 'expense':
        moneyService.updateTransactionArea(entityId, areaId);
        break;
      case 'note':
        noteAreaUpdater(entityId, areaId);
        break;
    }
  }
}
