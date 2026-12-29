import '../../domain/models/time_entry.dart';

/// Storage-agnostic port for Part 17 Time Tracking & Estimate Calibration.
abstract class TimeTrackingRepositoryPort {
  List<TimeEntry> getTimeEntries();
  List<TimeEntry> getTimeEntriesForTask(String taskId);
  void saveTimeEntry(TimeEntry entry);
  void deleteTimeEntry(String id);
  void replaceAllTimeEntries(List<TimeEntry> entries);

  List<CalibrationStat> getCalibrationStats();
  CalibrationStat? getCalibrationStat(String bucketKey);
  void replaceAllCalibrationStats(List<CalibrationStat> stats);

  ActiveTimerState? get activeTimer;
  set activeTimer(ActiveTimerState? value);

  int get idleThresholdMinutes;
  set idleThresholdMinutes(int value);

  bool get useCalibratedDurationsInPlanner;
  set useCalibratedDurationsInPlanner(bool value);

  Map<String, int> getAreaWeeklyBudgetsMinutes();
  void setAreaWeeklyBudgetMinutes(String areaId, int? minutes);
  void replaceAllAreaWeeklyBudgets(Map<String, int> budgets);
}

class InMemoryTimeTrackingRepository implements TimeTrackingRepositoryPort {
  final Map<String, TimeEntry> _entries = {};
  final Map<String, CalibrationStat> _stats = {};
  final Map<String, int> _budgetsMinutes = {};

  ActiveTimerState? _activeTimer;
  int _idleThresholdMinutes;
  bool _useCalibratedDurationsInPlanner;

  InMemoryTimeTrackingRepository({
    this._idleThresholdMinutes = 45,
    this._useCalibratedDurationsInPlanner = false,
  });

  @override
  List<TimeEntry> getTimeEntries() {
    final list = _entries.values.toList();
    list.sort((a, b) => b.startAt.compareTo(a.startAt));
    return list;
  }

  @override
  List<TimeEntry> getTimeEntriesForTask(String taskId) =>
      _entries.values.where((e) => e.taskId == taskId).toList()
        ..sort((a, b) => a.startAt.compareTo(b.startAt));

  @override
  void saveTimeEntry(TimeEntry entry) {
    _entries[entry.id] = entry;
  }

  @override
  void deleteTimeEntry(String id) {
    _entries.remove(id);
  }

  @override
  void replaceAllTimeEntries(List<TimeEntry> entries) {
    _entries
      ..clear()
      ..addEntries(entries.map((e) => MapEntry(e.id, e)));
  }

  @override
  List<CalibrationStat> getCalibrationStats() => _stats.values.toList()
    ..sort((a, b) => b.sampleCount.compareTo(a.sampleCount));

  @override
  CalibrationStat? getCalibrationStat(String bucketKey) => _stats[bucketKey];

  @override
  void replaceAllCalibrationStats(List<CalibrationStat> stats) {
    _stats
      ..clear()
      ..addEntries(stats.map((s) => MapEntry(s.bucketKey, s)));
  }

  @override
  ActiveTimerState? get activeTimer => _activeTimer;

  @override
  set activeTimer(ActiveTimerState? value) {
    _activeTimer = value;
  }

  @override
  int get idleThresholdMinutes => _idleThresholdMinutes;

  @override
  set idleThresholdMinutes(int value) {
    _idleThresholdMinutes = value.clamp(5, 240);
  }

  @override
  bool get useCalibratedDurationsInPlanner => _useCalibratedDurationsInPlanner;

  @override
  set useCalibratedDurationsInPlanner(bool value) {
    _useCalibratedDurationsInPlanner = value;
  }

  @override
  Map<String, int> getAreaWeeklyBudgetsMinutes() => Map.unmodifiable(_budgetsMinutes);

  @override
  void setAreaWeeklyBudgetMinutes(String areaId, int? minutes) {
    if (minutes == null || minutes <= 0) {
      _budgetsMinutes.remove(areaId);
    } else {
      _budgetsMinutes[areaId] = minutes;
    }
  }

  @override
  void replaceAllAreaWeeklyBudgets(Map<String, int> budgets) {
    _budgetsMinutes
      ..clear()
      ..addAll(budgets);
  }
}
