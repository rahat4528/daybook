import 'package:flutter/foundation.dart';

enum PlaceIconKey {
  home('home'),
  campus('campus'),
  work('work'),
  mosque('mosque'),
  market('market'),
  other('other');

  final String value;
  const PlaceIconKey(this.value);

  static PlaceIconKey fromString(String? raw) => PlaceIconKey.values.firstWhere(
        (e) => e.value == raw,
        orElse: () => PlaceIconKey.other,
      );

  String label({bool isBangla = false}) {
    switch (this) {
      case PlaceIconKey.home:
        return isBangla ? 'বাসা' : 'Home';
      case PlaceIconKey.campus:
        return isBangla ? 'ক্যাম্পাস' : 'Campus';
      case PlaceIconKey.work:
        return isBangla ? 'কর্মস্থল' : 'Work';
      case PlaceIconKey.mosque:
        return isBangla ? 'মসজিদ' : 'Mosque';
      case PlaceIconKey.market:
        return isBangla ? 'বাজার' : 'Market';
      case PlaceIconKey.other:
        return isBangla ? 'অন্যান্য' : 'Other';
    }
  }
}

enum PlaceEventType {
  arrive('arrive'),
  leave('leave');

  final String value;
  const PlaceEventType(this.value);

  static PlaceEventType fromString(String? raw) => PlaceEventType.values.firstWhere(
        (e) => e.value == raw,
        orElse: () => PlaceEventType.arrive,
      );

  String label({bool isBangla = false}) => this == PlaceEventType.arrive
      ? (isBangla ? 'আগমন' : 'Arrived')
      : (isBangla ? 'প্রস্থান' : 'Left');
}

enum CommuteTimeBucket {
  morning('morning'), // 05:00 - 10:59
  midday('midday'), // 11:00 - 15:59
  evening('evening'), // 16:00 - 20:59
  night('night'); // 21:00 - 04:59

  final String value;
  const CommuteTimeBucket(this.value);

  static CommuteTimeBucket fromDateTime(DateTime dt) {
    final h = dt.hour;
    if (h >= 5 && h <= 10) return CommuteTimeBucket.morning;
    if (h >= 11 && h <= 15) return CommuteTimeBucket.midday;
    if (h >= 16 && h <= 20) return CommuteTimeBucket.evening;
    return CommuteTimeBucket.night;
  }

  static CommuteTimeBucket fromString(String? raw) => CommuteTimeBucket.values.firstWhere(
        (e) => e.value == raw,
        orElse: () => CommuteTimeBucket.morning,
      );

  String label({bool isBangla = false}) {
    switch (this) {
      case CommuteTimeBucket.morning:
        return isBangla ? 'সকাল' : 'Morning';
      case CommuteTimeBucket.midday:
        return isBangla ? 'দুপুর' : 'Midday';
      case CommuteTimeBucket.evening:
        return isBangla ? 'সন্ধ্যা' : 'Evening';
      case CommuteTimeBucket.night:
        return isBangla ? 'রাত' : 'Night';
    }
  }
}

enum LocationAccessLevel {
  notRequested('not_requested'),
  foregroundOnly('foreground_only'),
  backgroundGeofence('background_geofence'),
  denied('denied');

  final String value;
  const LocationAccessLevel(this.value);

  static LocationAccessLevel fromString(String? raw) =>
      LocationAccessLevel.values.firstWhere(
        (e) => e.value == raw,
        orElse: () => LocationAccessLevel.notRequested,
      );
}

/// User-defined saved place (`places` table). Never continuous tracking.
@immutable
class SavedPlace {
  final String id;
  final String name;
  final String? nameBn;
  final PlaceIconKey iconKey;
  final int radiusMeters; // Clamped 50..2000m
  final double? latitude;
  final double? longitude;
  final bool geofenceEnabled;
  final int visitCount;
  final DateTime? lastVisitedAt;
  final DateTime createdAt;

  const SavedPlace({
    required this.id,
    required this.name,
    this.nameBn,
    this.iconKey = PlaceIconKey.other,
    this.radiusMeters = 150,
    this.latitude,
    this.longitude,
    this.geofenceEnabled = true,
    this.visitCount = 0,
    this.lastVisitedAt,
    required this.createdAt,
  });

  String label({bool isBangla = false}) =>
      (isBangla && nameBn != null && nameBn!.isNotEmpty) ? nameBn! : name;

  SavedPlace copyWith({
    String? name,
    String? nameBn,
    PlaceIconKey? iconKey,
    int? radiusMeters,
    double? latitude,
    double? longitude,
    bool? geofenceEnabled,
    int? visitCount,
    DateTime? lastVisitedAt,
  }) =>
      SavedPlace(
        id: id,
        name: name ?? this.name,
        nameBn: nameBn ?? this.nameBn,
        iconKey: iconKey ?? this.iconKey,
        radiusMeters: (radiusMeters ?? this.radiusMeters).clamp(50, 2000),
        latitude: latitude ?? this.latitude,
        longitude: longitude ?? this.longitude,
        geofenceEnabled: geofenceEnabled ?? this.geofenceEnabled,
        visitCount: visitCount ?? this.visitCount,
        lastVisitedAt: lastVisitedAt ?? this.lastVisitedAt,
        createdAt: createdAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'nameBn': nameBn,
        'iconKey': iconKey.value,
        'radiusMeters': radiusMeters,
        'latitude': latitude,
        'longitude': longitude,
        'geofenceEnabled': geofenceEnabled,
        'visitCount': visitCount,
        'lastVisitedAt': lastVisitedAt?.toIso8601String(),
        'createdAt': createdAt.toIso8601String(),
      };

  factory SavedPlace.fromJson(Map<String, dynamic> json) => SavedPlace(
        id: json['id'] as String,
        name: json['name'] as String? ?? 'Place',
        nameBn: json['nameBn'] as String?,
        iconKey: PlaceIconKey.fromString(json['iconKey'] as String?),
        radiusMeters: ((json['radiusMeters'] as num?)?.toInt() ?? 150).clamp(50, 2000),
        latitude: (json['latitude'] as num?)?.toDouble(),
        longitude: (json['longitude'] as num?)?.toDouble(),
        geofenceEnabled: json['geofenceEnabled'] != false,
        visitCount: (json['visitCount'] as num?)?.toInt() ?? 0,
        lastVisitedAt: json['lastVisitedAt'] != null
            ? DateTime.parse(json['lastVisitedAt'] as String)
            : null,
        createdAt: DateTime.parse(json['createdAt'] as String),
      );
}

/// Arrive/leave visit record (`place_events` table), stored strictly on-device.
@immutable
class PlaceEvent {
  final String id;
  final String placeId;
  final String placeName;
  final PlaceEventType eventType;
  final String dayKey; // YYYY-MM-DD
  final DateTime ts;
  final String source; // 'geofence' | 'manual'

  const PlaceEvent({
    required this.id,
    required this.placeId,
    required this.placeName,
    required this.eventType,
    required this.dayKey,
    required this.ts,
    this.source = 'manual',
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'placeId': placeId,
        'placeName': placeName,
        'eventType': eventType.value,
        'dayKey': dayKey,
        'ts': ts.toIso8601String(),
        'source': source,
      };

  factory PlaceEvent.fromJson(Map<String, dynamic> json) => PlaceEvent(
        id: json['id'] as String,
        placeId: json['placeId'] as String,
        placeName: json['placeName'] as String? ?? '',
        eventType: PlaceEventType.fromString(json['eventType'] as String?),
        dayKey: json['dayKey'] as String? ?? '',
        ts: DateTime.parse(json['ts'] as String),
        source: json['source'] as String? ?? 'manual',
      );
}

/// Learned median travel duration between two saved places (`commute_stats` table).
@immutable
class CommuteStat {
  final String routeKey; // '${fromPlaceId}->${toPlaceId}|${timeBucket.value}'
  final String fromPlaceId;
  final String toPlaceId;
  final CommuteTimeBucket timeBucket;
  final int sampleCount;
  final int typicalMinutes;
  final int minMinutes;
  final int maxMinutes;
  final DateTime updatedAt;

  const CommuteStat({
    required this.routeKey,
    required this.fromPlaceId,
    required this.toPlaceId,
    required this.timeBucket,
    required this.sampleCount,
    required this.typicalMinutes,
    required this.minMinutes,
    required this.maxMinutes,
    required this.updatedAt,
  });

  Map<String, dynamic> toJson() => {
        'routeKey': routeKey,
        'fromPlaceId': fromPlaceId,
        'toPlaceId': toPlaceId,
        'timeBucket': timeBucket.value,
        'sampleCount': sampleCount,
        'typicalMinutes': typicalMinutes,
        'minMinutes': minMinutes,
        'maxMinutes': maxMinutes,
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory CommuteStat.fromJson(Map<String, dynamic> json) => CommuteStat(
        routeKey: json['routeKey'] as String,
        fromPlaceId: json['fromPlaceId'] as String,
        toPlaceId: json['toPlaceId'] as String,
        timeBucket: CommuteTimeBucket.fromString(json['timeBucket'] as String?),
        sampleCount: (json['sampleCount'] as num?)?.toInt() ?? 0,
        typicalMinutes: (json['typicalMinutes'] as num?)?.toInt() ?? 0,
        minMinutes: (json['minMinutes'] as num?)?.toInt() ?? 0,
        maxMinutes: (json['maxMinutes'] as num?)?.toInt() ?? 0,
        updatedAt: DateTime.parse(json['updatedAt'] as String),
      );
}

/// Calculated "Leave now" reminder recommendation.
@immutable
class LeaveNowReminder {
  final String fromPlaceId;
  final String toPlaceId;
  final DateTime arrivalDeadline;
  final int learnedDurationMinutes;
  final int userBufferMinutes;
  final int rainAdjustmentMinutes;
  final DateTime leaveAt;

  const LeaveNowReminder({
    required this.fromPlaceId,
    required this.toPlaceId,
    required this.arrivalDeadline,
    required this.learnedDurationMinutes,
    required this.userBufferMinutes,
    required this.rainAdjustmentMinutes,
    required this.leaveAt,
  });

  int get totalMinutes =>
      learnedDurationMinutes + userBufferMinutes + rainAdjustmentMinutes;
}
