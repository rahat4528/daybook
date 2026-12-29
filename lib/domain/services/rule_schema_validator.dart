import '../models/automation_rule.dart';

class RuleValidationResult {
  final bool isValid;
  final List<String> errors;
  final List<String> warnings;

  const RuleValidationResult({
    required this.isValid,
    this.errors = const [],
    this.warnings = const [],
  });
}

/// Strict allowlist validator and static cycle detector for [AutomationRule].
///
/// Zero dynamic code, zero eval, zero regular expressions (to prevent ReDoS
/// on untrusted rule text or AI proposals).
class RuleSchemaValidator {
  const RuleSchemaValidator._();

  static const Set<String> _allowedRuleKeys = {
    'schema_version',
    'id',
    'name',
    'name_bn',
    'enabled',
    'trigger',
    'conditions',
    'actions',
    'cooldown_minutes',
    'max_runs_per_day',
    'created_by',
    'created_at',
    'updated_at',
  };

  /// Validates a raw JSON map (e.g., from AI `create_rule` proposals or import).
  static RuleValidationResult validateJson(
    Map<String, dynamic> raw, {
    List<AutomationRule> existingRules = const [],
  }) {
    final errors = <String>[];
    for (final key in raw.keys) {
      if (!_allowedRuleKeys.contains(key)) {
        errors.add("Unknown rule field '$key' is not allowed.");
      }
    }
    if (raw['schema_version'] != AutomationRule.currentSchemaVersion) {
      errors.add(
        "Unsupported schema_version '${raw['schema_version']}'. Expected ${AutomationRule.currentSchemaVersion}.",
      );
    }
    if (errors.isNotEmpty) {
      return RuleValidationResult(isValid: false, errors: errors);
    }

    try {
      final rule = AutomationRule.fromJson(raw);
      return validate(rule, existingRules: existingRules);
    } catch (e) {
      return RuleValidationResult(isValid: false, errors: ['Malformed rule JSON: $e']);
    }
  }

  /// Validates a parsed [AutomationRule] against mandatory safety limits and allowlists.
  static RuleValidationResult validate(
    AutomationRule rule, {
    List<AutomationRule> existingRules = const [],
  }) {
    final errors = <String>[];
    final warnings = <String>[];

    if (rule.schemaVersion != AutomationRule.currentSchemaVersion) {
      errors.add('Unsupported schema_version: ${rule.schemaVersion}.');
    }
    if (rule.id.trim().isEmpty || rule.id.length > 80) {
      errors.add('Rule id must be 1..80 characters.');
    }
    if (rule.name.trim().isEmpty || rule.name.length > AutomationRule.maxStringLength) {
      errors.add('Rule name must be 1..${AutomationRule.maxStringLength} characters.');
    }
    if (rule.nameBn != null && rule.nameBn!.length > AutomationRule.maxStringLength) {
      errors.add('Bangla rule name exceeds ${AutomationRule.maxStringLength} characters.');
    }

    // Mandatory cooldown and daily cap
    if (rule.cooldownMinutes < 1) {
      errors.add('cooldown_minutes is mandatory and must be >= 1.');
    }
    if (rule.maxRunsPerDay < 1 || rule.maxRunsPerDay > AutomationRule.maxRunsPerDayCeiling) {
      errors.add(
        'max_runs_per_day is mandatory and must be between 1 and ${AutomationRule.maxRunsPerDayCeiling}.',
      );
    }

    // Trigger validation
    if (rule.trigger.type.isDeferredToPart26) {
      errors.add(
        "Trigger '${rule.trigger.type.value}' is unavailable (Coming in Part 26; no READ_CALENDAR permission).",
      );
    }
    if (rule.trigger.type == RuleTriggerType.schedule) {
      final time = rule.trigger.params['time'] as String?;
      if (!_isValidHhmm(time)) {
        errors.add("Schedule trigger requires valid 'time' (HH:mm).");
      }
    }
    if (rule.trigger.type.requiresPart20PlacePort) {
      warnings.add(
        "Trigger '${rule.trigger.type.value}' requires Part 20 (Places & Geofences) and will report unavailable until then.",
      );
    }
    if (rule.trigger.type == RuleTriggerType.dayScoreThreshold) {
      final threshold = rule.trigger.params['threshold'];
      if (threshold is! num || threshold < 0 || threshold > 100) {
        errors.add('day_score_threshold requires numeric threshold in 0..100.');
      }
    }

    // Conditions validation
    if (rule.conditions.length > AutomationRule.maxConditions) {
      errors.add('Maximum ${AutomationRule.maxConditions} conditions allowed per rule.');
    }
    for (final cond in rule.conditions) {
      switch (cond.type) {
        case RuleConditionType.timeWindow:
          if (!_isValidHhmm(cond.params['start'] as String?) ||
              !_isValidHhmm(cond.params['end'] as String?)) {
            errors.add("time_window condition requires valid 'start' and 'end' (HH:mm).");
          }
          break;
        case RuleConditionType.weekday:
          final days = cond.params['days'];
          if (days is! List || days.isEmpty || days.any((d) => d is! int || d < 1 || d > 7)) {
            errors.add('weekday condition requires non-empty list of days (1..7).');
          }
          break;
        case RuleConditionType.mode:
          final ids = cond.params['mode_ids'];
          if (ids is! List || ids.isEmpty) {
            errors.add("mode condition requires non-empty 'mode_ids' list.");
          }
          break;
        case RuleConditionType.area:
          final areaId = cond.params['area_id'] as String?;
          if (areaId == null || areaId.trim().isEmpty) {
            errors.add("area condition requires 'area_id'.");
          }
          break;
        case RuleConditionType.batteryLevel:
          final pct = cond.params['percent'];
          if (pct is! num || pct < 0 || pct > 100) {
            errors.add('battery_level condition requires percent in 0..100.');
          }
          break;
      }
    }

    // Actions validation
    if (rule.actions.isEmpty) {
      errors.add('At least 1 action is required.');
    }
    if (rule.actions.length > AutomationRule.maxActions) {
      errors.add('Maximum ${AutomationRule.maxActions} actions allowed per rule.');
    }
    for (final action in rule.actions) {
      switch (action.type) {
        case RuleActionType.showNotification:
          final title = action.params['title'] as String?;
          if (title == null || title.trim().isEmpty || title.length > AutomationRule.maxStringLength) {
            errors.add("show_notification requires non-empty 'title' (<= 200 chars).");
          }
          break;
        case RuleActionType.createTask:
          final title = action.params['title'] as String?;
          if (title == null || title.trim().isEmpty || title.length > AutomationRule.maxStringLength) {
            errors.add("create_task requires non-empty 'title' (<= 200 chars).");
          }
          break;
        case RuleActionType.startFocus:
          final mins = action.params['minutes'];
          if (mins != null && (mins is! num || mins <= 0 || mins > 240)) {
            errors.add('start_focus minutes must be in 1..240.');
          }
          break;
        case RuleActionType.startRoutine:
          warnings.add(
            "Action 'start_routine' requires Part 18 (Routine Player) and will report unavailable until then.",
          );
          break;
        case RuleActionType.switchMode:
          final modeId = action.params['mode_id'] as String?;
          if (modeId == null || modeId.trim().isEmpty) {
            errors.add("switch_mode requires 'mode_id'.");
          }
          break;
        case RuleActionType.setDnd:
          if (action.params['enabled'] is! bool) {
            errors.add("set_dnd requires boolean 'enabled'.");
          }
          break;
        case RuleActionType.logEntry:
          final text = action.params['text'] as String?;
          if (text == null || text.trim().isEmpty || text.length > AutomationRule.maxStringLength) {
            errors.add("log_entry requires non-empty 'text' (<= 200 chars).");
          }
          break;
        case RuleActionType.reduceDailyLoad:
          final mins = action.params['minutes'];
          if (mins is! num || mins <= 0 || mins > 480) {
            errors.add('reduce_daily_load requires minutes in 1..480.');
          }
          break;
        case RuleActionType.openScreen:
          final screen = action.params['screen'] as String?;
          if (screen == null || !AutomationRule.allowedScreens.contains(screen)) {
            errors.add(
              "open_screen route '$screen' is not in allowlist: ${AutomationRule.allowedScreens.join(', ')}.",
            );
          }
          break;
      }
    }

    // Static cycle warning (does not block saving, still protected at runtime by loop+depth guards).
    warnings.addAll(detectCycles(rule, existingRules));

    return RuleValidationResult(
      isValid: errors.isEmpty,
      errors: errors,
      warnings: warnings,
    );
  }

  /// Event types potentially emitted by a rule's actions (conservative over-approximation).
  static Set<RuleTriggerType> emittedTriggersForAction(RuleActionType action) {
    switch (action) {
      case RuleActionType.switchMode:
        return {RuleTriggerType.modeChanged};
      case RuleActionType.createTask:
        return {RuleTriggerType.taskCompleted, RuleTriggerType.taskOverdue};
      case RuleActionType.logEntry:
        return {RuleTriggerType.dayScoreThreshold};
      case RuleActionType.showNotification:
      case RuleActionType.startFocus:
      case RuleActionType.startRoutine:
      case RuleActionType.setDnd:
      case RuleActionType.reduceDailyLoad:
      case RuleActionType.openScreen:
        return const {};
    }
  }

  /// Directed DFS checking whether [candidate] participates in any trigger -> action cycle.
  static List<String> detectCycles(
    AutomationRule candidate,
    List<AutomationRule> existingRules,
  ) {
    final all = <String, AutomationRule>{
      for (final r in existingRules) r.id: r,
      candidate.id: candidate,
    };

    // Map trigger type -> rules listening to it
    final listeners = <RuleTriggerType, List<AutomationRule>>{};
    for (final r in all.values) {
      if (!r.enabled && r.id != candidate.id) continue;
      listeners.putIfAbsent(r.trigger.type, () => []).add(r);
    }

    final warnings = <String>[];
    final visited = <String>{};
    final inStack = <String>{};

    void dfs(String ruleId, List<String> path) {
      inStack.add(ruleId);
      final rule = all[ruleId];
      if (rule != null) {
        for (final action in rule.actions) {
          for (final nextTrigger in emittedTriggersForAction(action.type)) {
            for (final target in listeners[nextTrigger] ?? const <AutomationRule>[]) {
              if (target.id == candidate.id || inStack.contains(target.id)) {
                final cyclePath = [...path, target.id].join(' → ');
                warnings.add('Potential automation loop detected: $cyclePath');
              } else if (!visited.contains(target.id)) {
                dfs(target.id, [...path, target.id]);
              }
            }
          }
        }
      }
      inStack.remove(ruleId);
      visited.add(ruleId);
    }

    dfs(candidate.id, [candidate.id]);
    return warnings.toSet().toList();
  }

  /// Strict HH:mm check without regexes.
  static bool _isValidHhmm(String? value) {
    if (value == null || value.length != 5 || value[2] != ':') return false;
    final h = int.tryParse(value.substring(0, 2));
    final m = int.tryParse(value.substring(3, 5));
    return h != null && m != null && h >= 0 && h <= 23 && m >= 0 && m <= 59;
  }

  static int? parseHhmmToMinutes(String? value) {
    if (!_isValidHhmm(value)) return null;
    final h = int.parse(value!.substring(0, 2));
    final m = int.parse(value.substring(3, 5));
    return h * 60 + m;
  }
}
