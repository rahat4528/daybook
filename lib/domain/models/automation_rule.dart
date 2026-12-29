import 'package:flutter/foundation.dart';

enum RuleTriggerType {
  schedule('schedule'),
  placeArrive('place_arrive'),
  placeLeave('place_leave'),
  chargerConnected('charger_connected'),
  chargerDisconnected('charger_disconnected'),
  headphonesConnected('headphones_connected'),
  alarmDismissed('alarm_dismissed'),
  taskCompleted('task_completed'),
  taskOverdue('task_overdue'),
  habitLogged('habit_logged'),
  modeChanged('mode_changed'),
  weatherCondition('weather_condition'),
  dayScoreThreshold('day_score_threshold'),
  calendarEventStart('calendar_event_start');

  final String value;
  const RuleTriggerType(this.value);

  static RuleTriggerType? tryParse(String? raw) {
    if (raw == null) return null;
    for (final t in RuleTriggerType.values) {
      if (t.value == raw || t.name == raw) return t;
    }
    return null;
  }

  /// Deferred per Answer 4 / Amendment E: calendar triggers wait until Part 26,
  /// place triggers require the Part 20 geofence port.
  bool get isDeferredToPart26 => this == RuleTriggerType.calendarEventStart;
  bool get requiresPart20PlacePort =>
      this == RuleTriggerType.placeArrive || this == RuleTriggerType.placeLeave;

  String label({bool isBangla = false}) {
    switch (this) {
      case RuleTriggerType.schedule:
        return isBangla ? 'নির্দিষ্ট সময়' : 'Schedule';
      case RuleTriggerType.placeArrive:
        return isBangla ? 'স্থানে পৌঁছানো (পার্ট ২০)' : 'Arrive place (Part 20)';
      case RuleTriggerType.placeLeave:
        return isBangla ? 'স্থান ত্যাগ (পার্ট ২০)' : 'Leave place (Part 20)';
      case RuleTriggerType.chargerConnected:
        return isBangla ? 'চার্জার যুক্ত' : 'Charger connected';
      case RuleTriggerType.chargerDisconnected:
        return isBangla ? 'চার্জার বিচ্ছিন্ন' : 'Charger disconnected';
      case RuleTriggerType.headphonesConnected:
        return isBangla ? 'হেডফোন যুক্ত' : 'Headphones connected';
      case RuleTriggerType.alarmDismissed:
        return isBangla ? 'অ্যালার্ম বন্ধ' : 'Alarm dismissed';
      case RuleTriggerType.taskCompleted:
        return isBangla ? 'কাজ সম্পন্ন' : 'Task completed';
      case RuleTriggerType.taskOverdue:
        return isBangla ? 'কাজের সময় পেরিয়েছে' : 'Task overdue';
      case RuleTriggerType.habitLogged:
        return isBangla ? 'অভ্যাস লগ করা হয়েছে' : 'Habit logged';
      case RuleTriggerType.modeChanged:
        return isBangla ? 'মোড পরিবর্তন' : 'Mode changed';
      case RuleTriggerType.weatherCondition:
        return isBangla ? 'আবহাওয়ার অবস্থা' : 'Weather condition';
      case RuleTriggerType.dayScoreThreshold:
        return isBangla ? 'দিন স্কোর সীমা' : 'Day Score threshold';
      case RuleTriggerType.calendarEventStart:
        return isBangla ? 'ক্যালেন্ডার ইভেন্ট (পার্ট ২৬)' : 'Calendar event (Coming in Part 26)';
    }
  }
}

enum RuleConditionType {
  timeWindow('time_window'),
  weekday('weekday'),
  mode('mode'),
  area('area'),
  batteryLevel('battery_level');

  final String value;
  const RuleConditionType(this.value);

  static RuleConditionType? tryParse(String? raw) {
    if (raw == null) return null;
    for (final c in RuleConditionType.values) {
      if (c.value == raw || c.name == raw) return c;
    }
    return null;
  }

  String label({bool isBangla = false}) {
    switch (this) {
      case RuleConditionType.timeWindow:
        return isBangla ? 'সময়সীমা' : 'Time window';
      case RuleConditionType.weekday:
        return isBangla ? 'সপ্তাহের দিন' : 'Weekday';
      case RuleConditionType.mode:
        return isBangla ? 'সক্রিয় মোড' : 'Mode';
      case RuleConditionType.area:
        return isBangla ? 'জীবনের ক্ষেত্র' : 'Life area';
      case RuleConditionType.batteryLevel:
        return isBangla ? 'ব্যাটারি স্তর' : 'Battery level';
    }
  }
}

enum RuleActionType {
  showNotification('show_notification'),
  createTask('create_task'),
  startFocus('start_focus'),
  startRoutine('start_routine'),
  switchMode('switch_mode'),
  setDnd('set_dnd'),
  logEntry('log_entry'),
  reduceDailyLoad('reduce_daily_load'),
  openScreen('open_screen');

  final String value;
  const RuleActionType(this.value);

  static RuleActionType? tryParse(String? raw) {
    if (raw == null) return null;
    for (final a in RuleActionType.values) {
      if (a.value == raw || a.name == raw) return a;
    }
    return null;
  }

  bool get requiresPart18RoutinePort => this == RuleActionType.startRoutine;

  String label({bool isBangla = false}) {
    switch (this) {
      case RuleActionType.showNotification:
        return isBangla ? 'নোটিফিকেশন দেখান' : 'Show notification';
      case RuleActionType.createTask:
        return isBangla ? 'টাস্ক তৈরি করুন' : 'Create task';
      case RuleActionType.startFocus:
        return isBangla ? 'ফোকাস শুরু করুন' : 'Start focus';
      case RuleActionType.startRoutine:
        return isBangla ? 'রুটিন শুরু (পার্ট ১৮)' : 'Start routine (Part 18)';
      case RuleActionType.switchMode:
        return isBangla ? 'মোড বদলান' : 'Switch mode';
      case RuleActionType.setDnd:
        return isBangla ? 'বিরক্ত করবেন না (DND)' : 'Set Do Not Disturb';
      case RuleActionType.logEntry:
        return isBangla ? 'এন্ট্রি লগ করুন' : 'Log entry';
      case RuleActionType.reduceDailyLoad:
        return isBangla ? 'আজকের লোড কমান' : 'Reduce daily load';
      case RuleActionType.openScreen:
        return isBangla ? 'স্ক্রিন খুলুন' : 'Open screen';
    }
  }
}

enum RuleRunStatus {
  executed('executed'),
  dryRun('dry_run'),
  skippedPaused('skipped_paused'),
  skippedDisabled('skipped_disabled'),
  skippedCondition('skipped_condition'),
  skippedCooldown('skipped_cooldown'),
  skippedDailyCap('skipped_daily_cap'),
  blockedLoop('blocked_loop'),
  blockedDepth('blocked_depth'),
  blockedPermission('blocked_permission'),
  unavailablePort('unavailable_port'),
  failed('failed');

  final String value;
  const RuleRunStatus(this.value);

  static RuleRunStatus fromString(String? raw) {
    return RuleRunStatus.values.firstWhere(
      (e) => e.value == raw || e.name == raw,
      orElse: () => RuleRunStatus.failed,
    );
  }
}

@immutable
class RuleTrigger {
  final RuleTriggerType type;
  final Map<String, dynamic> params;

  const RuleTrigger({required this.type, this.params = const {}});

  Map<String, dynamic> toJson() => {
        'type': type.value,
        'params': params,
      };

  factory RuleTrigger.fromJson(Map<String, dynamic> json) {
    final t = RuleTriggerType.tryParse(json['type'] as String?);
    if (t == null) {
      throw FormatException('Unknown rule trigger type: ${json['type']}');
    }
    return RuleTrigger(
      type: t,
      params: Map<String, dynamic>.from((json['params'] as Map?) ?? const {}),
    );
  }
}

@immutable
class RuleCondition {
  final RuleConditionType type;
  final Map<String, dynamic> params;

  const RuleCondition({required this.type, this.params = const {}});

  Map<String, dynamic> toJson() => {
        'type': type.value,
        'params': params,
      };

  factory RuleCondition.fromJson(Map<String, dynamic> json) {
    final c = RuleConditionType.tryParse(json['type'] as String?);
    if (c == null) {
      throw FormatException('Unknown rule condition type: ${json['type']}');
    }
    return RuleCondition(
      type: c,
      params: Map<String, dynamic>.from((json['params'] as Map?) ?? const {}),
    );
  }
}

@immutable
class RuleAction {
  final RuleActionType type;
  final Map<String, dynamic> params;

  const RuleAction({required this.type, this.params = const {}});

  Map<String, dynamic> toJson() => {
        'type': type.value,
        'params': params,
      };

  factory RuleAction.fromJson(Map<String, dynamic> json) {
    final a = RuleActionType.tryParse(json['type'] as String?);
    if (a == null) {
      throw FormatException('Unknown rule action type: ${json['type']}');
    }
    return RuleAction(
      type: a,
      params: Map<String, dynamic>.from((json['params'] as Map?) ?? const {}),
    );
  }
}

@immutable
class AutomationRule {
  static const int currentSchemaVersion = 1;
  static const int maxConditions = 10;
  static const int maxActions = 5;
  static const int maxRunsPerDayCeiling = 50;
  static const int maxStringLength = 200;

  static const Set<String> allowedScreens = {
    'today',
    'planner',
    'tasks',
    'book',
    'assistant',
    'areas',
    'modes',
    'rules',
    'focus',
    'habits',
    'money',
    'settings',
  };

  final int schemaVersion;
  final String id;
  final String name;
  final String? nameBn;
  final bool enabled;
  final RuleTrigger trigger;
  final List<RuleCondition> conditions;
  final List<RuleAction> actions;
  final int cooldownMinutes;
  final int maxRunsPerDay;
  final String createdBy; // user | template | ai_proposal
  final DateTime createdAt;
  final DateTime updatedAt;

  const AutomationRule({
    this.schemaVersion = currentSchemaVersion,
    required this.id,
    required this.name,
    this.nameBn,
    this.enabled = true,
    required this.trigger,
    this.conditions = const [],
    required this.actions,
    required this.cooldownMinutes,
    required this.maxRunsPerDay,
    this.createdBy = 'user',
    required this.createdAt,
    required this.updatedAt,
  });

  String label({bool isBangla = false}) =>
      (isBangla && nameBn != null && nameBn!.isNotEmpty) ? nameBn! : name;

  AutomationRule copyWith({
    int? schemaVersion,
    String? id,
    String? name,
    String? nameBn,
    bool? enabled,
    RuleTrigger? trigger,
    List<RuleCondition>? conditions,
    List<RuleAction>? actions,
    int? cooldownMinutes,
    int? maxRunsPerDay,
    String? createdBy,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) =>
      AutomationRule(
        schemaVersion: schemaVersion ?? this.schemaVersion,
        id: id ?? this.id,
        name: name ?? this.name,
        nameBn: nameBn ?? this.nameBn,
        enabled: enabled ?? this.enabled,
        trigger: trigger ?? this.trigger,
        conditions: conditions ?? this.conditions,
        actions: actions ?? this.actions,
        cooldownMinutes: cooldownMinutes ?? this.cooldownMinutes,
        maxRunsPerDay: maxRunsPerDay ?? this.maxRunsPerDay,
        createdBy: createdBy ?? this.createdBy,
        createdAt: createdAt ?? this.createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  Map<String, dynamic> toJson() => {
        'schema_version': schemaVersion,
        'id': id,
        'name': name,
        'name_bn': nameBn,
        'enabled': enabled,
        'trigger': trigger.toJson(),
        'conditions': conditions.map((c) => c.toJson()).toList(),
        'actions': actions.map((a) => a.toJson()).toList(),
        'cooldown_minutes': cooldownMinutes,
        'max_runs_per_day': maxRunsPerDay,
        'created_by': createdBy,
        'created_at': createdAt.toIso8601String(),
        'updated_at': updatedAt.toIso8601String(),
      };

  factory AutomationRule.fromJson(Map<String, dynamic> json) => AutomationRule(
        schemaVersion: json['schema_version'] as int? ?? currentSchemaVersion,
        id: json['id'] as String,
        name: json['name'] as String,
        nameBn: json['name_bn'] as String?,
        enabled: json['enabled'] == null || json['enabled'] == true || json['enabled'] == 1,
        trigger: RuleTrigger.fromJson(Map<String, dynamic>.from(json['trigger'] as Map)),
        conditions: (json['conditions'] as List<dynamic>? ?? const [])
            .map((c) => RuleCondition.fromJson(Map<String, dynamic>.from(c as Map)))
            .toList(),
        actions: (json['actions'] as List<dynamic>? ?? const [])
            .map((a) => RuleAction.fromJson(Map<String, dynamic>.from(a as Map)))
            .toList(),
        cooldownMinutes: (json['cooldown_minutes'] as num).toInt(),
        maxRunsPerDay: (json['max_runs_per_day'] as num).toInt(),
        createdBy: json['created_by'] as String? ?? 'user',
        createdAt: DateTime.tryParse((json['created_at'] ?? '').toString()) ?? DateTime.now(),
        updatedAt: DateTime.tryParse((json['updated_at'] ?? '').toString()) ?? DateTime.now(),
      );
}

@immutable
class RuleRunRecord {
  final String id;
  final String ruleId;
  final RuleTriggerType triggerType;
  final String? causationEventId;
  final String? rootEventId;
  final int chainDepth;
  final RuleRunStatus status;
  final String reason;
  final List<String> actionsResult;
  final String dayKey;
  final DateTime ranAt;

  const RuleRunRecord({
    required this.id,
    required this.ruleId,
    required this.triggerType,
    this.causationEventId,
    this.rootEventId,
    this.chainDepth = 0,
    required this.status,
    required this.reason,
    this.actionsResult = const [],
    required this.dayKey,
    required this.ranAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'rule_id': ruleId,
        'trigger_type': triggerType.value,
        'causation_event_id': causationEventId,
        'root_event_id': rootEventId,
        'chain_depth': chainDepth,
        'status': status.value,
        'reason': reason,
        'actions_result_json': actionsResult,
        'day_key': dayKey,
        'ran_at': ranAt.toIso8601String(),
      };

  factory RuleRunRecord.fromJson(Map<String, dynamic> json) => RuleRunRecord(
        id: json['id'] as String,
        ruleId: json['rule_id'] as String,
        triggerType: RuleTriggerType.tryParse(json['trigger_type'] as String?) ?? RuleTriggerType.schedule,
        causationEventId: json['causation_event_id'] as String?,
        rootEventId: json['root_event_id'] as String?,
        chainDepth: json['chain_depth'] as int? ?? 0,
        status: RuleRunStatus.fromString(json['status'] as String?),
        reason: json['reason'] as String? ?? '',
        actionsResult: (json['actions_result_json'] as List<dynamic>? ?? const [])
            .map((e) => e.toString())
            .toList(),
        dayKey: json['day_key'] as String? ?? '',
        ranAt: DateTime.tryParse((json['ran_at'] ?? '').toString()) ?? DateTime.now(),
      );
}

@immutable
class RuleEvent {
  final String eventId;
  final String rootEventId;
  final RuleTriggerType type;
  final Map<String, Object?> payload;
  final DateTime timestamp;
  final int depth;
  final Set<String> visitedRuleIds;

  RuleEvent({
    required this.eventId,
    String? rootEventId,
    required this.type,
    this.payload = const {},
    required this.timestamp,
    this.depth = 0,
    Set<String>? visitedRuleIds,
  })  : rootEventId = rootEventId ?? eventId,
        visitedRuleIds = Set.unmodifiable(visitedRuleIds ?? const <String>{});
}

@immutable
class RuleEvaluationSnapshot {
  final DateTime now;
  final String? activeModeId;
  final String? eventAreaId;
  final int batteryLevelPercent;
  final String? weatherCondition;
  final int? dayScore;

  const RuleEvaluationSnapshot({
    required this.now,
    this.activeModeId,
    this.eventAreaId,
    this.batteryLevelPercent = 100,
    this.weatherCondition,
    this.dayScore,
  });
}

@immutable
class DryRunReport {
  final AutomationRule rule;
  final bool wouldExecute;
  final RuleRunStatus predictedStatus;
  final String reason;
  final List<({RuleCondition condition, bool passed, String detail})> conditionChecks;
  final List<String> predictedActions;
  final List<String> cycleWarnings;

  const DryRunReport({
    required this.rule,
    required this.wouldExecute,
    required this.predictedStatus,
    required this.reason,
    required this.conditionChecks,
    required this.predictedActions,
    this.cycleWarnings = const [],
  });
}
