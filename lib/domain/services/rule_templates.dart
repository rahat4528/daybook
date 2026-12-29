import '../models/automation_rule.dart';
import '../models/mode_model.dart';

/// 10 bilingual starter templates for Part 16 Automations.
/// Every template passes [RuleSchemaValidator.validate] with mandatory cooldown & daily cap.
class RuleTemplates {
  const RuleTemplates._();

  static List<AutomationRule> all({DateTime? now}) {
    final ts = now ?? DateTime.now();
    return [
      AutomationRule(
        id: 'tpl_study_focus_lock',
        name: 'Study Mode -> Start Focus + DND',
        nameBn: 'পড়াশোনার মোডে ফোকাস ও DND চালু',
        trigger: const RuleTrigger(type: RuleTriggerType.modeChanged),
        conditions: const [
          RuleCondition(type: RuleConditionType.mode, params: {'op': 'in', 'mode_ids': [DayBookMode.studyId]}),
        ],
        actions: const [
          RuleAction(type: RuleActionType.startFocus, params: {'minutes': 45}),
          RuleAction(type: RuleActionType.setDnd, params: {'enabled': true}),
        ],
        cooldownMinutes: 60,
        maxRunsPerDay: 4,
        createdBy: 'template',
        createdAt: ts,
        updatedAt: ts,
      ),
      AutomationRule(
        id: 'tpl_exam_week_mode',
        name: 'Exam Mode -> Open Planner',
        nameBn: 'পরীক্ষা মোডে প্ল্যানার খুলুন',
        trigger: const RuleTrigger(type: RuleTriggerType.schedule, params: {'time': '08:00'}),
        conditions: const [
          RuleCondition(type: RuleConditionType.mode, params: {'op': 'in', 'mode_ids': [DayBookMode.examId]}),
        ],
        actions: const [
          RuleAction(type: RuleActionType.showNotification, params: {'title': 'Exam sprint ready'}),
          RuleAction(type: RuleActionType.openScreen, params: {'screen': 'planner'}),
        ],
        cooldownMinutes: 360,
        maxRunsPerDay: 1,
        createdBy: 'template',
        createdAt: ts,
        updatedAt: ts,
      ),
      AutomationRule(
        id: 'tpl_rest_day_protection',
        name: 'Rest Day -> Cap Planned Load',
        nameBn: 'বিশ্রামের দিনে কাজের চাপ কমান',
        trigger: const RuleTrigger(type: RuleTriggerType.modeChanged),
        conditions: const [
          RuleCondition(type: RuleConditionType.mode, params: {'op': 'in', 'mode_ids': [DayBookMode.restDayId]}),
        ],
        actions: const [
          RuleAction(type: RuleActionType.reduceDailyLoad, params: {'minutes': 120}),
          RuleAction(type: RuleActionType.logEntry, params: {'text': 'Rest day load cap applied.'}),
        ],
        cooldownMinutes: 240,
        maxRunsPerDay: 1,
        createdBy: 'template',
        createdAt: ts,
        updatedAt: ts,
      ),
      AutomationRule(
        id: 'tpl_night_charge_winddown',
        name: 'Night Charge -> Wind-Down',
        nameBn: 'রাতে চার্জ দিলে বিশ্রাম মোড',
        trigger: const RuleTrigger(type: RuleTriggerType.chargerConnected),
        conditions: const [
          RuleCondition(type: RuleConditionType.timeWindow, params: {'start': '21:30', 'end': '02:00'}),
        ],
        actions: const [
          RuleAction(type: RuleActionType.switchMode, params: {'mode_id': DayBookMode.restDayId}),
          RuleAction(type: RuleActionType.showNotification, params: {'title': 'Wind-down started'}),
        ],
        cooldownMinutes: 180,
        maxRunsPerDay: 1,
        createdBy: 'template',
        createdAt: ts,
        updatedAt: ts,
      ),
      AutomationRule(
        id: 'tpl_morning_alarm_focus',
        name: 'Alarm Dismissed -> 25m Focus',
        nameBn: 'অ্যালার্ম বন্ধ হলে ২৫মি. ফোকাস',
        trigger: const RuleTrigger(type: RuleTriggerType.alarmDismissed),
        conditions: const [
          RuleCondition(type: RuleConditionType.timeWindow, params: {'start': '05:00', 'end': '10:00'}),
        ],
        actions: const [
          RuleAction(type: RuleActionType.startFocus, params: {'minutes': 25}),
          RuleAction(type: RuleActionType.logEntry, params: {'text': 'Morning wake quest -> focus started.'}),
        ],
        cooldownMinutes: 120,
        maxRunsPerDay: 1,
        createdBy: 'template',
        createdAt: ts,
        updatedAt: ts,
      ),
      AutomationRule(
        id: 'tpl_overdue_load_relief',
        name: 'Task Overdue -> Reduce Load',
        nameBn: 'কাজের সময় পেরোলে লোড কমান',
        trigger: const RuleTrigger(type: RuleTriggerType.taskOverdue),
        conditions: const [
          RuleCondition(type: RuleConditionType.mode, params: {'op': 'not_in', 'mode_ids': [DayBookMode.examId]}),
        ],
        actions: const [
          RuleAction(type: RuleActionType.reduceDailyLoad, params: {'minutes': 60}),
          RuleAction(type: RuleActionType.showNotification, params: {'title': 'Shifted load to keep pace'}),
        ],
        cooldownMinutes: 180,
        maxRunsPerDay: 2,
        createdBy: 'template',
        createdAt: ts,
        updatedAt: ts,
      ),
      AutomationRule(
        id: 'tpl_rain_indoor_shift',
        name: 'Rainy Weather -> Indoor Plan',
        nameBn: 'বৃষ্টি হলে ঘরের কাজের রিমাইন্ডার',
        trigger: const RuleTrigger(type: RuleTriggerType.weatherCondition, params: {'condition': 'rain'}),
        conditions: const [
          RuleCondition(type: RuleConditionType.timeWindow, params: {'start': '08:00', 'end': '20:00'}),
        ],
        actions: const [
          RuleAction(type: RuleActionType.showNotification, params: {'title': 'Rain forecast: review indoor tasks'}),
          RuleAction(type: RuleActionType.openScreen, params: {'screen': 'tasks'}),
        ],
        cooldownMinutes: 240,
        maxRunsPerDay: 2,
        createdBy: 'template',
        createdAt: ts,
        updatedAt: ts,
      ),
      AutomationRule(
        id: 'tpl_low_battery_notice',
        name: 'Unplugged Low Battery -> Save Energy',
        nameBn: 'কম ব্যাটারিতে সতর্কবার্তা',
        trigger: const RuleTrigger(type: RuleTriggerType.chargerDisconnected),
        conditions: const [
          RuleCondition(type: RuleConditionType.batteryLevel, params: {'op': 'lte', 'percent': 25}),
        ],
        actions: const [
          RuleAction(type: RuleActionType.showNotification, params: {'title': 'Battery low: keep focus light'}),
        ],
        cooldownMinutes: 120,
        maxRunsPerDay: 3,
        createdBy: 'template',
        createdAt: ts,
        updatedAt: ts,
      ),
      AutomationRule(
        id: 'tpl_low_dayscore_checkin',
        name: 'Low Day Score -> Gentle Check-In',
        nameBn: 'কম দিন স্কোরে সহায়ক চেক-ইন',
        trigger: const RuleTrigger(type: RuleTriggerType.dayScoreThreshold, params: {'op': 'lte', 'threshold': 40}),
        conditions: const [
          RuleCondition(type: RuleConditionType.timeWindow, params: {'start': '18:00', 'end': '22:30'}),
        ],
        actions: const [
          RuleAction(type: RuleActionType.createTask, params: {'title': 'Pick 1 quick win for tomorrow', 'minutes': 15}),
        ],
        cooldownMinutes: 360,
        maxRunsPerDay: 1,
        createdBy: 'template',
        createdAt: ts,
        updatedAt: ts,
      ),
      AutomationRule(
        id: 'tpl_weekend_reset',
        name: 'Friday Morning -> Weekend Mode',
        nameBn: 'শুক্রবার সকালে সাপ্তাহিক ছুটি মোড',
        trigger: const RuleTrigger(type: RuleTriggerType.schedule, params: {'time': '09:00'}),
        conditions: const [
          RuleCondition(type: RuleConditionType.weekday, params: {'days': [DateTime.friday]}),
        ],
        actions: const [
          RuleAction(type: RuleActionType.switchMode, params: {'mode_id': DayBookMode.weekendId}),
          RuleAction(type: RuleActionType.showNotification, params: {'title': 'Weekend mode active'}),
        ],
        cooldownMinutes: 720,
        maxRunsPerDay: 1,
        createdBy: 'template',
        createdAt: ts,
        updatedAt: ts,
      ),
    ];
  }
}
