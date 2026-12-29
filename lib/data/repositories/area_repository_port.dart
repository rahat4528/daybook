import '../../domain/models/life_area.dart';

/// Storage-agnostic port for Life Areas, weekly targets, quarterly snapshots,
/// opt-in neglect nudge logs, and locale week-start preferences.
///
/// Services and UI talk ONLY through this port so the backing JSON store can be
/// swapped for Drift + SQLCipher + FTS5 in the Storage Foundation part without
/// modifying domain logic or screens.
abstract class AreaRepositoryPort {
  List<LifeArea> getAreas({bool includeArchived = false});
  LifeArea? getAreaById(String id);
  void saveArea(LifeArea area);
  void deleteArea(String id);
  void replaceAllAreas(List<LifeArea> areas);

  Map<String, AreaTarget> getActiveTargets();
  List<AreaTarget> getAllTargets();
  void setTarget(AreaTarget target);
  void deactivateTarget(String areaId);
  void replaceAllTargets(List<AreaTarget> targets);

  List<AreaSnapshot> getSnapshots();
  AreaSnapshot? getSnapshotForQuarter(String quarterKey);
  void saveSnapshot(AreaSnapshot snapshot);
  void replaceAllSnapshots(List<AreaSnapshot> snapshots);

  List<AreaNudgeRecord> getNudgeLogs();
  List<AreaNudgeRecord> getNudgeLogsForWeek(String weekKey);
  void addNudgeLog(AreaNudgeRecord record);
  void replaceAllNudgeLogs(List<AreaNudgeRecord> logs);

  int get weekStartDay;
  set weekStartDay(int value);

  bool get neglectNudgesEnabled;
  set neglectNudgesEnabled(bool value);

  bool get backfillReviewed;
  set backfillReviewed(bool value);
}

/// Default in-memory implementation backed by the active state store adapter.
class InMemoryAreaRepository implements AreaRepositoryPort {
  final Map<String, LifeArea> _areas = {};
  final List<AreaTarget> _targets = [];
  final Map<String, AreaSnapshot> _snapshotsByQuarter = {};
  final List<AreaNudgeRecord> _nudgeLogs = [];

  int _weekStartDay;
  bool _neglectNudgesEnabled;
  bool _backfillReviewed;

  InMemoryAreaRepository({
    this._weekStartDay = DateTime.sunday,
    this._neglectNudgesEnabled = false,
    this._backfillReviewed = false,
  });

  @override
  List<LifeArea> getAreas({bool includeArchived = false}) {
    final list = includeArchived
        ? _areas.values.toList()
        : _areas.values.where((a) => !a.isArchived).toList();
    list.sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    return list;
  }

  @override
  LifeArea? getAreaById(String id) => _areas[id];

  @override
  void saveArea(LifeArea area) {
    _areas[area.id] = area;
  }

  @override
  void deleteArea(String id) {
    _areas.remove(id);
    _targets.removeWhere((t) => t.areaId == id);
  }

  @override
  void replaceAllAreas(List<LifeArea> areas) {
    _areas
      ..clear()
      ..addEntries(areas.map((a) => MapEntry(a.id, a)));
  }

  @override
  Map<String, AreaTarget> getActiveTargets() {
    final active = <String, AreaTarget>{};
    for (final t in _targets) {
      if (t.isActive) {
        active[t.areaId] = t;
      }
    }
    return active;
  }

  @override
  List<AreaTarget> getAllTargets() => List.unmodifiable(_targets);

  @override
  void setTarget(AreaTarget target) {
    for (int i = 0; i < _targets.length; i++) {
      if (_targets[i].areaId == target.areaId && _targets[i].isActive) {
        _targets[i] = _targets[i].copyWith(isActive: false);
      }
    }
    _targets.add(target.copyWith(isActive: true));
  }

  @override
  void deactivateTarget(String areaId) {
    for (int i = 0; i < _targets.length; i++) {
      if (_targets[i].areaId == areaId && _targets[i].isActive) {
        _targets[i] = _targets[i].copyWith(isActive: false);
      }
    }
  }

  @override
  void replaceAllTargets(List<AreaTarget> targets) {
    _targets
      ..clear()
      ..addAll(targets);
  }

  @override
  List<AreaSnapshot> getSnapshots() {
    final list = _snapshotsByQuarter.values.toList();
    list.sort((a, b) => b.quarterKey.compareTo(a.quarterKey));
    return list;
  }

  @override
  AreaSnapshot? getSnapshotForQuarter(String quarterKey) =>
      _snapshotsByQuarter[quarterKey];

  @override
  void saveSnapshot(AreaSnapshot snapshot) {
    _snapshotsByQuarter[snapshot.quarterKey] = snapshot;
  }

  @override
  void replaceAllSnapshots(List<AreaSnapshot> snapshots) {
    _snapshotsByQuarter
      ..clear()
      ..addEntries(snapshots.map((s) => MapEntry(s.quarterKey, s)));
  }

  @override
  List<AreaNudgeRecord> getNudgeLogs() => List.unmodifiable(_nudgeLogs);

  @override
  List<AreaNudgeRecord> getNudgeLogsForWeek(String weekKey) =>
      _nudgeLogs.where((l) => l.weekKey == weekKey).toList();

  @override
  void addNudgeLog(AreaNudgeRecord record) {
    _nudgeLogs.add(record);
  }

  @override
  void replaceAllNudgeLogs(List<AreaNudgeRecord> logs) {
    _nudgeLogs
      ..clear()
      ..addAll(logs);
  }

  @override
  int get weekStartDay => _weekStartDay;

  @override
  set weekStartDay(int value) {
    if (value < DateTime.monday || value > DateTime.sunday) {
      throw ArgumentError.value(value, 'weekStartDay', 'Must be 1..7.');
    }
    _weekStartDay = value;
  }

  @override
  bool get neglectNudgesEnabled => _neglectNudgesEnabled;

  @override
  set neglectNudgesEnabled(bool value) {
    _neglectNudgesEnabled = value;
  }

  @override
  bool get backfillReviewed => _backfillReviewed;

  @override
  set backfillReviewed(bool value) {
    _backfillReviewed = value;
  }
}

/// Port for app-level persistence so [AppRepository] does not depend directly on JSON file I/O.
abstract class AppStateStorePort {
  Future<StorageLoadStatus> loadAppState(covariant dynamic repo);
  Future<bool> saveAppState(covariant dynamic repo);
}

/// No-disk in-memory [AppStateStorePort] for headless unit and widget smoke tests.
class InMemoryAppStateStore implements AppStateStorePort {
  int saveCount = 0;

  @override
  Future<StorageLoadStatus> loadAppState(covariant dynamic repo) async =>
      StorageLoadStatus.notFound;

  @override
  Future<bool> saveAppState(covariant dynamic repo) async {
    saveCount++;
    return true;
  }
}

enum StorageLoadStatus {
  notFound,
  loaded,
  migrated,
  corrupted,
}
