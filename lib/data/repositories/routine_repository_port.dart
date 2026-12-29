import '../../domain/models/routine_models.dart';

/// Storage-agnostic port for Part 18 Routines, Steps, Runs, and Nightstand settings.
abstract class RoutineRepositoryPort {
  List<RoutineModel> getRoutines();
  RoutineModel? getRoutineById(String id);
  void saveRoutine(RoutineModel routine);
  void deleteRoutine(String id);
  void replaceAllRoutines(List<RoutineModel> routines);

  List<RoutineStepModel> getStepsForRoutine(String routineId);
  List<RoutineStepModel> getAllSteps();
  void replaceStepsForRoutine(String routineId, List<RoutineStepModel> steps);
  void replaceAllSteps(List<RoutineStepModel> steps);

  List<RoutineRunModel> getRuns();
  RoutineRunModel? getActiveRun();
  void saveRun(RoutineRunModel run);
  void replaceAllRuns(List<RoutineRunModel> runs);

  NightstandSettings get nightstandSettings;
  set nightstandSettings(NightstandSettings value);
}

class InMemoryRoutineRepository implements RoutineRepositoryPort {
  final Map<String, RoutineModel> _routines = {};
  final List<RoutineStepModel> _steps = [];
  final Map<String, RoutineRunModel> _runs = {};
  NightstandSettings _nightstand = const NightstandSettings();

  @override
  List<RoutineModel> getRoutines() => _routines.values.toList();

  @override
  RoutineModel? getRoutineById(String id) => _routines[id];

  @override
  void saveRoutine(RoutineModel routine) => _routines[routine.id] = routine;

  @override
  void deleteRoutine(String id) {
    _routines.remove(id);
    _steps.removeWhere((s) => s.routineId == id);
  }

  @override
  void replaceAllRoutines(List<RoutineModel> routines) => _routines
    ..clear()
    ..addEntries(routines.map((r) => MapEntry(r.id, r)));

  @override
  List<RoutineStepModel> getStepsForRoutine(String routineId) => _steps
      .where((s) => s.routineId == routineId)
      .toList()
    ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

  @override
  List<RoutineStepModel> getAllSteps() => List.unmodifiable(_steps);

  @override
  void replaceStepsForRoutine(String routineId, List<RoutineStepModel> steps) {
    _steps.removeWhere((s) => s.routineId == routineId);
    _steps.addAll(steps);
  }

  @override
  void replaceAllSteps(List<RoutineStepModel> steps) => _steps
    ..clear()
    ..addAll(steps);

  @override
  List<RoutineRunModel> getRuns() => _runs.values.toList()
    ..sort((a, b) => b.startedAt.compareTo(a.startedAt));

  @override
  RoutineRunModel? getActiveRun() {
    for (final r in _runs.values) {
      if (r.status == RoutineRunStatus.running ||
          r.status == RoutineRunStatus.paused) {
        return r;
      }
    }
    return null;
  }

  @override
  void saveRun(RoutineRunModel run) => _runs[run.id] = run;

  @override
  void replaceAllRuns(List<RoutineRunModel> runs) => _runs
    ..clear()
    ..addEntries(runs.map((r) => MapEntry(r.id, r)));

  @override
  NightstandSettings get nightstandSettings => _nightstand;

  @override
  set nightstandSettings(NightstandSettings value) {
    _nightstand = value;
  }
}
