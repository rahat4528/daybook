import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/design/app_tokens.dart';
import '../../data/repositories/mode_rule_repository_port.dart';
import '../../domain/models/alarm_item.dart';
import '../../domain/models/routine_models.dart';
import '../../domain/models/task_item.dart';
import '../../domain/services/routine_service.dart';

/// Part 18 Nightstand Mode: pure OLED black clock with dim lime digits that shift
/// smoothly every minute to prevent burn-in, optional next alarm & tomorrow's
/// first task, wind-down checklist, DND toggle, and quick gesture dismiss.
class NightstandScreen extends StatefulWidget {
  final RoutineService routineService;
  final List<AlarmItem> alarms;
  final List<TaskItem> tasks;
  final DndControllerPort dndController;
  final bool isBangla;
  final DateTime? clockOverride;

  const NightstandScreen({
    super.key,
    required this.routineService,
    required this.alarms,
    required this.tasks,
    required this.dndController,
    this.isBangla = false,
    this.clockOverride,
  });

  @override
  State<NightstandScreen> createState() => _NightstandScreenState();
}

class _NightstandScreenState extends State<NightstandScreen> {
  Timer? _clockTimer;
  Timer? _fadeTimer;
  late DateTime _now;
  late NightstandSettings _settings;
  final Set<int> _checkedItems = {};
  bool _dndEnabled = false;
  bool _dndGranted = false;
  bool _controlsVisible = true;
  int? _fadeRemainingMinutes;
  String? _statusNote;

  @override
  void initState() {
    super.initState();
    _now = widget.clockOverride ?? DateTime.now();
    _settings = widget.routineService.nightstandSettings;
    if (widget.clockOverride == null) {
      _clockTimer = Timer.periodic(const Duration(seconds: 15), (_) {
        if (!mounted) return;
        setState(() => _now = DateTime.now());
      });
    }
    _checkDndPermission();
  }

  Future<void> _checkDndPermission() async {
    final granted = await widget.dndController.hasPermission();
    if (!mounted) return;
    setState(() => _dndGranted = granted);
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _fadeTimer?.cancel();
    super.dispose();
  }

  void _updateSettings(NightstandSettings next) {
    setState(() => _settings = next);
    widget.routineService.updateNightstandSettings(next);
  }

  void _startFadeCountdown() {
    _fadeTimer?.cancel();
    if (_settings.sleepSoundscape == 'none') {
      setState(() => _fadeRemainingMinutes = null);
      return;
    }
    setState(() => _fadeRemainingMinutes = _settings.fadeOutMinutes);
    _fadeTimer = Timer.periodic(const Duration(minutes: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      final next = (_fadeRemainingMinutes ?? 0) - 1;
      if (next <= 0) {
        timer.cancel();
        setState(() => _fadeRemainingMinutes = 0);
      } else {
        setState(() => _fadeRemainingMinutes = next);
      }
    });
  }

  Future<void> _toggleDnd(bool wantEnabled) async {
    final hasPerm = await widget.dndController.hasPermission();
    if (!hasPerm) {
      if (!mounted) return;
      setState(() {
        _dndGranted = false;
        _statusNote = widget.isBangla
            ? 'ডু নট ডিস্টার্ব অনুমতি নেই; সিস্টেম সেটিংস থেকে চালু করুন।'
            : 'Do Not Disturb access not granted; enable in system settings.';
      });
      await widget.dndController.openPermissionSettings();
      return;
    }
    final ok = await widget.dndController.setEnabled(wantEnabled);
    if (!mounted) return;
    setState(() {
      _dndGranted = true;
      if (ok) {
        _dndEnabled = wantEnabled;
        _statusNote = null;
      } else {
        _statusNote = widget.isBangla
            ? 'DND অবস্থা পরিবর্তন করা যায়নি।'
            : 'Could not change Do Not Disturb state.';
      }
    });
  }

  AlarmItem? _nextAlarm() {
    final enabled = widget.alarms.where((a) => a.isEnabled).toList();
    if (enabled.isEmpty) return null;
    enabled.sort((a, b) => a.getNextTrigger(_now).compareTo(b.getNextTrigger(_now)));
    return enabled.first;
  }

  TaskItem? _tomorrowsFirstTask() {
    if (!_settings.showTomorrowsFirstTask) return null;
    final tomorrow = DateTime(_now.year, _now.month, _now.day + 1);
    final pending = widget.tasks.where((t) => !t.isCompleted).toList();
    if (pending.isEmpty) return null;
    final dueTomorrow = pending
        .where((t) =>
            t.dueAt != null &&
            t.dueAt!.year == tomorrow.year &&
            t.dueAt!.month == tomorrow.month &&
            t.dueAt!.day == tomorrow.day)
        .toList();
    if (dueTomorrow.isNotEmpty) {
      dueTomorrow.sort((a, b) => a.dueAt!.compareTo(b.dueAt!));
      return dueTomorrow.first;
    }
    pending.sort((a, b) => b.computeDynamicScore(_now).compareTo(a.computeDynamicScore(_now)));
    return pending.first;
  }

  void _quickDismiss() {
    HapticFeedback.selectionClick();
    Navigator.of(context).maybePop();
  }

  String _formatClock(DateTime dt) =>
      '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final bn = widget.isBangla;
    final minuteOfDay = _now.hour * 60 + _now.minute;
    final offset = NightstandSettings.burnInOffsetForMinute(minuteOfDay);
    final dimLime = AppColors.accentLime.withValues(alpha: _settings.brightness);
    final dimText = AppColors.textSecondary.withValues(
      alpha: (_settings.brightness * 0.95).clamp(0.18, 0.85),
    );
    final nextAlarm = _nextAlarm();
    final firstTask = _tomorrowsFirstTask();

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _controlsVisible = !_controlsVisible),
          onDoubleTap: _quickDismiss,
          onVerticalDragEnd: (details) {
            if ((details.primaryVelocity ?? 0) > 450) {
              _quickDismiss();
            }
          },
          child: Stack(
            children: [
              // OLED clock with per-minute burn-in drift
              Center(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 800),
                  curve: Curves.easeInOut,
                  transform: Matrix4.translationValues(offset.dx, offset.dy, 0),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Semantics(
                        label: bn ? 'রাতের ঘড়ি ${_formatClock(_now)}' : 'Nightstand clock ${_formatClock(_now)}',
                        child: Text(
                          _formatClock(_now),
                          key: const ValueKey('nightstand_clock_text'),
                          style: TextStyle(
                            color: dimLime,
                            fontSize: 88,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 4,
                            height: 1.0,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      if (nextAlarm != null)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.alarm, size: 16, color: dimText),
                            const SizedBox(width: 6),
                            Text(
                              '${nextAlarm.timeFormatted} • ${nextAlarm.label}',
                              style: TextStyle(color: dimText, fontSize: 13),
                            ),
                          ],
                        ),
                      if (firstTask != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          bn ? 'পরবর্তী কাজ: ${firstTask.title}' : 'First task: ${firstTask.title}',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: dimText, fontSize: 12),
                        ),
                      ],
                      const SizedBox(height: 16),
                      Text(
                        bn
                            ? 'বন্ধ করতে দুইবার ট্যাপ বা নিচে সোয়াইপ করুন'
                            : 'Double-tap or swipe down to dismiss',
                        style: TextStyle(
                          color: AppColors.textSecondary.withValues(alpha: 0.35),
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Subtle top-right close button (always reachable without waking whole screen)
              Positioned(
                top: 8,
                right: 8,
                child: IconButton(
                  key: const ValueKey('nightstand_dismiss_btn'),
                  tooltip: bn ? 'বন্ধ করুন' : 'Dismiss Nightstand',
                  onPressed: _quickDismiss,
                  icon: Icon(
                    Icons.close,
                    color: AppColors.textSecondary.withValues(alpha: _controlsVisible ? 0.8 : 0.25),
                  ),
                ),
              ),

              // Collapsible bottom drawer with brightness, wind-down checklist, sound & DND
              if (_controlsVisible)
                Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Material(
                      color: AppColors.surface1.withValues(alpha: 0.96),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.card),
                        side: const BorderSide(color: AppColors.border),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Container(
                        constraints: const BoxConstraints(maxHeight: 310),
                        padding: const EdgeInsets.all(14),
                        child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Brightness
                          Row(
                            children: [
                              const Icon(Icons.brightness_low, size: 16, color: AppColors.accentLime),
                              const SizedBox(width: 8),
                              Text(
                                bn ? 'উজ্জ্বলতা' : 'Dim Brightness',
                                style: const TextStyle(color: AppColors.textPrimary, fontSize: 12, fontWeight: FontWeight.bold),
                              ),
                              Expanded(
                                child: Slider(
                                  value: _settings.brightness,
                                  min: 0.08,
                                  max: 1.0,
                                  activeColor: AppColors.accentLime,
                                  inactiveColor: AppColors.border,
                                  onChanged: (v) => _updateSettings(_settings.copyWith(brightness: v)),
                                ),
                              ),
                            ],
                          ),
                          // Toggles row
                          SwitchListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            activeThumbColor: AppColors.accentLime,
                            title: Text(
                              bn ? 'আগামীকালের প্রথম কাজ দেখান' : 'Show tomorrow\'s first task',
                              style: const TextStyle(color: AppColors.textPrimary, fontSize: 12),
                            ),
                            value: _settings.showTomorrowsFirstTask,
                            onChanged: (v) => _updateSettings(_settings.copyWith(showTomorrowsFirstTask: v)),
                          ),
                          SwitchListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            activeThumbColor: AppColors.accentLime,
                            title: Text(
                              bn ? 'শুধু চার্জ চলাকালে স্ক্রিন চালু' : 'Screen-on only while charging',
                              style: const TextStyle(color: AppColors.textPrimary, fontSize: 12),
                            ),
                            subtitle: Text(
                              bn ? 'নেটিভ চার্জিং ওয়েক-লক প্লাগইন এখনও যুক্ত হয়নি' : 'Native charging wakelock hook not wired yet',
                              style: const TextStyle(color: AppColors.textSecondary, fontSize: 10),
                            ),
                            value: _settings.screenOnOnlyWhileCharging,
                            onChanged: (v) => _updateSettings(_settings.copyWith(screenOnOnlyWhileCharging: v)),
                          ),
                          SwitchListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            activeThumbColor: AppColors.accentLime,
                            title: Text(
                              bn ? 'ডু নট ডিস্টার্ব (DND)' : 'Do Not Disturb (DND)',
                              style: const TextStyle(color: AppColors.textPrimary, fontSize: 12),
                            ),
                            subtitle: Text(
                              _dndGranted
                                  ? (bn ? 'অনুমতি সক্রিয়' : 'Permission granted')
                                  : (bn ? 'সিস্টেম অনুমতি প্রয়োজন' : 'Requires system special access'),
                              style: const TextStyle(color: AppColors.textSecondary, fontSize: 10),
                            ),
                            value: _dndEnabled,
                            onChanged: _toggleDnd,
                          ),
                          if (_statusNote != null)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Text(
                                _statusNote!,
                                style: const TextStyle(color: AppColors.errorRed, fontSize: 11),
                              ),
                            ),
                          const Divider(color: AppColors.border, height: 16),
                          // Sleep soundscape selector + fade-out timer
                          Text(
                            bn ? 'স্লিপ সাউন্ড ও ফেড-আউট (অডিও অ্যাসেট এখনও যুক্ত হয়নি)' : 'Sleep Soundscape & Fade-out (audio assets not bundled yet)',
                            style: const TextStyle(color: AppColors.textSecondary, fontSize: 11),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              for (final entry in const [
                                ('none', 'Off'),
                                ('rain', 'Rain'),
                                ('brown_noise', 'Brown Noise'),
                                ('fan', 'Fan'),
                              ])
                                ChoiceChip(
                                  label: Text(entry.$2, style: const TextStyle(fontSize: 11)),
                                  selected: _settings.sleepSoundscape == entry.$1,
                                  selectedColor: AppColors.accentLime,
                                  backgroundColor: AppColors.surface2,
                                  labelStyle: TextStyle(
                                    color: _settings.sleepSoundscape == entry.$1
                                        ? AppColors.textOnLime
                                        : AppColors.textPrimary,
                                  ),
                                  onSelected: (_) {
                                    _updateSettings(_settings.copyWith(sleepSoundscape: entry.$1));
                                    _startFadeCountdown();
                                  },
                                ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Text(
                                bn ? 'ফেড-আউট:' : 'Fade-out:',
                                style: const TextStyle(color: AppColors.textSecondary, fontSize: 11),
                              ),
                              const SizedBox(width: 8),
                              for (final mins in const [15, 30, 45, 60])
                                Padding(
                                  padding: const EdgeInsets.only(right: 6),
                                  child: ChoiceChip(
                                    label: Text('${mins}m', style: const TextStyle(fontSize: 10)),
                                    selected: _settings.fadeOutMinutes == mins,
                                    selectedColor: AppColors.accentLime,
                                    backgroundColor: AppColors.surface2,
                                    labelStyle: TextStyle(
                                      color: _settings.fadeOutMinutes == mins
                                          ? AppColors.textOnLime
                                          : AppColors.textPrimary,
                                    ),
                                    onSelected: (_) {
                                      _updateSettings(_settings.copyWith(fadeOutMinutes: mins));
                                      _startFadeCountdown();
                                    },
                                  ),
                                ),
                              if (_fadeRemainingMinutes != null)
                                Text(
                                  '${_fadeRemainingMinutes}m',
                                  style: const TextStyle(color: AppColors.accentLime, fontSize: 11, fontWeight: FontWeight.bold),
                                ),
                            ],
                          ),
                          if (_settings.windDownChecklist.isNotEmpty) ...[
                            const Divider(color: AppColors.border, height: 16),
                            Text(
                              bn ? 'উইন্ড-ডাউন চেকলিস্ট' : 'Wind-Down Checklist',
                              style: const TextStyle(color: AppColors.textPrimary, fontSize: 12, fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 4),
                            for (int i = 0; i < _settings.windDownChecklist.length; i++)
                              CheckboxListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                activeColor: AppColors.accentLime,
                                checkColor: AppColors.textOnLime,
                                title: Text(
                                  _settings.windDownChecklist[i],
                                  style: TextStyle(
                                    color: _checkedItems.contains(i)
                                        ? AppColors.textSecondary
                                        : AppColors.textPrimary,
                                    fontSize: 12,
                                    decoration: _checkedItems.contains(i)
                                        ? TextDecoration.lineThrough
                                        : null,
                                  ),
                                ),
                                value: _checkedItems.contains(i),
                                onChanged: (v) {
                                  setState(() {
                                    if (v == true) {
                                      _checkedItems.add(i);
                                    } else {
                                      _checkedItems.remove(i);
                                    }
                                  });
                                },
                              ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            ],
          ),
        ),
      ),
    );
  }
}
