import '../../data/repositories/entries_repository.dart';
import '../models/day_page.dart';
import '../models/journal_entry.dart';
import '../models/portability_models.dart';

/// Read-only Health Connect port (strictly `READ_STEPS` & `READ_SLEEP` — NO write permissions).
abstract class HealthConnectPort {
  Future<HealthSdkStatus> getSdkStatus();
  Future<bool> hasReadPermissions();
  Future<bool> requestReadPermissions();
  Future<int> readSteps(DateTime from, DateTime to);
  Future<List<SleepSessionRecord>> readSleepSessions(DateTime from, DateTime to);
}

/// Honest offline stub until the native Health Connect Kotlin binding & Play Console
/// Health Apps declaration form are completed.
class UnavailableHealthConnectPort implements HealthConnectPort {
  const UnavailableHealthConnectPort();

  @override
  Future<HealthSdkStatus> getSdkStatus() async => HealthSdkStatus.notInstalled;

  @override
  Future<bool> hasReadPermissions() async => false;

  @override
  Future<bool> requestReadPermissions() async => false;

  @override
  Future<int> readSteps(DateTime from, DateTime to) async => 0;

  @override
  Future<List<SleepSessionRecord>> readSleepSessions(DateTime from, DateTime to) async =>
      const [];
}

/// Read-only Health Connect coordinator enforcing prominent in-app rationale
/// BEFORE runtime permission requests (Google Play Health Apps policy).
class HealthConnectService {
  static const List<String> requiredReadOnlyPermissions = [
    'android.permission.health.READ_STEPS',
    'android.permission.health.READ_SLEEP',
  ];

  static const String rationaleEn =
      'DayBook requests READ-ONLY access to Steps and Sleep Sessions from Health Connect '
      'to optionally show your daily activity and rest alongside your Day Page. '
      'Data stays encrypted on this device and is never uploaded or written back.';

  static const String rationaleBn =
      'দিনবই শুধু পড়ার (read-only) জন্য Health Connect থেকে পদক্ষেপ (Steps) ও ঘুমের তথ্য '
      'চাইতে পারে যাতে আজকের পাতায় দেখানো যায়। সব তথ্য শুধু আপনার ডিভাইসে এনক্রিপ্টেড থাকে।';

  final HealthConnectPort port;
  final EntriesRepository entriesRepository;
  final void Function()? onChanged;

  bool rationaleAccepted = false;

  HealthConnectService({
    HealthConnectPort? port,
    required this.entriesRepository,
    this.onChanged,
  }) : port = port ?? const UnavailableHealthConnectPort();

  void acceptRationale() {
    rationaleAccepted = true;
    onChanged?.call();
  }

  /// Requests read-only Health Connect permissions. Throws [StateError] if called
  /// before the prominent in-app rationale has been accepted.
  Future<bool> requestPermissionsAfterRationale() async {
    if (!rationaleAccepted) {
      throw StateError(
        'Health Connect prominent in-app rationale must be accepted before requesting permissions.',
      );
    }
    return port.requestReadPermissions();
  }

  /// Reads steps and sleep sessions for [day] and logs them as optional `health_connect` entries.
  Future<HealthDataSnapshot?> syncDay(DateTime day) async {
    if (!rationaleAccepted || !(await port.hasReadPermissions())) {
      return null;
    }
    final from = DateTime(day.year, day.month, day.day);
    final to = DateTime(day.year, day.month, day.day, 23, 59, 59);
    final steps = await port.readSteps(from, to);
    final sleep = await port.readSleepSessions(from, to);
    final dayKey = DayPageModel.formatDayKey(day);

    entriesRepository.insertEntry(
      JournalEntry(
        id: 'hc_steps_$dayKey',
        type: EntryType.manualNote,
        ts: to,
        dayKey: dayKey,
        source: 'health_connect',
        payload: {
          'action': 'health_steps',
          'steps': steps,
          'title': 'Steps (Health Connect): $steps',
        },
      ),
    );
    for (final s in sleep) {
      entriesRepository.insertEntry(
        JournalEntry(
          id: 'hc_sleep_${s.id}',
          type: EntryType.manualNote,
          ts: s.endTime,
          dayKey: dayKey,
          source: 'health_connect',
          payload: {
            'action': 'health_sleep',
            'duration_minutes': s.durationMinutes,
            'title': 'Sleep (Health Connect): ${(s.durationMinutes / 60).toStringAsFixed(1)}h',
          },
        ),
      );
    }
    onChanged?.call();
    return HealthDataSnapshot(
      from: from,
      to: to,
      totalSteps: steps,
      sleepSessions: sleep,
    );
  }
}
