import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/design/app_tokens.dart';
import '../../data/repositories/mode_rule_repository_port.dart';
import '../../domain/models/alarm_item.dart';
import '../../domain/models/routine_models.dart';
import '../../domain/models/task_item.dart';
import '../../domain/services/routine_service.dart';
import 'nightstand_screen.dart';

/// Part 18 Routine Player screen: editable templates (Full & adaptive Short mode),
/// live step player with pause/extend/skip/done, streaks, lifecycle recovery after
/// calls or app switches, and launcher for Nightstand Mode.
class RoutinesScreen extends StatefulWidget {
  final RoutineService routineService;
  final List<AlarmItem> alarms;
  final List<TaskItem> tasks;
  final DndControllerPort dndController;
  final bool isBangla;

  const RoutinesScreen({
    super.key,
    required this.routineService,
    required this.alarms,
    required this.tasks,
    required this.dndController,
    this.isBangla = false,
  });

  @override
  State<RoutinesScreen> createState() => _RoutinesScreenState();
}

class _RoutinesScreenState extends State<RoutinesScreen>
    with WidgetsBindingObserver {
  Timer? _tickTimer;
  int _displayRemaining = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.routineService.ensureTemplatePackSeeded();
    _syncRemainingFromRun(recoverIfRunning: true);
    _startTicker();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _syncRemainingFromRun(recoverIfRunning: true);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tickTimer?.cancel();
    super.dispose();
  }

  void _syncRemainingFromRun({bool recoverIfRunning = false}) {
    final active = widget.routineService.activeRun;
    if (active == null) {
      if (mounted) setState(() => _displayRemaining = 0);
      return;
    }
    final synced = (recoverIfRunning && active.status == RoutineRunStatus.running)
        ? widget.routineService.resumeAfterProcessDeath(DateTime.now())
        : active;
    if (!mounted) return;
    setState(() => _displayRemaining = synced?.remainingStepSeconds ?? 0);
  }

  void _startTicker() {
    _tickTimer?.cancel();
    _tickTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      final run = widget.routineService.activeRun;
      if (run == null || run.status != RoutineRunStatus.running) return;
      final recovered = widget.routineService.resumeAfterProcessDeath(DateTime.now());
      if (!mounted) return;
      setState(() => _displayRemaining = recovered?.remainingStepSeconds ?? 0);
    });
  }

  String _formatDuration(int seconds) {
    final clamped = seconds < 0 ? 0 : seconds;
    final m = (clamped ~/ 60).toString().padLeft(2, '0');
    final s = (clamped % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Future<void> _launchRoutine(RoutineModel routine, {required bool shortVersion}) async {
    final run = widget.routineService.startRoutine(
      routine.id,
      shortVersion: shortVersion,
    );
    if (run == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppColors.errorSurface,
          content: Text(
            widget.isBangla ? 'চালানোর মতো কোনো ধাপ নেই।' : 'No steps available for this routine.',
            style: const TextStyle(color: AppColors.errorRed),
          ),
        ),
      );
      return;
    }
    if (run.currentStep?.playHaptic == true) {
      HapticFeedback.selectionClick();
    }
    setState(() => _displayRemaining = run.remainingStepSeconds);
  }

  Future<void> _editRoutineDialog(RoutineModel routine) async {
    final bn = widget.isBangla;
    final nameController = TextEditingController(text: routine.name);
    final steps = widget.routineService
        .stepsFor(routine.id)
        .map((s) => s)
        .toList();

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface1,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.sheet)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          return Padding(
            padding: EdgeInsets.only(
              left: 16,
              right: 16,
              top: 16,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    bn ? 'রুটিন সম্পাদনা' : 'Edit Routine',
                    style: const TextStyle(
                      color: AppColors.accentLime,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: nameController,
                    style: const TextStyle(color: AppColors.textPrimary),
                    decoration: InputDecoration(
                      labelText: bn ? 'রুটিনের নাম' : 'Routine name',
                      labelStyle: const TextStyle(color: AppColors.textSecondary),
                      enabledBorder: const OutlineInputBorder(
                        borderSide: BorderSide(color: AppColors.border),
                      ),
                      focusedBorder: const OutlineInputBorder(
                        borderSide: BorderSide(color: AppColors.accentLime),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  for (int i = 0; i < steps.length; i++)
                    Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: AppColors.surface2,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  steps[i].label(isBangla: bn),
                                  style: const TextStyle(color: AppColors.textPrimary, fontSize: 13),
                                ),
                                Text(
                                  '${steps[i].durationSeconds}s • ${steps[i].isEssential ? (bn ? "আবশ্যক" : "Essential") : (bn ? "ঐচ্ছিক" : "Optional")}',
                                  style: const TextStyle(color: AppColors.textSecondary, fontSize: 11),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: bn ? 'আবশ্যক টগল' : 'Toggle essential',
                            icon: Icon(
                              steps[i].isEssential ? Icons.star : Icons.star_border,
                              color: steps[i].isEssential
                                  ? AppColors.accentLime
                                  : AppColors.textSecondary,
                              size: 20,
                            ),
                            onPressed: () {
                              setSheetState(() {
                                final s = steps[i];
                                steps[i] = RoutineStepModel(
                                  id: s.id,
                                  routineId: s.routineId,
                                  sortOrder: s.sortOrder,
                                  title: s.title,
                                  titleBn: s.titleBn,
                                  durationSeconds: s.durationSeconds,
                                  isEssential: !s.isEssential,
                                  playSound: s.playSound,
                                  playHaptic: s.playHaptic,
                                );
                              });
                            },
                          ),
                          IconButton(
                            tooltip: bn ? 'মুছে ফেলুন' : 'Delete step',
                            icon: const Icon(Icons.delete_outline, color: AppColors.errorRed, size: 20),
                            onPressed: () => setSheetState(() => steps.removeAt(i)),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        child: Text(
                          bn ? 'বাতিল' : 'Cancel',
                          style: const TextStyle(color: AppColors.textSecondary),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.accentLime,
                          foregroundColor: AppColors.textOnLime,
                        ),
                        onPressed: () {
                          final trimmed = nameController.text.trim();
                          widget.routineService.repository.saveRoutine(
                            routine.copyWith(
                              name: trimmed.isEmpty ? routine.name : trimmed,
                              updatedAt: DateTime.now(),
                            ),
                          );
                          final reindexed = List.generate(
                            steps.length,
                            (idx) => RoutineStepModel(
                              id: steps[idx].id,
                              routineId: routine.id,
                              sortOrder: idx,
                              title: steps[idx].title,
                              titleBn: steps[idx].titleBn,
                              durationSeconds: steps[idx].durationSeconds,
                              isEssential: steps[idx].isEssential,
                              playSound: steps[idx].playSound,
                              playHaptic: steps[idx].playHaptic,
                            ),
                          );
                          widget.routineService.repository
                              .replaceStepsForRoutine(routine.id, reindexed);
                          widget.routineService.onChanged?.call();
                          Navigator.of(ctx).pop();
                          if (mounted) setState(() {});
                        },
                        child: Text(bn ? 'সংরক্ষণ' : 'Save', style: const TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    nameController.dispose();
  }

  void _openNightstand() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => NightstandScreen(
          routineService: widget.routineService,
          alarms: widget.alarms,
          tasks: widget.tasks,
          dndController: widget.dndController,
          isBangla: widget.isBangla,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bn = widget.isBangla;
    final activeRun = widget.routineService.activeRun;
    final routines = widget.routineService.routines;

    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        foregroundColor: AppColors.textPrimary,
        title: Text(
          bn ? 'রুটিন ও নাইটস্ট্যান্ড' : 'Routines & Nightstand',
          style: const TextStyle(color: AppColors.accentLime, fontWeight: FontWeight.bold),
        ),
        actions: [
          TextButton.icon(
            key: const ValueKey('open_nightstand_btn'),
            onPressed: _openNightstand,
            icon: const Icon(Icons.nightlight_round, color: AppColors.accentLime, size: 18),
            label: Text(
              bn ? 'নাইটস্ট্যান্ড' : 'Nightstand',
              style: const TextStyle(color: AppColors.accentLime, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (activeRun != null) ...[
            _buildActivePlayer(activeRun, bn),
            const SizedBox(height: 20),
          ],
          Text(
            bn ? 'টেমপ্লেট ও আপনার রুটিন' : 'Routine Templates',
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            bn
                ? 'দেরি হলে "সংক্ষিপ্ত" মোডে শুধু আবশ্যক ধাপগুলো চলে।'
                : 'Short mode keeps only essential steps when running late.',
            style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
          ),
          const SizedBox(height: 12),
          for (final routine in routines) ...[
            _buildRoutineCard(routine, bn),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }

  Widget _buildActivePlayer(RoutineRunModel run, bool bn) {
    final step = run.currentStep;
    final total = run.activeSteps.length;
    final stepNum = (run.currentStepIndex + 1).clamp(1, total);
    final isPaused = run.status == RoutineRunStatus.paused;
    final progress = total == 0 ? 0.0 : run.currentStepIndex / total;

    return Container(
      key: const ValueKey('active_routine_player'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface1,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppColors.accentLime, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${run.routineName}${run.shortVersion ? " • SHORT" : ""}',
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.surface2,
                  borderRadius: BorderRadius.circular(AppRadius.chip),
                  border: Border.all(color: AppColors.border),
                ),
                child: Text(
                  isPaused ? (bn ? 'বিরতি' : 'PAUSED') : (bn ? 'চলমান' : 'RUNNING'),
                  style: TextStyle(
                    color: isPaused ? AppColors.textSecondary : AppColors.accentLime,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          LinearProgressIndicator(
            value: progress,
            backgroundColor: AppColors.border,
            color: AppColors.accentLime,
            minHeight: 4,
          ),
          const SizedBox(height: 12),
          Text(
            bn ? 'ধাপ $stepNum / $total' : 'Step $stepNum of $total',
            style: const TextStyle(color: AppColors.textSecondary, fontSize: 11),
          ),
          const SizedBox(height: 4),
          Text(
            step?.label(isBangla: bn) ?? '',
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            _formatDuration(_displayRemaining),
            style: const TextStyle(
              color: AppColors.accentLime,
              fontSize: 44,
              fontWeight: FontWeight.w800,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.accentLime,
                  foregroundColor: AppColors.textOnLime,
                ),
                onPressed: () {
                  if (step?.playHaptic == true) HapticFeedback.mediumImpact();
                  widget.routineService.completeCurrentStep();
                  _syncRemainingFromRun();
                },
                icon: const Icon(Icons.check, size: 18),
                label: Text(bn ? 'সম্পন্ন' : 'Done', style: const TextStyle(fontWeight: FontWeight.bold)),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.textPrimary,
                  side: const BorderSide(color: AppColors.border),
                ),
                onPressed: () {
                  if (isPaused) {
                    widget.routineService.resume();
                  } else {
                    widget.routineService.pause();
                  }
                  _syncRemainingFromRun();
                },
                icon: Icon(isPaused ? Icons.play_arrow : Icons.pause, size: 18),
                label: Text(isPaused ? (bn ? 'চালান' : 'Resume') : (bn ? 'বিরতি' : 'Pause')),
              ),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.textPrimary,
                  side: const BorderSide(color: AppColors.border),
                ),
                onPressed: () {
                  widget.routineService.extendCurrentStep(120);
                  _syncRemainingFromRun();
                },
                child: const Text('+2m'),
              ),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.textSecondary,
                  side: const BorderSide(color: AppColors.border),
                ),
                onPressed: () {
                  widget.routineService.skipCurrentStep();
                  _syncRemainingFromRun();
                },
                child: Text(bn ? 'এড়িয়ে যান' : 'Skip'),
              ),
              TextButton(
                onPressed: () {
                  widget.routineService.cancelActiveRun();
                  _syncRemainingFromRun();
                },
                child: Text(
                  bn ? 'বাতিল' : 'Cancel',
                  style: const TextStyle(color: AppColors.errorRed),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRoutineCard(RoutineModel routine, bool bn) {
    final steps = widget.routineService.stepsFor(routine.id);
    final totalSec = steps.fold<int>(0, (sum, s) => sum + s.durationSeconds);
    final essentialSteps = steps.where((s) => s.isEssential).toList();
    final shortSec = essentialSteps.fold<int>(0, (sum, s) => sum + s.durationSeconds);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface1,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  routine.label(isBangla: bn),
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              if (routine.currentStreak > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.surface2,
                    borderRadius: BorderRadius.circular(AppRadius.chip),
                    border: Border.all(color: AppColors.accentLime),
                  ),
                  child: Text(
                    bn
                        ? '${routine.currentStreak} দিন স্ট্রিক'
                        : '${routine.currentStreak}d streak',
                    style: const TextStyle(
                      color: AppColors.accentLime,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              IconButton(
                tooltip: bn ? 'সম্পাদনা' : 'Edit routine',
                onPressed: () => _editRoutineDialog(routine),
                icon: const Icon(Icons.edit_outlined, color: AppColors.textSecondary, size: 18),
              ),
            ],
          ),
          Text(
            bn
                ? '${steps.length} ধাপ • পূর্ণ ${(totalSec / 60).ceil()} মি • সংক্ষিপ্ত ${(shortSec / 60).ceil()} মি'
                : '${steps.length} steps • Full ${(totalSec / 60).ceil()}m • Short ${(shortSec / 60).ceil()}m (${essentialSteps.length} essential)',
            style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.accentLime,
                  foregroundColor: AppColors.textOnLime,
                ),
                onPressed: () => _launchRoutine(routine, shortVersion: false),
                icon: const Icon(Icons.play_arrow, size: 18),
                label: Text(
                  bn ? 'পূর্ণ শুরু' : 'Start Full',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.accentLime,
                  side: const BorderSide(color: AppColors.accentLime),
                ),
                onPressed: essentialSteps.isEmpty
                    ? null
                    : () => _launchRoutine(routine, shortVersion: true),
                child: Text(bn ? 'সংক্ষিপ্ত' : 'Short'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
