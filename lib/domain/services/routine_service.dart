import '../../data/repositories/entries_repository.dart';
import '../../data/repositories/mode_rule_repository_port.dart';
import '../../data/repositories/routine_repository_port.dart';
import '../models/day_page.dart';
import '../models/journal_entry.dart';
import '../models/routine_models.dart';

/// Orchestrates Part 18 Routine Player (with interruption/process-death resume,
/// adaptive short mode, streaks, template pack) and Nightstand settings.
class RoutineService {
  static int _idCounter = 0;

  final RoutineRepositoryPort repository;
  final EntriesRepository entriesRepository;
  final void Function()? onChanged;

  RoutineService({
    required this.repository,
    required this.entriesRepository,
    this.onChanged,
  });

  List<RoutineModel> get routines => repository.getRoutines();
  RoutineRunModel? get activeRun => repository.getActiveRun();
  NightstandSettings get nightstandSettings => repository.nightstandSettings;

  List<RoutineStepModel> stepsFor(String routineId) =>
      repository.getStepsForRoutine(routineId);

  void updateNightstandSettings(NightstandSettings settings) {
    repository.nightstandSettings = settings;
    onChanged?.call();
  }

  /// Seeds the 4 editable starter templates if no routines exist yet.
  void ensureTemplatePackSeeded({DateTime? now}) {
    if (repository.getRoutines().isNotEmpty) return;
    final ts = now ?? DateTime.now();

    void add(
      String id,
      String en,
      String bn,
      RoutineTemplateKey key,
      List<(String en, String bn, int sec, bool essential)> steps,
    ) {
      repository.saveRoutine(RoutineModel(
        id: id,
        name: en,
        nameBn: bn,
        templateKey: key,
        updatedAt: ts,
      ));
      repository.replaceStepsForRoutine(
        id,
        List.generate(
          steps.length,
          (i) => RoutineStepModel(
            id: '${id}_s$i',
            routineId: id,
            sortOrder: i,
            title: steps[i].$1,
            titleBn: steps[i].$2,
            durationSeconds: steps[i].$3,
            isEssential: steps[i].$4,
          ),
        ),
      );
    }

    add('rt_morning', 'Morning Launch', 'সকালের শুরু', RoutineTemplateKey.morning, const [
      ('Drink water', 'পানি পান করুন', 60, true),
      ('Stretch & breathe', 'স্ট্রেচিং ও শ্বাস-প্রশ্বাস', 300, true),
      ('Sunlight walk', 'রোদে হাঁটা', 600, false),
      ('Pick today\'s Big Frog', 'আজকের মূল কাজ ঠিক করুন', 180, true),
    ]);
    add('rt_study', 'Study Start', 'পড়াশোনা শুরু', RoutineTemplateKey.studyStart, const [
      ('Clear desk & phone away', 'টেবিল গুছিয়ে ফোন দূরে রাখুন', 120, true),
      ('Open target chapter', 'অধ্যায় খুলুন', 60, true),
      ('Review last notes', 'আগের নোট দেখুন', 300, false),
    ]);
    add('rt_shutdown', 'Work Shutdown', 'কাজ সমাপ্তি', RoutineTemplateKey.shutdown, const [
      ('Log remaining tasks', 'বাকি কাজ লিখে রাখুন', 180, true),
      ('Check tomorrow\'s calendar', 'আগামীকালের পরিকল্পনা দেখুন', 120, true),
      ('Tidy workspace', 'কাজের জায়গা গুছান', 180, false),
    ]);
    add('rt_winddown', 'Night Wind-Down', 'রাতের বিশ্রাম', RoutineTemplateKey.windDown, const [
      ('Dim lights & screens', 'আলো কমান', 120, true),
      ('Check Wake Quest alarm', 'সকালের অ্যালার্ম যাচাই করুন', 60, true),
      ('Light reading / journaling', 'হালকা পড়া / দিনলিপি', 600, false),
    ]);
  }

  /// Starts a routine run (or adaptive essential-only `"short version"`).
  RoutineRunModel? startRoutine(
    String routineId, {
    String triggerSource = 'manual',
    bool shortVersion = false,
    DateTime? now,
  }) {
    final routine = repository.getRoutineById(routineId);
    if (routine == null) return null;
    final allSteps = repository.getStepsForRoutine(routineId);
    final selected = shortVersion
        ? allSteps.where((s) => s.isEssential).toList()
        : allSteps;
    if (selected.isEmpty) return null;

    final ts = now ?? DateTime.now();
    // Cancel any previous incomplete run cleanly so only one active run exists.
    final prev = repository.getActiveRun();
    if (prev != null) {
      repository.saveRun(prev.copyWith(status: RoutineRunStatus.cancelled, endedAt: ts));
    }

    final run = RoutineRunModel(
      id: 'rrun_${ts.microsecondsSinceEpoch}_${++_idCounter}',
      routineId: routine.id,
      routineName: routine.name,
      triggerSource: triggerSource,
      shortVersion: shortVersion,
      status: RoutineRunStatus.running,
      activeSteps: selected,
      currentStepIndex: 0,
      remainingStepSeconds: selected.first.durationSeconds,
      startedAt: ts,
      lastTickAt: ts,
    );
    repository.saveRun(run);
    onChanged?.call();
    return run;
  }

  RoutineRunModel? pause({DateTime? now}) {
    final run = repository.getActiveRun();
    if (run == null || run.status != RoutineRunStatus.running) return run;
    final ts = now ?? DateTime.now();
    final updated = _advanceClock(run, ts).copyWith(
      status: RoutineRunStatus.paused,
      lastTickAt: ts,
    );
    repository.saveRun(updated);
    onChanged?.call();
    return updated;
  }

  RoutineRunModel? resume({DateTime? now}) {
    final run = repository.getActiveRun();
    if (run == null || run.status != RoutineRunStatus.paused) return run;
    final ts = now ?? DateTime.now();
    final updated = run.copyWith(
      status: RoutineRunStatus.running,
      lastTickAt: ts,
    );
    repository.saveRun(updated);
    onChanged?.call();
    return updated;
  }

  /// Recovers an interrupted `running` routine after call, app switch, or process death.
  /// Deducts elapsed time cleanly capped at the end of the current step so the user
  /// resumes at a safe checkpoint rather than silently skipping the entire routine.
  RoutineRunModel? resumeAfterProcessDeath(DateTime now) {
    final run = repository.getActiveRun();
    if (run == null || run.status != RoutineRunStatus.running) return run;
    final updated = _advanceClock(run, now);
    repository.saveRun(updated);
    onChanged?.call();
    return updated;
  }

  RoutineRunModel _advanceClock(RoutineRunModel run, DateTime now) {
    final elapsed = now.difference(run.lastTickAt).inSeconds;
    if (elapsed <= 0) return run;
    final clampedElapsed = elapsed > run.remainingStepSeconds
        ? run.remainingStepSeconds
        : elapsed;
    return run.copyWith(
      remainingStepSeconds: run.remainingStepSeconds - clampedElapsed,
      elapsedCurrentStepSeconds: run.elapsedCurrentStepSeconds + clampedElapsed,
      lastTickAt: now,
    );
  }

  RoutineRunModel? extendCurrentStep(int extraSeconds) {
    final run = repository.getActiveRun();
    if (run == null || extraSeconds <= 0) return run;
    final updated = run.copyWith(
      remainingStepSeconds: run.remainingStepSeconds + extraSeconds,
    );
    repository.saveRun(updated);
    onChanged?.call();
    return updated;
  }

  RoutineRunModel? skipCurrentStep({DateTime? now}) =>
      _finishCurrentStep(skipped: true, now: now ?? DateTime.now());

  RoutineRunModel? completeCurrentStep({DateTime? now}) =>
      _finishCurrentStep(skipped: false, now: now ?? DateTime.now());

  RoutineRunModel? _finishCurrentStep({
    required bool skipped,
    required DateTime now,
  }) {
    var run = repository.getActiveRun();
    if (run == null) return null;
    if (run.status == RoutineRunStatus.running) {
      run = _advanceClock(run, now);
    }
    final step = run.currentStep;
    if (step == null) return run;

    final actuals = [
      ...run.stepActuals,
      RoutineStepActual(
        stepId: step.id,
        title: step.title,
        plannedSeconds: step.durationSeconds,
        actualSeconds: skipped ? run.elapsedCurrentStepSeconds : (run.elapsedCurrentStepSeconds > 0 ? run.elapsedCurrentStepSeconds : 1),
        skipped: skipped,
      ),
    ];

    final nextIdx = run.currentStepIndex + 1;
    if (nextIdx >= run.activeSteps.length) {
      final completed = run.copyWith(
        status: RoutineRunStatus.completed,
        currentStepIndex: nextIdx,
        remainingStepSeconds: 0,
        elapsedCurrentStepSeconds: 0,
        stepActuals: actuals,
        lastTickAt: now,
        endedAt: now,
      );
      repository.saveRun(completed);
      _recordCompletion(completed, now);
      onChanged?.call();
      return completed;
    }

    final advanced = run.copyWith(
      currentStepIndex: nextIdx,
      remainingStepSeconds: run.activeSteps[nextIdx].durationSeconds,
      elapsedCurrentStepSeconds: 0,
      stepActuals: actuals,
      lastTickAt: now,
    );
    repository.saveRun(advanced);
    onChanged?.call();
    return advanced;
  }

  void cancelActiveRun({DateTime? now}) {
    final run = repository.getActiveRun();
    if (run == null) return;
    repository.saveRun(
      run.copyWith(status: RoutineRunStatus.cancelled, endedAt: now ?? DateTime.now()),
    );
    onChanged?.call();
  }

  void _recordCompletion(RoutineRunModel run, DateTime now) {
    final dayKey = DayPageModel.formatDayKey(now);
    final yesterdayKey =
        DayPageModel.formatDayKey(DateTime(now.year, now.month, now.day - 1));
    final routine = repository.getRoutineById(run.routineId);
    if (routine != null && routine.lastCompletedDayKey != dayKey) {
      final newStreak = routine.lastCompletedDayKey == yesterdayKey
          ? routine.currentStreak + 1
          : 1;
      final best = newStreak > routine.longestStreak ? newStreak : routine.longestStreak;
      repository.saveRoutine(routine.copyWith(
        currentStreak: newStreak,
        longestStreak: best,
        lastCompletedDayKey: dayKey,
        updatedAt: now,
      ));
    }

    entriesRepository.insertEntry(
      JournalEntry(
        id: 'entry_routine_${run.id}',
        type: EntryType.manualNote,
        ts: now,
        dayKey: dayKey,
        source: run.triggerSource,
        payload: {
          'action': 'routine_completed',
          'routine_id': run.routineId,
          'title': 'Completed routine: ${run.routineName}${run.shortVersion ? " (short)" : ""}',
          'steps_actual': run.stepActuals.map((s) => s.toJson()).toList(),
        },
      ),
    );
  }
}

/// Part 18 live implementation of Part 16's [RoutineRunnerPort].
class LiveRoutineRunner implements RoutineRunnerPort {
  final RoutineService routineService;

  const LiveRoutineRunner(this.routineService);

  @override
  bool get isAvailable => true;

  @override
  String get unavailableReason => '';

  @override
  Future<bool> startRoutine(String routineId) async =>
      routineService.startRoutine(routineId, triggerSource: 'automation') != null;
}
