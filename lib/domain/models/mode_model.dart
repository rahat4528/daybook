import 'package:flutter/material.dart';

enum ModePresetKey {
  work,
  study,
  exam,
  ramadan,
  travel,
  restDay,
  weekend,
}

enum ModeHomeLayout {
  standard,
  focus,
  minimal,
  student;

  String label({bool isBangla = false}) {
    switch (this) {
      case ModeHomeLayout.standard:
        return isBangla ? 'স্ট্যান্ডার্ড' : 'Standard';
      case ModeHomeLayout.focus:
        return isBangla ? 'ফোকাস' : 'Focus';
      case ModeHomeLayout.minimal:
        return isBangla ? 'মিনিমাল' : 'Minimal';
      case ModeHomeLayout.student:
        return isBangla ? 'শিক্ষার্থী' : 'Student';
    }
  }
}

enum ModeSwitchSourceType {
  schedule('schedule'),
  place('place'),
  calendarKeyword('calendar_keyword');

  final String value;
  const ModeSwitchSourceType(this.value);

  static ModeSwitchSourceType fromString(String? raw) {
    return ModeSwitchSourceType.values.firstWhere(
      (e) => e.value == raw || e.name == raw,
      orElse: () => ModeSwitchSourceType.schedule,
    );
  }

  /// Calendar keyword source is deferred to Part 26 (no READ_CALENDAR permission yet).
  bool get isAvailableNow => this == ModeSwitchSourceType.schedule;

  String statusLabel({bool isBangla = false}) {
    switch (this) {
      case ModeSwitchSourceType.schedule:
        return isBangla ? 'সময়সূচী' : 'Schedule';
      case ModeSwitchSourceType.place:
        return isBangla ? 'পার্ট ২০-এ আসছে' : 'Unavailable until Part 20';
      case ModeSwitchSourceType.calendarKeyword:
        return isBangla ? 'পার্ট ২৬-এ আসছে' : 'Coming in Part 26';
    }
  }
}

enum AutoSwitchPolicy {
  ask('ask'),
  autoAllow('auto_allow'),
  autoDeny('auto_deny');

  final String value;
  const AutoSwitchPolicy(this.value);

  static AutoSwitchPolicy fromString(String? raw) {
    return AutoSwitchPolicy.values.firstWhere(
      (e) => e.value == raw || e.name == raw,
      orElse: () => AutoSwitchPolicy.ask,
    );
  }
}

enum HabitExpectation {
  required,
  optional,
  paused;

  String label({bool isBangla = false}) {
    switch (this) {
      case HabitExpectation.required:
        return isBangla ? 'আবশ্যিক' : 'Required';
      case HabitExpectation.optional:
        return isBangla ? 'ঐচ্ছিক' : 'Optional';
      case HabitExpectation.paused:
        return isBangla ? 'বিরতি' : 'Paused';
    }
  }
}

IconData resolveModeIcon(String iconKey) {
  switch (iconKey) {
    case 'work_outline':
      return Icons.work_outline;
    case 'menu_book_outlined':
      return Icons.menu_book_outlined;
    case 'school_outlined':
      return Icons.school_outlined;
    case 'nights_stay_outlined':
      return Icons.nights_stay_outlined;
    case 'flight_takeoff':
      return Icons.flight_takeoff;
    case 'self_improvement':
      return Icons.self_improvement;
    case 'weekend_outlined':
      return Icons.weekend_outlined;
    default:
      return Icons.tune;
  }
}

@immutable
class PlannerParams {
  final int maxDailyLoadMinutes;
  final int bufferMinutes;
  final String wakeTargetHhmm;
  final String sleepTargetHhmm;
  final bool autoApplyStreakFreeze;
  final bool hideOverdueShaming;

  const PlannerParams({
    this.maxDailyLoadMinutes = 360,
    this.bufferMinutes = 10,
    this.wakeTargetHhmm = '06:30',
    this.sleepTargetHhmm = '23:00',
    this.autoApplyStreakFreeze = false,
    this.hideOverdueShaming = false,
  });

  PlannerParams copyWith({
    int? maxDailyLoadMinutes,
    int? bufferMinutes,
    String? wakeTargetHhmm,
    String? sleepTargetHhmm,
    bool? autoApplyStreakFreeze,
    bool? hideOverdueShaming,
  }) =>
      PlannerParams(
        maxDailyLoadMinutes: maxDailyLoadMinutes ?? this.maxDailyLoadMinutes,
        bufferMinutes: bufferMinutes ?? this.bufferMinutes,
        wakeTargetHhmm: wakeTargetHhmm ?? this.wakeTargetHhmm,
        sleepTargetHhmm: sleepTargetHhmm ?? this.sleepTargetHhmm,
        autoApplyStreakFreeze: autoApplyStreakFreeze ?? this.autoApplyStreakFreeze,
        hideOverdueShaming: hideOverdueShaming ?? this.hideOverdueShaming,
      );

  Map<String, dynamic> toJson() => {
        'max_daily_load_minutes': maxDailyLoadMinutes,
        'buffer_minutes': bufferMinutes,
        'wake_target_hhmm': wakeTargetHhmm,
        'sleep_target_hhmm': sleepTargetHhmm,
        'auto_apply_streak_freeze': autoApplyStreakFreeze,
        'hide_overdue_shaming': hideOverdueShaming,
      };

  factory PlannerParams.fromJson(Map<String, dynamic> json) => PlannerParams(
        maxDailyLoadMinutes: (json['max_daily_load_minutes'] ?? json['maxDailyLoadMinutes']) as int? ?? 360,
        bufferMinutes: (json['buffer_minutes'] ?? json['bufferMinutes']) as int? ?? 10,
        wakeTargetHhmm: (json['wake_target_hhmm'] ?? json['wakeTargetHhmm']) as String? ?? '06:30',
        sleepTargetHhmm: (json['sleep_target_hhmm'] ?? json['sleepTargetHhmm']) as String? ?? '23:00',
        autoApplyStreakFreeze: json['auto_apply_streak_freeze'] == true || json['autoApplyStreakFreeze'] == true,
        hideOverdueShaming: json['hide_overdue_shaming'] == true || json['hideOverdueShaming'] == true,
      );
}

@immutable
class AlarmProfile {
  final String? challengeOverride;
  final bool snoozeAllowed;
  final bool timezoneSafe;
  final String ianaTimezone;

  const AlarmProfile({
    this.challengeOverride,
    this.snoozeAllowed = true,
    this.timezoneSafe = false,
    this.ianaTimezone = 'Asia/Dhaka',
  });

  AlarmProfile copyWith({
    String? challengeOverride,
    bool? snoozeAllowed,
    bool? timezoneSafe,
    String? ianaTimezone,
  }) =>
      AlarmProfile(
        challengeOverride: challengeOverride ?? this.challengeOverride,
        snoozeAllowed: snoozeAllowed ?? this.snoozeAllowed,
        timezoneSafe: timezoneSafe ?? this.timezoneSafe,
        ianaTimezone: ianaTimezone ?? this.ianaTimezone,
      );

  Map<String, dynamic> toJson() => {
        'challenge_override': challengeOverride,
        'snooze_allowed': snoozeAllowed,
        'timezone_safe': timezoneSafe,
        'iana_tz': ianaTimezone,
      };

  factory AlarmProfile.fromJson(Map<String, dynamic> json) => AlarmProfile(
        challengeOverride: (json['challenge_override'] ?? json['challengeOverride']) as String?,
        snoozeAllowed: json['snooze_allowed'] == null ? true : json['snooze_allowed'] == true,
        timezoneSafe: json['timezone_safe'] == true || json['timezoneSafe'] == true,
        ianaTimezone: (json['iana_tz'] ?? json['ianaTimezone']) as String? ?? 'Asia/Dhaka',
      );
}

@immutable
class DayBookMode {
  static const String workId = 'mode_work';
  static const String studyId = 'mode_study';
  static const String examId = 'mode_exam';
  static const String ramadanId = 'mode_ramadan';
  static const String travelId = 'mode_travel';
  static const String restDayId = 'mode_rest_day';
  static const String weekendId = 'mode_weekend';

  final String id;
  final String nameEn;
  final String nameBn;
  final ModePresetKey? presetKey;
  final String iconKey;
  final ModeHomeLayout homeLayoutPreset;
  final List<String> allowedNotificationCategories;
  final PlannerParams plannerParams;
  final AlarmProfile alarmProfile;
  final List<String> activeRoutineIds;
  final Map<String, HabitExpectation> habitExpectations;
  final bool isPreset;
  final bool isActive;
  final DateTime createdAt;
  final DateTime updatedAt;

  const DayBookMode({
    required this.id,
    required this.nameEn,
    required this.nameBn,
    this.presetKey,
    this.iconKey = 'tune',
    this.homeLayoutPreset = ModeHomeLayout.standard,
    this.allowedNotificationCategories = const ['alarms', 'tasks', 'critical'],
    this.plannerParams = const PlannerParams(),
    this.alarmProfile = const AlarmProfile(),
    this.activeRoutineIds = const [],
    this.habitExpectations = const {},
    this.isPreset = false,
    this.isActive = false,
    required this.createdAt,
    required this.updatedAt,
  });

  String label({bool isBangla = false}) => isBangla ? nameBn : nameEn;

  /// Per Amendment C: never fake Sehri/Iftar features until Part 10 is completed.
  bool get isRamadanPreset => presetKey == ModePresetKey.ramadan;

  static List<DayBookMode> presets({DateTime? now}) {
    final ts = now ?? DateTime.now();
    return [
      DayBookMode(
        id: workId,
        nameEn: 'Work',
        nameBn: 'কাজ',
        presetKey: ModePresetKey.work,
        iconKey: 'work_outline',
        homeLayoutPreset: ModeHomeLayout.focus,
        allowedNotificationCategories: const ['alarms', 'critical', 'focus'],
        plannerParams: const PlannerParams(
          maxDailyLoadMinutes: 360,
          bufferMinutes: 10,
          wakeTargetHhmm: '06:30',
          sleepTargetHhmm: '23:00',
        ),
        isPreset: true,
        isActive: true,
        createdAt: ts,
        updatedAt: ts,
      ),
      DayBookMode(
        id: studyId,
        nameEn: 'Study',
        nameBn: 'পড়াশোনা',
        presetKey: ModePresetKey.study,
        iconKey: 'menu_book_outlined',
        homeLayoutPreset: ModeHomeLayout.student,
        allowedNotificationCategories: const ['alarms', 'critical', 'study'],
        plannerParams: const PlannerParams(
          maxDailyLoadMinutes: 300,
          bufferMinutes: 15,
          wakeTargetHhmm: '06:30',
          sleepTargetHhmm: '23:00',
        ),
        isPreset: true,
        createdAt: ts,
        updatedAt: ts,
      ),
      DayBookMode(
        id: examId,
        nameEn: 'Exam',
        nameBn: 'পরীক্ষা',
        presetKey: ModePresetKey.exam,
        iconKey: 'school_outlined',
        homeLayoutPreset: ModeHomeLayout.student,
        allowedNotificationCategories: const ['alarms', 'critical'],
        plannerParams: const PlannerParams(
          maxDailyLoadMinutes: 420,
          bufferMinutes: 15,
          wakeTargetHhmm: '06:00',
          sleepTargetHhmm: '23:30',
        ),
        alarmProfile: const AlarmProfile(challengeOverride: 'math', snoozeAllowed: false),
        isPreset: true,
        createdAt: ts,
        updatedAt: ts,
      ),
      DayBookMode(
        id: ramadanId,
        nameEn: 'Ramadan',
        nameBn: 'রমজান',
        presetKey: ModePresetKey.ramadan,
        iconKey: 'nights_stay_outlined',
        homeLayoutPreset: ModeHomeLayout.minimal,
        allowedNotificationCategories: const ['alarms', 'critical'],
        plannerParams: const PlannerParams(
          maxDailyLoadMinutes: 240,
          bufferMinutes: 20,
          wakeTargetHhmm: '04:30',
          sleepTargetHhmm: '22:30',
          hideOverdueShaming: true,
        ),
        isPreset: true,
        createdAt: ts,
        updatedAt: ts,
      ),
      DayBookMode(
        id: travelId,
        nameEn: 'Travel',
        nameBn: 'ভ্রমণ',
        presetKey: ModePresetKey.travel,
        iconKey: 'flight_takeoff',
        homeLayoutPreset: ModeHomeLayout.minimal,
        allowedNotificationCategories: const ['alarms', 'critical', 'travel'],
        plannerParams: const PlannerParams(
          maxDailyLoadMinutes: 180,
          bufferMinutes: 20,
          wakeTargetHhmm: '07:00',
          sleepTargetHhmm: '23:30',
          autoApplyStreakFreeze: true,
        ),
        alarmProfile: const AlarmProfile(timezoneSafe: true, ianaTimezone: 'UTC'),
        isPreset: true,
        createdAt: ts,
        updatedAt: ts,
      ),
      DayBookMode(
        id: restDayId,
        nameEn: 'Rest day',
        nameBn: 'বিশ্রামের দিন',
        presetKey: ModePresetKey.restDay,
        iconKey: 'self_improvement',
        homeLayoutPreset: ModeHomeLayout.minimal,
        allowedNotificationCategories: const ['alarms', 'critical'],
        plannerParams: const PlannerParams(
          maxDailyLoadMinutes: 120,
          bufferMinutes: 20,
          wakeTargetHhmm: '08:00',
          sleepTargetHhmm: '23:00',
          autoApplyStreakFreeze: true,
          hideOverdueShaming: true,
        ),
        isPreset: true,
        createdAt: ts,
        updatedAt: ts,
      ),
      DayBookMode(
        id: weekendId,
        nameEn: 'Weekend',
        nameBn: 'সাপ্তাহিক ছুটি',
        presetKey: ModePresetKey.weekend,
        iconKey: 'weekend_outlined',
        homeLayoutPreset: ModeHomeLayout.standard,
        allowedNotificationCategories: const ['alarms', 'critical', 'social'],
        plannerParams: const PlannerParams(
          maxDailyLoadMinutes: 180,
          bufferMinutes: 15,
          wakeTargetHhmm: '08:00',
          sleepTargetHhmm: '23:30',
          hideOverdueShaming: true,
        ),
        isPreset: true,
        createdAt: ts,
        updatedAt: ts,
      ),
    ];
  }

  DayBookMode copyWith({
    String? id,
    String? nameEn,
    String? nameBn,
    ModePresetKey? presetKey,
    String? iconKey,
    ModeHomeLayout? homeLayoutPreset,
    List<String>? allowedNotificationCategories,
    PlannerParams? plannerParams,
    AlarmProfile? alarmProfile,
    List<String>? activeRoutineIds,
    Map<String, HabitExpectation>? habitExpectations,
    bool? isPreset,
    bool? isActive,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) =>
      DayBookMode(
        id: id ?? this.id,
        nameEn: nameEn ?? this.nameEn,
        nameBn: nameBn ?? this.nameBn,
        presetKey: presetKey ?? this.presetKey,
        iconKey: iconKey ?? this.iconKey,
        homeLayoutPreset: homeLayoutPreset ?? this.homeLayoutPreset,
        allowedNotificationCategories: allowedNotificationCategories ?? this.allowedNotificationCategories,
        plannerParams: plannerParams ?? this.plannerParams,
        alarmProfile: alarmProfile ?? this.alarmProfile,
        activeRoutineIds: activeRoutineIds ?? this.activeRoutineIds,
        habitExpectations: habitExpectations ?? this.habitExpectations,
        isPreset: isPreset ?? this.isPreset,
        isActive: isActive ?? this.isActive,
        createdAt: createdAt ?? this.createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name_en': nameEn,
        'name_bn': nameBn,
        'preset_key': presetKey?.name,
        'icon_key': iconKey,
        'home_layout_preset': homeLayoutPreset.name,
        'allowed_notification_categories_json': allowedNotificationCategories,
        'planner_params_json': plannerParams.toJson(),
        'alarm_profile_json': alarmProfile.toJson(),
        'active_routine_ids_json': activeRoutineIds,
        'habit_expectations_json': habitExpectations.map((k, v) => MapEntry(k, v.name)),
        'is_preset': isPreset,
        'is_active': isActive,
        'created_at': createdAt.toIso8601String(),
        'updated_at': updatedAt.toIso8601String(),
      };

  factory DayBookMode.fromJson(Map<String, dynamic> json) {
    final presetRaw = json['preset_key'] as String?;
    final preset = presetRaw == null
        ? null
        : ModePresetKey.values.cast<ModePresetKey?>().firstWhere(
              (e) => e?.name == presetRaw,
              orElse: () => null,
            );
    final rawHabitMap = (json['habit_expectations_json'] as Map?) ?? const {};
    final habitMap = <String, HabitExpectation>{};
    for (final entry in rawHabitMap.entries) {
      habitMap[entry.key.toString()] = HabitExpectation.values.firstWhere(
        (e) => e.name == entry.value.toString(),
        orElse: () => HabitExpectation.required,
      );
    }

    return DayBookMode(
      id: json['id'] as String,
      nameEn: json['name_en'] as String? ?? 'Mode',
      nameBn: json['name_bn'] as String? ?? json['name_en'] as String? ?? 'মোড',
      presetKey: preset,
      iconKey: json['icon_key'] as String? ?? 'tune',
      homeLayoutPreset: ModeHomeLayout.values.firstWhere(
        (e) => e.name == json['home_layout_preset'],
        orElse: () => ModeHomeLayout.standard,
      ),
      allowedNotificationCategories:
          (json['allowed_notification_categories_json'] as List<dynamic>? ?? ['alarms', 'critical'])
              .map((e) => e.toString())
              .toList(),
      plannerParams: json['planner_params_json'] is Map
          ? PlannerParams.fromJson(Map<String, dynamic>.from(json['planner_params_json'] as Map))
          : const PlannerParams(),
      alarmProfile: json['alarm_profile_json'] is Map
          ? AlarmProfile.fromJson(Map<String, dynamic>.from(json['alarm_profile_json'] as Map))
          : const AlarmProfile(),
      activeRoutineIds:
          (json['active_routine_ids_json'] as List<dynamic>? ?? const []).map((e) => e.toString()).toList(),
      habitExpectations: habitMap,
      isPreset: json['is_preset'] == true || json['is_preset'] == 1,
      isActive: json['is_active'] == true || json['is_active'] == 1,
      createdAt: DateTime.tryParse((json['created_at'] ?? '').toString()) ?? DateTime.now(),
      updatedAt: DateTime.tryParse((json['updated_at'] ?? '').toString()) ?? DateTime.now(),
    );
  }
}

@immutable
class ModeSchedule {
  static const int maxConfirmationPrompts = 3;

  final String id;
  final String modeId;
  final ModeSwitchSourceType sourceType;
  final int? startMinute; // 0..1439
  final int? endMinute; // 0..1439
  final List<int> days; // 1=Mon .. 7=Sun
  final String? placeId; // reserved for Part 20
  final String? calendarKeyword; // deferred to Part 26
  final String? ianaTimezone;
  final int autoSwitchConfirmCount;
  final AutoSwitchPolicy autoSwitchPolicy;
  final bool enabled;
  final int priority;

  const ModeSchedule({
    required this.id,
    required this.modeId,
    required this.sourceType,
    this.startMinute,
    this.endMinute,
    this.days = const [1, 2, 3, 4, 5, 6, 7],
    this.placeId,
    this.calendarKeyword,
    this.ianaTimezone,
    this.autoSwitchConfirmCount = 0,
    this.autoSwitchPolicy = AutoSwitchPolicy.ask,
    this.enabled = true,
    this.priority = 0,
  });

  int get remainingConfirmPrompts =>
      (maxConfirmationPrompts - autoSwitchConfirmCount).clamp(0, maxConfirmationPrompts);

  ModeSchedule copyWith({
    String? id,
    String? modeId,
    ModeSwitchSourceType? sourceType,
    int? startMinute,
    int? endMinute,
    List<int>? days,
    String? placeId,
    String? calendarKeyword,
    String? ianaTimezone,
    int? autoSwitchConfirmCount,
    AutoSwitchPolicy? autoSwitchPolicy,
    bool? enabled,
    int? priority,
  }) =>
      ModeSchedule(
        id: id ?? this.id,
        modeId: modeId ?? this.modeId,
        sourceType: sourceType ?? this.sourceType,
        startMinute: startMinute ?? this.startMinute,
        endMinute: endMinute ?? this.endMinute,
        days: days ?? this.days,
        placeId: placeId ?? this.placeId,
        calendarKeyword: calendarKeyword ?? this.calendarKeyword,
        ianaTimezone: ianaTimezone ?? this.ianaTimezone,
        autoSwitchConfirmCount: autoSwitchConfirmCount ?? this.autoSwitchConfirmCount,
        autoSwitchPolicy: autoSwitchPolicy ?? this.autoSwitchPolicy,
        enabled: enabled ?? this.enabled,
        priority: priority ?? this.priority,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'mode_id': modeId,
        'source_type': sourceType.value,
        'start_minute': startMinute,
        'end_minute': endMinute,
        'days_json': days,
        'place_id': placeId,
        'calendar_keyword': calendarKeyword,
        'iana_timezone': ianaTimezone,
        'auto_switch_confirm_count': autoSwitchConfirmCount,
        'auto_switch_policy': autoSwitchPolicy.value,
        'enabled': enabled,
        'priority': priority,
      };

  factory ModeSchedule.fromJson(Map<String, dynamic> json) => ModeSchedule(
        id: json['id'] as String,
        modeId: json['mode_id'] as String,
        sourceType: ModeSwitchSourceType.fromString(json['source_type'] as String?),
        startMinute: json['start_minute'] as int?,
        endMinute: json['end_minute'] as int?,
        days: (json['days_json'] as List<dynamic>? ?? [1, 2, 3, 4, 5, 6, 7])
            .map((e) => (e as num).toInt())
            .toList(),
        placeId: json['place_id'] as String?,
        calendarKeyword: json['calendar_keyword'] as String?,
        ianaTimezone: json['iana_timezone'] as String?,
        autoSwitchConfirmCount: json['auto_switch_confirm_count'] as int? ?? 0,
        autoSwitchPolicy: AutoSwitchPolicy.fromString(json['auto_switch_policy'] as String?),
        enabled: json['enabled'] == null || json['enabled'] == true || json['enabled'] == 1,
        priority: json['priority'] as int? ?? 0,
      );
}
