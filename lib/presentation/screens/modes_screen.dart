import 'package:flutter/material.dart';

import '../../core/design/app_tokens.dart';
import '../../core/design/app_typography.dart';
import '../../domain/models/mode_model.dart';
import '../../domain/services/mode_service.dart';

class ModesScreen extends StatefulWidget {
  final ModeService modeService;
  final bool isBangla;

  const ModesScreen({
    super.key,
    required this.modeService,
    this.isBangla = false,
  });

  @override
  State<ModesScreen> createState() => _ModesScreenState();
}

class _ModesScreenState extends State<ModesScreen> {
  String? _selectedModeId;

  @override
  void initState() {
    super.initState();
    widget.modeService.ensurePresetsSeeded();
    _selectedModeId = widget.modeService.activeMode?.id ??
        (widget.modeService.modes.isNotEmpty ? widget.modeService.modes.first.id : null);
    widget.modeService.addListener(_onChanged);
  }

  @override
  void dispose() {
    widget.modeService.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  DayBookMode? get _selectedMode {
    if (_selectedModeId == null) return widget.modeService.activeMode;
    return widget.modeService.repository.getModeById(_selectedModeId!) ??
        widget.modeService.activeMode;
  }

  void _addScheduleDialog(DayBookMode mode) {
    final isBn = widget.isBangla;
    ModeSwitchSourceType sourceType = ModeSwitchSourceType.schedule;
    int startHour = 22;
    int endHour = 7;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: AppColors.surface1,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.card),
            side: const BorderSide(color: AppColors.border),
          ),
          title: Text(
            isBn ? 'অটো-সুইচ সময়সূচী যোগ করুন' : 'Add Auto-Switch Trigger',
            style: const TextStyle(color: AppColors.accentLime, fontWeight: FontWeight.bold),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DropdownButtonFormField<ModeSwitchSourceType>(
                initialValue: sourceType,
                dropdownColor: AppColors.surface2,
                style: const TextStyle(color: AppColors.textPrimary),
                decoration: InputDecoration(
                  labelText: isBn ? 'উৎস' : 'Source',
                  labelStyle: const TextStyle(color: AppColors.textSecondary),
                  filled: true,
                  fillColor: AppColors.surface2,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
                items: ModeSwitchSourceType.values
                    .map((s) => DropdownMenuItem(
                          value: s,
                          child: Text(s.statusLabel(isBangla: isBn)),
                        ))
                    .toList(),
                onChanged: (val) {
                  if (val != null) setDialogState(() => sourceType = val);
                },
              ),
              if (!sourceType.isAvailableNow) ...[
                const SizedBox(height: 10),
                Text(
                  sourceType.statusLabel(isBangla: isBn),
                  style: const TextStyle(color: AppColors.errorRed, fontSize: 12),
                ),
              ] else ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        initialValue: startHour,
                        dropdownColor: AppColors.surface2,
                        style: const TextStyle(color: AppColors.textPrimary),
                        decoration: InputDecoration(
                          labelText: isBn ? 'শুরু' : 'Start hour',
                          filled: true,
                          fillColor: AppColors.surface2,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        items: List.generate(
                          24,
                          (h) => DropdownMenuItem(
                            value: h,
                            child: Text('${h.toString().padLeft(2, '0')}:00'),
                          ),
                        ),
                        onChanged: (v) {
                          if (v != null) setDialogState(() => startHour = v);
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        initialValue: endHour,
                        dropdownColor: AppColors.surface2,
                        style: const TextStyle(color: AppColors.textPrimary),
                        decoration: InputDecoration(
                          labelText: isBn ? 'শেষ' : 'End hour',
                          filled: true,
                          fillColor: AppColors.surface2,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        items: List.generate(
                          24,
                          (h) => DropdownMenuItem(
                            value: h,
                            child: Text('${h.toString().padLeft(2, '0')}:00'),
                          ),
                        ),
                        onChanged: (v) {
                          if (v != null) setDialogState(() => endHour = v);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  isBn
                      ? 'প্রথম ৩ বার অটো-সুইচের আগে অনুমতি চাইবে।'
                      : 'Asks confirmation the first 3 times, then remembers your choice.',
                  style: AppTypography.caption,
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(isBn ? 'বাতিল' : 'Cancel',
                  style: const TextStyle(color: AppColors.textSecondary)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: sourceType.isAvailableNow
                    ? AppColors.accentLime
                    : AppColors.limeDisabled,
                foregroundColor: AppColors.textOnLime,
              ),
              onPressed: !sourceType.isAvailableNow
                  ? null
                  : () {
                      widget.modeService.saveSchedule(
                        ModeSchedule(
                          id: 'msch_${DateTime.now().microsecondsSinceEpoch}',
                          modeId: mode.id,
                          sourceType: sourceType,
                          startMinute: startHour * 60,
                          endMinute: endHour * 60,
                        ),
                      );
                      Navigator.pop(ctx);
                    },
              child: Text(isBn ? 'যোগ করুন' : 'Add', style: AppTypography.buttonText),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isBn = widget.isBangla;
    final modes = widget.modeService.modes;
    final active = widget.modeService.activeMode;
    final mode = _selectedMode;
    final modeSchedules = mode == null
        ? const <ModeSchedule>[]
        : widget.modeService.schedules.where((s) => s.modeId == mode.id).toList();

    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        title: Text(isBn ? 'মোডসমূহ' : 'MODES', style: AppTypography.screenTitle),
        actions: [
          if (active != null)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Chip(
                backgroundColor: AppColors.accentLime,
                label: Text(
                  '${isBn ? "সক্রিয়: " : "Active: "}${active.label(isBangla: isBn)}',
                  style: const TextStyle(
                    color: AppColors.textOnLime,
                    fontWeight: FontWeight.bold,
                    fontSize: 11,
                  ),
                ),
              ),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          // Presets strip
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: modes.map((m) {
              final selected = mode?.id == m.id;
              return ChoiceChip(
                avatar: Icon(
                  resolveModeIcon(m.iconKey),
                  size: 16,
                  color: selected ? AppColors.textOnLime : AppColors.textPrimary,
                ),
                label: Text(m.label(isBangla: isBn)),
                selected: selected,
                selectedColor: AppColors.accentLime,
                backgroundColor: AppColors.surface2,
                side: BorderSide(color: selected ? AppColors.accentLime : AppColors.border),
                labelStyle: TextStyle(
                  color: selected ? AppColors.textOnLime : AppColors.textPrimary,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
                onSelected: (_) => setState(() => _selectedModeId = m.id),
              );
            }).toList(),
          ),
          const SizedBox(height: 16),

          if (mode != null) ...[
            // Honest Ramadan Gap Banner (Amendment C)
            if (mode.isRamadanPreset)
              Container(
                margin: const EdgeInsets.only(bottom: 14),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.surface2,
                  borderRadius: BorderRadius.circular(AppRadius.card),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.info_outline, color: AppColors.accentLime),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        isBn
                            ? 'রমজান টুল এখনো তৈরি হয়নি (সেহরি/ইফতার ফিচার সক্রিয় নয়; নিরাপদ ডিফল্ট চালু আছে)।'
                            : 'Ramadan tools not built yet. Safe planner/alarm defaults are applied without fake Sehri/Iftar data.',
                        style: AppTypography.bodySecondary,
                      ),
                    ),
                  ],
                ),
              ),

            // Mode Editor Card
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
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
                      Icon(resolveModeIcon(mode.iconKey), color: AppColors.accentLime),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(mode.label(isBangla: isBn), style: AppTypography.screenTitle),
                      ),
                      Text(
                        mode.homeLayoutPreset.label(isBangla: isBn),
                        style: AppTypography.caption,
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(isBn ? 'প্ল্যানার প্যারামিটার' : 'PLANNER PARAMETERS',
                      style: AppTypography.sectionHeader),
                  const SizedBox(height: 10),
                  _kvRow(
                    isBn ? 'সর্বোচ্চ দৈনিক লোড' : 'Max daily load',
                    '${mode.plannerParams.maxDailyLoadMinutes} min',
                  ),
                  Slider(
                    value: mode.plannerParams.maxDailyLoadMinutes.toDouble(),
                    min: 60,
                    max: 600,
                    divisions: 18,
                    activeColor: AppColors.accentLime,
                    inactiveColor: AppColors.surface2,
                    onChanged: (v) {
                      widget.modeService.saveMode(
                        mode.copyWith(
                          plannerParams:
                              mode.plannerParams.copyWith(maxDailyLoadMinutes: v.round()),
                        ),
                      );
                    },
                  ),
                  _kvRow(
                    isBn ? 'ব্লকের মাঝের বিরতি' : 'Buffer between blocks',
                    '${mode.plannerParams.bufferMinutes} min',
                  ),
                  _kvRow(
                    isBn ? 'ঘুম থেকে ওঠার লক্ষ্য' : 'Wake target',
                    mode.plannerParams.wakeTargetHhmm,
                  ),
                  Material(
                    type: MaterialType.transparency,
                    child: Column(
                      children: [
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          activeThumbColor: AppColors.textOnLime,
                          activeTrackColor: AppColors.accentLime,
                          title: Text(
                            isBn ? 'স্বয়ংক্রিয় স্ট্রিক ফ্রিজ' : 'Auto-apply streak freeze',
                            style: AppTypography.body,
                          ),
                          value: mode.plannerParams.autoApplyStreakFreeze,
                          onChanged: (v) => widget.modeService.saveMode(
                            mode.copyWith(
                              plannerParams:
                                  mode.plannerParams.copyWith(autoApplyStreakFreeze: v),
                            ),
                          ),
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          activeThumbColor: AppColors.textOnLime,
                          activeTrackColor: AppColors.accentLime,
                          title: Text(
                            isBn ? 'বিলম্বিত কাজের চাপ লুকান' : 'Hide overdue shaming',
                            style: AppTypography.body,
                          ),
                          value: mode.plannerParams.hideOverdueShaming,
                          onChanged: (v) => widget.modeService.saveMode(
                            mode.copyWith(
                              plannerParams:
                                  mode.plannerParams.copyWith(hideOverdueShaming: v),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Divider(color: AppColors.border, height: 24),
                  Text(isBn ? 'অ্যালার্ম প্রোফাইল' : 'ALARM PROFILE',
                      style: AppTypography.sectionHeader),
                  const SizedBox(height: 8),
                  _kvRow(
                    isBn ? 'টাইমজোন-সেফ (ভ্রমণ)' : 'Timezone-safe',
                    mode.alarmProfile.timezoneSafe
                        ? '${mode.alarmProfile.ianaTimezone} (ON)'
                        : 'Local',
                  ),
                  _kvRow(
                    isBn ? 'সক্রিয় রুটিন' : 'Active routines',
                    isBn ? 'পার্ট ১৮-এ আসছে' : 'Unavailable until Part 18',
                  ),
                  const Divider(color: AppColors.border, height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(isBn ? 'অটো-সুইচ ট্রিগার' : 'AUTO-SWITCH TRIGGERS',
                          style: AppTypography.sectionHeader),
                      IconButton(
                        icon: const Icon(Icons.add_circle_outline, color: AppColors.accentLime),
                        onPressed: () => _addScheduleDialog(mode),
                      ),
                    ],
                  ),
                  if (modeSchedules.isEmpty)
                    Text(
                      isBn ? 'কোনো অটো-সুইচ সেট করা নেই।' : 'No auto-switch triggers configured.',
                      style: AppTypography.caption,
                    )
                  else
                    ...modeSchedules.map(
                      (s) => Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppColors.surface2,
                          borderRadius: BorderRadius.circular(AppRadius.chip),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    s.sourceType == ModeSwitchSourceType.schedule
                                        ? '${((s.startMinute ?? 0) ~/ 60).toString().padLeft(2, '0')}:00 – ${((s.endMinute ?? 0) ~/ 60).toString().padLeft(2, '0')}:00'
                                        : s.sourceType.statusLabel(isBangla: isBn),
                                    style: AppTypography.body,
                                  ),
                                  Text(
                                    s.autoSwitchPolicy == AutoSwitchPolicy.ask
                                        ? (isBn
                                            ? 'অনুমতি বাকি: ${s.remainingConfirmPrompts}/৩'
                                            : 'Ask: ${s.remainingConfirmPrompts}/3 left')
                                        : 'Policy: ${s.autoSwitchPolicy.value}',
                                    style: AppTypography.caption,
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.close, color: AppColors.textSecondary, size: 18),
                              onPressed: () => widget.modeService.deleteSchedule(s.id),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.accentLime,
                  foregroundColor: AppColors.textOnLime,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.button),
                  ),
                ),
                onPressed: () {
                  widget.modeService.switchMode(mode.id, source: 'manual');
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      backgroundColor: AppColors.accentLime,
                      content: Text(
                        isBn
                            ? '${mode.label(isBangla: true)} মোড চালু হয়েছে।'
                            : '${mode.label()} mode activated.',
                        style: const TextStyle(
                            color: AppColors.textOnLime, fontWeight: FontWeight.bold),
                      ),
                    ),
                  );
                },
                child: Text(
                  isBn ? 'মোড সংরক্ষণ ও চালু করুন' : 'SAVE & ACTIVATE MODE',
                  style: AppTypography.buttonText,
                ),
              ),
            ),
          ],
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _kvRow(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: AppTypography.bodySecondary),
            Text(value, style: AppTypography.tabularNumber.copyWith(fontSize: 13)),
          ],
        ),
      );
}
