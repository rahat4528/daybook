import '../../domain/models/automation_rule.dart';
import '../../domain/models/mode_model.dart';

/// Storage-agnostic port for Modes and Mode Schedules (Part 16).
abstract class ModeRepositoryPort {
  List<DayBookMode> getModes();
  DayBookMode? getModeById(String id);
  DayBookMode? getActiveMode();
  void saveMode(DayBookMode mode);
  void deleteMode(String id);
  void setActiveMode(String id);
  void replaceAllModes(List<DayBookMode> modes);

  List<ModeSchedule> getSchedules();
  ModeSchedule? getScheduleById(String id);
  void saveSchedule(ModeSchedule schedule);
  void deleteSchedule(String id);
  void replaceAllSchedules(List<ModeSchedule> schedules);
}

class InMemoryModeRepository implements ModeRepositoryPort {
  final Map<String, DayBookMode> _modes = {};
  final Map<String, ModeSchedule> _schedules = {};

  @override
  List<DayBookMode> getModes() => _modes.values.toList();

  @override
  DayBookMode? getModeById(String id) => _modes[id];

  @override
  DayBookMode? getActiveMode() {
    for (final m in _modes.values) {
      if (m.isActive) return m;
    }
    return null;
  }

  @override
  void saveMode(DayBookMode mode) {
    _modes[mode.id] = mode;
  }

  @override
  void deleteMode(String id) {
    _modes.remove(id);
    _schedules.removeWhere((_, s) => s.modeId == id);
  }

  @override
  void setActiveMode(String id) {
    if (!_modes.containsKey(id)) return;
    for (final entry in _modes.entries.toList()) {
      _modes[entry.key] = entry.value.copyWith(isActive: entry.key == id);
    }
  }

  @override
  void replaceAllModes(List<DayBookMode> modes) {
    _modes
      ..clear()
      ..addEntries(modes.map((m) => MapEntry(m.id, m)));
  }

  @override
  List<ModeSchedule> getSchedules() => _schedules.values.toList()
    ..sort((a, b) => b.priority.compareTo(a.priority));

  @override
  ModeSchedule? getScheduleById(String id) => _schedules[id];

  @override
  void saveSchedule(ModeSchedule schedule) {
    _schedules[schedule.id] = schedule;
  }

  @override
  void deleteSchedule(String id) {
    _schedules.remove(id);
  }

  @override
  void replaceAllSchedules(List<ModeSchedule> schedules) {
    _schedules
      ..clear()
      ..addEntries(schedules.map((s) => MapEntry(s.id, s)));
  }
}

/// Storage-agnostic port for Automation Rules and Rule Run audit logs (Part 16).
abstract class RuleRepositoryPort {
  List<AutomationRule> getRules();
  AutomationRule? getRuleById(String id);
  void saveRule(AutomationRule rule);
  void deleteRule(String id);
  void replaceAllRules(List<AutomationRule> rules);

  List<RuleRunRecord> getRuleRuns({String? ruleId, int? limit});
  List<RuleRunRecord> getExecutedRunsForRuleOnDay(String ruleId, String dayKey);
  RuleRunRecord? getLastExecutedRun(String ruleId);
  void addRuleRun(RuleRunRecord record);
  void replaceAllRuleRuns(List<RuleRunRecord> runs);

  bool get automationsPaused;
  set automationsPaused(bool value);
}

class InMemoryRuleRepository implements RuleRepositoryPort {
  final Map<String, AutomationRule> _rules = {};
  final List<RuleRunRecord> _runs = [];
  bool _paused;

  InMemoryRuleRepository({bool automationsPaused = false}) : _paused = automationsPaused;

  @override
  List<AutomationRule> getRules() => _rules.values.toList();

  @override
  AutomationRule? getRuleById(String id) => _rules[id];

  @override
  void saveRule(AutomationRule rule) {
    _rules[rule.id] = rule;
  }

  @override
  void deleteRule(String id) {
    _rules.remove(id);
  }

  @override
  void replaceAllRules(List<AutomationRule> rules) {
    _rules
      ..clear()
      ..addEntries(rules.map((r) => MapEntry(r.id, r)));
  }

  @override
  List<RuleRunRecord> getRuleRuns({String? ruleId, int? limit}) {
    var items = ruleId == null
        ? List<RuleRunRecord>.from(_runs)
        : _runs.where((r) => r.ruleId == ruleId).toList();
    items.sort((a, b) => b.ranAt.compareTo(a.ranAt));
    if (limit != null && items.length > limit) {
      items = items.take(limit).toList();
    }
    return items;
  }

  @override
  List<RuleRunRecord> getExecutedRunsForRuleOnDay(String ruleId, String dayKey) =>
      _runs
          .where((r) =>
              r.ruleId == ruleId &&
              r.dayKey == dayKey &&
              r.status == RuleRunStatus.executed)
          .toList();

  @override
  RuleRunRecord? getLastExecutedRun(String ruleId) {
    RuleRunRecord? latest;
    for (final r in _runs) {
      if (r.ruleId == ruleId && r.status == RuleRunStatus.executed) {
        if (latest == null || r.ranAt.isAfter(latest.ranAt)) {
          latest = r;
        }
      }
    }
    return latest;
  }

  @override
  void addRuleRun(RuleRunRecord record) {
    _runs.add(record);
  }

  @override
  void replaceAllRuleRuns(List<RuleRunRecord> runs) {
    _runs
      ..clear()
      ..addAll(runs);
  }

  @override
  bool get automationsPaused => _paused;

  @override
  set automationsPaused(bool value) {
    _paused = value;
  }
}

// --- Cross-Part Ports (honest "Unavailable" defaults until their Parts ship) ---

/// Part 20 geofence integration port.
abstract class PlaceEventSourcePort {
  bool get isAvailable;
  String get unavailableReason;
}

class UnavailablePlaceEventSource implements PlaceEventSourcePort {
  const UnavailablePlaceEventSource();

  @override
  bool get isAvailable => false;

  @override
  String get unavailableReason => 'Unavailable until Part 20 (Places & Geofences)';
}

/// Part 18 routine player integration port.
abstract class RoutineRunnerPort {
  bool get isAvailable;
  String get unavailableReason;
  Future<bool> startRoutine(String routineId);
}

class UnavailableRoutineRunner implements RoutineRunnerPort {
  const UnavailableRoutineRunner();

  @override
  bool get isAvailable => false;

  @override
  String get unavailableReason => 'Unavailable until Part 18 (Routine Player)';

  @override
  Future<bool> startRoutine(String routineId) async => false;
}

/// Optional OS Do Not Disturb (`ACCESS_NOTIFICATION_POLICY`) port.
abstract class DndControllerPort {
  Future<bool> hasPermission();
  Future<bool> setEnabled(bool enabled);
  Future<void> openPermissionSettings();
}

class NoOpDndController implements DndControllerPort {
  final bool granted;
  final List<bool> recordedStates;

  NoOpDndController({this.granted = false, List<bool>? recordedStates})
      : recordedStates = recordedStates ?? [];

  @override
  Future<bool> hasPermission() async => granted;

  @override
  Future<bool> setEnabled(bool enabled) async {
    if (!granted) return false;
    recordedStates.add(enabled);
    return true;
  }

  @override
  Future<void> openPermissionSettings() async {}
}

/// Scheduler port using INEXACT alarms / WorkManager (Amendment D: exact alarms stay Wake Quest only).
abstract class AutomationSchedulerPort {
  Future<void> syncSchedules({
    required List<ModeSchedule> modeSchedules,
    required List<AutomationRule> rules,
  });
}

class NoOpAutomationScheduler implements AutomationSchedulerPort {
  const NoOpAutomationScheduler();

  @override
  Future<void> syncSchedules({
    required List<ModeSchedule> modeSchedules,
    required List<AutomationRule> rules,
  }) async {}
}
