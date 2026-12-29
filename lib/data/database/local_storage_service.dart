import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../app_repository.dart';
import '../repositories/area_repository_port.dart';
import '../../domain/models/automation_rule.dart';
import '../../domain/models/mode_model.dart';
import '../../domain/models/task_item.dart';
import '../../domain/models/alarm_item.dart';
import '../../domain/models/habit_item.dart';
import '../../domain/models/goal_item.dart';
import '../../domain/models/focus_session.dart';
import '../../domain/models/money_transaction.dart';
import '../../domain/models/dhar_record.dart';
import '../../domain/models/person_item.dart';
import '../../domain/models/journal_entry.dart';
import '../../domain/models/chat_and_memory.dart';
import '../../domain/models/daily_plan_block.dart';
import '../../domain/models/rich_note.dart';
import '../../domain/models/student_models.dart';
import '../../domain/models/life_area.dart';
import '../../domain/services/week_calendar.dart';

/// JSON-backed state store adapter implementing [AppStateStorePort].
///
/// NOTE (honest security disclosure): Local storage is currently **unencrypted JSON**.
/// Moving to Drift + SQLCipher + FTS5 is scheduled as the Storage Foundation part
/// after Part 16 and before Part 17 (see `docs/threat-model.md` and `docs/backlog.md`).
class LocalStorageService implements AppStateStorePort {
  static const int currentSchemaVersion = 3;
  static const String stateFileName = 'daybook_state_v1.json';
  static const String backupFileName = 'daybook_state_v1.json.bak';
  static const String tempFileName = 'daybook_state_v1.json.tmp';

  final Directory? directoryOverride;

  const LocalStorageService({this.directoryOverride});

  /// Resolves the storage directory safely for all platforms and test runners.
  Future<Directory> _resolveDir() async {
    if (directoryOverride != null) return directoryOverride!;
    return _getStorageDirectory();
  }

  static Future<Directory> _getStorageDirectory() async {
    try {
      return await getApplicationDocumentsDirectory();
    } catch (_) {
      try {
        final temp = await getTemporaryDirectory();
        return temp;
      } catch (_) {
        return Directory.current;
      }
    }
  }

  /// Pure `v1 -> v2` migration transform (Part 15).
  ///
  /// - Preserves ALL existing user items without silently modifying `areaId`
  ///   (real untagged items remain `null` so the user can review them in the
  ///   one-time backfill sheet).
  /// - Seeds editable default `areas` ONLY if absent.
  /// - Initializes `area_targets`, `area_snapshots`, `area_nudge_log`, `goals`,
  ///   `notes`, `habitLogs`, and `focusSessions` when missing.
  static Map<String, dynamic> migrateV1ToV2(
    Map<String, dynamic> source, {
    DateTime? now,
    String localeTag = 'bn_BD',
  }) {
    final ts = now ?? DateTime.now();
    final migrated = Map<String, dynamic>.from(source);
    final settings = Map<String, dynamic>.from(
      (migrated['settings'] is Map) ? migrated['settings'] as Map : const {},
    );

    final isBangla = settings['isBangla'] == true;
    final defaultWeekStart = WeekCalendar.defaultWeekStartDayFallback(
      isBangla ? 'bn_BD' : localeTag,
    );

    settings.putIfAbsent('weekStartDay', () => defaultWeekStart);
    settings.putIfAbsent('areaNeglectNudgesEnabled', () => false);
    settings.putIfAbsent('areaBackfillReviewed', () => false);

    migrated['settings'] = settings;
    migrated['version'] = currentSchemaVersion;
    migrated['migratedFromVersion'] = (source['version'] as int?) ?? 1;
    migrated['migratedAt'] = ts.toIso8601String();

    migrated.putIfAbsent(
      'areas',
      () => LifeArea.defaults(now: ts).map((a) => a.toJson()).toList(),
    );
    migrated.putIfAbsent('areaTargets', () => <Map<String, dynamic>>[]);
    migrated.putIfAbsent('areaSnapshots', () => <Map<String, dynamic>>[]);
    migrated.putIfAbsent('areaNudgeLog', () => <Map<String, dynamic>>[]);
    migrated.putIfAbsent('goals', () => <Map<String, dynamic>>[]);
    migrated.putIfAbsent('notes', () => <Map<String, dynamic>>[]);
    migrated.putIfAbsent('habitLogs', () => <Map<String, dynamic>>[]);
    migrated.putIfAbsent('focusSessions', () => <Map<String, dynamic>>[]);

    return migrated;
  }

  /// Pure `v2 -> v3` migration transform (Part 16: Modes & Automations).
  static Map<String, dynamic> migrateV2ToV3(
    Map<String, dynamic> source, {
    DateTime? now,
  }) {
    final ts = now ?? DateTime.now();
    final migrated = Map<String, dynamic>.from(source);
    final settings = Map<String, dynamic>.from(
      (migrated['settings'] is Map) ? migrated['settings'] as Map : const {},
    );
    settings.putIfAbsent('automationsPaused', () => false);
    migrated['settings'] = settings;
    migrated['version'] = currentSchemaVersion;
    migrated['migratedFromVersion'] = (source['version'] as int?) ?? 2;
    migrated['migratedAt'] = ts.toIso8601String();

    migrated.putIfAbsent(
      'modes',
      () => DayBookMode.presets(now: ts).map((m) => m.toJson()).toList(),
    );
    migrated.putIfAbsent('modeSchedules', () => <Map<String, dynamic>>[]);
    migrated.putIfAbsent('rules', () => <Map<String, dynamic>>[]);
    migrated.putIfAbsent('ruleRuns', () => <Map<String, dynamic>>[]);
    return migrated;
  }

  /// Writes [jsonStr] to a temp file (`flush: true`), then renames it atomically over [target].
  static Future<void> _atomicWrite(File target, String jsonStr) async {
    final dir = target.parent;
    final tmpFile = File('${dir.path}/$tempFileName');
    await tmpFile.writeAsString(jsonStr, flush: true);
    if (await target.exists()) {
      try {
        await tmpFile.rename(target.path);
      } catch (_) {
        // On some Windows filesystems rename fails when destination exists.
        // Backup already exists before migration; replace safely.
        await target.delete();
        await tmpFile.rename(target.path);
      }
    } else {
      await tmpFile.rename(target.path);
    }
  }

  @override
  Future<bool> saveAppState(covariant AppRepository repo) async {
    try {
      final dir = await _resolveDir();
      final target = File('${dir.path}/$stateFileName');
      final jsonStr = jsonEncode(_serializeRepo(repo));
      await _atomicWrite(target, jsonStr);
      return true;
    } catch (e) {
      debugPrint('[LocalStorageService] Error saving state: $e');
      return false;
    }
  }

  static Map<String, dynamic> _serializeRepo(AppRepository repo) => {
        'version': currentSchemaVersion,
        'savedAt': DateTime.now().toIso8601String(),
        'settings': {
          'isBangla': repo.isBangla,
          'themeMode': repo.themeMode.index,
          'wakeHour': repo.wakeHour,
          'wakeMinute': repo.wakeMinute,
          'sleepHour': repo.sleepHour,
          'sleepMinute': repo.sleepMinute,
          'selectedCity': repo.selectedCity,
          'weekStartDay': repo.areaRepository.weekStartDay,
          'areaNeglectNudgesEnabled': repo.areaRepository.neglectNudgesEnabled,
          'areaBackfillReviewed': repo.areaRepository.backfillReviewed,
          'automationsPaused': repo.ruleRepository.automationsPaused,
        },
        'tasks': repo.taskService.tasks.map((t) => t.toJson()).toList(),
        'goals': repo.tasksAndGoalsRepository.getGoals().map((g) => g.toJson()).toList(),
        'alarms': repo.alarms.map((a) => a.toJson()).toList(),
        'planBlocks': repo.planBlocks.map((b) => b.toJson()).toList(),
        'chatMessages': repo.chatMessages.map((m) => m.toJson()).toList(),
        'memories': repo.memoryVaultService.memories.map((m) => m.toJson()).toList(),
        'habits': repo.habitService.habits.map((h) => h.toJson()).toList(),
        'habitLogs': repo.habitService.allLogs.map((l) => l.toJson()).toList(),
        'focusSessions': repo.focusService.sessions.map((f) => f.toJson()).toList(),
        'transactions': repo.moneyService.transactions.map((t) => t.toJson()).toList(),
        'dharRecords': repo.dharService.allRecords.map((r) => r.toJson()).toList(),
        'people': repo.peopleService.allPeople.map((p) => p.toJson()).toList(),
        'notes': repo.notes.map((n) => n.toJson()).toList(),
        'entries': repo.entriesRepository.entries.map((e) => e.toJson()).toList(),
        'courses': repo.studentService.allCourses.map((c) => c.toJson()).toList(),
        'exams': repo.studentService.allExams.map((e) => e.toJson()).toList(),
        'assignments': repo.studentService.allAssignments.map((a) => a.toJson()).toList(),
        'areas': repo.areaRepository.getAreas(includeArchived: true).map((a) => a.toJson()).toList(),
        'areaTargets': repo.areaRepository.getAllTargets().map((t) => t.toJson()).toList(),
        'areaSnapshots': repo.areaRepository.getSnapshots().map((s) => s.toJson()).toList(),
        'areaNudgeLog': repo.areaRepository.getNudgeLogs().map((l) => l.toJson()).toList(),
        'modes': repo.modeRepository.getModes().map((m) => m.toJson()).toList(),
        'modeSchedules': repo.modeRepository.getSchedules().map((s) => s.toJson()).toList(),
        'rules': repo.ruleRepository.getRules().map((r) => r.toJson()).toList(),
        'ruleRuns': repo.ruleRepository.getRuleRuns().map((r) => r.toJson()).toList(),
      };

  /// Public helper exposing repository serialization for migration adapters.
  static Map<String, dynamic> serializeRepoToMap(AppRepository repo) =>
      _serializeRepo(repo);

  /// Public helper exposing repository hydration for migration adapters.
  static void hydrateRepoFromMap(AppRepository repo, Map<String, dynamic> data) =>
      _hydrateRepo(repo, data);

  /// Reads, validates, and migrates legacy JSON (`v1 -> v2 -> v3`) in [dir].
  ///
  /// Fails safe on corrupted JSON: preserves the raw file and ensures a `.bak`
  /// exists without modifying or deleting the source file.
  static Future<LegacyJsonReadResult> readAndMigrateLegacyJson(
    Directory dir, {
    bool writeBackMigratedJson = false,
  }) async {
    final file = File('${dir.path}/$stateFileName');
    final bakFile = File('${dir.path}/$backupFileName');
    if (!await file.exists()) {
      return const LegacyJsonReadResult(status: StorageLoadStatus.notFound);
    }

    final jsonStr = await file.readAsString();
    if (jsonStr.trim().isEmpty) {
      if (!await bakFile.exists()) {
        await file.copy(bakFile.path);
      }
      return const LegacyJsonReadResult(status: StorageLoadStatus.corrupted);
    }

    final dynamic decoded;
    try {
      decoded = jsonDecode(jsonStr);
    } catch (_) {
      if (!await bakFile.exists()) {
        await file.copy(bakFile.path);
      }
      return const LegacyJsonReadResult(status: StorageLoadStatus.corrupted);
    }

    if (decoded is! Map<String, dynamic>) {
      if (!await bakFile.exists()) {
        await file.copy(bakFile.path);
      }
      return const LegacyJsonReadResult(status: StorageLoadStatus.corrupted);
    }

    var data = decoded;
    final fileVersion = (data['version'] as int?) ?? 1;
    var migrated = false;

    if (fileVersion < currentSchemaVersion) {
      await file.copy(bakFile.path);
      if (fileVersion < 2) {
        data = migrateV1ToV2(data);
      }
      if ((data['version'] as int? ?? 2) < 3) {
        data = migrateV2ToV3(data);
      }
      if (writeBackMigratedJson) {
        await _atomicWrite(file, jsonEncode(data));
      }
      migrated = true;
    }

    return LegacyJsonReadResult(
      status: migrated ? StorageLoadStatus.migrated : StorageLoadStatus.loaded,
      data: data,
      sourceVersion: fileVersion,
    );
  }

  @override
  Future<StorageLoadStatus> loadAppState(covariant AppRepository repo) async {
    try {
      final dir = await _resolveDir();
      final result = await readAndMigrateLegacyJson(
        dir,
        writeBackMigratedJson: true,
      );
      if (result.status == StorageLoadStatus.notFound ||
          result.status == StorageLoadStatus.corrupted ||
          result.data == null) {
        return result.status;
      }

      _hydrateRepo(repo, result.data!);
      return result.status;
    } catch (e) {
      debugPrint('[LocalStorageService] Error loading state: $e');
      return StorageLoadStatus.corrupted;
    }
  }

  static void _hydrateRepo(AppRepository repo, Map<String, dynamic> data) {
    // 1. Settings
    if (data['settings'] is Map<String, dynamic>) {
      final s = data['settings'] as Map<String, dynamic>;
      repo.isBangla = s['isBangla'] as bool? ?? repo.isBangla;
      repo.wakeHour = s['wakeHour'] as int? ?? repo.wakeHour;
      repo.wakeMinute = s['wakeMinute'] as int? ?? repo.wakeMinute;
      repo.sleepHour = s['sleepHour'] as int? ?? repo.sleepHour;
      repo.sleepMinute = s['sleepMinute'] as int? ?? repo.sleepMinute;
      repo.selectedCity = s['selectedCity'] as String? ?? repo.selectedCity;
      final storedStart = s['weekStartDay'] as int?;
      if (storedStart != null && storedStart >= 1 && storedStart <= 7) {
        repo.areaRepository.weekStartDay = storedStart;
      }
      repo.areaRepository.neglectNudgesEnabled =
          s['areaNeglectNudgesEnabled'] as bool? ?? false;
      repo.areaRepository.backfillReviewed =
          s['areaBackfillReviewed'] as bool? ?? false;
      repo.ruleRepository.automationsPaused =
          s['automationsPaused'] as bool? ?? false;
    }

    // 1b. Modes & Automations (Part 16)
    if (data['modes'] is List) {
      repo.modeRepository.replaceAllModes(
        (data['modes'] as List)
            .map((item) => DayBookMode.fromJson(Map<String, dynamic>.from(item as Map)))
            .toList(),
      );
    }
    if (data['modeSchedules'] is List) {
      repo.modeRepository.replaceAllSchedules(
        (data['modeSchedules'] as List)
            .map((item) => ModeSchedule.fromJson(Map<String, dynamic>.from(item as Map)))
            .toList(),
      );
    }
    if (data['rules'] is List) {
      repo.ruleRepository.replaceAllRules(
        (data['rules'] as List)
            .map((item) => AutomationRule.fromJson(Map<String, dynamic>.from(item as Map)))
            .toList(),
      );
    }
    if (data['ruleRuns'] is List) {
      repo.ruleRepository.replaceAllRuleRuns(
        (data['ruleRuns'] as List)
            .map((item) => RuleRunRecord.fromJson(Map<String, dynamic>.from(item as Map)))
            .toList(),
      );
    }

    // 2. Areas, Targets, Snapshots, Nudge Log (Part 15)
    if (data['areas'] is List) {
      repo.areaRepository.replaceAllAreas(
        (data['areas'] as List)
            .map((item) => LifeArea.fromJson(Map<String, dynamic>.from(item as Map)))
            .toList(),
      );
    }
    if (data['areaTargets'] is List) {
      repo.areaRepository.replaceAllTargets(
        (data['areaTargets'] as List)
            .map((item) => AreaTarget.fromJson(Map<String, dynamic>.from(item as Map)))
            .toList(),
      );
    }
    if (data['areaSnapshots'] is List) {
      repo.areaRepository.replaceAllSnapshots(
        (data['areaSnapshots'] as List)
            .map((item) => AreaSnapshot.fromJson(Map<String, dynamic>.from(item as Map)))
            .toList(),
      );
    }
    if (data['areaNudgeLog'] is List) {
      repo.areaRepository.replaceAllNudgeLogs(
        (data['areaNudgeLog'] as List)
            .map((item) => AreaNudgeRecord.fromJson(Map<String, dynamic>.from(item as Map)))
            .toList(),
      );
    }

    // 3. Tasks (preserve null areaId!)
    if (data['tasks'] is List) {
      final tasksList = (data['tasks'] as List)
          .map((item) => TaskItem.fromJson(Map<String, dynamic>.from(item as Map)))
          .toList();
      repo.taskService.loadTasks(tasksList);
    }

    // 4. Goals
    if (data['goals'] is List) {
      repo.tasksAndGoalsRepository.replaceAllGoals(
        (data['goals'] as List)
            .map((item) => GoalItem.fromJson(Map<String, dynamic>.from(item as Map)))
            .toList(),
      );
    }

    // 5. Alarms
    if (data['alarms'] is List) {
      repo.alarms = (data['alarms'] as List)
          .map((item) => AlarmItem.fromJson(Map<String, dynamic>.from(item as Map)))
          .toList();
    }

    // 6. Plan Blocks
    if (data['planBlocks'] is List) {
      repo.planBlocks = (data['planBlocks'] as List)
          .map((item) => DailyPlanBlock.fromJson(Map<String, dynamic>.from(item as Map)))
          .toList();
    }

    // 7. Chat Messages
    if (data['chatMessages'] is List) {
      repo.chatMessages = (data['chatMessages'] as List)
          .map((item) => ChatMessage.fromJson(Map<String, dynamic>.from(item as Map)))
          .toList();
    }

    // 8. Memories
    if (data['memories'] is List) {
      final memList = (data['memories'] as List)
          .map((item) => PersonalMemory.fromJson(Map<String, dynamic>.from(item as Map)))
          .toList();
      repo.memoryVaultService.loadMemories(memList);
    }

    // 9. Habits & Habit Logs
    if (data['habits'] is List) {
      repo.habitService.replaceAllHabits(
        (data['habits'] as List)
            .map((item) => HabitItem.fromJson(Map<String, dynamic>.from(item as Map)))
            .toList(),
      );
    }
    if (data['habitLogs'] is List) {
      repo.habitService.replaceAllLogs(
        (data['habitLogs'] as List)
            .map((item) => HabitLog.fromJson(Map<String, dynamic>.from(item as Map)))
            .toList(),
      );
    }

    // 10. Focus Sessions
    if (data['focusSessions'] is List) {
      repo.focusService.replaceAllSessions(
        (data['focusSessions'] as List)
            .map((item) => FocusSession.fromJson(Map<String, dynamic>.from(item as Map)))
            .toList(),
      );
    }

    // 11. Transactions (preserve exact IDs & areaId)
    if (data['transactions'] is List) {
      repo.moneyService.replaceAllTransactions(
        (data['transactions'] as List)
            .map((item) => MoneyTransaction.fromJson(Map<String, dynamic>.from(item as Map)))
            .toList(),
      );
    }

    // 12. Dhar Records
    if (data['dharRecords'] is List) {
      for (final item in (data['dharRecords'] as List)) {
        final r = DharRecord.fromJson(Map<String, dynamic>.from(item as Map));
        repo.dharService.restoreRecord(r);
      }
    }

    // 13. People
    if (data['people'] is List) {
      for (final item in (data['people'] as List)) {
        final p = PersonItem.fromJson(Map<String, dynamic>.from(item as Map));
        repo.peopleService.restorePerson(p);
      }
    }

    // 14. Notes
    if (data['notes'] is List) {
      repo.replaceAllNotes(
        (data['notes'] as List)
            .map((item) => RichNote.fromJson(Map<String, dynamic>.from(item as Map)))
            .toList(),
      );
    }

    // 15. Journal Entries
    if (data['entries'] is List) {
      repo.entriesRepository.replaceAllEntries(
        (data['entries'] as List)
            .map((item) => JournalEntry.fromJson(Map<String, dynamic>.from(item as Map)))
            .toList(),
      );
    }

    // 16. Student
    if (data['courses'] is List) {
      for (final item in (data['courses'] as List)) {
        repo.studentService.restoreCourse(
          CourseItem.fromJson(Map<String, dynamic>.from(item as Map)),
        );
      }
    }
    if (data['exams'] is List) {
      for (final item in (data['exams'] as List)) {
        repo.studentService.restoreExam(
          ExamItem.fromJson(Map<String, dynamic>.from(item as Map)),
        );
      }
    }
    if (data['assignments'] is List) {
      for (final item in (data['assignments'] as List)) {
        repo.studentService.restoreAssignment(
          AssignmentItem.fromJson(Map<String, dynamic>.from(item as Map)),
        );
      }
    }
  }

  /// Legacy static convenience wrapper kept for compatibility.
  static Future<bool> saveAppStateLegacy(AppRepository repo) =>
      const LocalStorageService().saveAppState(repo);

  /// Exports text content to a shared file via Android/system Share Sheet.
  static Future<void> shareTextFile({
    required String fileName,
    required String content,
    String mimeType = 'text/plain',
  }) async {
    try {
      final dir = await _getStorageDirectory();
      final file = File('${dir.path}/$fileName');
      await file.writeAsString(content, flush: true);

      await Share.shareXFiles(
        [XFile(file.path, mimeType: mimeType, name: fileName)],
        subject: fileName,
      );
    } catch (_) {
      // Fallback to clipboard
      await Clipboard.setData(ClipboardData(text: content));
    }
  }

  /// Exports binary bytes (such as PDF) to a shared file via Android/system Share Sheet.
  static Future<void> shareBinaryFile({
    required String fileName,
    required Uint8List bytes,
    String mimeType = 'application/pdf',
  }) async {
    try {
      final dir = await _getStorageDirectory();
      final file = File('${dir.path}/$fileName');
      await file.writeAsBytes(bytes, flush: true);

      await Share.shareXFiles(
        [XFile(file.path, mimeType: mimeType, name: fileName)],
        subject: fileName,
      );
    } catch (e) {
      debugPrint('[LocalStorageService] Share binary error: $e');
    }
  }
}

/// Result of inspecting and optionally migrating legacy JSON state.
class LegacyJsonReadResult {
  final StorageLoadStatus status;
  final Map<String, dynamic>? data;
  final int? sourceVersion;

  const LegacyJsonReadResult({
    required this.status,
    this.data,
    this.sourceVersion,
  });
}
