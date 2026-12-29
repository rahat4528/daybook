import '../../core/enums/core_enums.dart';
import '../../data/repositories/life_admin_repository_port.dart';
import '../models/alarm_item.dart';
import '../models/life_admin_models.dart';
import '../models/money_transaction.dart';
import 'money_service.dart';

/// Orchestrates Part 21 Life Admin:
/// - Subscriptions & Packs (integer paisa, monthly total, linked to ledger)
/// - Bills Calendar (subscriptions + packs + warranties in one chronological view)
/// - Medicine Reminders (**reminder only**; NO dosing advice or interaction checks;
///   schedules through Wake Quest `AlarmItem` engine for reliability)
/// - Receipts & Warranties (photo attachment refs + expiry alerts)
/// - Offline Trips (itinerary, packing templates, budget linked to ledger, Vault ID refs)
class LifeAdminService {
  static const String medicineDisclaimerEn =
      'Reminder only. DayBook does not provide dosing advice, medical guidance, or drug interaction checks. Always follow your doctor or pharmacist.';
  static const String medicineDisclaimerBn =
      'শুধুমাত্র রিমাইন্ডার। DayBook কোনো ডোজের পরামর্শ, চিকিৎসা নির্দেশনা বা ওষুধের পারস্পরিক ক্রিয়া পরীক্ষা দেয় না। সর্বদা আপনার চিকিৎসক বা ফার্মাসিস্টের পরামর্শ অনুসরণ করুন।';

  static const Map<String, List<String>> packingTemplates = {
    'weekend': ['Clothes (2 sets)', 'Charger & powerbank', 'Toiletries', 'Water bottle', 'ID copy (Vault)'],
    'flight': ['Passport (Vault)', 'Boarding pass / Ticket', 'Carry-on essentials', 'Headphones', 'Adapter'],
    'study_trip': ['Notebooks', 'Laptop & charger', 'Student ID', 'Medicines', 'Umbrella'],
  };

  static int _idCounter = 0;

  final LifeAdminRepositoryPort repository;
  final MoneyService moneyService;
  final List<AlarmItem> Function()? alarmsReader;
  final void Function(List<AlarmItem> alarms)? alarmsWriter;
  final void Function()? onChanged;

  LifeAdminService({
    required this.repository,
    required this.moneyService,
    this.alarmsReader,
    this.alarmsWriter,
    this.onChanged,
  });

  // --- Subscriptions & Packs ---

  List<SubscriptionItem> get subscriptions => repository.getSubscriptions();
  List<PackItem> get packs => repository.getPacks();
  List<MedicineSchedule> get medicineSchedules => repository.getMedicineSchedules();
  List<WarrantyItem> get warranties => repository.getWarranties();
  List<TripPlan> get trips => repository.getTrips();

  int get monthlySubscriptionsTotalPaisa =>
      repository.getSubscriptions().fold<int>(0, (s, item) => s + item.monthlyCostPaisa);

  SubscriptionItem addSubscription({
    required String name,
    required int costPaisa,
    BillingCycle cycle = BillingCycle.monthly,
    int customCycleDays = 30,
    required DateTime nextRenewalDate,
    int reminderDaysBefore = 3,
    bool logToLedger = true,
  }) {
    String? txId;
    if (logToLedger && costPaisa > 0) {
      final tx = moneyService.recordTransaction(
        amountPaisa: costPaisa,
        type: TransactionType.expense,
        category: ExpenseCategory.utilities,
        notes: 'Subscription: ${name.trim()}',
        date: DateTime.now(),
      );
      txId = tx.id;
    }
    final item = SubscriptionItem(
      id: 'sub_${DateTime.now().microsecondsSinceEpoch}_${++_idCounter}',
      name: name.trim(),
      costPaisa: costPaisa,
      cycle: cycle,
      customCycleDays: customCycleDays,
      nextRenewalDate: nextRenewalDate,
      reminderDaysBefore: reminderDaysBefore,
      linkedExpenseId: txId,
    );
    repository.saveSubscription(item);
    onChanged?.call();
    return item;
  }

  PackItem addPack({
    required String name,
    String kind = 'data',
    required int costPaisa,
    required DateTime expiryDate,
    String allowanceLabel = '',
    bool logToLedger = true,
  }) {
    String? txId;
    if (logToLedger && costPaisa > 0) {
      final tx = moneyService.recordTransaction(
        amountPaisa: costPaisa,
        type: TransactionType.expense,
        category: ExpenseCategory.utilities,
        notes: 'Pack: ${name.trim()}',
        date: DateTime.now(),
      );
      txId = tx.id;
    }
    final item = PackItem(
      id: 'pack_${DateTime.now().microsecondsSinceEpoch}_${++_idCounter}',
      name: name.trim(),
      kind: kind,
      costPaisa: costPaisa,
      expiryDate: expiryDate,
      allowanceLabel: allowanceLabel,
      linkedExpenseId: txId,
    );
    repository.savePack(item);
    onChanged?.call();
    return item;
  }

  /// Unified chronological Bills Calendar combining subscriptions, packs, and warranties.
  List<BillCalendarEvent> buildBillsCalendar({int horizonDays = 60, DateTime? now}) {
    final ref = now ?? DateTime.now();
    final cutoff = ref.add(Duration(days: horizonDays));
    final events = <BillCalendarEvent>[];

    for (final s in repository.getSubscriptions()) {
      if (!s.isActive || s.nextRenewalDate.isAfter(cutoff)) continue;
      events.add(BillCalendarEvent(
        id: 'bill_sub_${s.id}',
        title: s.name,
        kind: 'subscription',
        date: s.nextRenewalDate,
        amountPaisa: s.costPaisa,
      ));
    }
    for (final p in repository.getPacks()) {
      if (p.expiryDate.isAfter(cutoff)) continue;
      events.add(BillCalendarEvent(
        id: 'bill_pack_${p.id}',
        title: '${p.name} (${p.allowanceLabel})',
        kind: 'pack',
        date: p.expiryDate,
        amountPaisa: p.costPaisa,
      ));
    }
    for (final w in repository.getWarranties()) {
      if (w.warrantyEndDate.isAfter(cutoff)) continue;
      events.add(BillCalendarEvent(
        id: 'bill_war_${w.id}',
        title: 'Warranty ends: ${w.itemName}',
        kind: 'warranty',
        date: w.warrantyEndDate,
      ));
    }
    events.sort((a, b) => a.date.compareTo(b.date));
    return events;
  }

  // --- Medicine Reminders (Reminder-Only + Alarm Engine Integration) ---

  MedicineSchedule addMedicineReminder({
    required String name,
    required List<String> timesHhmm,
    DateTime? refillDate,
    String notes = '',
  }) {
    final alarmIds = <String>[];
    final currentAlarms = alarmsReader != null ? List<AlarmItem>.from(alarmsReader!()) : <AlarmItem>[];

    for (final t in timesHhmm) {
      final parts = t.split(':');
      if (parts.length != 2) continue;
      final h = int.tryParse(parts[0]);
      final m = int.tryParse(parts[1]);
      if (h == null || m == null || h < 0 || h > 23 || m < 0 || m > 59) continue;

      final alarmId = 'alarm_med_${DateTime.now().microsecondsSinceEpoch}_${++_idCounter}';
      alarmIds.add(alarmId);
      currentAlarms.add(AlarmItem(
        id: alarmId,
        label: 'Medicine reminder: ${name.trim()}',
        hour: h,
        minute: m,
        repeatDays: const [1, 2, 3, 4, 5, 6, 7],
        isEnabled: true,
        challengeType: AlarmChallengeType.math,
        difficulty: ChallengeDifficulty.easy,
        snoozeAllowed: true,
      ));
    }
    if (alarmsWriter != null && alarmIds.isNotEmpty) {
      alarmsWriter!(currentAlarms);
    }

    final schedule = MedicineSchedule(
      id: 'med_${DateTime.now().microsecondsSinceEpoch}_${++_idCounter}',
      name: name.trim(),
      timesHhmm: List.unmodifiable(timesHhmm),
      refillDate: refillDate,
      linkedAlarmIds: alarmIds,
      notes: notes.trim(),
    );
    repository.saveMedicineSchedule(schedule);
    onChanged?.call();
    return schedule;
  }

  DoseLog confirmDose({
    required String scheduleId,
    required String scheduledTimeHhmm,
    required bool taken,
    DateTime? loggedAt,
  }) {
    final sched = repository
        .getMedicineSchedules()
        .firstWhere((m) => m.id == scheduleId);
    final log = DoseLog(
      id: 'dose_${DateTime.now().microsecondsSinceEpoch}_${++_idCounter}',
      scheduleId: scheduleId,
      medicineName: sched.name,
      scheduledTimeHhmm: scheduledTimeHhmm,
      taken: taken,
      loggedAt: loggedAt ?? DateTime.now(),
    );
    repository.addDoseLog(log);
    onChanged?.call();
    return log;
  }

  List<DoseLog> doseLogsFor(String scheduleId) =>
      repository.getDoseLogs(scheduleId: scheduleId);

  // --- Receipts & Warranties ---

  WarrantyItem addWarranty({
    required String itemName,
    String? linkedExpenseId,
    String? receiptPhotoPath,
    required DateTime purchaseDate,
    required DateTime warrantyEndDate,
    String notes = '',
  }) {
    final item = WarrantyItem(
      id: 'war_${DateTime.now().microsecondsSinceEpoch}_${++_idCounter}',
      itemName: itemName.trim(),
      linkedExpenseId: linkedExpenseId,
      receiptPhotoPath: receiptPhotoPath,
      purchaseDate: purchaseDate,
      warrantyEndDate: warrantyEndDate,
      notes: notes.trim(),
    );
    repository.saveWarranty(item);
    onChanged?.call();
    return item;
  }

  // --- Offline Trips ---

  TripPlan createTripPlan({
    required String title,
    required String destination,
    required DateTime startDate,
    required DateTime endDate,
    int budgetPaisa = 0,
    List<String> itinerarySteps = const [],
    List<String> linkedVaultItemIds = const [],
    String? packingTemplateKey,
  }) {
    final trip = TripPlan(
      id: 'trip_plan_${DateTime.now().microsecondsSinceEpoch}_${++_idCounter}',
      title: title.trim(),
      destination: destination.trim(),
      startDate: startDate,
      endDate: endDate,
      budgetPaisa: budgetPaisa,
      itinerarySteps: itinerarySteps,
      linkedVaultItemIds: linkedVaultItemIds,
    );
    repository.saveTrip(trip);

    final templateItems =
        packingTemplateKey != null ? packingTemplates[packingTemplateKey] : null;
    if (templateItems != null) {
      for (final label in templateItems) {
        repository.saveTripItem(TripPackingItem(
          id: 'tpi_${DateTime.now().microsecondsSinceEpoch}_${++_idCounter}',
          tripId: trip.id,
          label: label,
        ));
      }
    }
    onChanged?.call();
    return trip;
  }

  void recordTripExpense({
    required String tripId,
    required int amountPaisa,
    required String notes,
  }) {
    final trip = repository.getTripById(tripId);
    if (trip == null || amountPaisa <= 0) return;
    moneyService.recordTransaction(
      amountPaisa: amountPaisa,
      type: TransactionType.expense,
      category: ExpenseCategory.transport,
      notes: 'Trip (${trip.title}): $notes',
      date: DateTime.now(),
    );
    repository.saveTrip(trip.copyWith(spentPaisa: trip.spentPaisa + amountPaisa));
    onChanged?.call();
  }

  void togglePackingItem(String itemId) {
    final item = repository
        .getTripItems()
        .firstWhere((i) => i.id == itemId);
    repository.saveTripItem(item.copyWith(isPacked: !item.isPacked));
    onChanged?.call();
  }

  List<TripPackingItem> packingItemsFor(String tripId) =>
      repository.getTripItems(tripId: tripId);
}
