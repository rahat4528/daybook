import 'package:flutter/material.dart';

enum AreaLineStyle {
  solid,
  dashed,
  dotted;

  String label({bool isBangla = false}) {
    switch (this) {
      case AreaLineStyle.solid:
        return isBangla ? 'সলিড লাইন' : 'Solid line';
      case AreaLineStyle.dashed:
        return isBangla ? 'ড্যাশড লাইন' : 'Dashed line';
      case AreaLineStyle.dotted:
        return isBangla ? 'ডটেড লাইন' : 'Dotted line';
    }
  }
}

enum AreaTargetType {
  hoursPerWeek('hours_per_week'),
  touchesPerWeek('touches_per_week');

  final String value;
  const AreaTargetType(this.value);

  static AreaTargetType fromString(String? raw) {
    return AreaTargetType.values.firstWhere(
      (e) => e.value == raw || e.name == raw,
      orElse: () => AreaTargetType.touchesPerWeek,
    );
  }

  String unitLabel({bool isBangla = false}) {
    switch (this) {
      case AreaTargetType.hoursPerWeek:
        return isBangla ? 'ঘণ্টা/সপ্তাহ' : 'h/week';
      case AreaTargetType.touchesPerWeek:
        return isBangla ? 'টাচ/সপ্তাহ' : 'touches/week';
    }
  }
}

/// Monochrome Material icon resolver keyed by string ID (never hue-only encoding).
IconData resolveAreaIcon(String iconKey) {
  switch (iconKey) {
    case 'favorite_outline':
      return Icons.favorite_outline;
    case 'family_restroom':
      return Icons.family_restroom;
    case 'work_outline':
      return Icons.work_outline;
    case 'account_balance_wallet_outlined':
      return Icons.account_balance_wallet_outlined;
    case 'groups_outlined':
      return Icons.groups_outlined;
    case 'trending_up':
      return Icons.trending_up;
    case 'mosque_outlined':
      return Icons.mosque_outlined;
    case 'sports_esports_outlined':
      return Icons.sports_esports_outlined;
    case 'school_outlined':
      return Icons.school_outlined;
    case 'auto_stories_outlined':
      return Icons.auto_stories_outlined;
    case 'fitness_center':
      return Icons.fitness_center;
    case 'home_outlined':
      return Icons.home_outlined;
    case 'palette_outlined':
      return Icons.palette_outlined;
    case 'flight_outlined':
      return Icons.flight_outlined;
    default:
      return Icons.category_outlined;
  }
}

const List<String> availableAreaIconKeys = [
  'favorite_outline',
  'family_restroom',
  'work_outline',
  'account_balance_wallet_outlined',
  'groups_outlined',
  'trending_up',
  'mosque_outlined',
  'sports_esports_outlined',
  'school_outlined',
  'auto_stories_outlined',
  'fitness_center',
  'home_outlined',
  'palette_outlined',
  'flight_outlined',
];

@immutable
class LifeArea {
  static const String healthId = 'area_health';
  static const String familyId = 'area_family';
  static const String studyWorkId = 'area_study_work';
  static const String moneyId = 'area_money';
  static const String socialId = 'area_social';
  static const String growthId = 'area_growth';
  static const String faithId = 'area_faith';
  static const String funId = 'area_fun';

  final String id;
  final String nameEn;
  final String nameBn;
  final String iconKey;
  final AreaLineStyle lineStyle;
  final int sortOrder;
  final bool isDefault;
  final bool isArchived;
  final DateTime createdAt;
  final DateTime updatedAt;

  const LifeArea({
    required this.id,
    required this.nameEn,
    required this.nameBn,
    this.iconKey = 'category_outlined',
    this.lineStyle = AreaLineStyle.solid,
    this.sortOrder = 0,
    this.isDefault = false,
    this.isArchived = false,
    required this.createdAt,
    required this.updatedAt,
  });

  String label({bool isBangla = false}) => isBangla ? nameBn : nameEn;

  static List<LifeArea> defaults({DateTime? now}) {
    final ts = now ?? DateTime.now();
    return [
      LifeArea(
        id: healthId,
        nameEn: 'Health',
        nameBn: 'স্বাস্থ্য',
        iconKey: 'favorite_outline',
        lineStyle: AreaLineStyle.solid,
        sortOrder: 0,
        isDefault: true,
        createdAt: ts,
        updatedAt: ts,
      ),
      LifeArea(
        id: familyId,
        nameEn: 'Family',
        nameBn: 'পরিবার',
        iconKey: 'family_restroom',
        lineStyle: AreaLineStyle.dashed,
        sortOrder: 1,
        isDefault: true,
        createdAt: ts,
        updatedAt: ts,
      ),
      LifeArea(
        id: studyWorkId,
        nameEn: 'Study/Work',
        nameBn: 'পড়াশোনা ও কাজ',
        iconKey: 'work_outline',
        lineStyle: AreaLineStyle.solid,
        sortOrder: 2,
        isDefault: true,
        createdAt: ts,
        updatedAt: ts,
      ),
      LifeArea(
        id: moneyId,
        nameEn: 'Money',
        nameBn: 'টাকা',
        iconKey: 'account_balance_wallet_outlined',
        lineStyle: AreaLineStyle.dotted,
        sortOrder: 3,
        isDefault: true,
        createdAt: ts,
        updatedAt: ts,
      ),
      LifeArea(
        id: socialId,
        nameEn: 'Social',
        nameBn: 'সামাজিক',
        iconKey: 'groups_outlined',
        lineStyle: AreaLineStyle.dashed,
        sortOrder: 4,
        isDefault: true,
        createdAt: ts,
        updatedAt: ts,
      ),
      LifeArea(
        id: growthId,
        nameEn: 'Growth',
        nameBn: 'উন্নতি',
        iconKey: 'trending_up',
        lineStyle: AreaLineStyle.solid,
        sortOrder: 5,
        isDefault: true,
        createdAt: ts,
        updatedAt: ts,
      ),
      LifeArea(
        id: faithId,
        nameEn: 'Faith',
        nameBn: 'ইবাদত ও বিশ্বাস',
        iconKey: 'mosque_outlined',
        lineStyle: AreaLineStyle.dotted,
        sortOrder: 6,
        isDefault: true,
        createdAt: ts,
        updatedAt: ts,
      ),
      LifeArea(
        id: funId,
        nameEn: 'Fun',
        nameBn: 'আনন্দ',
        iconKey: 'sports_esports_outlined',
        lineStyle: AreaLineStyle.dashed,
        sortOrder: 7,
        isDefault: true,
        createdAt: ts,
        updatedAt: ts,
      ),
    ];
  }

  LifeArea copyWith({
    String? id,
    String? nameEn,
    String? nameBn,
    String? iconKey,
    AreaLineStyle? lineStyle,
    int? sortOrder,
    bool? isDefault,
    bool? isArchived,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return LifeArea(
      id: id ?? this.id,
      nameEn: nameEn ?? this.nameEn,
      nameBn: nameBn ?? this.nameBn,
      iconKey: iconKey ?? this.iconKey,
      lineStyle: lineStyle ?? this.lineStyle,
      sortOrder: sortOrder ?? this.sortOrder,
      isDefault: isDefault ?? this.isDefault,
      isArchived: isArchived ?? this.isArchived,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name_en': nameEn,
        'name_bn': nameBn,
        'icon_key': iconKey,
        'line_style': lineStyle.name,
        'sort_order': sortOrder,
        'is_default': isDefault,
        'is_archived': isArchived,
        'created_at': createdAt.toIso8601String(),
        'updated_at': updatedAt.toIso8601String(),
      };

  factory LifeArea.fromJson(Map<String, dynamic> json) => LifeArea(
        id: json['id'] as String,
        nameEn: json['name_en'] as String? ?? json['nameEn'] as String? ?? 'Area',
        nameBn: json['name_bn'] as String? ??
            json['nameBn'] as String? ??
            json['name_en'] as String? ??
            'ক্ষেত্র',
        iconKey: json['icon_key'] as String? ?? json['iconKey'] as String? ?? 'category_outlined',
        lineStyle: AreaLineStyle.values.firstWhere(
          (e) => e.name == (json['line_style'] ?? json['lineStyle']),
          orElse: () => AreaLineStyle.solid,
        ),
        sortOrder: (json['sort_order'] ?? json['sortOrder']) as int? ?? 0,
        isDefault: json['is_default'] == true || json['is_default'] == 1,
        isArchived: json['is_archived'] == true || json['is_archived'] == 1,
        createdAt: DateTime.tryParse((json['created_at'] ?? json['createdAt'] ?? '').toString()) ?? DateTime.now(),
        updatedAt: DateTime.tryParse((json['updated_at'] ?? json['updatedAt'] ?? '').toString()) ?? DateTime.now(),
      );
}

@immutable
class AreaTarget {
  final String id;
  final String areaId;
  final AreaTargetType targetType;
  final double targetValue;
  final String effectiveFromWeek;
  final bool isActive;
  final DateTime createdAt;

  const AreaTarget({
    required this.id,
    required this.areaId,
    required this.targetType,
    required this.targetValue,
    required this.effectiveFromWeek,
    this.isActive = true,
    required this.createdAt,
  });

  AreaTarget copyWith({
    String? id,
    String? areaId,
    AreaTargetType? targetType,
    double? targetValue,
    String? effectiveFromWeek,
    bool? isActive,
    DateTime? createdAt,
  }) {
    return AreaTarget(
      id: id ?? this.id,
      areaId: areaId ?? this.areaId,
      targetType: targetType ?? this.targetType,
      targetValue: targetValue ?? this.targetValue,
      effectiveFromWeek: effectiveFromWeek ?? this.effectiveFromWeek,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'area_id': areaId,
        'target_type': targetType.value,
        'target_value': targetValue,
        'effective_from_week': effectiveFromWeek,
        'is_active': isActive,
        'created_at': createdAt.toIso8601String(),
      };

  factory AreaTarget.fromJson(Map<String, dynamic> json) => AreaTarget(
        id: json['id'] as String,
        areaId: (json['area_id'] ?? json['areaId']) as String,
        targetType: AreaTargetType.fromString((json['target_type'] ?? json['targetType']) as String?),
        targetValue: ((json['target_value'] ?? json['targetValue']) as num).toDouble(),
        effectiveFromWeek: (json['effective_from_week'] ?? json['effectiveFromWeek'] ?? '') as String,
        isActive: json['is_active'] == null || json['is_active'] == true || json['is_active'] == 1,
        createdAt: DateTime.tryParse((json['created_at'] ?? json['createdAt'] ?? '').toString()) ?? DateTime.now(),
      );
}

@immutable
class AreaContributor {
  final String entityType; // task | habit | goal | focus | expense | note | entry
  final String entityId;
  final String title;
  final DateTime ts;
  final int? minutes;
  final bool isEstimated;

  const AreaContributor({
    required this.entityType,
    required this.entityId,
    required this.title,
    required this.ts,
    this.minutes,
    this.isEstimated = false,
  });

  Map<String, dynamic> toJson() => {
        'entity_type': entityType,
        'entity_id': entityId,
        'title': title,
        'ts': ts.toIso8601String(),
        'minutes': minutes,
        'is_estimated': isEstimated,
      };
}

@immutable
class AreaSpokeMetric {
  final LifeArea area;
  final AreaTarget? target;
  final double actualValue;
  final int trackedMinutes;
  final int estimatedMinutes;
  final bool hasEstimatedHours;
  final double? score; // 0.0..1.0 when target exists; null when untargeted
  final double? fourWeekAvgScore;
  final double fourWeekAvgActual;
  final int contributorCount;
  final List<AreaContributor> contributors;
  final DateTime? lastEntryAt;
  final int? daysSinceLastEntry;

  const AreaSpokeMetric({
    required this.area,
    this.target,
    required this.actualValue,
    required this.trackedMinutes,
    required this.estimatedMinutes,
    required this.hasEstimatedHours,
    this.score,
    this.fourWeekAvgScore,
    required this.fourWeekAvgActual,
    required this.contributorCount,
    this.contributors = const [],
    this.lastEntryAt,
    this.daysSinceLastEntry,
  });

  bool get hasTarget => target != null && target!.targetValue > 0;

  String formattedActual({bool isBangla = false}) {
    if (target?.targetType == AreaTargetType.hoursPerWeek) {
      final hrs = actualValue.toStringAsFixed(actualValue == actualValue.roundToDouble() ? 0 : 1);
      final estSuffix = hasEstimatedHours ? (isBangla ? ' ≈ আনুমানিক' : ' ≈ estimated') : '';
      return '${hrs}h$estSuffix';
    }
    return '${actualValue.round()}';
  }

  String semanticsLabel({bool isBangla = false}) {
    final name = area.label(isBangla: isBangla);
    if (!hasTarget) {
      final touchesText = isBangla
          ? '$contributorCountটি এন্ট্রি, কোনো লক্ষ্য নির্ধারিত নয়'
          : '$contributorCount entries, no target set';
      return '$name: $touchesText. ${isBangla ? "বিস্তারিত দেখতে ডাবল ট্যাপ করুন।" : "Double tap to inspect."}';
    }

    final pct = ((score ?? 0) * 100).round();
    final avgPct = fourWeekAvgScore != null ? (fourWeekAvgScore! * 100).round() : null;
    final targetType = target!.targetType;
    final targetStr = targetType == AreaTargetType.hoursPerWeek
        ? '${target!.targetValue.toStringAsFixed(target!.targetValue == target!.targetValue.roundToDouble() ? 0 : 1)}h'
        : '${target!.targetValue.round()}';
    final estNote = (targetType == AreaTargetType.hoursPerWeek && hasEstimatedHours)
        ? (isBangla ? ' (≈ আনুমানিক)' : ' (≈ estimated)')
        : '';
    final actualStr = targetType == AreaTargetType.hoursPerWeek
        ? '${actualValue.toStringAsFixed(actualValue == actualValue.roundToDouble() ? 0 : 1)}h'
        : '${actualValue.round()}';

    if (isBangla) {
      final avgPart = avgPct != null ? ', ৪-সপ্তাহের গড় $avgPct%' : '';
      return '$name: লক্ষ্য $targetStr এর মধ্যে $actualStr$estNote ($pct%)$avgPart। বিস্তারিত দেখতে ডাবল ট্যাপ করুন।';
    }
    final avgPart = avgPct != null ? ', 4-week average $avgPct%' : '';
    return '$name: $actualStr$estNote of $targetStr ($pct%)$avgPart. Double tap to inspect.';
  }

  Map<String, dynamic> toSummaryJson() => {
        'area_id': area.id,
        'name_en': area.nameEn,
        'name_bn': area.nameBn,
        'target_type': target?.targetType.value,
        'target_value': target?.targetValue,
        'actual_value': actualValue,
        'tracked_minutes': trackedMinutes,
        'estimated_minutes': estimatedMinutes,
        'has_estimated_hours': hasEstimatedHours,
        'score': score,
        'four_week_avg_score': fourWeekAvgScore,
        'four_week_avg_actual': fourWeekAvgActual,
        'contributor_count': contributorCount,
      };
}

@immutable
class AreaBalanceReport {
  final String weekKey;
  final int weekStartDay;
  final DateTime weekStart;
  final DateTime weekEnd;
  final double lambdaWeight;
  final double? balanceIndex; // 0.0..1.0; null when no targeted areas exist
  final double? meanScore;
  final double? minScore;
  final LifeArea? lowestArea;
  final double penalty;
  final int unassignedCount;
  final List<AreaSpokeMetric> spokes;

  const AreaBalanceReport({
    required this.weekKey,
    required this.weekStartDay,
    required this.weekStart,
    required this.weekEnd,
    required this.lambdaWeight,
    required this.balanceIndex,
    required this.meanScore,
    required this.minScore,
    required this.lowestArea,
    required this.penalty,
    required this.unassignedCount,
    required this.spokes,
  });

  int get balanceIndexPercent => balanceIndex == null ? 0 : (balanceIndex! * 100).round();
}

@immutable
class AreaSnapshot {
  final String id;
  final String quarterKey; // e.g. 2026-Q4
  final double balanceIndex;
  final double lambdaWeight; // stored permanently so formula changes never rewrite history
  final int weekStartDay;
  final List<Map<String, dynamic>> spokeMetrics;
  final String? entryId;
  final DateTime createdAt;

  const AreaSnapshot({
    required this.id,
    required this.quarterKey,
    required this.balanceIndex,
    required this.lambdaWeight,
    required this.weekStartDay,
    required this.spokeMetrics,
    this.entryId,
    required this.createdAt,
  });

  int get balanceIndexPercent => (balanceIndex * 100).round();

  Map<String, dynamic> toJson() => {
        'id': id,
        'quarter_key': quarterKey,
        'balance_index': balanceIndex,
        'lambda_weight': lambdaWeight,
        'week_start_day': weekStartDay,
        'spoke_metrics_json': spokeMetrics,
        'entry_id': entryId,
        'created_at': createdAt.toIso8601String(),
      };

  factory AreaSnapshot.fromJson(Map<String, dynamic> json) => AreaSnapshot(
        id: json['id'] as String,
        quarterKey: json['quarter_key'] as String,
        balanceIndex: (json['balance_index'] as num).toDouble(),
        lambdaWeight: (json['lambda_weight'] as num).toDouble(),
        weekStartDay: json['week_start_day'] as int? ?? DateTime.sunday,
        spokeMetrics: (json['spoke_metrics_json'] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList(),
        entryId: json['entry_id'] as String?,
        createdAt: DateTime.tryParse((json['created_at'] ?? '').toString()) ?? DateTime.now(),
      );
}

@immutable
class AreaNudgeRecord {
  final String id;
  final String areaId;
  final String weekKey;
  final int daysInactive;
  final DateTime sentAt;

  const AreaNudgeRecord({
    required this.id,
    required this.areaId,
    required this.weekKey,
    required this.daysInactive,
    required this.sentAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'area_id': areaId,
        'week_key': weekKey,
        'days_inactive': daysInactive,
        'sent_at': sentAt.toIso8601String(),
      };

  factory AreaNudgeRecord.fromJson(Map<String, dynamic> json) => AreaNudgeRecord(
        id: json['id'] as String,
        areaId: json['area_id'] as String,
        weekKey: json['week_key'] as String,
        daysInactive: json['days_inactive'] as int,
        sentAt: DateTime.tryParse((json['sent_at'] ?? '').toString()) ?? DateTime.now(),
      );
}

@immutable
class AreaBackfillSuggestion {
  final String entityType; // task | habit | goal | focus | expense | note
  final String entityId;
  final String title;
  final String category;
  final String? suggestedAreaId;
  final String? selectedAreaId;

  const AreaBackfillSuggestion({
    required this.entityType,
    required this.entityId,
    required this.title,
    required this.category,
    required this.suggestedAreaId,
    required this.selectedAreaId,
  });

  AreaBackfillSuggestion copyWith({String? selectedAreaId}) => AreaBackfillSuggestion(
        entityType: entityType,
        entityId: entityId,
        title: title,
        category: category,
        suggestedAreaId: suggestedAreaId,
        selectedAreaId: selectedAreaId,
      );
}

@immutable
class AreaBackfillChange {
  final String entityType;
  final String entityId;
  final String? previousAreaId;
  final String? newAreaId;

  const AreaBackfillChange({
    required this.entityType,
    required this.entityId,
    required this.previousAreaId,
    required this.newAreaId,
  });
}

@immutable
class AreaBackfillUndoToken {
  final List<AreaBackfillChange> changes;
  final DateTime appliedAt;

  const AreaBackfillUndoToken({
    required this.changes,
    required this.appliedAt,
  });
}
