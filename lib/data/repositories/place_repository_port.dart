import '../../domain/models/place_models.dart';
import 'mode_rule_repository_port.dart';

/// Storage-agnostic port for Part 20 Saved Places, Place Events, Commute Stats,
/// Day Map toggle, buffers, and prominent disclosure consent state.
abstract class PlaceRepositoryPort {
  List<SavedPlace> getPlaces();
  SavedPlace? getPlaceById(String id);
  void savePlace(SavedPlace place);
  void deletePlace(String id);
  void replaceAllPlaces(List<SavedPlace> places);

  List<PlaceEvent> getPlaceEvents({String? dayKey});
  void addPlaceEvent(PlaceEvent event);
  int deleteEventsForDay(String dayKey);
  void replaceAllPlaceEvents(List<PlaceEvent> events);

  List<CommuteStat> getCommuteStats();
  void replaceAllCommuteStats(List<CommuteStat> stats);

  bool get dayMapEnabled;
  set dayMapEnabled(bool value);

  int get userCommuteBufferMinutes;
  set userCommuteBufferMinutes(int value);

  int get rainAdjustmentMinutes;
  set rainAdjustmentMinutes(int value);

  bool get foregroundDisclosureAccepted;
  set foregroundDisclosureAccepted(bool value);

  bool get backgroundDisclosureAccepted;
  set backgroundDisclosureAccepted(bool value);

  LocationAccessLevel get permissionLevel;
  set permissionLevel(LocationAccessLevel value);
}

class InMemoryPlaceRepository implements PlaceRepositoryPort {
  final Map<String, SavedPlace> _places = {};
  final List<PlaceEvent> _events = [];
  final Map<String, CommuteStat> _commuteStats = {};

  bool _dayMapEnabled = false;
  int _userCommuteBufferMinutes = 10;
  int _rainAdjustmentMinutes = 15;
  bool _foregroundDisclosureAccepted = false;
  bool _backgroundDisclosureAccepted = false;
  LocationAccessLevel _permissionLevel = LocationAccessLevel.notRequested;

  @override
  List<SavedPlace> getPlaces() => _places.values.toList()
    ..sort((a, b) {
      final v = b.visitCount.compareTo(a.visitCount);
      if (v != 0) return v;
      return a.name.compareTo(b.name);
    });

  @override
  SavedPlace? getPlaceById(String id) => _places[id];

  @override
  void savePlace(SavedPlace place) {
    _places[place.id] = place;
  }

  @override
  void deletePlace(String id) {
    _places.remove(id);
  }

  @override
  void replaceAllPlaces(List<SavedPlace> places) {
    _places
      ..clear()
      ..addEntries(places.map((p) => MapEntry(p.id, p)));
  }

  @override
  List<PlaceEvent> getPlaceEvents({String? dayKey}) {
    final items = dayKey == null
        ? List<PlaceEvent>.from(_events)
        : _events.where((e) => e.dayKey == dayKey).toList();
    items.sort((a, b) => b.ts.compareTo(a.ts));
    return items;
  }

  @override
  void addPlaceEvent(PlaceEvent event) {
    _events.add(event);
  }

  @override
  int deleteEventsForDay(String dayKey) {
    final before = _events.length;
    _events.removeWhere((e) => e.dayKey == dayKey);
    return before - _events.length;
  }

  @override
  void replaceAllPlaceEvents(List<PlaceEvent> events) {
    _events
      ..clear()
      ..addAll(events);
  }

  @override
  List<CommuteStat> getCommuteStats() => _commuteStats.values.toList()
    ..sort((a, b) => b.sampleCount.compareTo(a.sampleCount));

  @override
  void replaceAllCommuteStats(List<CommuteStat> stats) {
    _commuteStats
      ..clear()
      ..addEntries(stats.map((s) => MapEntry(s.routeKey, s)));
  }

  @override
  bool get dayMapEnabled => _dayMapEnabled;

  @override
  set dayMapEnabled(bool value) {
    _dayMapEnabled = value;
  }

  @override
  int get userCommuteBufferMinutes => _userCommuteBufferMinutes;

  @override
  set userCommuteBufferMinutes(int value) {
    _userCommuteBufferMinutes = value.clamp(0, 120);
  }

  @override
  int get rainAdjustmentMinutes => _rainAdjustmentMinutes;

  @override
  set rainAdjustmentMinutes(int value) {
    _rainAdjustmentMinutes = value.clamp(0, 120);
  }

  @override
  bool get foregroundDisclosureAccepted => _foregroundDisclosureAccepted;

  @override
  set foregroundDisclosureAccepted(bool value) {
    _foregroundDisclosureAccepted = value;
  }

  @override
  bool get backgroundDisclosureAccepted => _backgroundDisclosureAccepted;

  @override
  set backgroundDisclosureAccepted(bool value) {
    _backgroundDisclosureAccepted = value;
  }

  @override
  LocationAccessLevel get permissionLevel => _permissionLevel;

  @override
  set permissionLevel(LocationAccessLevel value) {
    _permissionLevel = value;
  }
}

/// Part 20 live implementation of Part 16's [PlaceEventSourcePort].
class LocalPlaceEventSource implements PlaceEventSourcePort {
  final PlaceRepositoryPort placeRepository;

  const LocalPlaceEventSource(this.placeRepository);

  @override
  bool get isAvailable => placeRepository.getPlaces().isNotEmpty;

  @override
  String get unavailableReason =>
      'Add a saved place in Places & Smart Context first.';
}
