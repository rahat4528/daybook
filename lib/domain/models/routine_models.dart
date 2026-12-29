import 'dart:math';

import 'package:flutter/foundation.dart';

enum RoutineTemplateKey {
  morning('morning'),
  studyStart('study_start'),
  shutdown('shutdown'),
  windDown('wind_down'),
  custom('custom');

  final String value;
  const RoutineTemplateKey(this.value);

  static RoutineTemplateKey fromString(String? raw) =>
      RoutineTemplateKey.values.firstWhere(
        (e) => e.value == raw,
        orElse: () => RoutineTemplateKey.custom,
      );
}

enum RoutineRunStatus {
  running('running'),
  paused('paused'),
  completed('completed'),
  cancelled('cancelled');

  final String value;
  const RoutineRunStatus(this.value);

  static RoutineRunStatus fromString(String? raw) =>
      RoutineRunStatus.values.firstWhere(
        (e) => e.value == raw,
        orElse: () => RoutineRunStatus.paused,
      );
}

@immutable
class RoutineStepModel {
  final String id;
  final String routineId;
  final int sortOrder;
  final String title;
  final String? titleBn;
  final int durationSeconds;
  final bool isEssential; // Kept in adaptive "short version" when running late.
  final bool playSound;
  final bool playHaptic;

  const RoutineStepModel({
    required this.id,
    required this.routineId,
    required this.sortOrder,
    required this.title,
    this.titleBn,
    required this.durationSeconds,
    this.isEssential = true,
    this.playSound = false,
    this.playHaptic = true,
  });

  String label({bool isBangla = false}) =>
      (isBangla && titleBn != null && titleBn!.isNotEmpty) ? titleBn! : title;

  Map<String, dynamic> toJson() => {
        'id': id,
        'routineId': routineId,
        'sortOrder': sortOrder,
        'title': title,
        'titleBn': titleBn,
        'durationSeconds': durationSeconds,
        'isEssential': isEssential,
        'playSound': playSound,
        'playHaptic': playHaptic,
      };

  factory RoutineStepModel.fromJson(Map<String, dynamic> json) =>
      RoutineStepModel(
        id: json['id'] as String,
        routineId: json['routineId'] as String? ?? '',
        sortOrder: (json['sortOrder'] as num?)?.toInt() ?? 0,
        title: json['title'] as String? ?? '',
        titleBn: json['titleBn'] as String?,
        durationSeconds: ((json['durationSeconds'] as num?)?.toInt() ?? 60).clamp(10, 7200),
        isEssential: json['isEssential'] != false,
        playSound: json['playSound'] == true,
        playHaptic: json['playHaptic'] != false,
      );
}

@immutable
class RoutineModel {
  final String id;
  final String name;
  final String? nameBn;
  final RoutineTemplateKey templateKey;
  final int currentStreak;
  final int longestStreak;
  final String? lastCompletedDayKey;
  final DateTime updatedAt;

  const RoutineModel({
    required this.id,
    required this.name,
    this.nameBn,
    this.templateKey = RoutineTemplateKey.custom,
    this.currentStreak = 0,
    this.longestStreak = 0,
    this.lastCompletedDayKey,
    required this.updatedAt,
  });

  String label({bool isBangla = false}) =>
      (isBangla && nameBn != null && nameBn!.isNotEmpty) ? nameBn! : name;

  RoutineModel copyWith({
    String? name,
    String? nameBn,
    int? currentStreak,
    int? longestStreak,
    String? lastCompletedDayKey,
    DateTime? updatedAt,
  }) =>
      RoutineModel(
        id: id,
        name: name ?? this.name,
        nameBn: nameBn ?? this.nameBn,
        templateKey: templateKey,
        currentStreak: currentStreak ?? this.currentStreak,
        longestStreak: longestStreak ?? this.longestStreak,
        lastCompletedDayKey: lastCompletedDayKey ?? this.lastCompletedDayKey,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'nameBn': nameBn,
        'templateKey': templateKey.value,
        'currentStreak': currentStreak,
        'longestStreak': longestStreak,
        'lastCompletedDayKey': lastCompletedDayKey,
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory RoutineModel.fromJson(Map<String, dynamic> json) => RoutineModel(
        id: json['id'] as String,
        name: json['name'] as String? ?? '',
        nameBn: json['nameBn'] as String?,
        templateKey: RoutineTemplateKey.fromString(json['templateKey'] as String?),
        currentStreak: (json['currentStreak'] as num?)?.toInt() ?? 0,
        longestStreak: (json['longestStreak'] as num?)?.toInt() ?? 0,
        lastCompletedDayKey: json['lastCompletedDayKey'] as String?,
        updatedAt: DateTime.parse(json['updatedAt'] as String),
      );
}

@immutable
class RoutineStepActual {
  final String stepId;
  final String title;
  final int plannedSeconds;
  final int actualSeconds;
  final bool skipped;

  const RoutineStepActual({
    required this.stepId,
    required this.title,
    required this.plannedSeconds,
    required this.actualSeconds,
    this.skipped = false,
  });

  Map<String, dynamic> toJson() => {
        'stepId': stepId,
        'title': title,
        'plannedSeconds': plannedSeconds,
        'actualSeconds': actualSeconds,
        'skipped': skipped,
      };

  factory RoutineStepActual.fromJson(Map<String, dynamic> json) =>
      RoutineStepActual(
        stepId: json['stepId'] as String? ?? '',
        title: json['title'] as String? ?? '',
        plannedSeconds: (json['plannedSeconds'] as num?)?.toInt() ?? 0,
        actualSeconds: (json['actualSeconds'] as num?)?.toInt() ?? 0,
        skipped: json['skipped'] == true,
      );
}

/// Persisted execution record (`routine_runs` table) enabling interruption/process-death resume.
@immutable
class RoutineRunModel {
  final String id;
  final String routineId;
  final String routineName;
  final String triggerSource; // 'manual' | 'wake_quest' | 'mode' | 'automation'
  final bool shortVersion;
  final RoutineRunStatus status;
  final List<RoutineStepModel> activeSteps;
  final int currentStepIndex;
  final int remainingStepSeconds;
  final int elapsedCurrentStepSeconds;
  final List<RoutineStepActual> stepActuals;
  final DateTime startedAt;
  final DateTime lastTickAt;
  final DateTime? endedAt;

  const RoutineRunModel({
    required this.id,
    required this.routineId,
    required this.routineName,
    this.triggerSource = 'manual',
    this.shortVersion = false,
    required this.status,
    required this.activeSteps,
    required this.currentStepIndex,
    required this.remainingStepSeconds,
    this.elapsedCurrentStepSeconds = 0,
    this.stepActuals = const [],
    required this.startedAt,
    required this.lastTickAt,
    this.endedAt,
  });

  RoutineStepModel? get currentStep =>
      (currentStepIndex >= 0 && currentStepIndex < activeSteps.length)
          ? activeSteps[currentStepIndex]
          : null;

  RoutineRunModel copyWith({
    RoutineRunStatus? status,
    int? currentStepIndex,
    int? remainingStepSeconds,
    int? elapsedCurrentStepSeconds,
    List<RoutineStepActual>? stepActuals,
    DateTime? lastTickAt,
    DateTime? endedAt,
  }) =>
      RoutineRunModel(
        id: id,
        routineId: routineId,
        routineName: routineName,
        triggerSource: triggerSource,
        shortVersion: shortVersion,
        status: status ?? this.status,
        activeSteps: activeSteps,
        currentStepIndex: currentStepIndex ?? this.currentStepIndex,
        remainingStepSeconds: remainingStepSeconds ?? this.remainingStepSeconds,
        elapsedCurrentStepSeconds:
            elapsedCurrentStepSeconds ?? this.elapsedCurrentStepSeconds,
        stepActuals: stepActuals ?? this.stepActuals,
        startedAt: startedAt,
        lastTickAt: lastTickAt ?? this.lastTickAt,
        endedAt: endedAt ?? this.endedAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'routineId': routineId,
        'routineName': routineName,
        'triggerSource': triggerSource,
        'shortVersion': shortVersion,
        'status': status.value,
        'activeSteps': activeSteps.map((s) => s.toJson()).toList(),
        'currentStepIndex': currentStepIndex,
        'remainingStepSeconds': remainingStepSeconds,
        'elapsedCurrentStepSeconds': elapsedCurrentStepSeconds,
        'stepActuals': stepActuals.map((a) => a.toJson()).toList(),
        'startedAt': startedAt.toIso8601String(),
        'lastTickAt': lastTickAt.toIso8601String(),
        'endedAt': endedAt?.toIso8601String(),
      };

  factory RoutineRunModel.fromJson(Map<String, dynamic> json) => RoutineRunModel(
        id: json['id'] as String,
        routineId: json['routineId'] as String? ?? '',
        routineName: json['routineName'] as String? ?? '',
        triggerSource: json['triggerSource'] as String? ?? 'manual',
        shortVersion: json['shortVersion'] == true,
        status: RoutineRunStatus.fromString(json['status'] as String?),
        activeSteps: (json['activeSteps'] as List?)
                ?.map((e) => RoutineStepModel.fromJson(Map<String, dynamic>.from(e as Map)))
                .toList() ??
            const [],
        currentStepIndex: (json['currentStepIndex'] as num?)?.toInt() ?? 0,
        remainingStepSeconds: (json['remainingStepSeconds'] as num?)?.toInt() ?? 0,
        elapsedCurrentStepSeconds:
            (json['elapsedCurrentStepSeconds'] as num?)?.toInt() ?? 0,
        stepActuals: (json['stepActuals'] as List?)
                ?.map((e) => RoutineStepActual.fromJson(Map<String, dynamic>.from(e as Map)))
                .toList() ??
            const [],
        startedAt: DateTime.parse(json['startedAt'] as String),
        lastTickAt: DateTime.parse(json['lastTickAt'] as String),
        endedAt: json['endedAt'] != null
            ? DateTime.parse(json['endedAt'] as String)
            : null,
      );
}

@immutable
class NightstandSettings {
  final double brightness; // 0.08..1.0 (dim lime opacity)
  final bool showTomorrowsFirstTask;
  final bool screenOnOnlyWhileCharging;
  final String sleepSoundscape; // 'none' | 'rain' | 'brown_noise' | 'fan'
  final int fadeOutMinutes; // 15 | 30 | 45 | 60
  final List<String> windDownChecklist;

  const NightstandSettings({
    this.brightness = 0.4,
    this.showTomorrowsFirstTask = true,
    this.screenOnOnlyWhileCharging = true,
    this.sleepSoundscape = 'none',
    this.fadeOutMinutes = 30,
    this.windDownChecklist = const [
      'Phone on silent / DND',
      'Alarm verified',
      'Glass of water beside bed',
      'Lights dimmed',
    ],
  });

  NightstandSettings copyWith({
    double? brightness,
    bool? showTomorrowsFirstTask,
    bool? screenOnOnlyWhileCharging,
    String? sleepSoundscape,
    int? fadeOutMinutes,
    List<String>? windDownChecklist,
  }) =>
      NightstandSettings(
        brightness: (brightness ?? this.brightness).clamp(0.08, 1.0),
        showTomorrowsFirstTask:
            showTomorrowsFirstTask ?? this.showTomorrowsFirstTask,
        screenOnOnlyWhileCharging:
            screenOnOnlyWhileCharging ?? this.screenOnOnlyWhileCharging,
        sleepSoundscape: sleepSoundscape ?? this.sleepSoundscape,
        fadeOutMinutes: (fadeOutMinutes ?? this.fadeOutMinutes).clamp(5, 180),
        windDownChecklist: windDownChecklist ?? this.windDownChecklist,
      );

  /// Smooth OLED burn-in prevention shift that moves the clock every minute.
  static ({double dx, double dy}) burnInOffsetForMinute(int minuteOfDay) {
    final angle = (minuteOfDay % 60) * (2 * pi / 60.0);
    return (
      dx: sin(angle) * 20.0,
      dy: cos(angle * 2.0) * 28.0,
    );
  }

  Map<String, dynamic> toJson() => {
        'brightness': brightness,
        'showTomorrowsFirstTask': showTomorrowsFirstTask,
        'screenOnOnlyWhileCharging': screenOnOnlyWhileCharging,
        'sleepSoundscape': sleepSoundscape,
        'fadeOutMinutes': fadeOutMinutes,
        'windDownChecklist': windDownChecklist,
      };

  factory NightstandSettings.fromJson(Map<String, dynamic> json) =>
      NightstandSettings(
        brightness: ((json['brightness'] as num?)?.toDouble() ?? 0.4).clamp(0.08, 1.0),
        showTomorrowsFirstTask: json['showTomorrowsFirstTask'] != false,
        screenOnOnlyWhileCharging: json['screenOnOnlyWhileCharging'] != false,
        sleepSoundscape: json['sleepSoundscape'] as String? ?? 'none',
        fadeOutMinutes: ((json['fadeOutMinutes'] as num?)?.toInt() ?? 30).clamp(5, 180),
        windDownChecklist: (json['windDownChecklist'] as List?)
                ?.map((e) => e.toString())
                .toList() ??
            const [],
      );
}
