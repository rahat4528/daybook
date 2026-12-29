import 'dart:math';

import '../models/place_models.dart';

/// Deterministic commute-time learner from paired `leave(A) -> arrive(B)` events.
class CommuteLearner {
  const CommuteLearner._();

  static const int maxTripDurationMinutes = 240; // Ignore >4h gaps as non-commute.
  static const int minTripDurationMinutes = 1;

  /// Learns median travel times per `(fromPlaceId, toPlaceId, timeBucket)`.
  static List<CommuteStat> learnFromEvents(
    List<PlaceEvent> events, {
    DateTime? now,
  }) {
    final ts = now ?? DateTime.now();
    final chronological = List<PlaceEvent>.from(events)
      ..sort((a, b) => a.ts.compareTo(b.ts));

    final durationsByRoute = <String, ({String from, String to, CommuteTimeBucket bucket, List<int> mins})>{};
    PlaceEvent? lastLeave;

    for (final evt in chronological) {
      if (evt.eventType == PlaceEventType.leave) {
        lastLeave = evt;
      } else if (evt.eventType == PlaceEventType.arrive && lastLeave != null) {
        if (lastLeave.placeId != evt.placeId) {
          final mins = evt.ts.difference(lastLeave.ts).inMinutes;
          if (mins >= minTripDurationMinutes && mins <= maxTripDurationMinutes) {
            final bucket = CommuteTimeBucket.fromDateTime(lastLeave.ts);
            final key = '${lastLeave.placeId}->${evt.placeId}|${bucket.value}';
            final rec = durationsByRoute.putIfAbsent(
              key,
              () => (
                from: lastLeave!.placeId,
                to: evt.placeId,
                bucket: bucket,
                mins: <int>[],
              ),
            );
            rec.mins.add(mins);
          }
        }
        lastLeave = null;
      }
    }

    final stats = <CommuteStat>[];
    for (final entry in durationsByRoute.entries) {
      final list = List<int>.from(entry.value.mins)..sort();
      final mid = list.length ~/ 2;
      final median = list.length.isOdd
          ? list[mid]
          : ((list[mid - 1] + list[mid]) / 2.0).round();
      stats.add(CommuteStat(
        routeKey: entry.key,
        fromPlaceId: entry.value.from,
        toPlaceId: entry.value.to,
        timeBucket: entry.value.bucket,
        sampleCount: list.length,
        typicalMinutes: median,
        minMinutes: list.reduce(min),
        maxMinutes: list.reduce(max),
        updatedAt: ts,
      ));
    }
    stats.sort((a, b) => b.sampleCount.compareTo(a.sampleCount));
    return stats;
  }

  /// Computes `"Leave now"` reminder:
  ///   `leaveAt = arrivalDeadline - (learnedDuration + userBuffer + (isRaining ? rainAdjustment : 0))`
  static LeaveNowReminder computeLeaveNow({
    required CommuteStat stat,
    required DateTime arrivalDeadline,
    required int userBufferMinutes,
    required int rainAdjustmentMinutes,
    required bool isRaining,
  }) {
    final rainMins = isRaining ? rainAdjustmentMinutes : 0;
    final totalMins = stat.typicalMinutes + userBufferMinutes + rainMins;
    return LeaveNowReminder(
      fromPlaceId: stat.fromPlaceId,
      toPlaceId: stat.toPlaceId,
      arrivalDeadline: arrivalDeadline,
      learnedDurationMinutes: stat.typicalMinutes,
      userBufferMinutes: userBufferMinutes,
      rainAdjustmentMinutes: rainMins,
      leaveAt: arrivalDeadline.subtract(Duration(minutes: totalMins)),
    );
  }
}
