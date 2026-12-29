import '../models/review_models.dart';

/// Deterministic calibration metrics for the Decision Journal (Part 19).
class DecisionCalibrationCalculator {
  const DecisionCalibrationCalculator._();

  static const List<({String label, int minInclusive, int maxInclusive, double center})>
      _bins = [
    (label: '0–20%', minInclusive: 0, maxInclusive: 20, center: 10),
    (label: '21–40%', minInclusive: 21, maxInclusive: 40, center: 30),
    (label: '41–60%', minInclusive: 41, maxInclusive: 60, center: 50),
    (label: '61–80%', minInclusive: 61, maxInclusive: 80, center: 70),
    (label: '81–100%', minInclusive: 81, maxInclusive: 100, center: 90),
  ];

  /// Computes Brier score, mean confidence, mean outcome, overconfidence bias,
  /// and 5 confidence buckets across all reviewed decisions.
  static DecisionCalibrationReport compute({
    required List<DecisionRecord> decisions,
    required List<DecisionReview> reviews,
  }) {
    final reviewByDecision = {for (final r in reviews) r.decisionId: r};
    final paired = <({int confidence, double outcome})>[];

    for (final d in decisions) {
      final rev = reviewByDecision[d.id];
      if (rev == null) continue;
      paired.add((
        confidence: d.confidence.clamp(0, 100),
        outcome: rev.outcomeScore.clamp(0.0, 1.0),
      ));
    }

    if (paired.isEmpty) {
      return const DecisionCalibrationReport.empty();
    }

    double brierSum = 0.0;
    double confSum = 0.0;
    double outcomeSum = 0.0;

    for (final item in paired) {
      final p = item.confidence / 100.0;
      final diff = p - item.outcome;
      brierSum += diff * diff;
      confSum += item.confidence;
      outcomeSum += item.outcome * 100.0;
    }

    final n = paired.length;
    final meanConf = confSum / n;
    final meanOutcome = outcomeSum / n;

    final bins = <CalibrationBin>[];
    for (final b in _bins) {
      final items = paired.where(
        (x) => x.confidence >= b.minInclusive && x.confidence <= b.maxInclusive,
      ).toList();
      if (items.isEmpty) continue;
      final avgConf = items.fold<double>(0, (s, x) => s + x.confidence) / items.length;
      final avgOut = items.fold<double>(0, (s, x) => s + x.outcome * 100.0) / items.length;
      bins.add(CalibrationBin(
        label: b.label,
        binCenterPercent: b.center,
        avgConfidencePercent: avgConf,
        avgOutcomePercent: avgOut,
        count: items.length,
      ));
    }

    return DecisionCalibrationReport(
      sampleCount: n,
      brierScore: brierSum / n,
      meanConfidencePercent: meanConf,
      meanOutcomePercent: meanOutcome,
      overconfidenceBiasPercent: meanConf - meanOutcome,
      bins: bins,
    );
  }
}
