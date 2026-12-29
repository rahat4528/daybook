import 'package:flutter/foundation.dart';

// --- VAULT (stored ONLY in separate encrypted daybook_vault.sqlite) ---

enum VaultItemType {
  idDocument('id_document'),
  certificate('certificate'),
  ticket('ticket'),
  passport('passport'),
  license('license'),
  other('other');

  final String value;
  const VaultItemType(this.value);

  static VaultItemType fromString(String? raw) => VaultItemType.values.firstWhere(
        (e) => e.value == raw,
        orElse: () => VaultItemType.other,
      );

  String label({bool isBangla = false}) {
    switch (this) {
      case VaultItemType.idDocument:
        return isBangla ? 'পরিচয়পত্র' : 'ID Copy';
      case VaultItemType.certificate:
        return isBangla ? 'সনদপত্র' : 'Certificate';
      case VaultItemType.ticket:
        return isBangla ? 'টিকিট' : 'Ticket';
      case VaultItemType.passport:
        return isBangla ? 'পাসপোর্ট' : 'Passport';
      case VaultItemType.license:
        return isBangla ? 'লাইসেন্স' : 'License';
      case VaultItemType.other:
        return isBangla ? 'অন্যান্য' : 'Other';
    }
  }
}

@immutable
class VaultItem {
  final String id;
  final String title;
  final VaultItemType type;
  final String secretValue; // Stored strictly in separate encrypted vault DB.
  final String? attachmentPath;
  final DateTime? expiresAt;
  final String notes;
  final DateTime createdAt;

  const VaultItem({
    required this.id,
    required this.title,
    required this.type,
    required this.secretValue,
    this.attachmentPath,
    this.expiresAt,
    this.notes = '',
    required this.createdAt,
  });

  bool isExpiringWithinDays(int days, [DateTime? now]) {
    if (expiresAt == null) return false;
    final ref = now ?? DateTime.now();
    final diff = expiresAt!.difference(ref).inDays;
    return diff >= 0 && diff <= days;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'type': type.value,
        'secretValue': secretValue,
        'attachmentPath': attachmentPath,
        'expiresAt': expiresAt?.toIso8601String(),
        'notes': notes,
        'createdAt': createdAt.toIso8601String(),
      };

  factory VaultItem.fromJson(Map<String, dynamic> json) => VaultItem(
        id: json['id'] as String,
        title: json['title'] as String? ?? '',
        type: VaultItemType.fromString(json['type'] as String?),
        secretValue: json['secretValue'] as String? ?? '',
        attachmentPath: json['attachmentPath'] as String?,
        expiresAt: json['expiresAt'] != null
            ? DateTime.parse(json['expiresAt'] as String)
            : null,
        notes: json['notes'] as String? ?? '',
        createdAt: DateTime.parse(json['createdAt'] as String),
      );
}

// --- SUBSCRIPTIONS & PACKS ---

enum BillingCycle {
  weekly('weekly'),
  monthly('monthly'),
  yearly('yearly'),
  customDays('custom_days');

  final String value;
  const BillingCycle(this.value);

  static BillingCycle fromString(String? raw) => BillingCycle.values.firstWhere(
        (e) => e.value == raw,
        orElse: () => BillingCycle.monthly,
      );

  String label({bool isBangla = false}) {
    switch (this) {
      case BillingCycle.weekly:
        return isBangla ? 'সাপ্তাহিক' : 'Weekly';
      case BillingCycle.monthly:
        return isBangla ? 'মাসিক' : 'Monthly';
      case BillingCycle.yearly:
        return isBangla ? 'বার্ষিক' : 'Yearly';
      case BillingCycle.customDays:
        return isBangla ? 'কাস্টম দিন' : 'Custom Days';
    }
  }
}

@immutable
class SubscriptionItem {
  final String id;
  final String name;
  final int costPaisa; // Exact integer paisa (1 BDT = 100 paisa)
  final BillingCycle cycle;
  final int customCycleDays;
  final DateTime nextRenewalDate;
  final int reminderDaysBefore;
  final bool isActive;
  final String? linkedExpenseId;

  const SubscriptionItem({
    required this.id,
    required this.name,
    required this.costPaisa,
    this.cycle = BillingCycle.monthly,
    this.customCycleDays = 30,
    required this.nextRenewalDate,
    this.reminderDaysBefore = 3,
    this.isActive = true,
    this.linkedExpenseId,
  });

  /// Normalized monthly cost in integer paisa.
  int get monthlyCostPaisa {
    if (!isActive || costPaisa <= 0) return 0;
    switch (cycle) {
      case BillingCycle.weekly:
        return ((costPaisa * 52) / 12).round();
      case BillingCycle.monthly:
        return costPaisa;
      case BillingCycle.yearly:
        return (costPaisa / 12).round();
      case BillingCycle.customDays:
        final d = customCycleDays <= 0 ? 30 : customCycleDays;
        return ((costPaisa * 30.0) / d).round();
    }
  }

  double get costBdt => costPaisa / 100.0;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'costPaisa': costPaisa,
        'cycle': cycle.value,
        'customCycleDays': customCycleDays,
        'nextRenewalDate': nextRenewalDate.toIso8601String(),
        'reminderDaysBefore': reminderDaysBefore,
        'isActive': isActive,
        'linkedExpenseId': linkedExpenseId,
      };

  factory SubscriptionItem.fromJson(Map<String, dynamic> json) => SubscriptionItem(
        id: json['id'] as String,
        name: json['name'] as String? ?? '',
        costPaisa: (json['costPaisa'] as num?)?.toInt() ?? 0,
        cycle: BillingCycle.fromString(json['cycle'] as String?),
        customCycleDays: (json['customCycleDays'] as num?)?.toInt() ?? 30,
        nextRenewalDate: DateTime.parse(json['nextRenewalDate'] as String),
        reminderDaysBefore: (json['reminderDaysBefore'] as num?)?.toInt() ?? 3,
        isActive: json['isActive'] != false,
        linkedExpenseId: json['linkedExpenseId'] as String?,
      );
}

@immutable
class PackItem {
  final String id;
  final String name; // e.g. 'GP 30GB Data Pack'
  final String kind; // 'data' | 'minutes' | 'combo'
  final int costPaisa;
  final DateTime expiryDate;
  final String allowanceLabel; // e.g. '30 GB' / '500 min'
  final int reminderDaysBefore;
  final String? linkedExpenseId;

  const PackItem({
    required this.id,
    required this.name,
    this.kind = 'data',
    required this.costPaisa,
    required this.expiryDate,
    this.allowanceLabel = '',
    this.reminderDaysBefore = 2,
    this.linkedExpenseId,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'kind': kind,
        'costPaisa': costPaisa,
        'expiryDate': expiryDate.toIso8601String(),
        'allowanceLabel': allowanceLabel,
        'reminderDaysBefore': reminderDaysBefore,
        'linkedExpenseId': linkedExpenseId,
      };

  factory PackItem.fromJson(Map<String, dynamic> json) => PackItem(
        id: json['id'] as String,
        name: json['name'] as String? ?? '',
        kind: json['kind'] as String? ?? 'data',
        costPaisa: (json['costPaisa'] as num?)?.toInt() ?? 0,
        expiryDate: DateTime.parse(json['expiryDate'] as String),
        allowanceLabel: json['allowanceLabel'] as String? ?? '',
        reminderDaysBefore: (json['reminderDaysBefore'] as num?)?.toInt() ?? 2,
        linkedExpenseId: json['linkedExpenseId'] as String?,
      );
}

@immutable
class BillCalendarEvent {
  final String id;
  final String title;
  final String kind; // 'subscription' | 'pack' | 'warranty'
  final DateTime date;
  final int? amountPaisa;

  const BillCalendarEvent({
    required this.id,
    required this.title,
    required this.kind,
    required this.date,
    this.amountPaisa,
  });
}

// --- MEDICINE REMINDERS (REMINDER ONLY — NO DOSING ADVICE / INTERACTIONS) ---

@immutable
class MedicineSchedule {
  final String id;
  final String name;
  final List<String> timesHhmm; // e.g. ['08:00', '20:00']
  final DateTime? refillDate;
  final bool enabled;
  final List<String> linkedAlarmIds;
  final String notes; // User's own notes only.

  const MedicineSchedule({
    required this.id,
    required this.name,
    required this.timesHhmm,
    this.refillDate,
    this.enabled = true,
    this.linkedAlarmIds = const [],
    this.notes = '',
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'timesHhmm': timesHhmm,
        'refillDate': refillDate?.toIso8601String(),
        'enabled': enabled,
        'linkedAlarmIds': linkedAlarmIds,
        'notes': notes,
      };

  factory MedicineSchedule.fromJson(Map<String, dynamic> json) => MedicineSchedule(
        id: json['id'] as String,
        name: json['name'] as String? ?? '',
        timesHhmm: (json['timesHhmm'] as List?)?.map((e) => e.toString()).toList() ?? const [],
        refillDate: json['refillDate'] != null
            ? DateTime.parse(json['refillDate'] as String)
            : null,
        enabled: json['enabled'] != false,
        linkedAlarmIds: (json['linkedAlarmIds'] as List?)?.map((e) => e.toString()).toList() ?? const [],
        notes: json['notes'] as String? ?? '',
      );
}

@immutable
class DoseLog {
  final String id;
  final String scheduleId;
  final String medicineName;
  final String scheduledTimeHhmm;
  final bool taken; // true = taken, false = skipped
  final DateTime loggedAt;

  const DoseLog({
    required this.id,
    required this.scheduleId,
    required this.medicineName,
    required this.scheduledTimeHhmm,
    required this.taken,
    required this.loggedAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'scheduleId': scheduleId,
        'medicineName': medicineName,
        'scheduledTimeHhmm': scheduledTimeHhmm,
        'taken': taken,
        'loggedAt': loggedAt.toIso8601String(),
      };

  factory DoseLog.fromJson(Map<String, dynamic> json) => DoseLog(
        id: json['id'] as String,
        scheduleId: json['scheduleId'] as String? ?? '',
        medicineName: json['medicineName'] as String? ?? '',
        scheduledTimeHhmm: json['scheduledTimeHhmm'] as String? ?? '',
        taken: json['taken'] == true,
        loggedAt: DateTime.parse(json['loggedAt'] as String),
      );
}

// --- RECEIPTS & WARRANTIES ---

@immutable
class WarrantyItem {
  final String id;
  final String itemName;
  final String? linkedExpenseId;
  final String? receiptPhotoPath;
  final DateTime purchaseDate;
  final DateTime warrantyEndDate;
  final int reminderDaysBefore;
  final String notes;

  const WarrantyItem({
    required this.id,
    required this.itemName,
    this.linkedExpenseId,
    this.receiptPhotoPath,
    required this.purchaseDate,
    required this.warrantyEndDate,
    this.reminderDaysBefore = 14,
    this.notes = '',
  });

  bool isExpiringWithinDays(int days, [DateTime? now]) {
    final ref = now ?? DateTime.now();
    final diff = warrantyEndDate.difference(ref).inDays;
    return diff >= 0 && diff <= days;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'itemName': itemName,
        'linkedExpenseId': linkedExpenseId,
        'receiptPhotoPath': receiptPhotoPath,
        'purchaseDate': purchaseDate.toIso8601String(),
        'warrantyEndDate': warrantyEndDate.toIso8601String(),
        'reminderDaysBefore': reminderDaysBefore,
        'notes': notes,
      };

  factory WarrantyItem.fromJson(Map<String, dynamic> json) => WarrantyItem(
        id: json['id'] as String,
        itemName: json['itemName'] as String? ?? '',
        linkedExpenseId: json['linkedExpenseId'] as String?,
        receiptPhotoPath: json['receiptPhotoPath'] as String?,
        purchaseDate: DateTime.parse(json['purchaseDate'] as String),
        warrantyEndDate: DateTime.parse(json['warrantyEndDate'] as String),
        reminderDaysBefore: (json['reminderDaysBefore'] as num?)?.toInt() ?? 14,
        notes: json['notes'] as String? ?? '',
      );
}

// --- OFFLINE TRIPS (itinerary, packing templates, budget, vault doc links) ---

@immutable
class TripPlan {
  final String id;
  final String title;
  final String destination;
  final DateTime startDate;
  final DateTime endDate;
  final int budgetPaisa;
  final int spentPaisa;
  final List<String> itinerarySteps;
  final List<String> linkedVaultItemIds;

  const TripPlan({
    required this.id,
    required this.title,
    required this.destination,
    required this.startDate,
    required this.endDate,
    this.budgetPaisa = 0,
    this.spentPaisa = 0,
    this.itinerarySteps = const [],
    this.linkedVaultItemIds = const [],
  });

  TripPlan copyWith({
    int? spentPaisa,
    List<String>? itinerarySteps,
    List<String>? linkedVaultItemIds,
  }) =>
      TripPlan(
        id: id,
        title: title,
        destination: destination,
        startDate: startDate,
        endDate: endDate,
        budgetPaisa: budgetPaisa,
        spentPaisa: spentPaisa ?? this.spentPaisa,
        itinerarySteps: itinerarySteps ?? this.itinerarySteps,
        linkedVaultItemIds: linkedVaultItemIds ?? this.linkedVaultItemIds,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'destination': destination,
        'startDate': startDate.toIso8601String(),
        'endDate': endDate.toIso8601String(),
        'budgetPaisa': budgetPaisa,
        'spentPaisa': spentPaisa,
        'itinerarySteps': itinerarySteps,
        'linkedVaultItemIds': linkedVaultItemIds,
      };

  factory TripPlan.fromJson(Map<String, dynamic> json) => TripPlan(
        id: json['id'] as String,
        title: json['title'] as String? ?? '',
        destination: json['destination'] as String? ?? '',
        startDate: DateTime.parse(json['startDate'] as String),
        endDate: DateTime.parse(json['endDate'] as String),
        budgetPaisa: (json['budgetPaisa'] as num?)?.toInt() ?? 0,
        spentPaisa: (json['spentPaisa'] as num?)?.toInt() ?? 0,
        itinerarySteps:
            (json['itinerarySteps'] as List?)?.map((e) => e.toString()).toList() ?? const [],
        linkedVaultItemIds:
            (json['linkedVaultItemIds'] as List?)?.map((e) => e.toString()).toList() ?? const [],
      );
}

@immutable
class TripPackingItem {
  final String id;
  final String tripId;
  final String label;
  final bool isPacked;

  const TripPackingItem({
    required this.id,
    required this.tripId,
    required this.label,
    this.isPacked = false,
  });

  TripPackingItem copyWith({bool? isPacked}) => TripPackingItem(
        id: id,
        tripId: tripId,
        label: label,
        isPacked: isPacked ?? this.isPacked,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'tripId': tripId,
        'label': label,
        'isPacked': isPacked,
      };

  factory TripPackingItem.fromJson(Map<String, dynamic> json) => TripPackingItem(
        id: json['id'] as String,
        tripId: json['tripId'] as String? ?? '',
        label: json['label'] as String? ?? '',
        isPacked: json['isPacked'] == true,
      );
}
