import '../models/life_area.dart';
import '../models/task_item.dart';
import '../models/time_entry.dart';

/// Deterministic Estimate Calibration math & MAPE evaluator (Part 17).
///
/// Formula:
/// - Group each completed task by `(area_id ?? category, size_bucket)`.
/// - Ratio = `actual_minutes / estimated_minutes` (clamped `[0.25, 4.0]` outlier guard).
/// - Take the median of the last `maxWindow` (30) completed tasks; require at least
///   `minSamples = 8` before emitting suggestions.
/// - Shrink toward `1.0` with weight `w = n / (n + 5)`:
///     `factor = w * median + (1 - w) * 1.0`.
/// - Never modifies task estimates silently.
class EstimateCalibrator {
  const EstimateCalibrator._();

  static const int minSamples = 8;
  static const int maxWindow = 30;
  static const double shrinkagePrior = 5.0;
  static const double minFactorClamp = 0.25;
  static const double maxFactorClamp = 4.0;
  static const double minSuggestionDeltaRatio = 0.12; // Suggest only when >=12% shift.

  /// Builds the canonical grouping key for a task.
  static ({String groupKey, String bucketKey, TimeSizeBucket sizeBucket, String groupLabel})
      groupInfoForTask(
    TaskItem task, {
    Map<String, LifeArea> areaById = const {},
    bool isBangla = false,
  }) {
    final bucket = TimeSizeBucket.fromEstimateMinutes(task.estimatedMinutes);
    if (task.areaId != null && task.areaId!.isNotEmpty) {
      final area = areaById[task.areaId!];
      final label = area != null ? (isBangla ? area.nameBn : area.nameEn) : task.category;
      final groupKey = 'area:${task.areaId}';
      return (
        groupKey: groupKey,
        bucketKey: '$groupKey|${bucket.value}',
        sizeBucket: bucket,
        groupLabel: label,
      );
    }
    final normCat = task.category.trim().toLowerCase();
    final groupKey = 'cat:$normCat';
    return (
      groupKey: groupKey,
      bucketKey: '$groupKey|${bucket.value}',
      sizeBucket: bucket,
      groupLabel: task.category,
    );
  }

  /// Computes the median of a non-empty list of numbers.
  static double median(List<double> values) {
    if (values.isEmpty) return 1.0;
    final sorted = List<double>.from(values)..sort();
    final mid = sorted.length ~/ 2;
    if (sorted.length.isOdd) return sorted[mid];
    return (sorted[mid - 1] + sorted[mid]) / 2.0;
  }

  /// Computes shrunk calibration factor from a sample of ratios.
  static ({double medianRatio, double weight, double shrunkFactor}) computeFactor(
    List<double> ratios,
  ) {
    if (ratios.isEmpty) {
      return (medianRatio: 1.0, weight: 0.0, shrunkFactor: 1.0);
    }
    final window = ratios.length > maxWindow
        ? ratios.sublist(ratios.length - maxWindow)
        : ratios;
    final n = window.length;
    final med = median(window);
    final w = n / (n + shrinkagePrior);
    final shrunk = (w * med) + ((1.0 - w) * 1.0);
    return (
      medianRatio: med,
      weight: w,
      shrunkFactor: shrunk.clamp(minFactorClamp, maxFactorClamp),
    );
  }

  /// Builds real `(task, actualMinutes)` samples from completed tasks linked to `time_entries`.
  static List<_CompletedSample> _collectSamples({
    required List<TaskItem> tasks,
    required List<TimeEntry> timeEntries,
    required Map<String, LifeArea> areaById,
    bool isBangla = false,
  }) {
    final actualByTask = <String, int>{};
    for (final entry in timeEntries) {
      if (entry.taskId == null || entry.durationMinutes <= 0) continue;
      actualByTask[entry.taskId!] =
          (actualByTask[entry.taskId!] ?? 0) + entry.durationMinutes;
    }

    final samples = <_CompletedSample>[];
    for (final task in tasks) {
      if (!task.isCompleted || task.estimatedMinutes <= 0) continue;
      final actualMins = actualByTask[task.id] ?? 0;
      if (actualMins <= 0) continue;
      final info = groupInfoForTask(task, areaById: areaById, isBangla: isBangla);
      final rawRatio = actualMins / task.estimatedMinutes;
      samples.add(
        _CompletedSample(
          completedAt: task.completedAt ?? task.createdAt,
          bucketKey: info.bucketKey,
          groupKey: info.groupKey,
          groupLabel: info.groupLabel,
          sizeBucket: info.sizeBucket,
          estimatedMinutes: task.estimatedMinutes,
          actualMinutes: actualMins,
          ratio: rawRatio.clamp(minFactorClamp, maxFactorClamp),
        ),
      );
    }
    samples.sort((a, b) => a.completedAt.compareTo(b.completedAt));
    return samples;
  }

  /// Recomputes [CalibrationStat] records for every bucket with real tracked completed tasks.
  static List<CalibrationStat> computeStats({
    required List<TaskItem> tasks,
    required List<TimeEntry> timeEntries,
    List<LifeArea> areas = const [],
    bool isBangla = false,
    DateTime? now,
  }) {
    final ts = now ?? DateTime.now();
    final areaById = {for (final a in areas) a.id: a};
    final samples = _collectSamples(
      tasks: tasks,
      timeEntries: timeEntries,
      areaById: areaById,
      isBangla: isBangla,
    );

    final byBucket = <String, List<_CompletedSample>>{};
    for (final s in samples) {
      byBucket.putIfAbsent(s.bucketKey, () => []).add(s);
    }

    final stats = <CalibrationStat>[];
    for (final entry in byBucket.entries) {
      final list = entry.value;
      final window = list.length > maxWindow
          ? list.sublist(list.length - maxWindow)
          : list;
      final calc = computeFactor(window.map((s) => s.ratio).toList());
      final sample = window.last;
      stats.add(CalibrationStat(
        bucketKey: entry.key,
        groupKey: sample.groupKey,
        groupLabel: sample.groupLabel,
        sizeBucket: sample.sizeBucket,
        sampleCount: window.length,
        medianRatio: calc.medianRatio,
        shrinkageWeight: calc.weight,
        shrunkFactor: calc.shrunkFactor,
        meetsMinimumSamples: window.length >= minSamples,
        updatedAt: ts,
      ));
    }
    stats.sort((a, b) => b.sampleCount.compareTo(a.sampleCount));
    return stats;
  }

  /// Builds a suggestion for [task] if its calibration bucket has `n >= 8`
  /// and shifts the estimate by at least 12% (and >= 3 min).
  static CalibrationSuggestion? suggestForTask({
    required TaskItem task,
    required List<CalibrationStat> stats,
    List<LifeArea> areas = const [],
    bool isBangla = false,
  }) {
    if (task.estimatedMinutes <= 0) return null;
    final areaById = {for (final a in areas) a.id: a};
    final info = groupInfoForTask(task, areaById: areaById, isBangla: isBangla);
    CalibrationStat? stat;
    for (final s in stats) {
      if (s.bucketKey == info.bucketKey) {
        stat = s;
        break;
      }
    }
    if (stat == null || !stat.meetsMinimumSamples) return null;

    final suggested = (task.estimatedMinutes * stat.shrunkFactor).round().clamp(5, 480);
    final diff = (suggested - task.estimatedMinutes).abs();
    if (diff < 3 || (stat.shrunkFactor - 1.0).abs() < minSuggestionDeltaRatio) {
      return null;
    }

    return CalibrationSuggestion(
      taskId: task.id,
      bucketKey: info.bucketKey,
      groupLabel: info.groupLabel,
      originalMinutes: task.estimatedMinutes,
      suggestedMinutes: suggested,
      factor: stat.shrunkFactor,
      sampleCount: stat.sampleCount,
    );
  }

  /// Computes calibrated duration map for tasks (used ONLY behind the planner toggle).
  static Map<String, int> calibratedDurationsForTasks({
    required List<TaskItem> tasks,
    required List<CalibrationStat> stats,
    List<LifeArea> areas = const [],
  }) {
    final areaById = {for (final a in areas) a.id: a};
    final statByBucket = {for (final s in stats) s.bucketKey: s};
    final overrides = <String, int>{};

    for (final task in tasks) {
      if (task.estimatedMinutes <= 0) continue;
      final info = groupInfoForTask(task, areaById: areaById);
      final stat = statByBucket[info.bucketKey];
      if (stat == null || !stat.meetsMinimumSamples) continue;
      overrides[task.id] =
          (task.estimatedMinutes * stat.shrunkFactor).round().clamp(5, 480);
    }
    return overrides;
  }

  /// Chronological out-of-sample MAPE evaluation (zero data leakage):
  /// for each completed task after at least [minSamples] prior tasks exist in
  /// the same bucket, predicts calibrated duration from ONLY prior tasks and
  /// compares against the raw estimate's APE (`|actual - predicted| / actual`).
  static MapeEvaluationReport evaluateMape({
    required List<TaskItem> tasks,
    required List<TimeEntry> timeEntries,
    List<LifeArea> areas = const [],
  }) {
    final areaById = {for (final a in areas) a.id: a};
    final samples = _collectSamples(
      tasks: tasks,
      timeEntries: timeEntries,
      areaById: areaById,
    );

    final priorRatiosByBucket = <String, List<double>>{};
    double sumBeforeApe = 0.0;
    double sumAfterApe = 0.0;
    int evaluatedCount = 0;

    for (final s in samples) {
      final history = priorRatiosByBucket.putIfAbsent(s.bucketKey, () => []);
      if (history.length >= minSamples) {
        final factor = computeFactor(history).shrunkFactor;
        final predictedAfter = s.estimatedMinutes * factor;
        sumBeforeApe += (s.actualMinutes - s.estimatedMinutes).abs() / s.actualMinutes;
        sumAfterApe += (s.actualMinutes - predictedAfter).abs() / s.actualMinutes;
        evaluatedCount++;
      }
      history.add(s.ratio);
    }

    if (evaluatedCount == 0) {
      return const MapeEvaluationReport.notMeasured();
    }
    return MapeEvaluationReport(
      isMeasured: true,
      sampleSize: evaluatedCount,
      mapeBeforePercent: (sumBeforeApe / evaluatedCount) * 100.0,
      mapeAfterPercent: (sumAfterApe / evaluatedCount) * 100.0,
    );
  }
}

class _CompletedSample {
  final DateTime completedAt;
  final String bucketKey;
  final String groupKey;
  final String groupLabel;
  final TimeSizeBucket sizeBucket;
  final int estimatedMinutes;
  final int actualMinutes;
  final double ratio;

  const _CompletedSample({
    required this.completedAt,
    required this.bucketKey,
    required this.groupKey,
    required this.groupLabel,
    required this.sizeBucket,
    required this.estimatedMinutes,
    required this.actualMinutes,
    required this.ratio,
  });
}
