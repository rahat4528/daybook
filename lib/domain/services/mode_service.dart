import 'package:flutter/foundation.dart';

import '../../data/repositories/entries_repository.dart';
import '../../data/repositories/mode_rule_repository_port.dart';
import '../models/day_page.dart';
import '../models/journal_entry.dart';
import '../models/mode_model.dart';
import 'habit_service.dart';

class ModeSwitchDecision {
  final bool shouldSwitch;
  final bool shouldPrompt;
  final bool unavailable;
  final String reason;
  final ModeSchedule schedule;

  const ModeSwitchDecision({
    required this.shouldSwitch,
    required this.shouldPrompt,
    required this.unavailable,
    required this.reason,
    required this.schedule,
  });
}

/// Manages context Modes (7 presets + custom) and schedule/place/calendar auto-switch rules.
///
/// Depends strictly on [ModeRepositoryPort] and [PlaceEventSourcePort].
/// Calendar keyword source is deferred to Part 26 (no `READ_CALENDAR` permission).
class ModeService extends ChangeNotifier {
  final ModeRepositoryPort repository;
  final EntriesRepository entriesRepository;
  final HabitService? habitService;
  final PlaceEventSourcePort placeEventSource;
  final void Function(String modeId, String source)? onModeSwitched;
  final VoidCallback? onChanged;

  int dailyLoadReductionMinutes = 0;

  ModeService({
    required this.repository,
    required this.entriesRepository,
    this.habitService,
    this.placeEventSource = const UnavailablePlaceEventSource(),
    this.onModeSwitched,
    this.onChanged,
  });

  List<DayBookMode> get modes => repository.getModes();
  List<ModeSchedule> get schedules => repository.getSchedules();
  DayBookMode? get activeMode => repository.getActiveMode();

  void _emit() {
    onChanged?.call();
    notifyListeners();
  }

  void ensurePresetsSeeded({DateTime? now}) {
    if (repository.getModes().isEmpty) {
      repository.replaceAllModes(DayBookMode.presets(now: now));
      _emit();
    }
  }

  void saveMode(DayBookMode mode) {
    repository.saveMode(mode.copyWith(updatedAt: DateTime.now()));
    _emit();
  }

  void deleteMode(String id) {
    repository.deleteMode(id);
    _emit();
  }

  /// Switches the active Mode and logs `EntryType.modeChanged` to the single event log.
  DayBookMode? switchMode(
    String modeId, {
    String source = 'manual',
    DateTime? now,
    bool emitEvent = true,
  }) {
    final target = repository.getModeById(modeId);
    if (target == null) return null;

    final ts = now ?? DateTime.now();
    repository.setActiveMode(modeId);
    dailyLoadReductionMinutes = 0;

    // Rest day / Travel auto-freeze hook
    if (target.plannerParams.autoApplyStreakFreeze && habitService != null) {
      habitService!.evaluateStreakContinuity(ts, entriesRepository);
    }

    entriesRepository.insertEntry(
      JournalEntry(
        id: 'entry_mode_${ts.microsecondsSinceEpoch}',
        type: EntryType.modeChanged,
        ts: ts,
        dayKey: DayPageModel.formatDayKey(ts),
        source: 'mode_engine',
        payload: {
          'mode_id': target.id,
          'mode_name': target.nameEn,
          'mode_name_bn': target.nameBn,
          'switch_source': source,
          'max_daily_load_minutes': target.plannerParams.maxDailyLoadMinutes,
          'hide_overdue_shaming': target.plannerParams.hideOverdueShaming,
          'timezone_safe': target.alarmProfile.timezoneSafe,
        },
      ),
    );

    _emit();
    if (emitEvent) {
      onModeSwitched?.call(target.id, source);
    }
    return repository.getModeById(modeId);
  }

  /// Effective planner load ceiling after active mode + any rule-applied reductions.
  int get effectiveMaxDailyLoadMinutes {
    final base = activeMode?.plannerParams.maxDailyLoadMinutes ?? 360;
    return (base - dailyLoadReductionMinutes).clamp(0, 1440);
  }

  void reduceDailyLoad(int minutes) {
    if (minutes <= 0) return;
    dailyLoadReductionMinutes += minutes;
    _emit();
  }

  void saveSchedule(ModeSchedule schedule) {
    repository.saveSchedule(schedule);
    _emit();
  }

  void deleteSchedule(String id) {
    repository.deleteSchedule(id);
    _emit();
  }

  /// Evaluates an automatic mode switch under the "ask first 3 times, then remember" rule.
  ModeSwitchDecision evaluateAutoSwitch(ModeSchedule schedule, DateTime now) {
    if (!schedule.enabled) {
      return ModeSwitchDecision(
        shouldSwitch: false,
        shouldPrompt: false,
        unavailable: false,
        reason: 'Schedule is disabled.',
        schedule: schedule,
      );
    }

    if (schedule.sourceType == ModeSwitchSourceType.calendarKeyword) {
      return ModeSwitchDecision(
        shouldSwitch: false,
        shouldPrompt: false,
        unavailable: true,
        reason: 'Coming in Part 26 (READ_CALENDAR deferred).',
        schedule: schedule,
      );
    }

    if (schedule.sourceType == ModeSwitchSourceType.place && !placeEventSource.isAvailable) {
      return ModeSwitchDecision(
        shouldSwitch: false,
        shouldPrompt: false,
        unavailable: true,
        reason: placeEventSource.unavailableReason,
        schedule: schedule,
      );
    }

    if (schedule.sourceType == ModeSwitchSourceType.schedule) {
      if (!schedule.days.contains(now.weekday)) {
        return ModeSwitchDecision(
          shouldSwitch: false,
          shouldPrompt: false,
          unavailable: false,
          reason: 'Weekday does not match schedule.',
          schedule: schedule,
        );
      }
      final start = schedule.startMinute ?? 0;
      final end = schedule.endMinute ?? 1439;
      final cur = now.hour * 60 + now.minute;
      final matches = start <= end
          ? (cur >= start && cur <= end)
          : (cur >= start || cur <= end); // midnight wrap
      if (!matches) {
        return ModeSwitchDecision(
          shouldSwitch: false,
          shouldPrompt: false,
          unavailable: false,
          reason: 'Current time outside schedule window.',
          schedule: schedule,
        );
      }
    }

    if (schedule.autoSwitchPolicy == AutoSwitchPolicy.autoAllow) {
      return ModeSwitchDecision(
        shouldSwitch: true,
        shouldPrompt: false,
        unavailable: false,
        reason: 'Auto-switch allowed by remembered preference.',
        schedule: schedule,
      );
    }
    if (schedule.autoSwitchPolicy == AutoSwitchPolicy.autoDeny) {
      return ModeSwitchDecision(
        shouldSwitch: false,
        shouldPrompt: false,
        unavailable: false,
        reason: 'Auto-switch denied by remembered preference.',
        schedule: schedule,
      );
    }

    // First 3 auto-switches ask for confirmation.
    if (schedule.autoSwitchConfirmCount < ModeSchedule.maxConfirmationPrompts) {
      return ModeSwitchDecision(
        shouldSwitch: false,
        shouldPrompt: true,
        unavailable: false,
        reason:
            'Confirmation required (${schedule.autoSwitchConfirmCount + 1}/${ModeSchedule.maxConfirmationPrompts}).',
        schedule: schedule,
      );
    }

    return ModeSwitchDecision(
      shouldSwitch: false,
      shouldPrompt: false,
      unavailable: false,
      reason: 'Awaiting policy decision.',
      schedule: schedule,
    );
  }

  /// Records the user's confirmation or decline on an auto-switch prompt.
  /// After 3 prompts, remembers the choice (`auto_allow` or `auto_deny`).
  ModeSchedule recordAutoSwitchDecision(
    String scheduleId, {
    required bool approved,
    DateTime? now,
  }) {
    final existing = repository.getScheduleById(scheduleId);
    if (existing == null) {
      throw ArgumentError('ModeSchedule not found: $scheduleId');
    }

    final nextCount = existing.autoSwitchConfirmCount + 1;
    final nextPolicy = nextCount >= ModeSchedule.maxConfirmationPrompts
        ? (approved ? AutoSwitchPolicy.autoAllow : AutoSwitchPolicy.autoDeny)
        : AutoSwitchPolicy.ask;

    final updated = existing.copyWith(
      autoSwitchConfirmCount: nextCount,
      autoSwitchPolicy: nextPolicy,
    );
    repository.saveSchedule(updated);

    if (approved) {
      switchMode(existing.modeId, source: existing.sourceType.value, now: now);
    } else {
      _emit();
    }
    return updated;
  }
}
