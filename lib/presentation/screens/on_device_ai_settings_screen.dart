import 'package:flutter/material.dart';

import '../../core/design/app_tokens.dart';
import '../../data/app_repository.dart';
import '../../domain/models/on_device_ai_models.dart';
import '../../domain/services/on_device_ai_service.dart';

/// Part 24 unified Settings screen listing EVERY AI feature with ON/OFF flags,
/// EXPERIMENTAL badges, exact data-usage disclosures, plus Voice Diary typed
/// fallback and ADR-0022 Receipt Extraction preview.
class OnDeviceAiSettingsScreen extends StatefulWidget {
  final AppRepository repository;
  final bool isBangla;

  const OnDeviceAiSettingsScreen({
    super.key,
    required this.repository,
    this.isBangla = false,
  });

  @override
  State<OnDeviceAiSettingsScreen> createState() =>
      _OnDeviceAiSettingsScreenState();
}

class _OnDeviceAiSettingsScreenState extends State<OnDeviceAiSettingsScreen> {
  final TextEditingController _diaryController = TextEditingController();
  final TextEditingController _receiptController = TextEditingController();
  ReceiptExtractionResult? _receiptResult;
  String? _statusMessage;

  @override
  void dispose() {
    _diaryController.dispose();
    _receiptController.dispose();
    super.dispose();
  }

  void _toggleFeature(String id, bool value) {
    final repo = widget.repository;
    final flags = repo.onDeviceAiFlags;
    switch (id) {
      case 'online_assistant':
        repo.updateOnDeviceAiFlags(flags.copyWith(onlineAssistantEnabled: value));
        break;
      case 'ai_coach':
        repo.reviewRepository.aiCoachEnabled = value;
        repo.notifyDataChanged();
        break;
      case 'voice_diary':
        repo.updateOnDeviceAiFlags(flags.copyWith(voiceDiaryEnabled: value));
        break;
      case 'offline_tool_router':
        repo.updateOnDeviceAiFlags(flags.copyWith(offlineToolRouterEnabled: value));
        break;
      case 'auto_categorization':
        repo.updateOnDeviceAiFlags(flags.copyWith(autoCategorizationEnabled: value));
        break;
      case 'receipt_extraction':
        repo.updateOnDeviceAiFlags(flags.copyWith(receiptExtractionEnabled: value));
        break;
    }
    setState(() {});
  }

  Future<void> _saveVoiceDiaryDraft() async {
    final text = _diaryController.text.trim();
    if (text.isEmpty) return;
    final draft = await widget.repository.onDeviceAiService.draftFromAudioOrFallback(
      audioPath: '',
      typedFallback: text,
      languageCode: widget.isBangla ? 'bn-BD' : 'en-US',
    );
    final note = widget.repository.onDeviceAiService.saveVoiceDiaryNote(draft);
    _diaryController.clear();
    if (!mounted) return;
    setState(() {
      _statusMessage = 'Saved "${note.title}" (${draft.source}).';
    });
  }

  void _runReceiptExtract() {
    final res = ReceiptTextExtractor.extract(
      _receiptController.text,
      flags: widget.repository.onDeviceAiFlags,
    );
    setState(() => _receiptResult = res);
  }

  @override
  Widget build(BuildContext context) {
    final bn = widget.isBangla;
    final repo = widget.repository;
    final flags = repo.onDeviceAiFlags;
    final features = repo.onDeviceAiService.listAllAiFeatures(
      flags: flags,
      aiCoachEnabled: repo.reviewRepository.aiCoachEnabled,
    );

    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        foregroundColor: AppColors.textPrimary,
        title: Text(
          bn ? 'এআই ও অন-ডিভাইস নিয়ন্ত্রণ' : 'AI Features & On-Device AI',
          style: const TextStyle(color: AppColors.accentLime, fontWeight: FontWeight.bold),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            bn
                ? 'সব পরীক্ষামূলক (EXPERIMENTAL) ফ্ল্যাগ ডিফল্টভাবে বন্ধ থাকে। বন্ধ থাকলে অ্যাপ সম্পূর্ণ অপরিবর্তিত থাকে।'
                : 'All EXPERIMENTAL flags default OFF. With flags off, DayBook behavior is completely unchanged.',
            style: const TextStyle(color: AppColors.textSecondary, fontSize: 12, height: 1.4),
          ),
          const SizedBox(height: 12),
          for (final feat in features)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Material(
                color: AppColors.surface1,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.card),
                  side: BorderSide(
                    color: feat.enabled ? AppColors.accentLime : AppColors.border,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: SwitchListTile(
                key: ValueKey('ai_flag_${feat.id}'),
                activeThumbColor: AppColors.accentLime,
                title: Row(
                  children: [
                    Flexible(
                      child: Text(
                        bn ? feat.titleBn : feat.titleEn,
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                    ),
                    if (feat.experimental) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppColors.surface2,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: AppColors.accentLime),
                        ),
                        child: const Text(
                          'EXPERIMENTAL',
                          style: TextStyle(
                            color: AppColors.accentLime,
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                subtitle: Text(
                  bn ? feat.dataUsedBn : feat.dataUsedEn,
                  style: const TextStyle(color: AppColors.textSecondary, fontSize: 11.5),
                ),
                value: feat.enabled,
                onChanged: (v) => _toggleFeature(feat.id, v),
              ),
            ),
          ),
          if (flags.voiceDiaryEnabled) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.surface1,
                borderRadius: BorderRadius.circular(AppRadius.card),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    bn ? 'ভয়েস ডায়েরি (টাইপড ফলব্যাক)' : 'Voice Diary (Typed Fallback)',
                    style: const TextStyle(color: AppColors.accentLime, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    repo.onDeviceAiService.voiceDiaryPort.engineLabel,
                    style: const TextStyle(color: AppColors.textSecondary, fontSize: 11),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _diaryController,
                    maxLines: 3,
                    style: const TextStyle(color: AppColors.textPrimary),
                    decoration: InputDecoration(
                      hintText: bn ? 'আপনার নোট লিখুন বা সম্পাদনা করুন...' : 'Type or edit diary transcript...',
                    ),
                  ),
                  const SizedBox(height: 8),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.accentLime,
                      foregroundColor: AppColors.textOnLime,
                    ),
                    onPressed: _saveVoiceDiaryDraft,
                    child: Text(bn ? 'নোট সংরক্ষণ করুন' : 'Save Diary Note'),
                  ),
                ],
              ),
            ),
          ],
          if (flags.receiptExtractionEnabled) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.surface1,
                borderRadius: BorderRadius.circular(AppRadius.card),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    bn ? 'রসিদ এক্সট্র্যাকশন (ADR-0022)' : 'Receipt Extraction Preview (ADR-0022)',
                    style: const TextStyle(color: AppColors.accentLime, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _receiptController,
                    maxLines: 3,
                    style: const TextStyle(color: AppColors.textPrimary),
                    decoration: const InputDecoration(
                      hintText: 'Super Shop\n2026-12-30\nTotal: 450.50',
                    ),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: _runReceiptExtract,
                    child: Text(bn ? 'বিশ্লেষণ করুন' : 'Extract Total & Date'),
                  ),
                  if (_receiptResult != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Total: ${_receiptResult!.totalPaisa != null ? "৳${(_receiptResult!.totalPaisa! / 100).toStringAsFixed(2)}" : "—"} | Date: ${_receiptResult!.dateIso ?? "—"}',
                      style: const TextStyle(color: AppColors.textPrimary, fontSize: 12),
                    ),
                    Text(
                      _receiptResult!.caveat,
                      style: const TextStyle(color: AppColors.textSecondary, fontSize: 11),
                    ),
                  ],
                ],
              ),
            ),
          ],
          if (_statusMessage != null) ...[
            const SizedBox(height: 10),
            Text(_statusMessage!, style: const TextStyle(color: AppColors.accentLime, fontSize: 12)),
          ],
        ],
      ),
    );
  }
}
