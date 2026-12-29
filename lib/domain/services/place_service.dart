import '../../data/repositories/entries_repository.dart';
import '../../data/repositories/place_repository_port.dart';
import '../models/automation_rule.dart';
import '../models/day_page.dart';
import '../models/journal_entry.dart';
import '../models/mode_model.dart';
import '../models/place_models.dart';
import 'commute_learner.dart';
import 'mode_service.dart';
import 'rule_interpreter.dart';

/// Orchestrates Part 20 Saved Places, geofence prioritization (Android max 100),
/// arrive/leave dispatch into Entries + Automations + Modes, commute learning,
/// on-device Day Map deletion, and prominent disclosure consent gating.
class PlaceService {
  /// Hard Android Play Services `GeofencingClient` limit per app per user.
  static const int maxPlatformGeofences = 100;
  static int _idCounter = 0;

  final PlaceRepositoryPort repository;
  final EntriesRepository entriesRepository;
  final ModeService modeService;
  final RuleInterpreter ruleInterpreter;
  final void Function()? onChanged;

  PlaceService({
    required this.repository,
    required this.entriesRepository,
    required this.modeService,
    required this.ruleInterpreter,
    this.onChanged,
  });

  List<SavedPlace> get places => repository.getPlaces();
  List<CommuteStat> get commuteStats => repository.getCommuteStats();
  bool get dayMapEnabled => repository.dayMapEnabled;
  int get userCommuteBufferMinutes => repository.userCommuteBufferMinutes;
  int get rainAdjustmentMinutes => repository.rainAdjustmentMinutes;
  bool get foregroundDisclosureAccepted => repository.foregroundDisclosureAccepted;
  bool get backgroundDisclosureAccepted => repository.backgroundDisclosureAccepted;
  LocationAccessLevel get permissionLevel => repository.permissionLevel;

  /// Returns active geofence-enabled places prioritized by most-used then most-recent,
  /// strictly capped at [limit] (default: Android platform limit of `100`).
  List<SavedPlace> selectActiveGeofences({int limit = maxPlatformGeofences}) {
    final enabled = repository
        .getPlaces()
        .where((p) => p.geofenceEnabled)
        .toList()
      ..sort((a, b) {
        final v = b.visitCount.compareTo(a.visitCount);
        if (v != 0) return v;
        final aTs = a.lastVisitedAt ?? a.createdAt;
        final bTs = b.lastVisitedAt ?? b.createdAt;
        return bTs.compareTo(aTs);
      });
    final cap = limit.clamp(0, maxPlatformGeofences);
    return enabled.take(cap).toList();
  }

  SavedPlace addPlace({
    required String name,
    String? nameBn,
    PlaceIconKey iconKey = PlaceIconKey.other,
    int radiusMeters = 150,
    double? latitude,
    double? longitude,
    bool geofenceEnabled = true,
  }) {
    final place = SavedPlace(
      id: 'place_${DateTime.now().microsecondsSinceEpoch}_${++_idCounter}',
      name: name.trim(),
      nameBn: nameBn?.trim(),
      iconKey: iconKey,
      radiusMeters: radiusMeters.clamp(50, 2000),
      latitude: latitude,
      longitude: longitude,
      geofenceEnabled: geofenceEnabled,
      createdAt: DateTime.now(),
    );
    repository.savePlace(place);
    onChanged?.call();
    return place;
  }

  void updatePlace(SavedPlace place) {
    repository.savePlace(place);
    onChanged?.call();
  }

  void deletePlace(String id) {
    repository.deletePlace(id);
    onChanged?.call();
  }

  /// Logs an arrive or leave transition:
  /// 1. Stores `PlaceEvent` locally (never uploaded).
  /// 2. Updates `visitCount` and `lastVisitedAt` on arrive.
  /// 3. Writes an entry to `EntriesRepository`.
  /// 4. Dispatches `place_arrive`/`place_leave` into Part 16 `RuleInterpreter`.
  /// 5. Evaluates Part 16 `ModeService` place-based auto-switch.
  /// 6. Recomputes `commute_stats`.
  Future<PlaceEvent> recordPlaceEvent({
    required String placeId,
    required PlaceEventType eventType,
    DateTime? timestamp,
    String source = 'geofence',
  }) async {
    final place = repository.getPlaceById(placeId);
    if (place == null) {
      throw ArgumentError.value(placeId, 'placeId', 'Saved place not found.');
    }
    final ts = timestamp ?? DateTime.now();
    final dayKey = DayPageModel.formatDayKey(ts);

    final event = PlaceEvent(
      id: 'pe_${ts.microsecondsSinceEpoch}_${++_idCounter}',
      placeId: place.id,
      placeName: place.name,
      eventType: eventType,
      dayKey: dayKey,
      ts: ts,
      source: source,
    );
    repository.addPlaceEvent(event);

    if (eventType == PlaceEventType.arrive) {
      repository.savePlace(
        place.copyWith(visitCount: place.visitCount + 1, lastVisitedAt: ts),
      );
    }

    // Feed single event log (Day Map remains local-only and deletable per day).
    entriesRepository.insertEntry(
      JournalEntry(
        id: 'entry_place_${event.id}',
        type: EntryType.manualNote,
        ts: ts,
        dayKey: dayKey,
        source: source,
        payload: {
          'action': 'place_event',
          'place_id': place.id,
          'place_name': place.name,
          'event_type': eventType.value,
          'title': '${eventType.label()} • ${place.name}',
          'note': 'Saved-place transition ($source, stored on-device only)',
        },
      ),
    );

    // Feed Part 16 Rules Engine.
    final triggerType = eventType == PlaceEventType.arrive
        ? RuleTriggerType.placeArrive
        : RuleTriggerType.placeLeave;
    await ruleInterpreter.dispatchEvent(
      RuleEvent(
        eventId: 'evt_place_${event.id}',
        type: triggerType,
        payload: {'place_id': place.id, 'place_name': place.name},
        timestamp: ts,
      ),
      RuleEvaluationSnapshot(
        now: ts,
        activeModeId: modeService.activeMode?.id,
      ),
    );

    // Feed Part 16 Mode auto-switch (respects first-3-confirmations policy).
    if (eventType == PlaceEventType.arrive) {
      for (final schedule in modeService.repository.getSchedules()) {
        if (!schedule.enabled ||
            schedule.sourceType != ModeSwitchSourceType.place ||
            schedule.placeId != place.id) {
          continue;
        }
        final decision = modeService.evaluateAutoSwitch(schedule, ts);
        if (decision.shouldSwitch) {
          modeService.switchMode(schedule.modeId, source: 'place:${place.id}', now: ts);
        }
      }
    }

    refreshCommuteStats(now: ts);
    onChanged?.call();
    return event;
  }

  List<CommuteStat> refreshCommuteStats({DateTime? now}) {
    final stats = CommuteLearner.learnFromEvents(
      repository.getPlaceEvents(),
      now: now,
    );
    repository.replaceAllCommuteStats(stats);
    return stats;
  }

  LeaveNowReminder computeLeaveNow({
    required CommuteStat stat,
    required DateTime arrivalDeadline,
    required bool isRaining,
  }) =>
      CommuteLearner.computeLeaveNow(
        stat: stat,
        arrivalDeadline: arrivalDeadline,
        userBufferMinutes: repository.userCommuteBufferMinutes,
        rainAdjustmentMinutes: repository.rainAdjustmentMinutes,
        isRaining: isRaining,
      );

  /// Returns saved-place visits grouped by day for the optional on-device Day Map.
  Map<String, List<PlaceEvent>> getDayMapByDay() {
    final map = <String, List<PlaceEvent>>{};
    for (final evt in repository.getPlaceEvents()) {
      map.putIfAbsent(evt.dayKey, () => []).add(evt);
    }
    return map;
  }

  /// Deletes all saved-place visits for [dayKey] (and matching Day Map entries).
  int deleteDayMapForDay(String dayKey) {
    final deleted = repository.deleteEventsForDay(dayKey);
    final dayEntries = entriesRepository
        .getEntriesForDay(dayKey)
        .where((e) => e.payload['action'] == 'place_event')
        .toList();
    for (final e in dayEntries) {
      entriesRepository.deleteEntry(e.id);
    }
    refreshCommuteStats();
    onChanged?.call();
    return deleted;
  }

  void setDayMapEnabled(bool enabled) {
    repository.dayMapEnabled = enabled;
    onChanged?.call();
  }

  void setCommuteBuffers({int? bufferMinutes, int? rainMinutes}) {
    if (bufferMinutes != null) repository.userCommuteBufferMinutes = bufferMinutes;
    if (rainMinutes != null) repository.rainAdjustmentMinutes = rainMinutes;
    onChanged?.call();
  }

  // --- Prominent Disclosure & Independent Permission Flow ---

  void acceptForegroundDisclosure() {
    repository.foregroundDisclosureAccepted = true;
    repository.permissionLevel = LocationAccessLevel.foregroundOnly;
    onChanged?.call();
  }

  /// Only permitted AFTER foreground disclosure was accepted (Google Play two-step policy).
  bool acceptBackgroundDisclosure() {
    if (!repository.foregroundDisclosureAccepted) return false;
    repository.backgroundDisclosureAccepted = true;
    repository.permissionLevel = LocationAccessLevel.backgroundGeofence;
    onChanged?.call();
  return true;
  }

  void denyLocationPermission() {
    repository.permissionLevel = LocationAccessLevel.denied;
    onChanged?.call();
  }
}
