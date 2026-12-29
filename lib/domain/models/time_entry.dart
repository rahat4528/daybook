import 'package:flutter/foundation.dart';

/// How a [TimeEntry] was recorded.
enum TimeEntrySource {
  timer('timer'),
  focus('focus'),
  manual('manual');

  final String value;
  const TimeEntrySource(this.value);

  static TimeEntrySource fromString(String? raw) => TimeEntrySource.values.firstWhere(
        (e) => e.value == raw,
        orElse: () => TimeEntrySource.manual,
      );

  String label({bool isBangla = false}) {
    switch (this) {
      case TimeEntrySource.timer:
        return isBangla ? 'টাইমার' : 'Timer';
      case TimeEntrySource.focus:
        return isBangla ? 'ফোকাস সেশন' : 'Focus';
      case TimeEntrySource.manual:
        return isBangla ? 'ম্যানুয়াল' : 'Manual';
    }
  }
}

/// Task size bucket used for estimate calibration grouping.
enum TimeSizeBucket {
  small('small'), // <= 20 min
  medium('medium'), // 21..45 min
  large('large'); // > 45 min

  final String value;
  const TimeSizeBucket(this.value);

  static TimeSizeBucket fromEstimateMinutes(int estimatedMinutes) {
    if (estimatedMinutes <= 20) return TimeSizeBucket.small;
    if (estimatedMinutes <= 45) return TimeSizeBucket.medium;
    return TimeSizeBucket.large;
  }

  static TimeSizeBucket fromString(String? raw) => TimeSizeBucket.values.firstWhere(
        (e) => e.value == raw,
        orElse: () => TimeSizeBucket.medium,
      );

  String label({bool isBangla = false}) {
    switch (this) {
      case TimeSizeBucket.small:
        return isBangla ? 'ছোট (≤২০মি)' : 'Small (≤20m)';
      case TimeSizeBucket.medium:
        return isBangla ? 'মাঝারি (২১–৪৫মি)' : 'Medium (21–45m)';
      case TimeSizeBucket.large:
        return isBangla ? 'বড় (>৪৫মি)' : 'Large (>45m)';
    }
  }
}

/// A real tracked interval of time (`time_entries` table).
@immutable
class TimeEntry {
  final String id;
  final String? taskId;
  final String? areaId;
  final String category;
  final String title;
  final DateTime startAt;
  final DateTime endAt;
  final TimeEntrySource source;
  final bool idleFlagged;
  final String notes;

  const TimeEntry({
    required this.id,
    this.taskId,
    this.areaId,
    this.category = 'General',
    required this.title,
    required this.startAt,
    required this.endAt,
    this.source = TimeEntrySource.manual,
    this.idleFlagged = false,
    this.notes = '',
  });

  /// Actual tracked duration in whole minutes (minimum 0).
  int get durationMinutes {
    final diff = endAt.difference(startAt).inSeconds;
    if (diff <= 0) return 0;
    return (diff / 60.0).ceil();
  }

  double get durationHours => durationMinutes / 60.0;

  Map<String, dynamic> toJson() => {
        'id': id,
        'taskId': taskId,
        'areaId': areaId,
        'category': category,
        'title': title,
        'startAt': startAt.toIso8601String(),
        'endAt': endAt.toIso8601String(),
        'source': source.value,
        'idleFlagged': idleFlagged,
        'notes': notes,
      };

  factory TimeEntry.fromJson(Map<String, dynamic> json) => TimeEntry(
        id: json['id'] as String,
        taskId: json['taskId'] as String?,
        areaId: json['areaId'] as String?,
        category: json['category'] as String? ?? 'General',
        title: json['title'] as String? ?? '',
        startAt: DateTime.parse(json['startAt'] as String),
        endAt: DateTime.parse(json['endAt'] as String),
        source: TimeEntrySource.fromString(json['source'] as String?),
        idleFlagged: json['idleFlagged'] == true,
        notes: json['notes'] as String? ?? '',
      );
}

/// Currently running task timer (persisted so it survives app restarts).
@immutable
class ActiveTimerState {
  final String taskId;
  final String? areaId;
  final String category;
  final String title;
  final DateTime startedAt;
  final DateTime lastConfirmedAt;
  final bool idlePromptShown;

  const ActiveTimerState({
    required this.taskId,
    this.areaId,
    this.category = 'General',
    required this.title,
    required this.startedAt,
    required this.lastConfirmedAt,
    this.idlePromptShown = false,
  });

  ActiveTimerState copyWith({
    DateTime? lastConfirmedAt,
    bool? idlePromptShown,
  }) =>
      ActiveTimerState(
        taskId: taskId,
        areaId: areaId,
        category: category,
        title: title,
        startedAt: startedAt,
        lastConfirmedAt: lastConfirmedAt ?? this.lastConfirmedAt,
        idlePromptShown: idlePromptShown ?? this.idlePromptShown,
      );

  int elapsedMinutesAt(DateTime now) {
    final secs = now.difference(startedAt).inSeconds;
    return secs <= 0 ? 0 : (secs / 60.0).floor();
  }

  Map<String, dynamic> toJson() => {
        'taskId': taskId,
        'areaId': areaId,
        'category': category,
        'title': title,
        'startedAt': startedAt.toIso8601String(),
        'lastConfirmedAt': lastConfirmedAt.toIso8601String(),
        'idlePromptShown': idlePromptShown,
      };

  factory ActiveTimerState.fromJson(Map<String, dynamic> json) => ActiveTimerState(
        taskId: json['taskId'] as String,
        areaId: json['areaId'] as String?,
        category: json['category'] as String? ?? 'General',
        title: json['title'] as String? ?? '',
        startedAt: DateTime.parse(json['startedAt'] as String),
        lastConfirmedAt: DateTime.parse(
          (json['lastConfirmedAt'] as String?) ?? (json['startedAt'] as String),
        ),
        idlePromptShown: json['idlePromptShown'] == true,
      );
}

/// Persisted calibration statistic per `(groupKey, sizeBucket)` (`calibration_stats` table).
@immutable
class CalibrationStat {
  final String bucketKey; // e.g. 'area:area_study_work|medium' or 'cat:study|medium'
  final String groupKey;
  final String groupLabel;
  final TimeSizeBucket sizeBucket;
  final int sampleCount; // n
  final double medianRatio; // median(actual / estimate)
  final double shrinkageWeight; // n / (n + 5)
  final double shrunkFactor; // w * median + (1 - w) * 1.0 (clamped)
  final bool meetsMinimumSamples; // n >= 8
  final DateTime updatedAt;

  const CalibrationStat({
    required this.bucketKey,
    required this.groupKey,
    required this.groupLabel,
    required this.sizeBucket,
    required this.sampleCount,
    required this.medianRatio,
    required this.shrinkageWeight,
    required this.shrunkFactor,
    required this.meetsMinimumSamples,
    required this.updatedAt,
  });

  Map<String, dynamic> toJson() => {
        'bucketKey': bucketKey,
        'groupKey': groupKey,
        'groupLabel': groupLabel,
        'sizeBucket': sizeBucket.value,
        'sampleCount': sampleCount,
        'medianRatio': medianRatio,
        'shrinkageWeight': shrinkageWeight,
        'shrunkFactor': shrunkFactor,
        'meetsMinimumSamples': meetsMinimumSamples,
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory CalibrationStat.fromJson(Map<String, dynamic> json) => CalibrationStat(
        bucketKey: json['bucketKey'] as String,
        groupKey: json['groupKey'] as String,
        groupLabel: json['groupLabel'] as String? ?? json['groupKey'] as String,
        sizeBucket: TimeSizeBucket.fromString(json['sizeBucket'] as String?),
        sampleCount: (json['sampleCount'] as num?)?.toInt() ?? 0,
        medianRatio: (json['medianRatio'] as num?)?.toDouble() ?? 1.0,
        shrinkageWeight: (json['shrinkageWeight'] as num?)?.toDouble() ?? 0.0,
        shrunkFactor: (json['shrunkFactor'] as num?)?.toDouble() ?? 1.0,
        meetsMinimumSamples: json['meetsMinimumSamples'] == true,
        updatedAt: DateTime.parse(json['updatedAt'] as String),
      );
}

/// Non-destructive estimate suggestion shown to the user before planning.
@immutable
class CalibrationSuggestion {
  final String taskId;
  final String bucketKey;
  final String groupLabel;
  final int originalMinutes;
  final int suggestedMinutes;
  final double factor;
  final int sampleCount;

  const CalibrationSuggestion({
    required this.taskId,
    required this.bucketKey,
    required this.groupLabel,
    required this.originalMinutes,
    required this.suggestedMinutes,
    required this.factor,
    required this.sampleCount,
  });

  String formatMessage({bool isBangla = false}) {
    final factorStr = factor.toStringAsFixed(1);
    if (isBangla) {
      return 'আপনার $groupLabel ধরনের কাজ সাধারণত প্রায় ${factorStr}x সময় নেয়। $suggestedMinutes মিনিট পরিকল্পনা করবেন?';
    }
    return 'Your $groupLabel tasks usually take about ${factorStr}x longer. Plan $suggestedMinutes min?';
  }
}

/// Honest out-of-sample MAPE evaluation comparing raw vs calibrated estimates.
@immutable
class MapeEvaluationReport {
  final bool isMeasured;
  final int sampleSize;
  final double? mapeBeforePercent;
  final double? mapeAfterPercent;

  const MapeEvaluationReport({
    required this.isMeasured,
    required this.sampleSize,
    this.mapeBeforePercent,
    this.mapeAfterPercent,
  });

  const MapeEvaluationReport.notMeasured()
      : isMeasured = false,
        sampleSize = 0,
        mapeBeforePercent = null,
        mapeAfterPercent = null;
}

/// Grouped planned vs actual minutes for a single area on a day or week timeline.
@immutable
class AreaTimeAuditRow {
  final String? areaId;
  final String labelEn;
  final String labelBn;
  final int plannedMinutes;
  final int actualMinutes;
  final int? weeklyBudgetMinutes;
  final List<TimeEntry> entries;

  const AreaTimeAuditRow({
    this.areaId,
    required this.labelEn,
    required this.labelBn,
    required this.plannedMinutes,
    required this.actualMinutes,
    this.weeklyBudgetMinutes,
    this.entries = const [],
  });

  int get varianceMinutes => actualMinutes - plannedMinutes;
  double? get budgetProgress =>
      (weeklyBudgetMinutes != null && weeklyBudgetMinutes! > 0)
          ? actualMinutes / weeklyBudgetMinutes!
          : null;
  bool get isOverBudget =>
      weeklyBudgetMinutes != null &&
      weeklyBudgetMinutes! > 0 &&
      actualMinutes > weeklyBudgetMinutes!;
}

/// Summary report for "Where did my time go" (day or week) and Weekly Time Audit.
@immutable
class TimeAuditReport {
  final DateTime windowStart;
  final DateTime windowEnd;
  final bool isWeekly;
  final int totalPlannedMinutes;
  final int totalActualMinutes;
  final int untaggedActualMinutes;
  final List<AreaTimeAuditRow> areaRows;
  final int tasksCompletedWithEstimateOnly;

  const TimeAuditReport({
    required this.windowStart,
    required this.windowEnd,
    required this.isWeekly,
    required this.totalPlannedMinutes,
    required this.totalActualMinutes,
    required this.untaggedActualMinutes,
    required this.areaRows,
    required this.tasksCompletedWithEstimateOnly,
  });

  int get varianceMinutes => totalActualMinutes - totalPlannedMinutes;
}
