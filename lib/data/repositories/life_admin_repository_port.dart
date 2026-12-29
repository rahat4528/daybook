import '../../domain/models/life_admin_models.dart';

/// Storage-agnostic port for Part 21 non-Vault Life Admin records.
/// Note: `vault_items` are intentionally EXCLUDED here and live strictly
/// inside the separate encrypted `daybook_vault.sqlite` database.
abstract class LifeAdminRepositoryPort {
  List<SubscriptionItem> getSubscriptions();
  void saveSubscription(SubscriptionItem item);
  void deleteSubscription(String id);
  void replaceAllSubscriptions(List<SubscriptionItem> items);

  List<PackItem> getPacks();
  void savePack(PackItem item);
  void deletePack(String id);
  void replaceAllPacks(List<PackItem> items);

  List<MedicineSchedule> getMedicineSchedules();
  void saveMedicineSchedule(MedicineSchedule item);
  void deleteMedicineSchedule(String id);
  void replaceAllMedicineSchedules(List<MedicineSchedule> items);

  List<DoseLog> getDoseLogs({String? scheduleId});
  void addDoseLog(DoseLog log);
  void replaceAllDoseLogs(List<DoseLog> logs);

  List<WarrantyItem> getWarranties();
  void saveWarranty(WarrantyItem item);
  void deleteWarranty(String id);
  void replaceAllWarranties(List<WarrantyItem> items);

  List<TripPlan> getTrips();
  TripPlan? getTripById(String id);
  void saveTrip(TripPlan trip);
  void deleteTrip(String id);
  void replaceAllTrips(List<TripPlan> trips);

  List<TripPackingItem> getTripItems({String? tripId});
  void saveTripItem(TripPackingItem item);
  void deleteTripItem(String id);
  void replaceAllTripItems(List<TripPackingItem> items);
}

class InMemoryLifeAdminRepository implements LifeAdminRepositoryPort {
  final Map<String, SubscriptionItem> _subs = {};
  final Map<String, PackItem> _packs = {};
  final Map<String, MedicineSchedule> _meds = {};
  final List<DoseLog> _doseLogs = [];
  final Map<String, WarrantyItem> _warranties = {};
  final Map<String, TripPlan> _trips = {};
  final Map<String, TripPackingItem> _tripItems = {};

  @override
  List<SubscriptionItem> getSubscriptions() => _subs.values.toList()
    ..sort((a, b) => a.nextRenewalDate.compareTo(b.nextRenewalDate));

  @override
  void saveSubscription(SubscriptionItem item) => _subs[item.id] = item;

  @override
  void deleteSubscription(String id) => _subs.remove(id);

  @override
  void replaceAllSubscriptions(List<SubscriptionItem> items) => _subs
    ..clear()
    ..addEntries(items.map((e) => MapEntry(e.id, e)));

  @override
  List<PackItem> getPacks() => _packs.values.toList()
    ..sort((a, b) => a.expiryDate.compareTo(b.expiryDate));

  @override
  void savePack(PackItem item) => _packs[item.id] = item;

  @override
  void deletePack(String id) => _packs.remove(id);

  @override
  void replaceAllPacks(List<PackItem> items) => _packs
    ..clear()
    ..addEntries(items.map((e) => MapEntry(e.id, e)));

  @override
  List<MedicineSchedule> getMedicineSchedules() => _meds.values.toList();

  @override
  void saveMedicineSchedule(MedicineSchedule item) => _meds[item.id] = item;

  @override
  void deleteMedicineSchedule(String id) => _meds.remove(id);

  @override
  void replaceAllMedicineSchedules(List<MedicineSchedule> items) => _meds
    ..clear()
    ..addEntries(items.map((e) => MapEntry(e.id, e)));

  @override
  List<DoseLog> getDoseLogs({String? scheduleId}) {
    final items = scheduleId == null
        ? List<DoseLog>.from(_doseLogs)
        : _doseLogs.where((d) => d.scheduleId == scheduleId).toList();
    items.sort((a, b) => b.loggedAt.compareTo(a.loggedAt));
    return items;
  }

  @override
  void addDoseLog(DoseLog log) => _doseLogs.add(log);

  @override
  void replaceAllDoseLogs(List<DoseLog> logs) => _doseLogs
    ..clear()
    ..addAll(logs);

  @override
  List<WarrantyItem> getWarranties() => _warranties.values.toList()
    ..sort((a, b) => a.warrantyEndDate.compareTo(b.warrantyEndDate));

  @override
  void saveWarranty(WarrantyItem item) => _warranties[item.id] = item;

  @override
  void deleteWarranty(String id) => _warranties.remove(id);

  @override
  void replaceAllWarranties(List<WarrantyItem> items) => _warranties
    ..clear()
    ..addEntries(items.map((e) => MapEntry(e.id, e)));

  @override
  List<TripPlan> getTrips() => _trips.values.toList()
    ..sort((a, b) => a.startDate.compareTo(b.startDate));

  @override
  TripPlan? getTripById(String id) => _trips[id];

  @override
  void saveTrip(TripPlan trip) => _trips[trip.id] = trip;

  @override
  void deleteTrip(String id) {
    _trips.remove(id);
    _tripItems.removeWhere((_, i) => i.tripId == id);
  }

  @override
  void replaceAllTrips(List<TripPlan> trips) => _trips
    ..clear()
    ..addEntries(trips.map((t) => MapEntry(t.id, t)));

  @override
  List<TripPackingItem> getTripItems({String? tripId}) => tripId == null
      ? _tripItems.values.toList()
      : _tripItems.values.where((i) => i.tripId == tripId).toList();

  @override
  void saveTripItem(TripPackingItem item) => _tripItems[item.id] = item;

  @override
  void deleteTripItem(String id) => _tripItems.remove(id);

  @override
  void replaceAllTripItems(List<TripPackingItem> items) => _tripItems
    ..clear()
    ..addEntries(items.map((i) => MapEntry(i.id, i)));
}

/// Port controlling OS screenshot/recents blocking (`FLAG_SECURE` on Android).
abstract class VaultSecureWindowPort {
  Future<void> setSecureWindow(bool enabled);
}

class NoOpVaultSecureWindow implements VaultSecureWindowPort {
  const NoOpVaultSecureWindow();

  @override
  Future<void> setSecureWindow(bool enabled) async {}
}
