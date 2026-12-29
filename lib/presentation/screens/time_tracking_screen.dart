import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/design/app_tokens.dart';
import '../../domain/models/daily_plan_block.dart';
import '../../domain/models/life_area.dart';
import '../../domain/models/time_entry.dart';
import '../../domain/services/time_tracking_service.dart';

/// Part 17 UI:
/// - Tab 1: "Where did my time go" (Day/Week overlay of planned vs actual by area + budgets)
/// - Tab 2: Estimate Calibration (toggle, MAPE before/after, suggestions with Undo)
/// - Tab 3: Weekly Time Audit report
///
/// Strict design tokens: #000000 bg, #0A0A0A/#141414 surfaces, #262626 border,
/// #FFFFFF primary text, #A3A3A3 secondary, #B6FF00 lime accents, #FF4D4D error only.
class TimeTrackingScreen extends StatefulWidget {
  final TimeTrackingService service;
  final List<DailyPlanBlock> planBlocks;
  final bool isBangla;

  const TimeTrackingScreen({
    super.key,
    required this.service,
    this.planBlocks = const [],
    this.isBangla = false,
  });

  @override
  State<TimeTrackingScreen> createState() => _TimeTrackingScreenState();
}

class _TimeTrackingScreenState extends State<TimeTrackingScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  Timer? _tickTimer;
  bool _isWeekly = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    widget.service.refreshCalibration(isBangla: widget.isBangla);
    _tickTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!mounted) return;
      widget.service.checkIdle();
      setState(() {});
    });
  }

  @override
  void dispose() {
    _tickTimer?.cancel();
    _tabController.dispose();
    super.dispose();
  }

  String _fmtMinutes(int mins) {
    final h = mins ~/ 60;
    final m = mins % 60;
    if (h == 0) return widget.isBangla ? '$mমি' : '${m}m';
    if (m == 0) return widget.isBangla ? '$hঘ' : '${h}h';
    return widget.isBangla ? '$hঘ $mমি' : '${h}h ${m}m';
  }

  void _showManualEntrySheet() {
    final titleController = TextEditingController();
    final minsController = TextEditingController(text: '30');
    final areas = widget.service.areaRepository.getAreas();
    String? selectedAreaId;
    String category = 'Work';

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTokens.surface1,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppTokens.radiusSheet)),
        side: BorderSide(color: AppTokens.border),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 20,
            bottom: MediaQuery.of(context).viewInsets.bottom + 20,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.isBangla ? 'ম্যানুয়াল সময় যোগ করুন' : 'ADD MANUAL TIME',
                  style: const TextStyle(
                    color: AppTokens.accentLime,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: titleController,
                  style: const TextStyle(color: AppTokens.textPrimary),
                  decoration: InputDecoration(
                    labelText: widget.isBangla ? 'বিবরণ' : 'What did you work on?',
                    labelStyle: const TextStyle(color: AppTokens.textSecondary),
                    filled: true,
                    fillColor: AppTokens.surface2,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: AppTokens.border),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: minsController,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(color: AppTokens.textPrimary),
                  decoration: InputDecoration(
                    labelText: widget.isBangla ? 'মিনিট' : 'Duration (minutes)',
                    labelStyle: const TextStyle(color: AppTokens.textSecondary),
                    filled: true,
                    fillColor: AppTokens.surface2,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: AppTokens.border),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String?>(
                  initialValue: selectedAreaId,
                  dropdownColor: AppTokens.surface2,
                  style: const TextStyle(color: AppTokens.textPrimary),
                  decoration: InputDecoration(
                    labelText: widget.isBangla ? 'জীবনের ক্ষেত্র' : 'Life Area',
                    labelStyle: const TextStyle(color: AppTokens.textSecondary),
                    filled: true,
                    fillColor: AppTokens.surface2,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: AppTokens.border),
                    ),
                  ),
                  items: [
                    DropdownMenuItem<String?>(
                      value: null,
                      child: Text(widget.isBangla ? 'অনির্ধারিত' : 'Unassigned'),
                    ),
                    ...areas.map(
                      (LifeArea a) => DropdownMenuItem<String?>(
                        value: a.id,
                        child: Text(widget.isBangla ? a.nameBn : a.nameEn),
                      ),
                    ),
                  ],
                  onChanged: (v) => setModalState(() => selectedAreaId = v),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTokens.accentLime,
                      foregroundColor: AppTokens.textOnLime,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    onPressed: () {
                      final title = titleController.text.trim();
                      final mins = int.tryParse(minsController.text.trim()) ?? 0;
                      if (title.isEmpty || mins <= 0) return;
                      final end = DateTime.now();
                      final start = end.subtract(Duration(minutes: mins));
                      widget.service.addManualEntry(
                        title: title,
                        areaId: selectedAreaId,
                        category: category,
                        startAt: start,
                        endAt: end,
                      );
                      Navigator.of(ctx).pop();
                      setState(() {});
                    },
                    child: Text(
                      widget.isBangla ? 'সংরক্ষণ করুন' : 'SAVE TIME ENTRY',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _editAreaBudgetDialog(AreaTimeAuditRow row) {
    if (row.areaId == null) return;
    final ctrl = TextEditingController(
      text: row.weeklyBudgetMinutes != null ? '${row.weeklyBudgetMinutes}' : '',
    );
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTokens.surface1,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusCard),
          side: const BorderSide(color: AppTokens.border),
        ),
        title: Text(
          widget.isBangla
              ? '${row.labelBn} — সাপ্তাহিক সময় বাজেট'
              : '${row.labelEn} — Weekly Time Budget',
          style: const TextStyle(color: AppTokens.accentLime, fontSize: 16, fontWeight: FontWeight.bold),
        ),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          style: const TextStyle(color: AppTokens.textPrimary),
          decoration: InputDecoration(
            labelText: widget.isBangla ? 'মিনিট / সপ্তাহ (খালি = মুছে ফেলুন)' : 'Minutes / week (blank to clear)',
            labelStyle: const TextStyle(color: AppTokens.textSecondary),
            filled: true,
            fillColor: AppTokens.surface2,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(
              widget.isBangla ? 'বাতিল' : 'Cancel',
              style: const TextStyle(color: AppTokens.textSecondary),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTokens.accentLime,
              foregroundColor: AppTokens.textOnLime,
            ),
            onPressed: () {
              final raw = ctrl.text.trim();
              final val = raw.isEmpty ? null : int.tryParse(raw);
              widget.service.setAreaWeeklyBudget(row.areaId!, val);
              Navigator.of(ctx).pop();
              setState(() {});
            },
            child: Text(
              widget.isBangla ? 'সংরক্ষণ' : 'Save',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bn = widget.isBangla;
    return Scaffold(
      backgroundColor: AppTokens.bg,
      appBar: AppBar(
        backgroundColor: AppTokens.bg,
        title: Text(
          bn ? 'সময় ট্র্যাকিং ও ক্যালিব্রেশন' : 'TIME & CALIBRATION',
          style: const TextStyle(
            color: AppTokens.accentLime,
            fontWeight: FontWeight.bold,
            fontSize: 17,
          ),
        ),
        actions: [
          IconButton(
            tooltip: bn ? 'ম্যানুয়াল সময় যোগ করুন' : 'Add manual time',
            icon: const Icon(Icons.add_circle_outline, color: AppTokens.accentLime),
            onPressed: _showManualEntrySheet,
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: AppTokens.accentLime,
          labelColor: AppTokens.accentLime,
          unselectedLabelColor: AppTokens.textSecondary,
          tabs: [
            Tab(text: bn ? 'টাইমলাইন' : 'Timeline'),
            Tab(text: bn ? 'ক্যালিব্রেশন' : 'Calibration'),
            Tab(text: bn ? 'অডিট' : 'Audit'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildTimelineTab(),
          _buildCalibrationTab(),
          _buildAuditTab(),
        ],
      ),
    );
  }

  Widget _buildActiveTimerCard() {
    final timer = widget.service.activeTimer;
    if (timer == null) return const SizedBox.shrink();
    final bn = widget.isBangla;
    final now = DateTime.now();
    final elapsed = timer.elapsedMinutesAt(now);
    final isIdle = widget.service.checkIdle(now: now);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTokens.surface1,
        borderRadius: BorderRadius.circular(AppTokens.radiusCard),
        border: Border.all(color: isIdle ? AppTokens.errorRed : AppTokens.accentLime),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isIdle ? Icons.hourglass_bottom : Icons.timer_outlined,
                color: isIdle ? AppTokens.errorRed : AppTokens.accentLime,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${timer.title} • ${_fmtMinutes(elapsed)}',
                  style: const TextStyle(
                    color: AppTokens.textPrimary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              TextButton(
                onPressed: () {
                  widget.service.stopTimer();
                  setState(() {});
                },
                child: Text(
                  bn ? 'থামান' : 'STOP',
                  style: const TextStyle(
                    color: AppTokens.accentLime,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          if (isIdle) ...[
            const SizedBox(height: 8),
            Text(
              bn
                  ? 'এখনো কাজ করছেন? (${widget.service.idleThresholdMinutes} মিনিট নিষ্ক্রিয়)'
                  : 'Still working? (${widget.service.idleThresholdMinutes}m idle)',
              style: const TextStyle(color: AppTokens.errorRed, fontSize: 12.5),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTokens.accentLime,
                    side: const BorderSide(color: AppTokens.accentLime),
                  ),
                  onPressed: () {
                    widget.service.confirmStillWorking();
                    setState(() {});
                  },
                  child: Text(bn ? 'হ্যাঁ, চালু রাখুন' : 'Keep going'),
                ),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTokens.textPrimary,
                    side: const BorderSide(color: AppTokens.border),
                  ),
                  onPressed: () {
                    widget.service.stopTimerAtIdleCutoff();
                    setState(() {});
                  },
                  child: Text(bn ? 'নিষ্ক্রিয় সীমায় থামান' : 'Stop at idle cutoff'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTimelineTab() {
    final bn = widget.isBangla;
    final report = widget.service.buildTimeAuditReport(
      referenceDate: DateTime.now(),
      isWeekly: _isWeekly,
      planBlocks: widget.planBlocks,
    );

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _buildActiveTimerCard(),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                bn ? 'আমার সময় কোথায় গেল?' : 'Where did my time go?',
                style: const TextStyle(
                  color: AppTokens.textPrimary,
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                ),
              ),
            ),
            SegmentedButton<bool>(
              segments: [
                ButtonSegment(value: false, label: Text(bn ? 'দিন' : 'Day')),
                ButtonSegment(value: true, label: Text(bn ? 'সপ্তাহ' : 'Week')),
              ],
              selected: {_isWeekly},
              onSelectionChanged: (s) => setState(() => _isWeekly = s.first),
              style: ButtonStyle(
                foregroundColor: WidgetStateProperty.resolveWith((states) =>
                    states.contains(WidgetState.selected)
                        ? AppTokens.textOnLime
                        : AppTokens.textSecondary),
                backgroundColor: WidgetStateProperty.resolveWith((states) =>
                    states.contains(WidgetState.selected)
                        ? AppTokens.accentLime
                        : AppTokens.surface1),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            const Icon(Icons.horizontal_rule, color: AppTokens.accentLime, size: 18),
            Text(
              bn ? ' প্রকৃত সময়' : ' Actual',
              style: const TextStyle(color: AppTokens.textSecondary, fontSize: 11),
            ),
            const SizedBox(width: 14),
            const Icon(Icons.more_horiz, color: AppTokens.textSecondary, size: 18),
            Text(
              bn ? ' পরিকল্পিত ব্লক' : ' Planned',
              style: const TextStyle(color: AppTokens.textSecondary, fontSize: 11),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (report.areaRows.isEmpty)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppTokens.surface1,
              borderRadius: BorderRadius.circular(AppTokens.radiusCard),
              border: Border.all(color: AppTokens.border),
            ),
            child: Text(
              bn
                  ? 'এখনো কোনো সময় রেকর্ড করা হয়নি। কোনো টাস্ক থেকে টাইমার শুরু করুন বা + বাটন দিয়ে যোগ করুন।'
                  : 'No time logged in this window yet. Start a timer on any task or tap + to add manually.',
              style: const TextStyle(color: AppTokens.textSecondary),
            ),
          )
        else
          ...report.areaRows.map(_buildAreaOverlayCard),
        const SizedBox(height: 16),
        Text(
          bn ? 'সাম্প্রতিক এন্ট্রি' : 'RECENT TIME ENTRIES',
          style: const TextStyle(
            color: AppTokens.textSecondary,
            fontSize: 11,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 8),
        ...widget.service.entries.take(20).map(
              (entry) => Container(
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: AppTokens.surface1,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTokens.border),
                ),
                child: Material(
                  type: MaterialType.transparency,
                  child: ListTile(
                    dense: true,
                    leading: Icon(
                      entry.source == TimeEntrySource.focus
                          ? Icons.center_focus_strong_outlined
                          : entry.source == TimeEntrySource.timer
                              ? Icons.timer_outlined
                              : Icons.edit_note,
                      color: AppTokens.accentLime,
                      size: 18,
                    ),
                    title: Text(
                      entry.title,
                      style: const TextStyle(color: AppTokens.textPrimary, fontSize: 13),
                    ),
                    subtitle: Text(
                      '${entry.source.label(isBangla: bn)} • ${_fmtMinutes(entry.durationMinutes)}'
                      '${entry.idleFlagged ? (bn ? " • নিষ্ক্রিয় সীমা" : " • idle cutoff") : ""}',
                      style: const TextStyle(color: AppTokens.textSecondary, fontSize: 11),
                    ),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline, color: AppTokens.textSecondary, size: 18),
                      onPressed: () {
                        widget.service.deleteEntry(entry.id);
                        setState(() {});
                      },
                    ),
                  ),
                ),
              ),
            ),
      ],
    );
  }

  Widget _buildAreaOverlayCard(AreaTimeAuditRow row) {
    final bn = widget.isBangla;
    final maxVal = [
      row.actualMinutes,
      row.plannedMinutes,
      row.weeklyBudgetMinutes ?? 0,
      60,
    ].reduce((a, b) => a > b ? a : b);

    final actualFrac = (row.actualMinutes / maxVal).clamp(0.0, 1.0);
    final plannedFrac = (row.plannedMinutes / maxVal).clamp(0.0, 1.0);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTokens.surface1,
        borderRadius: BorderRadius.circular(AppTokens.radiusCard),
        border: Border.all(
          color: row.isOverBudget ? AppTokens.errorRed : AppTokens.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  bn ? row.labelBn : row.labelEn,
                  style: const TextStyle(
                    color: AppTokens.textPrimary,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
              ),
              Text(
                '${_fmtMinutes(row.actualMinutes)} / ${_fmtMinutes(row.plannedMinutes)}',
                style: const TextStyle(color: AppTokens.accentLime, fontSize: 12, fontWeight: FontWeight.bold),
              ),
              if (_isWeekly && row.areaId != null)
                IconButton(
                  tooltip: bn ? 'বাজেট সেট করুন' : 'Set weekly budget',
                  icon: const Icon(Icons.flag_outlined, color: AppTokens.textSecondary, size: 18),
                  onPressed: () => _editAreaBudgetDialog(row),
                ),
            ],
          ),
          const SizedBox(height: 8),
          // Overlay: Planned (dashed border track) + Actual (solid lime bar)
          LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              return Stack(
                children: [
                  Container(
                    height: 14,
                    width: width,
                    decoration: BoxDecoration(
                      color: AppTokens.surface2,
                      borderRadius: BorderRadius.circular(7),
                      border: Border.all(color: AppTokens.border),
                    ),
                  ),
                  if (plannedFrac > 0)
                    Container(
                      height: 14,
                      width: width * plannedFrac,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(7),
                        border: Border.all(color: AppTokens.textSecondary, width: 1.5),
                      ),
                    ),
                  if (actualFrac > 0)
                    Container(
                      height: 10,
                      margin: const EdgeInsets.only(top: 2, left: 2),
                      width: (width * actualFrac - 4).clamp(4.0, width),
                      decoration: BoxDecoration(
                        color: row.isOverBudget ? AppTokens.errorRed : AppTokens.accentLime,
                        borderRadius: BorderRadius.circular(5),
                      ),
                    ),
                ],
              );
            },
          ),
          if (row.weeklyBudgetMinutes != null) ...[
            const SizedBox(height: 6),
            Text(
              bn
                  ? 'সাপ্তাহিক বাজেট: ${_fmtMinutes(row.actualMinutes)} / ${_fmtMinutes(row.weeklyBudgetMinutes!)}'
                  : 'Weekly budget: ${_fmtMinutes(row.actualMinutes)} / ${_fmtMinutes(row.weeklyBudgetMinutes!)}'
                      '${row.isOverBudget ? (bn ? " (সীমা অতিক্রান্ত)" : " (over budget)") : ""}',
              style: TextStyle(
                color: row.isOverBudget ? AppTokens.errorRed : AppTokens.textSecondary,
                fontSize: 11,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCalibrationTab() {
    final bn = widget.isBangla;
    final stats = widget.service.calibrationStats;
    final mape = widget.service.evaluateMape();
    final suggestions = widget.service.taskService.tasks
        .where((t) => !t.isCompleted)
        .map((t) => widget.service.suggestionForTask(t, isBangla: bn))
        .whereType<CalibrationSuggestion>()
        .toList();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          decoration: BoxDecoration(
            color: AppTokens.surface1,
            borderRadius: BorderRadius.circular(AppTokens.radiusCard),
            border: Border.all(color: AppTokens.border),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: SwitchListTile(
              title: Text(
                bn ? 'প্ল্যানারে ক্যালিব্রেটেড সময় ব্যবহার করুন' : 'Use calibrated durations in Planner',
                style: const TextStyle(color: AppTokens.textPrimary, fontWeight: FontWeight.bold, fontSize: 14),
              ),
              subtitle: Text(
                bn
                    ? 'টাস্কের মূল অনুমান কখনো নীরবে বদলায় না।'
                    : 'Never modifies task estimates silently. Applies only inside auto-planner when ON.',
                style: const TextStyle(color: AppTokens.textSecondary, fontSize: 11.5),
              ),
              activeThumbColor: AppTokens.accentLime,
              value: widget.service.useCalibratedDurationsInPlanner,
              onChanged: (val) {
                widget.service.setUseCalibratedDurationsInPlanner(val);
                setState(() {});
              },
            ),
          ),
        ),
        const SizedBox(height: 12),
        // Idle threshold selector
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: AppTokens.surface1,
            borderRadius: BorderRadius.circular(AppTokens.radiusCard),
            border: Border.all(color: AppTokens.border),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                bn ? '"এখনো কাজ করছেন?" সীমা' : '"Still working?" idle prompt',
                style: const TextStyle(color: AppTokens.textPrimary, fontSize: 13),
              ),
              DropdownButton<int>(
                value: widget.service.idleThresholdMinutes,
                dropdownColor: AppTokens.surface2,
                underline: const SizedBox(),
                style: const TextStyle(color: AppTokens.accentLime, fontWeight: FontWeight.bold),
                items: const [15, 30, 45, 60, 90, 120]
                    .map((m) => DropdownMenuItem(value: m, child: Text('${m}m')))
                    .toList(),
                onChanged: (v) {
                  if (v != null) {
                    widget.service.setIdleThresholdMinutes(v);
                    setState(() {});
                  }
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        // Out-of-sample MAPE evaluation card
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppTokens.surface1,
            borderRadius: BorderRadius.circular(AppTokens.radiusCard),
            border: Border.all(color: AppTokens.accentLime.withValues(alpha: 0.5)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                bn ? 'অনুমানের নির্ভুলতা (MAPE মূল্যায়ন)' : 'ESTIMATE ERROR (MAPE EVALUATION)',
                style: const TextStyle(
                  color: AppTokens.accentLime,
                  fontWeight: FontWeight.bold,
                  fontSize: 11.5,
                  letterSpacing: 0.6,
                ),
              ),
              const SizedBox(height: 6),
              if (!mape.isMeasured)
                Text(
                  bn
                      ? 'পরিমাপ করা হয়নি (কমপক্ষে ৮টি ট্র্যাক করা সম্পন্ন কাজের পর out-of-sample ত্রুটি হিসাব হবে)'
                      : 'Not measured (needs ≥8 completed tracked tasks in a group before out-of-sample evaluation)',
                  style: const TextStyle(color: AppTokens.textSecondary, fontSize: 12.5),
                )
              else
                Text(
                  bn
                      ? 'আগে: ${mape.mapeBeforePercent!.toStringAsFixed(1)}% • পরে: ${mape.mapeAfterPercent!.toStringAsFixed(1)}% (নমুনা: ${mape.sampleSize})'
                      : 'Before: ${mape.mapeBeforePercent!.toStringAsFixed(1)}%  •  After: ${mape.mapeAfterPercent!.toStringAsFixed(1)}%  (n = ${mape.sampleSize})',
                  style: const TextStyle(
                    color: AppTokens.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
            ],
          ),
        ),
        if (suggestions.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(
            bn ? 'প্রস্তাবিত অনুমান' : 'SUGGESTED ADJUSTMENTS',
            style: const TextStyle(color: AppTokens.textSecondary, fontSize: 11, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          ...suggestions.map(
            (s) => Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTokens.surface1,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTokens.border),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      s.formatMessage(isBangla: bn),
                      style: const TextStyle(color: AppTokens.textPrimary, fontSize: 12.5),
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      final prev = s.originalMinutes;
                      widget.service.applySuggestion(s);
                      setState(() {});
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          backgroundColor: AppTokens.surface2,
                          content: Text(
                            bn
                                ? 'অনুমান ${s.suggestedMinutes} মিনিটে আপডেট হয়েছে।'
                                : 'Updated estimate to ${s.suggestedMinutes} min.',
                            style: const TextStyle(color: AppTokens.accentLime),
                          ),
                          action: SnackBarAction(
                            label: bn ? 'পূর্বাবস্থায়' : 'UNDO',
                            textColor: AppTokens.accentLime,
                            onPressed: () {
                              final idx = widget.service.taskService.tasks
                                  .indexWhere((t) => t.id == s.taskId);
                              if (idx >= 0) {
                                final t = widget.service.taskService.tasks[idx];
                                widget.service.taskService.updateTask(
                                  t.copyWith(estimatedMinutes: prev),
                                );
                                widget.service.onChanged?.call();
                                if (mounted) setState(() {});
                              }
                            },
                          ),
                        ),
                      );
                    },
                    child: Text(
                      bn ? 'প্রয়োগ করুন' : 'APPLY',
                      style: const TextStyle(color: AppTokens.accentLime, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 16),
        Text(
          bn ? 'ক্যালিব্রেশন গ্রুপ (সর্বনিম্ন n = 8, shrinkage w = n / (n + 5))' : 'CALIBRATION BUCKETS (min n = 8, shrinkage w = n / (n + 5))',
          style: const TextStyle(color: AppTokens.textSecondary, fontSize: 11, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        if (stats.isEmpty)
          Text(
            bn
                ? 'এখনো কোনো সম্পন্ন ট্র্যাক করা কাজ নেই।'
                : 'No completed tracked tasks yet.',
            style: const TextStyle(color: AppTokens.textSecondary, fontSize: 12.5),
          )
        else
          ...stats.map(
            (st) => Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTokens.surface1,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTokens.border),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${st.groupLabel} • ${st.sizeBucket.label(isBangla: bn)}',
                          style: const TextStyle(color: AppTokens.textPrimary, fontWeight: FontWeight.bold, fontSize: 13),
                        ),
                        Text(
                          'n = ${st.sampleCount} • median = ${st.medianRatio.toStringAsFixed(2)}x • w = ${st.shrinkageWeight.toStringAsFixed(2)}',
                          style: const TextStyle(color: AppTokens.textSecondary, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    st.meetsMinimumSamples
                        ? '${st.shrunkFactor.toStringAsFixed(2)}x'
                        : '${st.sampleCount}/8',
                    style: TextStyle(
                      color: st.meetsMinimumSamples
                          ? AppTokens.accentLime
                          : AppTokens.textSecondary,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildAuditTab() {
    final bn = widget.isBangla;
    final report = widget.service.buildTimeAuditReport(
      referenceDate: DateTime.now(),
      isWeekly: true,
      planBlocks: widget.planBlocks,
    );

    Widget statTile(String label, String value, {bool alert = false}) => Expanded(
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppTokens.surface1,
              borderRadius: BorderRadius.circular(AppTokens.radiusCard),
              border: Border.all(color: alert ? AppTokens.errorRed : AppTokens.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(color: AppTokens.textSecondary, fontSize: 11),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: TextStyle(
                    color: alert ? AppTokens.errorRed : AppTokens.accentLime,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        );

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          bn ? 'সাপ্তাহিক সময় অডিট' : 'WEEKLY TIME AUDIT',
          style: const TextStyle(
            color: AppTokens.accentLime,
            fontSize: 15,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            statTile(bn ? 'মোট ট্র্যাকড' : 'Total Tracked', _fmtMinutes(report.totalActualMinutes)),
            const SizedBox(width: 8),
            statTile(bn ? 'পরিকল্পিত' : 'Planned', _fmtMinutes(report.totalPlannedMinutes)),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            statTile(
              bn ? 'পার্থক্য' : 'Variance',
              '${report.varianceMinutes >= 0 ? "+" : ""}${_fmtMinutes(report.varianceMinutes.abs())}',
              alert: report.varianceMinutes > 120,
            ),
            const SizedBox(width: 8),
            statTile(bn ? 'অনির্ধারিত সময়' : 'Untagged Time', _fmtMinutes(report.untaggedActualMinutes)),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppTokens.surface1,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppTokens.border),
          ),
          child: Text(
            bn
                ? 'শুধু অনুমানে সম্পন্ন কাজ (কোনো টাইম এন্ট্রি ছাড়া): ${report.tasksCompletedWithEstimateOnly}'
                : 'Completed tasks with estimate only (no time_entries): ${report.tasksCompletedWithEstimateOnly}',
            style: const TextStyle(color: AppTokens.textSecondary, fontSize: 12.5),
          ),
        ),
        const SizedBox(height: 14),
        ...report.areaRows.map(_buildAreaOverlayCard),
      ],
    );
  }
}
