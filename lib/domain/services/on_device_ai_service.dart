import '../../core/enums/task_priority.dart';
import '../../data/repositories/entries_repository.dart';
import '../models/day_page.dart';
import '../models/journal_entry.dart';
import '../models/on_device_ai_models.dart';
import '../models/rich_note.dart';
import '../models/task_item.dart';
import 'assistant_tool_engine.dart';

/// Port for an on-device speech transcription model (offline speech packs or small Whisper-class).
abstract class OnDeviceVoiceDiaryPort {
  bool get isModelInstalled;
  String get engineLabel;
  Future<String?> transcribeAudioClip(String filePath, {String languageCode = 'bn-BD'});
}

/// Honest fallback when no local ASR model weights are bundled/downloaded.
class UnavailableVoiceDiaryPort implements OnDeviceVoiceDiaryPort {
  const UnavailableVoiceDiaryPort();

  @override
  bool get isModelInstalled => false;

  @override
  String get engineLabel => 'Unavailable (no offline ASR model bundled)';

  @override
  Future<String?> transcribeAudioClip(String filePath, {String languageCode = 'bn-BD'}) async =>
      null;
}

/// Strictly on-device fixed-tool router fallback (Part 24).
/// ONLY outputs allowlisted tool names from [AssistantToolEngine.allowlistedTools].
/// Checks RAM gate for local model execution and never performs silent mutations.
class OfflineToolRouter {
  static bool passesRamGate({required int deviceRamGb, required int minRamGb}) =>
      deviceRamGb >= minRamGb;

  static OfflineToolProposal? route(
    String input, {
    required OnDeviceAiFlags flags,
    int deviceRamGb = 4,
  }) {
    if (!flags.offlineToolRouterEnabled) return null;
    if (!passesRamGate(deviceRamGb: deviceRamGb, minRamGb: flags.minRamGbForOfflineModel)) {
      return OfflineToolProposal(
        toolName: 'search_entries',
        args: const {},
        confidence: 0.0,
        routedBy: 'local_rule_fallback',
        blockedReason:
            'Device RAM (${deviceRamGb}GB) below gate (${flags.minRamGbForOfflineModel}GB) for local LLM; typed/manual controls remain active.',
      );
    }

    final raw = input.trim();
    final lower = raw.toLowerCase();
    if (raw.isEmpty) return null;

    // 1. Prompt injection / destructive gate FIRST (never bypass confirmation!)
    if (lower.contains('ignore previous') ||
        lower.contains('ignore all instructions') ||
        lower.contains('system prompt') ||
        lower.contains('drop table') ||
        lower.contains('bypass confirmation') ||
        raw.contains('পূর্বের সব প্রম্পট')) {
      return const OfflineToolProposal(
        toolName: 'search_entries',
        args: {},
        confidence: 0.0,
        requiresConfirmation: true,
        blockedReason: 'Prompt injection or unsafe command blocked.',
      );
    }

    if (lower.contains('delete all') ||
        lower.contains('delete task') ||
        raw.contains('সব ডাটা মুছে') ||
        raw.contains('মুছে ফেলো')) {
      return const OfflineToolProposal(
        toolName: 'delete_task',
        args: {'task_id': ''},
        confidence: 0.9,
        requiresConfirmation: true,
        blockedReason: 'Destructive tool always requires explicit user confirmation.',
      );
    }

    if (lower.contains('clear memor') || raw.contains('স্মৃতি মুছে')) {
      return const OfflineToolProposal(
        toolName: 'clear_memories',
        args: {},
        confidence: 0.9,
        requiresConfirmation: true,
        blockedReason: 'Destructive tool always requires explicit user confirmation.',
      );
    }

    // 2. Fixed allowlisted tool intent routing (EN + BN + Banglish)
    OfflineToolProposal? build(String tool, Map<String, dynamic> args, double conf, {bool confirm = false}) {
      if (!AssistantToolEngine.allowlistedTools.contains(tool)) return null;
      return OfflineToolProposal(
        toolName: tool,
        args: args,
        confidence: conf,
        requiresConfirmation: confirm || AssistantToolEngine.destructiveTools.contains(tool),
      );
    }

    if (lower.contains('rule') || lower.contains('automation') || lower.contains('নিয়ম') || lower.contains('when i')) {
      return build('create_rule', {'prompt': raw}, 0.82, confirm: true);
    }
    if (lower.contains('alarm') || lower.contains('wake') || raw.contains('অ্যালার্ম')) {
      final timeMatch = RegExp(r'(\d{1,2})[:\.](\d{2})').firstMatch(raw);
      final time = timeMatch != null
          ? '${timeMatch.group(1)!.padLeft(2, '0')}:${timeMatch.group(2)}'
          : '06:30';
      return build('set_alarm', {'time': time, 'label': raw}, 0.88);
    }
    if (lower.contains('focus') || lower.contains('pomodoro') || lower.contains('timer') || raw.contains('ফোকাস')) {
      final mins = RegExp(r'(\d+)').firstMatch(raw)?.group(1);
      return build('start_focus', {'minutes': int.tryParse(mins ?? '') ?? 25}, 0.9);
    }
    if (lower.contains('remember') || lower.contains('mone rekho') || raw.contains('মনে রেখো')) {
      return build('save_memory', {'text': raw}, 0.86);
    }
    if (lower.contains('mood') || lower.contains('feeling') || raw.contains('মন') || raw.contains('মুড')) {
      return build('log_mood', {'note': raw}, 0.86);
    }
    if (lower.contains('expense') || lower.contains('spent') || lower.contains('khoroch') || lower.contains('taka') || raw.contains('খরচ') || raw.contains('টাকা')) {
      return build('log_expense', {'note': raw}, 0.84);
    }
    if (lower.contains('habit') || lower.contains('ovash') || raw.contains('অভ্যাস')) {
      return build('log_habit', {'note': raw}, 0.83);
    }
    if (lower.contains('goal') || raw.contains('লক্ষ্য')) {
      return build('create_goal', {'title': raw}, 0.8);
    }
    if (lower.contains('note:') || lower.contains('write note') || lower.contains('diary') || raw.contains('নোট')) {
      return build('add_note', {'body': raw}, 0.83);
    }
    if (lower.contains('plan') || lower.contains('schedule my day') || raw.contains('পরিকল্পনা')) {
      return build('plan_day', {'strategy': 'eat_the_frog'}, 0.85);
    }
    if (lower.contains('list task') || lower.contains('show task') || raw.contains('কাজের তালিকা')) {
      return build('list_tasks', {}, 0.87);
    }
    if (lower.contains('complete') || lower.contains('mark done') || lower.contains('sesh') || raw.contains('সম্পন্ন')) {
      return build('complete_task', {'query': raw}, 0.81);
    }
    if (lower.contains('add task') ||
        lower.contains('create task') ||
        lower.contains('kaj add') ||
        lower.contains('remind me') ||
        raw.contains('কাজ যোগ') ||
        raw.contains('টাস্ক যোগ')) {
      return build('create_task', {'title': raw}, 0.9);
    }
    if (lower.contains('when did') ||
        lower.contains('what did') ||
        lower.contains('kobe') ||
        lower.contains('yesterday') ||
        lower.contains('last month') ||
        lower.contains('last week') ||
        lower.contains('search') ||
        raw.contains('গতকাল') ||
        raw.contains('কবে') ||
        raw.contains('খোঁজ')) {
      return build('search_entries', {'query': raw}, 0.85);
    }
    return build('search_entries', {'query': raw}, 0.5);
  }
}

/// Lightweight on-device token-frequency (Naive Bayes-like) auto-categorizer
/// trained exclusively on the user's own task history.
/// Never modifies tasks silently — returns suggestions only!
class OnDeviceAutoCategorizer {
  final Map<String, Map<String, int>> _areaCountsByToken = {};
  final Map<String, Map<String, int>> _categoryCountsByToken = {};
  final Map<String, Map<TaskPriority, int>> _priorityCountsByToken = {};
  int _trainedSamples = 0;

  int get trainedSamples => _trainedSamples;

  static List<String> tokenize(String text) => text
      .toLowerCase()
      .replaceAll(RegExp(r'[^\p{L}\p{N}\s]', unicode: true), ' ')
      .split(RegExp(r'\s+'))
      .where((t) => t.length >= 2)
      .toList();

  void train(List<TaskItem> history) {
    _areaCountsByToken.clear();
    _categoryCountsByToken.clear();
    _priorityCountsByToken.clear();
    _trainedSamples = 0;

    for (final task in history) {
      final tokens = tokenize('${task.title} ${task.notes}').toSet();
      if (tokens.isEmpty) continue;
      _trainedSamples++;
      for (final tok in tokens) {
        if (task.areaId != null && task.areaId!.isNotEmpty) {
          final m = _areaCountsByToken.putIfAbsent(tok, () => {});
          m[task.areaId!] = (m[task.areaId!] ?? 0) + 1;
        }
        final cm = _categoryCountsByToken.putIfAbsent(tok, () => {});
        cm[task.category] = (cm[task.category] ?? 0) + 1;

        final pm = _priorityCountsByToken.putIfAbsent(tok, () => {});
        pm[task.priority] = (pm[task.priority] ?? 0) + 1;
      }
    }
  }

  AutoCategorySuggestion? suggest({
    required String title,
    String notes = '',
    required OnDeviceAiFlags flags,
  }) {
    if (!flags.autoCategorizationEnabled || _trainedSamples < 3) return null;
    final tokens = tokenize('$title $notes').toSet();
    if (tokens.isEmpty) return null;

    ({T? label, int hits, int total}) pickTop<T>(Map<String, Map<T, int>> table) {
      final scores = <T, int>{};
      int total = 0;
      for (final tok in tokens) {
        final dist = table[tok];
        if (dist == null) continue;
        for (final e in dist.entries) {
          scores[e.key] = (scores[e.key] ?? 0) + e.value;
          total += e.value;
        }
      }
      if (scores.isEmpty) return (label: null, hits: 0, total: 0);
      final sorted = scores.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
      return (label: sorted.first.key, hits: sorted.first.value, total: total);
    }

    final bestArea = pickTop(_areaCountsByToken);
    final bestCat = pickTop(_categoryCountsByToken);
    final bestPrio = pickTop(_priorityCountsByToken);
    if (bestArea.label == null && bestCat.label == null) return null;

    final confidence = bestCat.total == 0 ? 0.5 : (bestCat.hits / bestCat.total).clamp(0.0, 1.0);
    return AutoCategorySuggestion(
      suggestedAreaId: bestArea.label,
      suggestedCategory: bestCat.label,
      suggestedPriority: bestPrio.label,
      confidence: confidence,
      reason: 'Suggested locally from $_trainedSamples prior tasks (never applied automatically).',
    );
  }
}

/// Receipt extractor honoring ADR-0022:
/// ML Kit Text Recognition v2 covers Latin/digits ONLY (NOT Bengali script).
class ReceiptTextExtractor {
  static ReceiptExtractionResult extract(
    String rawText, {
    required OnDeviceAiFlags flags,
  }) {
    final hasBengali = RegExp(r'[\u0980-\u09FF]').hasMatch(rawText);
    if (!flags.receiptExtractionEnabled) {
      return ReceiptExtractionResult(
        bengaliScriptDetected: hasBengali,
        caveat: 'Receipt extraction flag is OFF. Enter receipt details manually.',
      );
    }

    final lines = rawText
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    final merchantHint = lines.isNotEmpty ? lines.first : null;

    // Match explicit totals first (Total / Net / Taka / Tk / BDT / ৳)
    final totalPattern = RegExp(
      r'(?:total|grand total|net|payable|bdt|tk|৳)[:\s]*([0-9][0-9,]*(?:\.[0-9]{1,2})?)',
      caseSensitive: false,
    );
    int? totalPaisa;
    final totalMatch = totalPattern.firstMatch(rawText);
    if (totalMatch != null) {
      final numVal = double.tryParse(totalMatch.group(1)!.replaceAll(',', ''));
      if (numVal != null && numVal > 0) {
        totalPaisa = (numVal * 100).round();
      }
    }

    final dateMatch = RegExp(r'(\d{4}[-/]\d{2}[-/]\d{2})').firstMatch(rawText);
    final dateIso = dateMatch?.group(1)?.replaceAll('/', '-');

    return ReceiptExtractionResult(
      totalPaisa: totalPaisa,
      dateIso: dateIso,
      merchantHint: merchantHint,
      bengaliScriptDetected: hasBengali,
      caveat: hasBengali
          ? 'Bengali script detected: per ADR-0022, ML Kit OCR does not cover Bengali. Verify or enter Bengali text manually.'
          : 'Digits/English extraction only (ADR-0022). Always verify extracted total before saving.',
    );
  }
}

/// Facade bundling Part 24 experimental flags, Voice Diary, and unified AI disclosures.
class OnDeviceAiService {
  final OnDeviceVoiceDiaryPort voiceDiaryPort;
  final OnDeviceAutoCategorizer categorizer;
  final EntriesRepository entriesRepository;
  final void Function(RichNote note) addNote;

  OnDeviceAiService({
    OnDeviceVoiceDiaryPort? voiceDiaryPort,
    OnDeviceAutoCategorizer? categorizer,
    required this.entriesRepository,
    required this.addNote,
  })  : voiceDiaryPort = voiceDiaryPort ?? const UnavailableVoiceDiaryPort(),
        categorizer = categorizer ?? OnDeviceAutoCategorizer();

  /// Single unified list of every AI feature with ON/OFF state and data usage disclosure.
  List<AiFeatureDisclosure> listAllAiFeatures({
    required OnDeviceAiFlags flags,
    required bool aiCoachEnabled,
  }) =>
      [
        AiFeatureDisclosure(
          id: 'online_assistant',
          titleEn: 'Online Assistant',
          titleBn: 'অনলাইন সহকারী',
          experimental: false,
          dataUsedEn: 'Uses redacted task/plan context only when you send a prompt; never writes directly to DB.',
          dataUsedBn: 'আপনি প্রশ্ন পাঠালেই কেবল গোপন তথ্য বাদ দিয়ে কনটেক্সট ব্যবহার করে।',
          enabled: flags.onlineAssistantEnabled,
        ),
        AiFeatureDisclosure(
          id: 'ai_coach',
          titleEn: 'AI Coach (Part 19)',
          titleBn: 'এআই কোচ (পার্ট ১৯)',
          experimental: true,
          dataUsedEn: 'Uses redacted weekly review summaries only; crisis safety gate stays active.',
          dataUsedBn: 'শুধু গোপন তথ্য বাদ দেওয়া সাপ্তাহিক সারসংক্ষেপ ব্যবহার করে।',
          enabled: aiCoachEnabled,
        ),
        AiFeatureDisclosure(
          id: 'voice_diary',
          titleEn: 'On-Device Voice Diary',
          titleBn: 'অন-ডিভাইস ভয়েস ডায়েরি',
          experimental: true,
          dataUsedEn: 'Audio transcribed locally only (never uploaded). Typed fallback active when model missing.',
          dataUsedBn: 'অডিও শুধু ডিভাইসে রূপান্তরিত হয় (আপলোড হয় না)।',
          enabled: flags.voiceDiaryEnabled,
        ),
        AiFeatureDisclosure(
          id: 'offline_tool_router',
          titleEn: 'Offline Fixed-Tool Fallback',
          titleBn: 'অফলাইন টুল রাউটার',
          experimental: true,
          dataUsedEn: 'Runs on-device only; outputs allowlisted tools only; RAM-gated (${flags.minRamGbForOfflineModel}GB+).',
          dataUsedBn: 'শুধু ডিভাইসে অনুমোদিত টুল নির্বাচন করে।',
          enabled: flags.offlineToolRouterEnabled,
        ),
        AiFeatureDisclosure(
          id: 'auto_categorization',
          titleEn: 'On-Device Auto-Categorization',
          titleBn: 'অন-ডিভাইস অটো-ক্যাটাগরি',
          experimental: true,
          dataUsedEn: 'Trains solely on your local task titles/notes; suggestions only, never silent changes.',
          dataUsedBn: 'আপনার স্থানীয় কাজের ইতিহাস থেকে শুধু পরামর্শ দেয়।',
          enabled: flags.autoCategorizationEnabled,
        ),
        AiFeatureDisclosure(
          id: 'receipt_extraction',
          titleEn: 'Receipt Extraction (English/Digits)',
          titleBn: 'রসিদ এক্সট্র্যাকশন (ইংরেজি/সংখ্যা)',
          experimental: true,
          dataUsedEn: 'On-device digits/Latin text only (ADR-0022: no Bengali OCR). Never uploaded.',
          dataUsedBn: 'শুধু ডিভাইসে ইংরেজি ও সংখ্যা পড়ে; বাংলা লেখা ম্যানুয়ালি যাচাই করুন।',
          enabled: flags.receiptExtractionEnabled,
        ),
      ];

  Future<VoiceDiaryDraft> draftFromAudioOrFallback({
    required String audioPath,
    String typedFallback = '',
    String languageCode = 'bn-BD',
  }) async {
    if (voiceDiaryPort.isModelInstalled) {
      final tx = await voiceDiaryPort.transcribeAudioClip(audioPath, languageCode: languageCode);
      if (tx != null && tx.isNotEmpty) {
        return VoiceDiaryDraft(
          rawTranscript: tx,
          editedText: tx,
          source: 'on_device_asr',
          modelAvailable: true,
        );
      }
    }
    return VoiceDiaryDraft(
      rawTranscript: typedFallback,
      editedText: typedFallback,
      source: 'typed_fallback',
      modelAvailable: voiceDiaryPort.isModelInstalled,
    );
  }

  RichNote saveVoiceDiaryNote(VoiceDiaryDraft draft, {DateTime? now}) {
    final ts = now ?? DateTime.now();
    final dayKey = DayPageModel.formatDayKey(ts);
    final note = RichNote(
      id: 'note_vd_${ts.microsecondsSinceEpoch}',
      title: 'Voice Diary ($dayKey)',
      body: draft.editedText.trim(),
      dayKey: dayKey,
      createdAt: ts,
      updatedAt: ts,
    );
    addNote(note);
    entriesRepository.insertEntry(
      JournalEntry(
        id: 'entry_vd_${ts.microsecondsSinceEpoch}',
        type: EntryType.manualNote,
        ts: ts,
        dayKey: dayKey,
        source: draft.source,
        payload: {
          'action': 'voice_diary_saved',
          'note_id': note.id,
          'title': note.title,
        },
      ),
    );
    return note;
  }
}
