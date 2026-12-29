import 'package:flutter/foundation.dart';

import '../../core/enums/task_priority.dart';

/// Persisted Part 24 experimental On-Device AI feature flags.
/// ALL experimental flags default to `false` so app behavior is unchanged when off.
@immutable
class OnDeviceAiFlags {
  final bool onlineAssistantEnabled;
  final bool voiceDiaryEnabled;
  final bool offlineToolRouterEnabled;
  final bool autoCategorizationEnabled;
  final bool receiptExtractionEnabled;
  final int minRamGbForOfflineModel;

  const OnDeviceAiFlags({
    this.onlineAssistantEnabled = false,
    this.voiceDiaryEnabled = false,
    this.offlineToolRouterEnabled = false,
    this.autoCategorizationEnabled = false,
    this.receiptExtractionEnabled = false,
    this.minRamGbForOfflineModel = 4,
  });

  bool get anyExperimentalEnabled =>
      voiceDiaryEnabled ||
      offlineToolRouterEnabled ||
      autoCategorizationEnabled ||
      receiptExtractionEnabled;

  OnDeviceAiFlags copyWith({
    bool? onlineAssistantEnabled,
    bool? voiceDiaryEnabled,
    bool? offlineToolRouterEnabled,
    bool? autoCategorizationEnabled,
    bool? receiptExtractionEnabled,
    int? minRamGbForOfflineModel,
  }) =>
      OnDeviceAiFlags(
        onlineAssistantEnabled:
            onlineAssistantEnabled ?? this.onlineAssistantEnabled,
        voiceDiaryEnabled: voiceDiaryEnabled ?? this.voiceDiaryEnabled,
        offlineToolRouterEnabled:
            offlineToolRouterEnabled ?? this.offlineToolRouterEnabled,
        autoCategorizationEnabled:
            autoCategorizationEnabled ?? this.autoCategorizationEnabled,
        receiptExtractionEnabled:
            receiptExtractionEnabled ?? this.receiptExtractionEnabled,
        minRamGbForOfflineModel:
            (minRamGbForOfflineModel ?? this.minRamGbForOfflineModel).clamp(2, 16),
      );

  Map<String, dynamic> toJson() => {
        'onlineAssistantEnabled': onlineAssistantEnabled,
        'voiceDiaryEnabled': voiceDiaryEnabled,
        'offlineToolRouterEnabled': offlineToolRouterEnabled,
        'autoCategorizationEnabled': autoCategorizationEnabled,
        'receiptExtractionEnabled': receiptExtractionEnabled,
        'minRamGbForOfflineModel': minRamGbForOfflineModel,
      };

  factory OnDeviceAiFlags.fromJson(Map<String, dynamic> json) => OnDeviceAiFlags(
        onlineAssistantEnabled: json['onlineAssistantEnabled'] == true,
        voiceDiaryEnabled: json['voiceDiaryEnabled'] == true,
        offlineToolRouterEnabled: json['offlineToolRouterEnabled'] == true,
        autoCategorizationEnabled: json['autoCategorizationEnabled'] == true,
        receiptExtractionEnabled: json['receiptExtractionEnabled'] == true,
        minRamGbForOfflineModel:
            ((json['minRamGbForOfflineModel'] as num?)?.toInt() ?? 4).clamp(2, 16),
      );
}

@immutable
class VoiceDiaryDraft {
  final String rawTranscript;
  final String editedText;
  final String source; // 'on_device_asr' | 'typed_fallback'
  final bool modelAvailable;

  const VoiceDiaryDraft({
    required this.rawTranscript,
    required this.editedText,
    required this.source,
    required this.modelAvailable,
  });
}

@immutable
class OfflineToolProposal {
  final String toolName;
  final Map<String, dynamic> args;
  final double confidence;
  final bool requiresConfirmation;
  final String routedBy; // 'local_rule_fallback' | 'on_device_model'
  final String? blockedReason;

  const OfflineToolProposal({
    required this.toolName,
    required this.args,
    required this.confidence,
    this.requiresConfirmation = false,
    this.routedBy = 'local_rule_fallback',
    this.blockedReason,
  });
}

@immutable
class AutoCategorySuggestion {
  final String? suggestedAreaId;
  final String? suggestedCategory;
  final TaskPriority? suggestedPriority;
  final double confidence;
  final String reason;

  const AutoCategorySuggestion({
    this.suggestedAreaId,
    this.suggestedCategory,
    this.suggestedPriority,
    required this.confidence,
    required this.reason,
  });
}

@immutable
class ReceiptExtractionResult {
  final int? totalPaisa;
  final String? dateIso;
  final String? merchantHint;
  final bool bengaliScriptDetected;
  final String caveat;

  const ReceiptExtractionResult({
    this.totalPaisa,
    this.dateIso,
    this.merchantHint,
    required this.bengaliScriptDetected,
    required this.caveat,
  });
}

@immutable
class AiFeatureDisclosure {
  final String id;
  final String titleEn;
  final String titleBn;
  final bool experimental;
  final String dataUsedEn;
  final String dataUsedBn;
  final bool enabled;

  const AiFeatureDisclosure({
    required this.id,
    required this.titleEn,
    required this.titleBn,
    required this.experimental,
    required this.dataUsedEn,
    required this.dataUsedBn,
    required this.enabled,
  });
}
