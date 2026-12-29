import 'package:flutter/foundation.dart';

import '../../data/repositories/entries_repository.dart';
import '../../data/repositories/mode_rule_repository_port.dart';
import '../models/automation_rule.dart';
import '../models/day_page.dart';
import '../models/journal_entry.dart';
import 'focus_service.dart';
import 'mode_service.dart';
import 'rule_schema_validator.dart';
import 'task_service.dart';

/// Sandboxed, zero-eval interpreter for Part 16 no-code automations.
///
/// Safety guarantees:
/// - Pure enum/AST evaluation (zero `eval`, zero dynamic code, zero regexes)
/// - Mandatory cooldown (`>= 1` min) & daily cap (`1..50`)
/// - Chain depth limited to [maxChainDepth] = 3
/// - Runtime cycle guard via `visitedRuleIds` + save-time DFS warning
/// - Global pause kill-switch (`ruleRepository.automationsPaused`)
/// - Every run (executed, skipped, blocked, failed) written to `rule_runs`
class RuleInterpreter extends ChangeNotifier {
  static const int maxChainDepth = 3;
  static int _runCounter = 0;

  final RuleRepositoryPort ruleRepository;
  final ModeService modeService;
  final TaskService taskService;
  final FocusService focusService;
  final EntriesRepository entriesRepository;
  final PlaceEventSourcePort placeEventSource;
  final RoutineRunnerPort routineRunner;
  final DndControllerPort dndController;
  final void Function(String title, String body)? onNotification;
  final void Function(String route)? onOpenScreen;
  final VoidCallback? onChanged;

  RuleInterpreter({
    required this.ruleRepository,
    required this.modeService,
    required this.taskService,
    required this.focusService,
    required this.entriesRepository,
    this.placeEventSource = const UnavailablePlaceEventSource(),
    this.routineRunner = const UnavailableRoutineRunner(),
    DndControllerPort? dndController,
    this.onNotification,
    this.onOpenScreen,
    this.onChanged,
  }) : dndController = dndController ?? NoOpDndController();

  bool get automationsPaused => ruleRepository.automationsPaused;

  void setAutomationsPaused(bool paused) {
    ruleRepository.automationsPaused = paused;
    _emit();
  }

  void _emit() {
    onChanged?.call();
    notifyListeners();
  }

  /// Dispatches an event through all matching rules with full safety enforcement.
  Future<List<RuleRunRecord>> dispatchEvent(
    RuleEvent event,
    RuleEvaluationSnapshot snapshot,
  ) async {
    final recorded = <RuleRunRecord>[];
    final rules = ruleRepository.getRules();

    for (final rule in rules) {
      if (rule.trigger.type != event.type) continue;
      final run = await _evaluateSingleRule(rule, event, snapshot);
      recorded.add(run);
    }
    if (recorded.isNotEmpty) {
      _emit();
    }
    return recorded;
  }

  Future<RuleRunRecord> _evaluateSingleRule(
    AutomationRule rule,
    RuleEvent event,
    RuleEvaluationSnapshot snapshot,
  ) async {
    final dayKey = DayPageModel.formatDayKey(snapshot.now);

    RuleRunRecord logRun(
      RuleRunStatus status,
      String reason, {
      List<String> actionsResult = const [],
    }) {
      final record = RuleRunRecord(
        id: 'rr_${snapshot.now.microsecondsSinceEpoch}_${++_runCounter}',
        ruleId: rule.id,
        triggerType: event.type,
        causationEventId: event.eventId,
        rootEventId: event.rootEventId,
        chainDepth: event.depth,
        status: status,
        reason: reason,
        actionsResult: actionsResult,
        dayKey: dayKey,
        ranAt: snapshot.now,
      );
      ruleRepository.addRuleRun(record);
      return record;
    }

    // 1. Global kill-switch
    if (ruleRepository.automationsPaused) {
      return logRun(RuleRunStatus.skippedPaused, 'Global pause all automations is active.');
    }

    // 2. Enabled gate
    if (!rule.enabled) {
      return logRun(RuleRunStatus.skippedDisabled, 'Rule is disabled.');
    }

    // 3. Deferred / unavailable trigger ports
    if (rule.trigger.type.isDeferredToPart26) {
      return logRun(
        RuleRunStatus.unavailablePort,
        'Coming in Part 26 (READ_CALENDAR not enabled).',
      );
    }
    if (rule.trigger.type.requiresPart20PlacePort && !placeEventSource.isAvailable) {
      return logRun(RuleRunStatus.unavailablePort, placeEventSource.unavailableReason);
    }

    // 4. Loop & chain depth guards
    if (event.visitedRuleIds.contains(rule.id)) {
      return logRun(
        RuleRunStatus.blockedLoop,
        'Loop detected: rule ${rule.id} already executed in chain ${event.rootEventId}.',
      );
    }
    if (event.depth >= maxChainDepth) {
      return logRun(
        RuleRunStatus.blockedDepth,
        'Chain depth ${event.depth} reached limit $maxChainDepth.',
      );
    }

    // 5. Trigger-specific parameter match
    if (!_triggerMatchesPayload(rule.trigger, event)) {
      return logRun(RuleRunStatus.skippedCondition, 'Trigger parameter did not match event payload.');
    }

    // 6. Mandatory cooldown
    final lastExec = ruleRepository.getLastExecutedRun(rule.id);
    if (lastExec != null) {
      final elapsedMins = snapshot.now.difference(lastExec.ranAt).inMinutes;
      if (elapsedMins < rule.cooldownMinutes) {
        return logRun(
          RuleRunStatus.skippedCooldown,
          'Cooldown active (${rule.cooldownMinutes - elapsedMins}m remaining).',
        );
      }
    }

    // 7. Mandatory daily cap
    final runsToday = ruleRepository.getExecutedRunsForRuleOnDay(rule.id, dayKey).length;
    if (runsToday >= rule.maxRunsPerDay) {
      return logRun(
        RuleRunStatus.skippedDailyCap,
        'Daily cap reached ($runsToday/${rule.maxRunsPerDay}).',
      );
    }

    // 8. Pure condition predicates (logical AND)
    for (final cond in rule.conditions) {
      final res = evaluateCondition(cond, snapshot);
      if (!res.passed) {
        return logRun(RuleRunStatus.skippedCondition, res.detail);
      }
    }

    // 9. Execute sandboxed actions
    final results = <String>[];
    final chainedEvents = <RuleEvent>[];
    final nextVisited = <String>{...event.visitedRuleIds, rule.id};
    bool hadPermissionBlock = false;
    bool hadUnavailablePort = false;

    for (final action in rule.actions) {
      try {
        switch (action.type) {
          case RuleActionType.showNotification:
            final title = (action.params['title'] ?? rule.name).toString();
            final body = (action.params['body'] ?? '').toString();
            onNotification?.call(title, body);
            results.add('notification:$title');
            break;

          case RuleActionType.createTask:
            final title = (action.params['title'] ?? 'Automated task').toString();
            final minutes = (action.params['minutes'] as num?)?.toInt() ?? 30;
            final created = taskService.addTask(
              title: title,
              estimatedMinutes: minutes,
              category: 'Automation',
              areaId: action.params['area_id'] as String?,
            );
            results.add('create_task:${created.id}');
            break;

          case RuleActionType.startFocus:
            final minutes = (action.params['minutes'] as num?)?.toInt() ?? 25;
            focusService.configureSession(
              taskTitle: (action.params['title'] ?? rule.name).toString(),
              targetMinutes: minutes,
              areaId: action.params['area_id'] as String?,
            );
            results.add('start_focus:${minutes}m');
            break;

          case RuleActionType.startRoutine:
            if (!routineRunner.isAvailable) {
              hadUnavailablePort = true;
              results.add('start_routine:${routineRunner.unavailableReason}');
            } else {
              final rid = (action.params['routine_id'] ?? '').toString();
              final ok = await routineRunner.startRoutine(rid);
              results.add(ok ? 'start_routine:$rid' : 'start_routine:failed');
            }
            break;

          case RuleActionType.switchMode:
            final modeId = (action.params['mode_id'] ?? '').toString();
            final switched = modeService.switchMode(
              modeId,
              source: 'rule:${rule.id}',
              now: snapshot.now,
              emitEvent: false,
            );
            results.add(switched != null ? 'switch_mode:$modeId' : 'switch_mode:missing');
            if (switched != null) {
              chainedEvents.add(
                RuleEvent(
                  eventId: 'evt_chain_${snapshot.now.microsecondsSinceEpoch}_${++_runCounter}',
                  rootEventId: event.rootEventId,
                  type: RuleTriggerType.modeChanged,
                  payload: {'mode_id': modeId},
                  timestamp: snapshot.now,
                  depth: event.depth + 1,
                  visitedRuleIds: nextVisited,
                ),
              );
            }
            break;

          case RuleActionType.setDnd:
            final enabled = action.params['enabled'] == true;
            final granted = await dndController.hasPermission();
            if (!granted) {
              hadPermissionBlock = true;
              results.add('set_dnd:blocked_permission');
            } else {
              await dndController.setEnabled(enabled);
              results.add('set_dnd:$enabled');
            }
            break;

          case RuleActionType.logEntry:
            final text = (action.params['text'] ?? rule.name).toString();
            final entryId = 'entry_rule_${snapshot.now.microsecondsSinceEpoch}_${++_runCounter}';
            entriesRepository.insertEntry(
              JournalEntry(
                id: entryId,
                type: EntryType.manualNote,
                ts: snapshot.now,
                dayKey: dayKey,
                source: 'automation:${rule.id}',
                payload: {
                  'note': text,
                  'title': text,
                  if (action.params['area_id'] != null) 'area_id': action.params['area_id'],
                },
              ),
            );
            results.add('log_entry:$entryId');
            break;

          case RuleActionType.reduceDailyLoad:
            final minutes = (action.params['minutes'] as num?)?.toInt() ?? 30;
            modeService.reduceDailyLoad(minutes);
            results.add('reduce_daily_load:${minutes}m');
            break;

          case RuleActionType.openScreen:
            final screen = (action.params['screen'] ?? '').toString();
            if (!AutomationRule.allowedScreens.contains(screen)) {
              results.add('open_screen:blocked_route');
            } else {
              onOpenScreen?.call(screen);
              results.add('open_screen:$screen');
            }
            break;
        }
      } catch (e) {
        return logRun(RuleRunStatus.failed, 'Action error: $e', actionsResult: results);
      }
    }

    final finalStatus = hadPermissionBlock && results.length == 1
        ? RuleRunStatus.blockedPermission
        : (hadUnavailablePort && results.length == 1
            ? RuleRunStatus.unavailablePort
            : RuleRunStatus.executed);
    final finalReason = finalStatus == RuleRunStatus.blockedPermission
        ? 'ACCESS_NOTIFICATION_POLICY permission not granted.'
        : (finalStatus == RuleRunStatus.unavailablePort
            ? routineRunner.unavailableReason
            : 'Executed ${rule.actions.length} action(s) on ${event.type.value}.');

    final primaryRun = logRun(finalStatus, finalReason, actionsResult: results);

    // 10. Propagate secondary events with depth+1 and visitedRuleIds
    if (finalStatus == RuleRunStatus.executed) {
      for (final nextEvent in chainedEvents) {
        final nextSnapshot = RuleEvaluationSnapshot(
          now: snapshot.now,
          activeModeId: modeService.activeMode?.id ?? snapshot.activeModeId,
          eventAreaId: snapshot.eventAreaId,
          batteryLevelPercent: snapshot.batteryLevelPercent,
          weatherCondition: snapshot.weatherCondition,
          dayScore: snapshot.dayScore,
        );
        await dispatchEvent(nextEvent, nextSnapshot);
      }
    }

    return primaryRun;
  }

  /// Side-effect-free dry-run preview showing condition pass/fail, cooldown status,
  /// cycle warnings, and predicted actions.
  DryRunReport dryRun(AutomationRule rule, RuleEvaluationSnapshot snapshot) {
    final checks = rule.conditions.map((c) {
      final res = evaluateCondition(c, snapshot);
      return (condition: c, passed: res.passed, detail: res.detail);
    }).toList();
    final cycleWarnings = RuleSchemaValidator.detectCycles(rule, ruleRepository.getRules());
    final predictedActions = rule.actions.map((a) {
      if (a.type.requiresPart18RoutinePort && !routineRunner.isAvailable) {
        return '${a.type.label()} — ${routineRunner.unavailableReason}';
      }
      return '${a.type.label()} ${a.params.isEmpty ? "" : a.params}';
    }).toList();

    if (ruleRepository.automationsPaused) {
      return DryRunReport(
        rule: rule,
        wouldExecute: false,
        predictedStatus: RuleRunStatus.skippedPaused,
        reason: 'Global pause all automations is ON.',
        conditionChecks: checks,
        predictedActions: predictedActions,
        cycleWarnings: cycleWarnings,
      );
    }
    if (!rule.enabled) {
      return DryRunReport(
        rule: rule,
        wouldExecute: false,
        predictedStatus: RuleRunStatus.skippedDisabled,
        reason: 'Rule is disabled.',
        conditionChecks: checks,
        predictedActions: predictedActions,
        cycleWarnings: cycleWarnings,
      );
    }
    if (rule.trigger.type.isDeferredToPart26) {
      return DryRunReport(
        rule: rule,
        wouldExecute: false,
        predictedStatus: RuleRunStatus.unavailablePort,
        reason: 'Coming in Part 26 (READ_CALENDAR deferred).',
        conditionChecks: checks,
        predictedActions: predictedActions,
        cycleWarnings: cycleWarnings,
      );
    }
    if (rule.trigger.type.requiresPart20PlacePort && !placeEventSource.isAvailable) {
      return DryRunReport(
        rule: rule,
        wouldExecute: false,
        predictedStatus: RuleRunStatus.unavailablePort,
        reason: placeEventSource.unavailableReason,
        conditionChecks: checks,
        predictedActions: predictedActions,
        cycleWarnings: cycleWarnings,
      );
    }

    final lastExec = ruleRepository.getLastExecutedRun(rule.id);
    if (lastExec != null) {
      final elapsed = snapshot.now.difference(lastExec.ranAt).inMinutes;
      if (elapsed < rule.cooldownMinutes) {
        return DryRunReport(
          rule: rule,
          wouldExecute: false,
          predictedStatus: RuleRunStatus.skippedCooldown,
          reason: 'Cooldown active (${rule.cooldownMinutes - elapsed}m remaining).',
          conditionChecks: checks,
          predictedActions: predictedActions,
          cycleWarnings: cycleWarnings,
        );
      }
    }

    final dayKey = DayPageModel.formatDayKey(snapshot.now);
    final runsToday = ruleRepository.getExecutedRunsForRuleOnDay(rule.id, dayKey).length;
    if (runsToday >= rule.maxRunsPerDay) {
      return DryRunReport(
        rule: rule,
        wouldExecute: false,
        predictedStatus: RuleRunStatus.skippedDailyCap,
        reason: 'Daily cap reached ($runsToday/${rule.maxRunsPerDay}).',
        conditionChecks: checks,
        predictedActions: predictedActions,
        cycleWarnings: cycleWarnings,
      );
    }

    final failed = checks.where((c) => !c.passed).toList();
    if (failed.isNotEmpty) {
      return DryRunReport(
        rule: rule,
        wouldExecute: false,
        predictedStatus: RuleRunStatus.skippedCondition,
        reason: failed.first.detail,
        conditionChecks: checks,
        predictedActions: predictedActions,
        cycleWarnings: cycleWarnings,
      );
    }

    return DryRunReport(
      rule: rule,
      wouldExecute: true,
      predictedStatus: RuleRunStatus.dryRun,
      reason: 'All conditions passed; cooldown & daily cap ready.',
      conditionChecks: checks,
      predictedActions: predictedActions,
      cycleWarnings: cycleWarnings,
    );
  }

  static bool _triggerMatchesPayload(RuleTrigger trigger, RuleEvent event) {
    switch (trigger.type) {
      case RuleTriggerType.schedule:
        final expected = trigger.params['time'] as String?;
        if (expected == null) return true;
        final actual = event.payload['time']?.toString();
        return actual == null || actual == expected;
      case RuleTriggerType.weatherCondition:
        final expected = trigger.params['condition']?.toString().toLowerCase();
        if (expected == null || expected.isEmpty) return true;
        final actual = event.payload['condition']?.toString().toLowerCase();
        return actual == expected;
      case RuleTriggerType.dayScoreThreshold:
        final threshold = (trigger.params['threshold'] as num?)?.toDouble();
        final score = (event.payload['day_score'] as num?)?.toDouble();
        if (threshold == null || score == null) return false;
        final op = (trigger.params['op'] ?? 'lte').toString();
        return _compareNumeric(score, threshold, op);
      default:
        return true;
    }
  }

  /// Pure condition predicate evaluator supporting midnight-wrapping time windows.
  static ({bool passed, String detail}) evaluateCondition(
    RuleCondition condition,
    RuleEvaluationSnapshot snapshot,
  ) {
    switch (condition.type) {
      case RuleConditionType.timeWindow:
        final start = RuleSchemaValidator.parseHhmmToMinutes(condition.params['start'] as String?);
        final end = RuleSchemaValidator.parseHhmmToMinutes(condition.params['end'] as String?);
        if (start == null || end == null) {
          return (passed: false, detail: 'Invalid time window bounds.');
        }
        final cur = snapshot.now.hour * 60 + snapshot.now.minute;
        final inWindow = start <= end
            ? (cur >= start && cur <= end)
            : (cur >= start || cur <= end); // wraps past midnight
        return (
          passed: inWindow,
          detail: inWindow
              ? 'Time matches ${condition.params['start']}–${condition.params['end']}'
              : 'Time outside ${condition.params['start']}–${condition.params['end']}',
        );

      case RuleConditionType.weekday:
        final days = (condition.params['days'] as List<dynamic>? ?? const [])
            .map((d) => (d as num).toInt())
            .toList();
        final ok = days.contains(snapshot.now.weekday);
        return (
          passed: ok,
          detail: ok ? 'Weekday matches' : 'Weekday ${snapshot.now.weekday} excluded',
        );

      case RuleConditionType.mode:
        final ids = (condition.params['mode_ids'] as List<dynamic>? ?? const [])
            .map((e) => e.toString())
            .toSet();
        final op = (condition.params['op'] ?? 'in').toString();
        final contains = snapshot.activeModeId != null && ids.contains(snapshot.activeModeId);
        final ok = op == 'not_in' ? !contains : contains;
        return (
          passed: ok,
          detail: ok ? 'Mode condition passed' : 'Active mode ${snapshot.activeModeId} failed ($op)',
        );

      case RuleConditionType.area:
        final expectedArea = condition.params['area_id']?.toString();
        final ok = expectedArea != null && snapshot.eventAreaId == expectedArea;
        return (
          passed: ok,
          detail: ok ? 'Area matches $expectedArea' : 'Area ${snapshot.eventAreaId} != $expectedArea',
        );

      case RuleConditionType.batteryLevel:
        final threshold = (condition.params['percent'] as num?)?.toDouble() ?? 100;
        final op = (condition.params['op'] ?? 'lte').toString();
        final ok = _compareNumeric(snapshot.batteryLevelPercent.toDouble(), threshold, op);
        return (
          passed: ok,
          detail: ok
              ? 'Battery ${snapshot.batteryLevelPercent}% $op ${threshold.round()}%'
              : 'Battery ${snapshot.batteryLevelPercent}% failed $op ${threshold.round()}%',
        );
    }
  }

  static bool _compareNumeric(double actual, double target, String op) {
    switch (op) {
      case 'lt':
        return actual < target;
      case 'lte':
        return actual <= target;
      case 'gt':
        return actual > target;
      case 'gte':
        return actual >= target;
      case 'eq':
        return actual == target;
      default:
        return actual <= target;
    }
  }
}
