import '../../data/repositories/entries_repository.dart';
import '../models/alarm_item.dart';
import '../models/day_page.dart';
import '../models/journal_entry.dart';
import 'task_service.dart';

/// Port for spoken TTS confirmations in Part 25 Hands-Free Voice Mode.
abstract class SpeechOutputPort {
  bool get isNativeAvailable;
  Future<void> speak(String text, {String languageCode = 'en-US'});
  Future<void> stop();
}

/// Honest offline stub when native TTS plugin is not yet bundled in `pubspec.yaml`.
class UnavailableSpeechOutput implements SpeechOutputPort {
  final List<String> spokenLog;

  UnavailableSpeechOutput({List<String>? spokenLog}) : spokenLog = spokenLog ?? [];

  @override
  bool get isNativeAvailable => false;

  @override
  Future<void> speak(String text, {String languageCode = 'en-US'}) async {
    spokenLog.add(text);
  }

  @override
  Future<void> stop() async {}
}

/// Port for microphone speech capture in Part 25 Hands-Free Voice Mode.
abstract class SpeechInputPort {
  bool get isNativeAvailable;
  Future<String?> listen({String languageCode = 'en-US'});
}

/// Honest offline stub when native STT plugin is not yet bundled in `pubspec.yaml`.
class UnavailableSpeechInput implements SpeechInputPort {
  const UnavailableSpeechInput();

  @override
  bool get isNativeAvailable => false;

  @override
  Future<String?> listen({String languageCode = 'en-US'}) async => null;
}

class HandsFreeAlarmChallenge {
  final String promptEn;
  final String promptBn;
  final String expectedAnswer;

  const HandsFreeAlarmChallenge({
    required this.promptEn,
    required this.promptBn,
    required this.expectedAnswer,
  });
}

class HandsFreeCommandResult {
  final String intent; // 'plan' | 'add_task' | 'log_mood' | 'alarm_dismiss' | 'unknown'
  final bool succeeded;
  final String spokenConfirmation;

  const HandsFreeCommandResult({
    required this.intent,
    required this.succeeded,
    required this.spokenConfirmation,
  });
}

/// Orchestrates Part 25 Hands-Free Voice Mode across the 4 primary flows:
/// 1. Hear today's plan
/// 2. Add a task
/// 3. Log mood
/// 4. Dismiss an alarm via voice challenge (with typed fallback)
///
/// Every action returns a spoken confirmation string and dispatches through
/// [SpeechOutputPort] (currently backed by an honest non-native log until a
/// TTS plugin is bundled).
class HandsFreeVoiceService {
  static int _entrySeq = 0;

  final TaskService taskService;
  final EntriesRepository entriesRepository;
  final List<AlarmItem> Function() alarmsReader;
  final SpeechOutputPort speechOutput;
  final SpeechInputPort speechInput;
  final void Function()? onChanged;

  HandsFreeVoiceService({
    required this.taskService,
    required this.entriesRepository,
    required this.alarmsReader,
    SpeechOutputPort? speechOutput,
    this.speechInput = const UnavailableSpeechInput(),
    this.onChanged,
  }) : speechOutput = speechOutput ?? UnavailableSpeechOutput();

  /// Deterministic voice/typed alarm dismissal challenge.
  HandsFreeAlarmChallenge createAlarmChallenge({int seed = 0}) {
    final a = 7 + (seed.abs() % 8);
    final b = 4 + ((seed.abs() ~/ 3) % 7);
    final sum = a + b;
    return HandsFreeAlarmChallenge(
      promptEn: 'To dismiss the alarm, say or type the sum of $a plus $b.',
      promptBn: 'অ্যালার্ম বন্ধ করতে $a এবং $b-এর যোগফল বলুন বা লিখুন।',
      expectedAnswer: '$sum',
    );
  }

  Future<HandsFreeCommandResult> verifyAlarmChallenge({
    required HandsFreeAlarmChallenge challenge,
    required String spokenOrTypedAnswer,
    bool isBangla = false,
  }) async {
    final cleaned = spokenOrTypedAnswer.trim().toLowerCase();
    final matched = cleaned == challenge.expectedAnswer ||
        cleaned.contains(challenge.expectedAnswer);
    final msg = matched
        ? (isBangla
            ? 'সঠিক উত্তর! অ্যালার্ম বন্ধ করা হয়েছে। শুভ সকাল।'
            : 'Correct! Alarm dismissed. Have a focused day.')
        : (isBangla
            ? 'উত্তর মিলেনি। আবার বলুন বা টাইপ করুন।'
            : 'Answer did not match. Please try speaking or typing again.');
    await speechOutput.speak(msg, languageCode: isBangla ? 'bn-BD' : 'en-US');
    return HandsFreeCommandResult(
      intent: 'alarm_dismiss',
      succeeded: matched,
      spokenConfirmation: msg,
    );
  }

  /// Parses and executes a voice transcript (or typed fallback) across the primary flows.
  Future<HandsFreeCommandResult> executeCommand(
    String transcript, {
    bool isBangla = false,
    DateTime? now,
  }) async {
    final raw = transcript.trim();
    final lower = raw.toLowerCase();
    final ts = now ?? DateTime.now();
    final lang = isBangla ? 'bn-BD' : 'en-US';

    if (raw.isEmpty) {
      final msg = isBangla
          ? 'কোনো কমান্ড পাওয়া যায়নি। আবার চেষ্টা করুন।'
          : 'No command heard. Try: hear today\'s plan, add task, or log mood.';
      await speechOutput.speak(msg, languageCode: lang);
      return HandsFreeCommandResult(intent: 'unknown', succeeded: false, spokenConfirmation: msg);
    }

    // 1. Hear today's plan
    if (lower.contains('plan') ||
        lower.contains('today') ||
        lower.contains('briefing') ||
        raw.contains('পরিকল্পনা') ||
        raw.contains('আজকের')) {
      final todayTasks = taskService.getTodayTasks();
      final pending = todayTasks.where((t) => !t.isCompleted).toList();
      final done = todayTasks.where((t) => t.isCompleted).length;
      final alarms = alarmsReader().where((a) => a.isEnabled).toList();
      final nextAlarmText = alarms.isNotEmpty
          ? (isBangla
              ? 'পরবর্তী অ্যালার্ম ${alarms.first.timeFormatted}।'
              : 'Next alarm at ${alarms.first.timeFormatted}.')
          : (isBangla ? 'কোনো সক্রিয় অ্যালার্ম নেই।' : 'No active alarms.');
      final topTitles = pending.take(3).map((t) => t.title).join(', ');
      final msg = isBangla
          ? 'আজ $doneটি কাজ শেষ, ${pending.length}টি বাকি। ${topTitles.isNotEmpty ? "শীর্ষ কাজ: $topTitles। " : ""}$nextAlarmText'
          : 'Today you have completed $done tasks with ${pending.length} remaining. '
              '${topTitles.isNotEmpty ? "Top pending: $topTitles. " : ""}$nextAlarmText';
      await speechOutput.speak(msg, languageCode: lang);
      return HandsFreeCommandResult(intent: 'plan', succeeded: true, spokenConfirmation: msg);
    }

    // 2. Add a task
    final addTaskMatch = RegExp(
      r'^(?:add\s+task|create\s+task|new\s+task|কাজ\s+যোগ\s*করো|টাস্ক\s+যোগ\s*করো)[:\s]+(.+)$',
      caseSensitive: false,
    ).firstMatch(raw);
    if (addTaskMatch != null) {
      final title = addTaskMatch.group(1)!.trim();
      if (title.isNotEmpty) {
        taskService.addTask(
          title: title,
          dueAt: DateTime(ts.year, ts.month, ts.day, 20, 0),
        );
        onChanged?.call();
        final msg = isBangla
            ? 'কাজ যোগ করা হয়েছে: $title।'
            : 'Added task: $title.';
        await speechOutput.speak(msg, languageCode: lang);
        return HandsFreeCommandResult(intent: 'add_task', succeeded: true, spokenConfirmation: msg);
      }
    }

    // 3. Log mood
    final moodMatch = RegExp(
      r'^(?:log\s+mood|mood|feeling|i\s+feel|মুড)[:\s]+(.+)$',
      caseSensitive: false,
    ).firstMatch(raw);
    if (moodMatch != null) {
      final moodText = moodMatch.group(1)!.trim();
      if (moodText.isNotEmpty) {
        entriesRepository.insertEntry(
          JournalEntry(
            id: 'entry_voice_mood_${ts.microsecondsSinceEpoch}_${++_entrySeq}',
            type: EntryType.manualNote,
            ts: ts,
            dayKey: DayPageModel.formatDayKey(ts),
            source: 'hands_free_voice',
            payload: {
              'action': 'mood_logged',
              'mood': moodText,
              'title': 'Mood: $moodText',
            },
          ),
        );
        onChanged?.call();
        final msg = isBangla
            ? 'মুড সংরক্ষিত হয়েছে: $moodText।'
            : 'Logged mood: $moodText.';
        await speechOutput.speak(msg, languageCode: lang);
        return HandsFreeCommandResult(intent: 'log_mood', succeeded: true, spokenConfirmation: msg);
      }
    }

    final fallback = isBangla
        ? 'কমান্ড বোঝা যায়নি। চেষ্টা করুন: "আজকের পরিকল্পনা", "কাজ যোগ করো বই পড়া", বা "মুড শান্ত"। '
        : 'Command not recognized. Try: "today\'s plan", "add task read chapter", or "log mood calm".';
    await speechOutput.speak(fallback, languageCode: lang);
    return HandsFreeCommandResult(intent: 'unknown', succeeded: false, spokenConfirmation: fallback);
  }
}
