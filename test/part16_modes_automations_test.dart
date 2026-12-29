import 'dart:convert';
import 'dart:io';

import 'package:daybook/data/app_repository.dart';
import 'package:daybook/data/database/local_storage_service.dart';
import 'package:daybook/data/database/tables.dart';
import 'package:daybook/data/repositories/area_repository_port.dart';
import 'package:daybook/data/repositories/entries_repository.dart';
import 'package:daybook/data/repositories/mode_rule_repository_port.dart';
import 'package:daybook/domain/models/automation_rule.dart';
import 'package:daybook/domain/models/journal_entry.dart';
import 'package:daybook/domain/models/life_area.dart';
import 'package:daybook/domain/models/mode_model.dart';
import 'package:daybook/domain/models/person_item.dart';
import 'package:daybook/domain/models/tool_call_item.dart';
import 'package:daybook/domain/services/focus_service.dart';
import 'package:daybook/domain/services/habit_service.dart';
import 'package:daybook/domain/services/mode_service.dart';
import 'package:daybook/domain/services/rule_interpreter.dart';
import 'package:daybook/domain/services/rule_schema_validator.dart';
import 'package:daybook/domain/services/rule_templates.dart';
import 'package:daybook/domain/services/task_service.dart';
import 'package:daybook/presentation/screens/day_page_screen.dart';
import 'package:daybook/presentation/screens/modes_screen.dart';
import 'package:daybook/presentation/screens/rules_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

({
  ModeRepositoryPort modeRepo,
  RuleRepositoryPort ruleRepo,
  EntriesRepository entries,
  HabitService habits,
  TaskService tasks,
  FocusService focus,
  ModeService modeService,
  RuleInterpreter interpreter,
  List<String> notifications,
  List<String> openedScreens,
  List<bool> dndStates,
}) _buildHarness({bool dndGranted = false}) {
  final modeRepo = InMemoryModeRepository();
  final ruleRepo = InMemoryRuleRepository();
  final entries = EntriesRepository();
  final habits = HabitService();
  final tasks = TaskService();
  final focus = FocusService();
  final notifications = <String>[];
  final openedScreens = <String>[];
  final dndStates = <bool>[];

  final modeService = ModeService(
    repository: modeRepo,
    entriesRepository: entries,
    habitService: habits,
  )..ensurePresetsSeeded(now: DateTime(2026, 12, 29));

  final interpreter = RuleInterpreter(
    ruleRepository: ruleRepo,
    modeService: modeService,
    taskService: tasks,
    focusService: focus,
    entriesRepository: entries,
    dndController: NoOpDndController(granted: dndGranted, recordedStates: dndStates),
    onNotification: (title, body) => notifications.add('$title|$body'),
    onOpenScreen: (route) => openedScreens.add(route),
  );

  return (
    modeRepo: modeRepo,
    ruleRepo: ruleRepo,
    entries: entries,
    habits: habits,
    tasks: tasks,
    focus: focus,
    modeService: modeService,
    interpreter: interpreter,
    notifications: notifications,
    openedScreens: openedScreens,
    dndStates: dndStates,
  );
}

AutomationRule _makeRule({
  required String id,
  required RuleTriggerType trigger,
  Map<String, dynamic> triggerParams = const {},
  List<RuleCondition> conditions = const [],
  required List<RuleAction> actions,
  int cooldownMinutes = 10,
  int maxRunsPerDay = 5,
  bool enabled = true,
}) {
  final now = DateTime(2026, 12, 29, 8, 0);
  return AutomationRule(
    id: id,
    name: 'Rule $id',
    enabled: enabled,
    trigger: RuleTrigger(type: trigger, params: triggerParams),
    conditions: conditions,
    actions: actions,
    cooldownMinutes: cooldownMinutes,
    maxRunsPerDay: maxRunsPerDay,
    createdAt: now,
    updatedAt: now,
  );
}

void main() {
  group('Regression — PersonItem.isBirthdaySoonOn year boundary', () {
    test('Handles Dec -> Jan rollover and leap-day birthdays cleanly', () {
      final jan2 = PersonItem(
        id: 'p_jan2',
        name: 'Sarah',
        birthday: DateTime(1998, 1, 2),
      );
      expect(jan2.isBirthdaySoonOn(DateTime(2026, 12, 29)), isTrue);
      expect(jan2.isBirthdaySoonOn(DateTime(2026, 12, 20)), isFalse);

      final dec28 = PersonItem(
        id: 'p_dec28',
        name: 'Tariq',
        birthday: DateTime(1995, 12, 28),
      );
      expect(dec28.isBirthdaySoonOn(DateTime(2026, 12, 29)), isFalse);

      final leap = PersonItem(
        id: 'p_leap',
        name: 'Nadia',
        birthday: DateTime(2000, 2, 29),
      );
      expect(leap.isBirthdaySoonOn(DateTime(2026, 2, 25)), isTrue);
    });
  });

  group('Part 16 — Modes & Auto-Switch Confirmation Policy', () {
    test('All 7 presets exist, switching logs mode_changed, Ramadan flags gap', () {
      final h = _buildHarness();
      expect(h.modeService.modes.length, 7);

      final ramadan = h.modeRepo.getModeById(DayBookMode.ramadanId)!;
      expect(ramadan.isRamadanPreset, isTrue);

      final travel = h.modeRepo.getModeById(DayBookMode.travelId)!;
      expect(travel.alarmProfile.timezoneSafe, isTrue);

      final switched = h.modeService.switchMode(DayBookMode.restDayId, source: 'manual');
      expect(switched?.id, DayBookMode.restDayId);
      expect(switched?.plannerParams.maxDailyLoadMinutes, 120);
      expect(switched?.plannerParams.hideOverdueShaming, isTrue);
      expect(
        h.entries.entries.any((e) => e.type == EntryType.modeChanged && e.payload['mode_id'] == DayBookMode.restDayId),
        isTrue,
      );
    });

    test('First 3 auto-switches ask confirmation then remember user choice', () {
      final h = _buildHarness();
      final schedule = const ModeSchedule(
        id: 'msch_1',
        modeId: DayBookMode.studyId,
        sourceType: ModeSwitchSourceType.schedule,
        startMinute: 9 * 60,
        endMinute: 12 * 60,
      );
      h.modeService.saveSchedule(schedule);

      final during = DateTime(2026, 12, 29, 10, 0);
      // 1st, 2nd, 3rd prompt
      for (int i = 0; i < 3; i++) {
        final current = h.modeRepo.getScheduleById('msch_1')!;
        final decision = h.modeService.evaluateAutoSwitch(current, during);
        expect(decision.shouldPrompt, isTrue);
        expect(decision.shouldSwitch, isFalse);
        h.modeService.recordAutoSwitchDecision('msch_1', approved: true, now: during);
      }

      // 4th run remembers auto_allow!
      final after3 = h.modeRepo.getScheduleById('msch_1')!;
      expect(after3.autoSwitchPolicy, AutoSwitchPolicy.autoAllow);
      final decision4 = h.modeService.evaluateAutoSwitch(after3, during);
      expect(decision4.shouldSwitch, isTrue);
      expect(decision4.shouldPrompt, isFalse);

      // Decline flow remembers auto_deny
      final denySched = const ModeSchedule(
        id: 'msch_deny',
        modeId: DayBookMode.examId,
        sourceType: ModeSwitchSourceType.schedule,
        startMinute: 9 * 60,
        endMinute: 12 * 60,
      );
      h.modeService.saveSchedule(denySched);
      for (int i = 0; i < 3; i++) {
        h.modeService.recordAutoSwitchDecision('msch_deny', approved: false, now: during);
      }
      expect(h.modeRepo.getScheduleById('msch_deny')!.autoSwitchPolicy, AutoSwitchPolicy.autoDeny);
      expect(h.modeService.evaluateAutoSwitch(h.modeRepo.getScheduleById('msch_deny')!, during).shouldSwitch, isFalse);

      // Deferred sources report unavailable honestly
      final calSched = const ModeSchedule(
        id: 'msch_cal',
        modeId: DayBookMode.workId,
        sourceType: ModeSwitchSourceType.calendarKeyword,
        calendarKeyword: 'standup',
      );
      expect(h.modeService.evaluateAutoSwitch(calSched, during).unavailable, isTrue);
      expect(h.modeService.evaluateAutoSwitch(calSched, during).reason, contains('Part 26'));

      final placeSched = const ModeSchedule(
        id: 'msch_place',
        modeId: DayBookMode.workId,
        sourceType: ModeSwitchSourceType.place,
        placeId: 'home',
      );
      expect(h.modeService.evaluateAutoSwitch(placeSched, during).unavailable, isTrue);
      expect(h.modeService.evaluateAutoSwitch(placeSched, during).reason, contains('Part 20'));
    });
  });

  group('Part 16 — Rule Schema Validator & 10 Templates', () {
    test('All 10 bilingual starter templates pass strict schema validation', () {
      final templates = RuleTemplates.all();
      expect(templates.length, 10);
      for (final tpl in templates) {
        final res = RuleSchemaValidator.validate(tpl);
        expect(res.isValid, isTrue, reason: '${tpl.id} failed: ${res.errors}');
        expect(tpl.nameBn, isNotNull);
        expect(tpl.cooldownMinutes, greaterThanOrEqualTo(1));
        expect(tpl.maxRunsPerDay, inInclusiveRange(1, 50));
      }
    });

    test('Rejects missing cooldown, excessive cap, unknown keys, deferred calendar trigger, bad route', () {
      final badUnknownKey = {
        'schema_version': 1,
        'id': 'r_bad',
        'name': 'Bad',
        'evil_code': 'eval(1)',
        'trigger': {'type': 'charger_connected', 'params': {}},
        'conditions': [],
        'actions': [{'type': 'show_notification', 'params': {'title': 'hi'}}],
        'cooldown_minutes': 5,
        'max_runs_per_day': 1,
      };
      expect(RuleSchemaValidator.validateJson(badUnknownKey).isValid, isFalse);

      final zeroCooldown = _makeRule(
        id: 'r_cd0',
        trigger: RuleTriggerType.chargerConnected,
        actions: const [RuleAction(type: RuleActionType.showNotification, params: {'title': 'x'})],
        cooldownMinutes: 0,
      );
      expect(RuleSchemaValidator.validate(zeroCooldown).isValid, isFalse);

      final highCap = _makeRule(
        id: 'r_cap99',
        trigger: RuleTriggerType.chargerConnected,
        actions: const [RuleAction(type: RuleActionType.showNotification, params: {'title': 'x'})],
        maxRunsPerDay: 99,
      );
      expect(RuleSchemaValidator.validate(highCap).isValid, isFalse);

      final calRule = _makeRule(
        id: 'r_cal',
        trigger: RuleTriggerType.calendarEventStart,
        actions: const [RuleAction(type: RuleActionType.showNotification, params: {'title': 'x'})],
      );
      expect(RuleSchemaValidator.validate(calRule).isValid, isFalse);

      final badRoute = _makeRule(
        id: 'r_route',
        trigger: RuleTriggerType.chargerConnected,
        actions: const [RuleAction(type: RuleActionType.openScreen, params: {'screen': 'secret_admin'})],
      );
      expect(RuleSchemaValidator.validate(badRoute).isValid, isFalse);
    });
  });

  group('Part 16 — Interpreter: All Triggers, Conditions, Actions & Safety Guards', () {
    test('Executes all 9 actions with permission & port honesty', () async {
      final h = _buildHarness(dndGranted: false);
      final now = DateTime(2026, 12, 29, 22, 0);
      final snap = RuleEvaluationSnapshot(
        now: now,
        activeModeId: DayBookMode.workId,
        eventAreaId: LifeArea.studyWorkId,
        batteryLevelPercent: 20,
        weatherCondition: 'rain',
        dayScore: 35,
      );

      final allActionsRule = _makeRule(
        id: 'r_all',
        trigger: RuleTriggerType.chargerConnected,
        conditions: const [
          RuleCondition(type: RuleConditionType.timeWindow, params: {'start': '21:30', 'end': '02:00'}),
          RuleCondition(type: RuleConditionType.weekday, params: {'days': [DateTime.tuesday]}),
          RuleCondition(type: RuleConditionType.mode, params: {'op': 'in', 'mode_ids': [DayBookMode.workId]}),
          RuleCondition(type: RuleConditionType.area, params: {'area_id': LifeArea.studyWorkId}),
          RuleCondition(type: RuleConditionType.batteryLevel, params: {'op': 'lte', 'percent': 25}),
        ],
        actions: const [
          RuleAction(type: RuleActionType.showNotification, params: {'title': 'Hi', 'body': 'Body'}),
          RuleAction(type: RuleActionType.createTask, params: {'title': 'Auto task', 'minutes': 20}),
          RuleAction(type: RuleActionType.startFocus, params: {'minutes': 30}),
          RuleAction(type: RuleActionType.logEntry, params: {'text': 'Logged by rule'}),
          RuleAction(type: RuleActionType.openScreen, params: {'screen': 'planner'}),
        ],
      );
      h.ruleRepo.saveRule(allActionsRule);

      // Midnight wrap test: 01:30 matches 21:30..02:00, 12:00 fails
      final tw = const RuleCondition(
        type: RuleConditionType.timeWindow,
        params: {'start': '21:30', 'end': '02:00'},
      );
      expect(
        RuleInterpreter.evaluateCondition(tw, RuleEvaluationSnapshot(now: DateTime(2026, 12, 30, 1, 30))).passed,
        isTrue,
      );
      expect(
        RuleInterpreter.evaluateCondition(tw, RuleEvaluationSnapshot(now: DateTime(2026, 12, 30, 12, 0))).passed,
        isFalse,
      );

      final runs = await h.interpreter.dispatchEvent(
        RuleEvent(eventId: 'e1', type: RuleTriggerType.chargerConnected, timestamp: now),
        snap,
      );
      expect(runs.single.status, RuleRunStatus.executed);
      expect(h.notifications, contains('Hi|Body'));
      expect(h.tasks.tasks.any((t) => t.title == 'Auto task'), isTrue);
      expect(h.focus.targetSeconds, 30 * 60);
      expect(h.entries.entries.any((e) => e.payload['title'] == 'Logged by rule'), isTrue);
      expect(h.openedScreens, contains('planner'));

      // DND blocked when permission denied, succeeds when granted
      final dndRule = _makeRule(
        id: 'r_dnd',
        trigger: RuleTriggerType.headphonesConnected,
        actions: const [RuleAction(type: RuleActionType.setDnd, params: {'enabled': true})],
      );
      h.ruleRepo.saveRule(dndRule);
      final denied = await h.interpreter.dispatchEvent(
        RuleEvent(eventId: 'e_dnd1', type: RuleTriggerType.headphonesConnected, timestamp: now),
        snap,
      );
      expect(denied.single.status, RuleRunStatus.blockedPermission);

      final hGranted = _buildHarness(dndGranted: true);
      hGranted.ruleRepo.saveRule(dndRule);
      final allowed = await hGranted.interpreter.dispatchEvent(
        RuleEvent(eventId: 'e_dnd2', type: RuleTriggerType.headphonesConnected, timestamp: now),
        snap,
      );
      expect(allowed.single.status, RuleRunStatus.executed);
      expect(hGranted.dndStates, [true]);

      // Part 18 routine action reports unavailable_port honestly
      final routineRule = _makeRule(
        id: 'r_routine',
        trigger: RuleTriggerType.alarmDismissed,
        actions: const [RuleAction(type: RuleActionType.startRoutine, params: {'routine_id': 'morning'})],
      );
      h.ruleRepo.saveRule(routineRule);
      final rtRun = await h.interpreter.dispatchEvent(
        RuleEvent(eventId: 'e_rt', type: RuleTriggerType.alarmDismissed, timestamp: now),
        snap,
      );
      expect(rtRun.single.status, RuleRunStatus.unavailablePort);
      expect(rtRun.single.reason, contains('Part 18'));

      // reduce_daily_load action
      final loadRule = _makeRule(
        id: 'r_load',
        trigger: RuleTriggerType.taskOverdue,
        actions: const [RuleAction(type: RuleActionType.reduceDailyLoad, params: {'minutes': 60})],
      );
      h.ruleRepo.saveRule(loadRule);
      final beforeLoad = h.modeService.effectiveMaxDailyLoadMinutes;
      await h.interpreter.dispatchEvent(
        RuleEvent(eventId: 'e_load', type: RuleTriggerType.taskOverdue, timestamp: now),
        snap,
      );
      expect(h.modeService.effectiveMaxDailyLoadMinutes, beforeLoad - 60);

      // Remaining trigger types fire cleanly (weather, dayScore, taskCompleted, habitLogged, place*, calendar*)
      final simpleTriggers = [
        (RuleTriggerType.chargerDisconnected, <String, dynamic>{}, <String, Object?>{}),
        (RuleTriggerType.taskCompleted, <String, dynamic>{}, <String, Object?>{}),
        (RuleTriggerType.habitLogged, <String, dynamic>{}, <String, Object?>{}),
        (RuleTriggerType.weatherCondition, {'condition': 'rain'}, <String, Object?>{'condition': 'rain'}),
        (RuleTriggerType.dayScoreThreshold, {'op': 'lte', 'threshold': 40}, <String, Object?>{'day_score': 30}),
      ];
      for (final (tType, tParams, payload) in simpleTriggers) {
        final r = _makeRule(
          id: 'r_${tType.value}',
          trigger: tType,
          triggerParams: tParams,
          actions: const [RuleAction(type: RuleActionType.showNotification, params: {'title': 'ok'})],
        );
        h.ruleRepo.saveRule(r);
        final res = await h.interpreter.dispatchEvent(
          RuleEvent(eventId: 'evt_${tType.value}', type: tType, payload: payload, timestamp: now),
          snap,
        );
        expect(res.any((x) => x.ruleId == r.id && x.status == RuleRunStatus.executed), isTrue);
      }

      // Deferred / unavailable trigger types
      final placeRule = _makeRule(
        id: 'r_place',
        trigger: RuleTriggerType.placeArrive,
        actions: const [RuleAction(type: RuleActionType.showNotification, params: {'title': 'x'})],
      );
      h.ruleRepo.saveRule(placeRule);
      final pRun = await h.interpreter.dispatchEvent(
        RuleEvent(eventId: 'e_p', type: RuleTriggerType.placeArrive, timestamp: now),
        snap,
      );
      expect(pRun.single.status, RuleRunStatus.unavailablePort);

      final calRule = _makeRule(
        id: 'r_cal',
        trigger: RuleTriggerType.calendarEventStart,
        actions: const [RuleAction(type: RuleActionType.showNotification, params: {'title': 'x'})],
      );
      h.ruleRepo.saveRule(calRule);
      final cRun = await h.interpreter.dispatchEvent(
        RuleEvent(eventId: 'e_c', type: RuleTriggerType.calendarEventStart, timestamp: now),
        snap,
      );
      expect(cRun.single.status, RuleRunStatus.unavailablePort);
    });

    test('Loop detection, depth limit 3, cooldown, daily cap, pause switch & dry-run', () async {
      final h = _buildHarness();
      final t0 = DateTime(2026, 12, 29, 10, 0);
      final snap = RuleEvaluationSnapshot(now: t0, activeModeId: DayBookMode.workId);

      // Indirect cycle: A (modeChanged -> switchMode) <-> B (modeChanged -> switchMode)
      final ruleA = _makeRule(
        id: 'cycle_a',
        trigger: RuleTriggerType.modeChanged,
        actions: const [RuleAction(type: RuleActionType.switchMode, params: {'mode_id': DayBookMode.studyId})],
        cooldownMinutes: 1,
      );
      final ruleB = _makeRule(
        id: 'cycle_b',
        trigger: RuleTriggerType.modeChanged,
        actions: const [RuleAction(type: RuleActionType.switchMode, params: {'mode_id': DayBookMode.workId})],
        cooldownMinutes: 1,
      );
      h.ruleRepo.saveRule(ruleA);
      h.ruleRepo.saveRule(ruleB);

      expect(RuleSchemaValidator.detectCycles(ruleA, [ruleB]), isNotEmpty);

      await h.interpreter.dispatchEvent(
        RuleEvent(eventId: 'root_cycle', type: RuleTriggerType.modeChanged, timestamp: t0),
        snap,
      );
      expect(h.ruleRepo.getRuleRuns().any((r) => r.status == RuleRunStatus.blockedLoop), isTrue);

      // Depth limit: direct dispatch at depth == 3 must be blocked_depth
      final depthRun = await h.interpreter.dispatchEvent(
        RuleEvent(eventId: 'root_depth', type: RuleTriggerType.modeChanged, timestamp: t0.add(const Duration(minutes: 5)), depth: 3),
        RuleEvaluationSnapshot(now: t0.add(const Duration(minutes: 5))),
      );
      expect(depthRun.every((r) => r.status == RuleRunStatus.blockedDepth), isTrue);

      // Cooldown & daily cap
      final h2 = _buildHarness();
      final capped = _makeRule(
        id: 'r_cap',
        trigger: RuleTriggerType.chargerConnected,
        actions: const [RuleAction(type: RuleActionType.showNotification, params: {'title': 'hi'})],
        cooldownMinutes: 30,
        maxRunsPerDay: 2,
      );
      h2.ruleRepo.saveRule(capped);

      final r1 = await h2.interpreter.dispatchEvent(
        RuleEvent(eventId: 'e1', type: RuleTriggerType.chargerConnected, timestamp: t0),
        RuleEvaluationSnapshot(now: t0),
      );
      expect(r1.single.status, RuleRunStatus.executed);

      // Within cooldown (10m < 30m)
      final r2 = await h2.interpreter.dispatchEvent(
        RuleEvent(eventId: 'e2', type: RuleTriggerType.chargerConnected, timestamp: t0.add(const Duration(minutes: 10))),
        RuleEvaluationSnapshot(now: t0.add(const Duration(minutes: 10))),
      );
      expect(r2.single.status, RuleRunStatus.skippedCooldown);

      // After cooldown (35m) -> 2nd run succeeds
      final r3 = await h2.interpreter.dispatchEvent(
        RuleEvent(eventId: 'e3', type: RuleTriggerType.chargerConnected, timestamp: t0.add(const Duration(minutes: 35))),
        RuleEvaluationSnapshot(now: t0.add(const Duration(minutes: 35))),
      );
      expect(r3.single.status, RuleRunStatus.executed);

      // 3rd run same day hits daily cap
      final r4 = await h2.interpreter.dispatchEvent(
        RuleEvent(eventId: 'e4', type: RuleTriggerType.chargerConnected, timestamp: t0.add(const Duration(minutes: 90))),
        RuleEvaluationSnapshot(now: t0.add(const Duration(minutes: 90))),
      );
      expect(r4.single.status, RuleRunStatus.skippedDailyCap);

      // Next day resets cap
      final r5 = await h2.interpreter.dispatchEvent(
        RuleEvent(eventId: 'e5', type: RuleTriggerType.chargerConnected, timestamp: t0.add(const Duration(days: 1))),
        RuleEvaluationSnapshot(now: t0.add(const Duration(days: 1))),
      );
      expect(r5.single.status, RuleRunStatus.executed);

      // Global pause switch
      h2.interpreter.setAutomationsPaused(true);
      final rPaused = await h2.interpreter.dispatchEvent(
        RuleEvent(eventId: 'e6', type: RuleTriggerType.chargerConnected, timestamp: t0.add(const Duration(days: 2))),
        RuleEvaluationSnapshot(now: t0.add(const Duration(days: 2))),
      );
      expect(rPaused.single.status, RuleRunStatus.skippedPaused);

      // Dry-run has zero side effects
      h2.interpreter.setAutomationsPaused(false);
      final runsBefore = h2.ruleRepo.getRuleRuns().length;
      final dry = h2.interpreter.dryRun(
        capped,
        RuleEvaluationSnapshot(now: t0.add(const Duration(days: 3))),
      );
      expect(dry.wouldExecute, isTrue);
      expect(h2.ruleRepo.getRuleRuns().length, runsBefore);
    });
  });

  group('Part 16 — AI Proposal-Only create_rule, Migration v2->v3 & Manifest Policy', () {
    test('AI create_rule ALWAYS proposes and never saves before user confirmation', () async {
      final repo = AppRepository(
        stateStore: InMemoryAppStateStore(),
        seedDemoData: false,
      );
      final validJson = {
        'schema_version': 1,
        'id': 'ai_rule_winddown',
        'name': 'Evening charge wind-down',
        'enabled': true,
        'trigger': {'type': 'charger_connected', 'params': {}},
        'conditions': [
          {'type': 'time_window', 'params': {'start': '20:00', 'end': '23:59'}},
        ],
        'actions': [
          {'type': 'show_notification', 'params': {'title': 'Start wind-down'}},
        ],
        'cooldown_minutes': 120,
        'max_runs_per_day': 1,
      };

      final proposed = await repo.assistantToolEngine.requestToolExecution(
        toolName: 'create_rule',
        arguments: {'rule': validJson},
      );
      expect(proposed.status, ToolCallStatus.proposed);
      expect(proposed.needsConfirmation, isTrue);
      expect(repo.ruleRepository.getRules(), isEmpty);

      final executed = await repo.assistantToolEngine.confirmAndExecute(proposed.id);
      expect(executed.status, ToolCallStatus.executed);
      expect(repo.ruleRepository.getRuleById('ai_rule_winddown'), isNotNull);

      final undone = await repo.assistantToolEngine.undoToolCall(proposed.id);
      expect(undone, isTrue);
      expect(repo.ruleRepository.getRuleById('ai_rule_winddown'), isNull);

      // Invalid proposal rejected immediately
      final bad = await repo.assistantToolEngine.requestToolExecution(
        toolName: 'create_rule',
        arguments: {
          'rule': {...validJson, 'cooldown_minutes': 0},
        },
      );
      expect(bad.status, ToolCallStatus.rejected);
    });

    test('v2 -> v3 atomic migration creates .bak, preserves data, and seeds 7 modes', () async {
      final tempDir = await Directory.systemTemp.createTemp('daybook_part16_test_');
      try {
        final v2Json = jsonEncode({
          'version': 2,
          'settings': {'isBangla': false, 'weekStartDay': 7},
          'areas': LifeArea.defaults(now: DateTime(2026, 12, 1)).map((a) => a.toJson()).toList(),
          'tasks': [],
          'entries': [],
        });
        final stateFile = File('${tempDir.path}/${LocalStorageService.stateFileName}');
        await stateFile.writeAsString(v2Json, flush: true);

        final store = LocalStorageService(directoryOverride: tempDir);
        final repo = AppRepository(stateStore: store, seedDemoData: false);
        final status = await store.loadAppState(repo);

        expect(status, StorageLoadStatus.migrated);
        final bakFile = File('${tempDir.path}/${LocalStorageService.backupFileName}');
        expect(await bakFile.readAsString(), v2Json);
        final migrated = jsonDecode(await stateFile.readAsString()) as Map<String, dynamic>;
        expect(migrated['version'], 3);
        expect(repo.modeRepository.getModes().length, 7);
        expect(DayBookSchemaRegistry.migrationV2ToV3Ddl.length, greaterThanOrEqualTo(8));
      } finally {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      }
    });

    test('AndroidManifest declares ACCESS_NOTIFICATION_POLICY and omits READ_CALENDAR', () async {
      final manifest = await File('android/app/src/main/AndroidManifest.xml').readAsString();
      expect(manifest, contains('android.permission.ACCESS_NOTIFICATION_POLICY'));
      expect(manifest, isNot(contains('android.permission.READ_CALENDAR')));
      expect(manifest, contains('.automation.AutomationReceiver'));
    });
  });

  group('Part 16 — Widget Smoke Tests', () {
    testWidgets('ModesScreen shows Ramadan honest notice and RulesScreen shows kill-switch & 10 templates', (tester) async {
      final h = _buildHarness();

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: ModesScreen(modeService: h.modeService),
        ),
      );
      await tester.tap(find.widgetWithText(ChoiceChip, 'Ramadan'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Ramadan tools not built yet'), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: RulesScreen(interpreter: h.interpreter),
        ),
      );
      expect(find.text('PAUSE ALL AUTOMATIONS'), findsOneWidget);
      expect(find.text('Templates (10)'), findsOneWidget);
      await tester.tap(find.text('Templates (10)'));
      await tester.pumpAndSettle();
      expect(find.text('Study Mode -> Start Focus + DND'), findsOneWidget);

      // DayPageScreen mode chip
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: DayPageScreen(
            repository: h.entries,
            modeService: h.modeService,
            initialDate: DateTime(2026, 12, 29),
          ),
        ),
      );
      expect(find.text('Work'), findsOneWidget);
    });
  });
}
