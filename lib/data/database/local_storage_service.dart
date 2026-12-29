import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../app_repository.dart';
import '../repositories/area_repository_port.dart';
import '../../domain/models/accessibility_settings.dart';
import '../../domain/models/automation_rule.dart';
import '../../domain/models/mode_model.dart';
import '../../domain/models/on_device_ai_models.dart';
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
import '../../domain/models/life_admin_models.dart';
import '../../domain/models/place_models.dart';
import '../../domain/models/review_models.dart';
import '../../domain/models/routine_models.dart';
import '../../domain/models/space_models.dart';
import '../../domain/models/time_entry.dart';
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
          'timeIdleThresholdMinutes': repo.timeTrackingRepository.idleThresholdMinutes,
          'useCalibratedDurationsInPlanner':
              repo.timeTrackingRepository.useCalibratedDurationsInPlanner,
          'activeTimer': repo.timeTrackingRepository.activeTimer?.toJson(),
          'areaWeeklyBudgetsMinutes': repo.timeTrackingRepository.getAreaWeeklyBudgetsMinutes(),
          'aiCoachEnabled': repo.reviewRepository.aiCoachEnabled,
          'dayMapEnabled': repo.placeRepository.dayMapEnabled,
          'userCommuteBufferMinutes': repo.placeRepository.userCommuteBufferMinutes,
          'rainAdjustmentMinutes': repo.placeRepository.rainAdjustmentMinutes,
          'foregroundDisclosureAccepted': repo.placeRepository.foregroundDisclosureAccepted,
          'backgroundDisclosureAccepted': repo.placeRepository.backgroundDisclosureAccepted,
          'locationPermissionLevel': repo.placeRepository.permissionLevel.value,
          'nightstandSettings': repo.routineRepository.nightstandSettings.toJson(),
          'accessibilitySettings': repo.accessibilitySettings.toJson(),
          'onDeviceAiFlags': repo.onDeviceAiFlags.toJson(),
          'sharedSpacesEnabled': repo.spaceRepository.sharedSpacesEnabled,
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
        'timeEntries': repo.timeTrackingRepository.getTimeEntries().map((e) => e.toJson()).toList(),
        'calibrationStats':
            repo.timeTrackingRepository.getCalibrationStats().map((s) => s.toJson()).toList(),
        'reviews': repo.reviewRepository.getReviews().map((r) => r.toJson()).toList(),
        'reviewAnswers': repo.reviewRepository.getAllAnswers().map((a) => a.toJson()).toList(),
        'chapters': repo.reviewRepository.getChapters().map((c) => c.toJson()).toList(),
        'decisions': repo.reviewRepository.getDecisions().map((d) => d.toJson()).toList(),
        'decisionReviews':
            repo.reviewRepository.getDecisionReviews().map((r) => r.toJson()).toList(),
        'places': repo.placeRepository.getPlaces().map((p) => p.toJson()).toList(),
        'placeEvents': repo.placeRepository.getPlaceEvents().map((e) => e.toJson()).toList(),
        'commuteStats': repo.placeRepository.getCommuteStats().map((s) => s.toJson()).toList(),
        'subscriptions': repo.lifeAdminRepository.getSubscriptions().map((e) => e.toJson()).toList(),
        'packs': repo.lifeAdminRepository.getPacks().map((e) => e.toJson()).toList(),
        'medicineSchedules':
            repo.lifeAdminRepository.getMedicineSchedules().map((e) => e.toJson()).toList(),
        'doseLogs': repo.lifeAdminRepository.getDoseLogs().map((e) => e.toJson()).toList(),
        'warranties': repo.lifeAdminRepository.getWarranties().map((e) => e.toJson()).toList(),
        'trips': repo.lifeAdminRepository.getTrips().map((e) => e.toJson()).toList(),
        'tripItems': repo.lifeAdminRepository.getTripItems().map((e) => e.toJson()).toList(),
        'routines': repo.routineRepository.getRoutines().map((e) => e.toJson()).toList(),
        'routineSteps': repo.routineRepository.getAllSteps().map((e) => e.toJson()).toList(),
        'routineRuns': repo.routineRepository.getRuns().map((e) => e.toJson()).toList(),
        'spaces': repo.spaceRepository.getSpaces().map((e) => e.toJson()).toList(),
        'spaceMembers': repo.spaceRepository.getMembers().map((e) => e.toJson()).toList(),
        'spaceItems': repo.spaceRepository.getItems().map((e) => e.toJson()).toList(),
        'quests': repo.spaceRepository.getQuests().map((e) => e.toJson()).toList(),
        'questMembers': repo.spaceRepository.getQuestMembers().map((e) => e.toJson()).toList(),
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
      final storedIdle = s['timeIdleThresholdMinutes'] as int?;
      if (storedIdle != null) {
        repo.timeTrackingRepository.idleThresholdMinutes = storedIdle;
      }
      repo.timeTrackingRepository.useCalibratedDurationsInPlanner =
          s['useCalibratedDurationsInPlanner'] == true;
      repo.reviewRepository.aiCoachEnabled = s['aiCoachEnabled'] == true;
      repo.placeRepository.dayMapEnabled = s['dayMapEnabled'] == true;
      final buf = s['userCommuteBufferMinutes'] as int?;
      if (buf != null) repo.placeRepository.userCommuteBufferMinutes = buf;
      final rain = s['rainAdjustmentMinutes'] as int?;
      if (rain != null) repo.placeRepository.rainAdjustmentMinutes = rain;
      repo.placeRepository.foregroundDisclosureAccepted =
          s['foregroundDisclosureAccepted'] == true;
      repo.placeRepository.backgroundDisclosureAccepted =
          s['backgroundDisclosureAccepted'] == true;
      repo.placeRepository.permissionLevel = LocationAccessLevel.fromString(
        s['locationPermissionLevel'] as String?,
      );
      if (s['nightstandSettings'] is Map) {
        repo.routineRepository.nightstandSettings = NightstandSettings.fromJson(
          Map<String, dynamic>.from(s['nightstandSettings'] as Map),
        );
      }
      if (s['accessibilitySettings'] is Map) {
        repo.accessibilitySettings = AccessibilitySettings.fromJson(
          Map<String, dynamic>.from(s['accessibilitySettings'] as Map),
        );
      }
      if (s['onDeviceAiFlags'] is Map) {
        repo.onDeviceAiFlags = OnDeviceAiFlags.fromJson(
          Map<String, dynamic>.from(s['onDeviceAiFlags'] as Map),
        );
      }
      repo.spaceRepository.sharedSpacesEnabled = s['sharedSpacesEnabled'] == true;
      if (s['activeTimer'] is Map) {
        repo.timeTrackingRepository.activeTimer = ActiveTimerState.fromJson(
          Map<String, dynamic>.from(s['activeTimer'] as Map),
        );
      } else {
        repo.timeTrackingRepository.activeTimer = null;
      }
      if (s['areaWeeklyBudgetsMinutes'] is Map) {
        final rawBudgets = s['areaWeeklyBudgetsMinutes'] as Map;
        final parsed = <String, int>{};
        for (final e in rawBudgets.entries) {
          final v = (e.value as num?)?.toInt();
          if (v != null && v > 0) parsed[e.key.toString()] = v;
        }
        repo.timeTrackingRepository.replaceAllAreaWeeklyBudgets(parsed);
      }
    }

    // 1c. Part 17 Time Tracking & Calibration
    if (data['timeEntries'] is List) {
      repo.timeTrackingRepository.replaceAllTimeEntries(
        (data['timeEntries'] as List)
            .map((item) => TimeEntry.fromJson(Map<String, dynamic>.from(item as Map)))
            .toList(),
      );
    }
    if (data['calibrationStats'] is List) {
      repo.timeTrackingRepository.replaceAllCalibrationStats(
        (data['calibrationStats'] as List)
            .map((item) => CalibrationStat.fromJson(Map<String, dynamic>.from(item as Map)))
            .toList(),
      );
    }

    // 1d. Part 19 Reviews, Chapters & Decisions
    final revList = (data['reviews'] is List)
        ? (data['reviews'] as List)
            .map((item) => ReviewRecord.fromJson(Map<String, dynamic>.from(item as Map)))
            .toList()
        : <ReviewRecord>[];
    final revAnsList = (data['reviewAnswers'] is List)
        ? (data['reviewAnswers'] as List)
            .map((item) => ReviewAnswer.fromJson(Map<String, dynamic>.from(item as Map)))
            .toList()
        : <ReviewAnswer>[];
    if (revList.isNotEmpty || revAnsList.isNotEmpty) {
      repo.reviewRepository.replaceAllReviews(revList, revAnsList);
    }
    if (data['chapters'] is List) {
      repo.reviewRepository.replaceAllChapters(
        (data['chapters'] as List)
            .map((item) => LifeChapter.fromJson(Map<String, dynamic>.from(item as Map)))
            .toList(),
      );
    }
    if (data['decisions'] is List) {
      repo.reviewRepository.replaceAllDecisions(
        (data['decisions'] as List)
            .map((item) => DecisionRecord.fromJson(Map<String, dynamic>.from(item as Map)))
            .toList(),
      );
    }
    if (data['decisionReviews'] is List) {
      repo.reviewRepository.replaceAllDecisionReviews(
        (data['decisionReviews'] as List)
            .map((item) => DecisionReview.fromJson(Map<String, dynamic>.from(item as Map)))
            .toList(),
      );
    }

    // 1e. Part 20 Places & Smart Context
    if (data['places'] is List) {
      repo.placeRepository.replaceAllPlaces(
        (data['places'] as List)
            .map((item) => SavedPlace.fromJson(Map<String, dynamic>.from(item as Map)))
            .toList(),
      );
    }
    if (data['placeEvents'] is List) {
      repo.placeRepository.replaceAllPlaceEvents(
        (data['placeEvents'] as List)
            .map((item) => PlaceEvent.fromJson(Map<String, dynamic>.from(item as Map)))
            .toList(),
      );
    }
    if (data['commuteStats'] is List) {
      repo.placeRepository.replaceAllCommuteStats(
        (data['commuteStats'] as List)
            .map((item) => CommuteStat.fromJson(Map<String, dynamic>.from(item as Map)))
            .toList(),
      );
    }

    // 1f. Part 21 Life Admin (non-Vault; vault_items live ONLY in daybook_vault.sqlite)
    if (data['subscriptions'] is List) {
      repo.lifeAdminRepository.replaceAllSubscriptions(
        (data['subscriptions'] as List)
            .map((item) => SubscriptionItem.fromJson(Map<String, dynamic>.from(item as Map)))
            .toList(),
      );
    }
    if (data['packs'] is List) {
      repo.lifeAdminRepository.replaceAllPacks(
        (data['packs'] as List)
            .map((item) => PackItem.fromJson(Map<String, dynamic>.from(item as Map)))
            .toList(),
      );
    }
    if (data['medicineSchedules'] is List) {
      repo.lifeAdminRepository.replaceAllMedicineSchedules(
        (data['medicineSchedules'] as List)
            .map((item) => MedicineSchedule.fromJson(Map<String, dynamic>.from(item as Map)))
            .toList(),
      );
    }
    if (data['doseLogs'] is List) {
      repo.lifeAdminRepository.replaceAllDoseLogs(
        (data['doseLogs'] as List)
            .map((item) => DoseLog.fromJson(Map<String, dynamic>.from(item as Map)))
            .toList(),
      );
    }
    if (data['warranties'] is List) {
      repo.lifeAdminRepository.replaceAllWarranties(
        (data['warranties'] as List)
            .map((item) => WarrantyItem.fromJson(Map<String, dynamic>.from(item as Map)))
            .toList(),
      );
    }
    if (data['trips'] is List) {
      repo.lifeAdminRepository.replaceAllTrips(
        (data['trips'] as List)
            .map((item) => TripPlan.fromJson(Map<String, dynamic>.from(item as Map)))
            .toList(),
      );
    }
    if (data['tripItems'] is List) {
      repo.lifeAdminRepository.replaceAllTripItems(
        (data['tripItems'] as List)
            .map((item) => TripPackingItem.fromJson(Map<String, dynamic>.from(item as Map)))
            .toList(),
      );
    }

    // 1g. Part 18 Routines & Runs
    if (data['routines'] is List) {
      repo.routineRepository.replaceAllRoutines(
        (data['routines'] as List)
            .map((item) => RoutineModel.fromJson(Map<String, dynamic>.from(item as Map)))
            .toList(),
      );
    }
    if (data['routineSteps'] is List) {
      repo.routineRepository.replaceAllSteps(
        (data['routineSteps'] as List)
            .map((item) => RoutineStepModel.fromJson(Map<String, dynamic>.from(item as Map)))
            .toList(),
      );
    }
    if (data['routineRuns'] is List) {
      repo.routineRepository.replaceAllRuns(
        (data['routineRuns'] as List)
            .map((item) => RoutineRunModel.fromJson(Map<String, dynamic>.from(item as Map)))
            .toList(),
      );
    }

    // 1h. Part 22 Shared Spaces & Social Quests (ciphertext envelopes only)
    if (data['spaces'] is List) {
      repo.spaceRepository.replaceAllSpaces(
        (data['spaces'] as List)
            .map((item) => SharedSpace.fromJson(Map<String, dynamic>.from(item as Map)))
            .toList(),
      );
    }
    if (data['spaceMembers'] is List) {
      repo.spaceRepository.replaceAllMembers(
        (data['spaceMembers'] as List)
            .map((item) => SpaceMember.fromJson(Map<String, dynamic>.from(item as Map)))
            .toList(),
      );
    }
    if (data['spaceItems'] is List) {
      repo.spaceRepository.replaceAllItems(
        (data['spaceItems'] as List)
            .map((item) => SpaceItemEnvelope.fromJson(Map<String, dynamic>.from(item as Map)))
            .toList(),
      );
    }
    if (data['quests'] is List) {
      repo.spaceRepository.replaceAllQuests(
        (data['quests'] as List)
            .map((item) => SocialQuest.fromJson(Map<String, dynamic>.from(item as Map)))
            .toList(),
      );
    }
    if (data['questMembers'] is List) {
      repo.spaceRepository.replaceAllQuestMembers(
        (data['questMembers'] as List)
            .map((item) => QuestMemberStatus.fromJson(Map<String, dynamic>.from(item as Map)))
            .toList(),
      );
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
