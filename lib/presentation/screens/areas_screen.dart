import 'package:flutter/material.dart';

import '../../core/design/app_tokens.dart';
import '../../core/design/app_typography.dart';
import '../../domain/models/life_area.dart';
import '../../domain/services/area_service.dart';
import '../../domain/services/balance_calculator.dart';
import '../../domain/services/week_calendar.dart';
import '../widgets/area_backfill_sheet.dart';
import '../widgets/balance_wheel.dart';

class AreasScreen extends StatefulWidget {
  final AreaService areaService;
  final bool isBangla;
  final DateTime? referenceDate;

  const AreasScreen({
    super.key,
    required this.areaService,
    this.isBangla = false,
    this.referenceDate,
  });

  @override
  State<AreasScreen> createState() => _AreasScreenState();
}

class _AreasScreenState extends State<AreasScreen> {
  bool _showListMode = false;
  String? _selectedAreaId;

  DateTime get _refDate => widget.referenceDate ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    widget.areaService.addListener(_onChanged);
  }

  @override
  void dispose() {
    widget.areaService.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  void _showFormulaSheet(AreaBalanceReport report) {
    final isBn = widget.isBangla;
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface1,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.sheet)),
        side: BorderSide(color: AppColors.border),
      ),
      builder: (ctx) => SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              isBn ? 'ব্যালেন্স ইনডেক্স সূত্র' : 'Balance Index Formula',
              style: AppTypography.sectionHeader,
            ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.surface2,
                borderRadius: BorderRadius.circular(AppRadius.card),
                border: Border.all(color: AppColors.border),
              ),
              child: Text(
                isBn
                    ? 'scoreᵢ = min(actualᵢ / targetᵢ, 1.0)\n'
                        'mean = Σscoreᵢ / k  (শুধু লক্ষ্যযুক্ত ক্ষেত্র)\n'
                        'penalty = λ × (mean − min(score))\n'
                        'BalanceIndex = clamp(mean − penalty, 0, 1)\n'
                        'λ = ${BalanceCalculator.defaultLambda}'
                    : 'scoreᵢ = min(actualᵢ / targetᵢ, 1.0)\n'
                        'mean = Σscoreᵢ / k  (targeted areas only)\n'
                        'penalty = λ × (mean − min(score))\n'
                        'BalanceIndex = clamp(mean − penalty, 0, 1)\n'
                        'λ = ${BalanceCalculator.defaultLambda}',
                style: const TextStyle(
                  color: AppColors.accentLime,
                  fontFamily: 'monospace',
                  fontSize: 12.5,
                  height: 1.6,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              isBn
                  ? '• লক্ষ্যহীন ক্ষেত্র ও অনির্ধারিত আইটেম হিসাবের বাইরে থাকে।\n'
                      '• কোনো ফোকাস সেশন ছাড়া সম্পন্ন কাজের সময় "≈ আনুমানিক" হিসেবে দেখানো হয়।\n'
                      '• প্রতিটি ত্রৈমাসিক স্ন্যাপশটে λ সংরক্ষিত থাকে, তাই ভবিষ্যতের পরিবর্তন ইতিহাস বদলায় না।'
                  : '• Untargeted areas and unassigned items are excluded.\n'
                      '• Completed tasks without a linked focus session are labeled "≈ estimated".\n'
                      '• Each quarterly snapshot stores λ permanently so future changes never rewrite history.',
              style: AppTypography.bodySecondary.copyWith(height: 1.5),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  void _showSpokeDetailSheet(AreaSpokeMetric spoke) {
    final isBn = widget.isBangla;
    setState(() => _selectedAreaId = spoke.area.id);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface1,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.sheet)),
        side: BorderSide(color: AppColors.border),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.62,
        maxChildSize: 0.9,
        builder: (_, scrollController) => Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: ListView(
            controller: scrollController,
            children: [
              Row(
                children: [
                  Icon(resolveAreaIcon(spoke.area.iconKey), color: AppColors.accentLime),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      spoke.area.label(isBangla: isBn),
                      style: AppTypography.screenTitle,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.edit_outlined, color: AppColors.textPrimary),
                    tooltip: isBn ? 'ক্ষেত্র সম্পাদনা' : 'Edit area',
                    onPressed: () {
                      Navigator.pop(ctx);
                      _showAreaEditorDialog(existing: spoke.area, currentTarget: spoke.target);
                    },
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete_outline, color: AppColors.errorRed),
                    tooltip: isBn ? 'ক্ষেত্র মুছুন' : 'Delete area',
                    onPressed: () {
                      Navigator.pop(ctx);
                      widget.areaService.deleteArea(spoke.area.id);
                    },
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                spoke.hasTarget
                    ? '${spoke.formattedActual(isBangla: isBn)} / ${spoke.target!.targetValue.toStringAsFixed(spoke.target!.targetValue == spoke.target!.targetValue.roundToDouble() ? 0 : 1)} ${spoke.target!.targetType.unitLabel(isBangla: isBn)} (${((spoke.score ?? 0) * 100).round()}%)'
                    : (isBn ? 'কোনো সাপ্তাহিক লক্ষ্য নির্ধারিত নেই' : 'No weekly target set'),
                style: AppTypography.body,
              ),
              if (spoke.daysSinceLastEntry != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    isBn
                        ? 'শেষ এন্ট্রি: ${spoke.daysSinceLastEntry} দিন আগে'
                        : 'Last entry: ${spoke.daysSinceLastEntry} days ago',
                    style: AppTypography.caption,
                  ),
                ),
              const SizedBox(height: 16),
              Text(
                isBn ? 'এই সপ্তাহে যা যোগ হয়েছে' : 'WHAT FILLED THIS SPOKE',
                style: AppTypography.sectionHeader,
              ),
              const SizedBox(height: 10),
              if (spoke.contributors.isEmpty)
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: AppColors.surface2,
                    borderRadius: BorderRadius.circular(AppRadius.card),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Text(
                    isBn ? 'এই সপ্তাহে কোনো এন্ট্রি নেই।' : 'No entries recorded this week.',
                    style: AppTypography.bodySecondary,
                    textAlign: TextAlign.center,
                  ),
                )
              else
                ...spoke.contributors.map(
                  (c) => Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.surface2,
                      borderRadius: BorderRadius.circular(AppRadius.card),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(c.title, style: AppTypography.body),
                              Text(
                                c.entityType.toUpperCase(),
                                style: AppTypography.caption,
                              ),
                            ],
                          ),
                        ),
                        if (c.minutes != null)
                          Text(
                            c.isEstimated
                                ? '${c.minutes}m ${isBn ? "≈ আনুমানিক" : "≈ estimated"}'
                                : '${c.minutes}m',
                            style: const TextStyle(
                              color: AppColors.accentLime,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _showAreaEditorDialog({LifeArea? existing, AreaTarget? currentTarget}) {
    final isBn = widget.isBangla;
    final enCtrl = TextEditingController(text: existing?.nameEn ?? '');
    final bnCtrl = TextEditingController(text: existing?.nameBn ?? '');
    final targetCtrl = TextEditingController(
      text: currentTarget != null ? currentTarget.targetValue.toString() : '',
    );
    String iconKey = existing?.iconKey ?? availableAreaIconKeys.first;
    AreaLineStyle lineStyle = existing?.lineStyle ?? AreaLineStyle.solid;
    AreaTargetType targetType = currentTarget?.targetType ?? AreaTargetType.touchesPerWeek;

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
            existing == null
                ? (isBn ? 'নতুন ক্ষেত্র যোগ করুন' : 'Add Life Area')
                : (isBn ? 'ক্ষেত্র সম্পাদনা করুন' : 'Edit Life Area'),
            style: const TextStyle(color: AppColors.accentLime, fontWeight: FontWeight.bold),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: enCtrl,
                  style: const TextStyle(color: AppColors.textPrimary),
                  decoration: InputDecoration(
                    labelText: 'Name (English)',
                    labelStyle: const TextStyle(color: AppColors.textSecondary),
                    filled: true,
                    fillColor: AppColors.surface2,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: bnCtrl,
                  style: const TextStyle(color: AppColors.textPrimary, height: 1.5),
                  decoration: InputDecoration(
                    labelText: 'নাম (বাংলা)',
                    labelStyle: const TextStyle(color: AppColors.textSecondary),
                    filled: true,
                    fillColor: AppColors.surface2,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
                const SizedBox(height: 12),
                Text(isBn ? 'আইকন' : 'Icon', style: AppTypography.caption),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: availableAreaIconKeys.map((k) {
                    final selected = k == iconKey;
                    return InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => setDialogState(() => iconKey = k),
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: selected ? AppColors.accentLime : AppColors.surface2,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: selected ? AppColors.accentLime : AppColors.border,
                          ),
                        ),
                        child: Icon(
                          resolveAreaIcon(k),
                          size: 18,
                          color: selected ? AppColors.textOnLime : AppColors.textPrimary,
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<AreaLineStyle>(
                  initialValue: lineStyle,
                  dropdownColor: AppColors.surface2,
                  style: const TextStyle(color: AppColors.textPrimary),
                  decoration: InputDecoration(
                    labelText: isBn ? 'লাইনের ধরন' : 'Spoke line style',
                    labelStyle: const TextStyle(color: AppColors.textSecondary),
                    filled: true,
                    fillColor: AppColors.surface2,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  items: AreaLineStyle.values
                      .map((s) => DropdownMenuItem(
                            value: s,
                            child: Text(s.label(isBangla: isBn)),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDialogState(() => lineStyle = v);
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<AreaTargetType>(
                  initialValue: targetType,
                  dropdownColor: AppColors.surface2,
                  style: const TextStyle(color: AppColors.textPrimary),
                  decoration: InputDecoration(
                    labelText: isBn ? 'সাপ্তাহিক লক্ষ্যের একক' : 'Weekly target unit',
                    labelStyle: const TextStyle(color: AppColors.textSecondary),
                    filled: true,
                    fillColor: AppColors.surface2,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  items: AreaTargetType.values
                      .map((t) => DropdownMenuItem(
                            value: t,
                            child: Text(t.unitLabel(isBangla: isBn)),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDialogState(() => targetType = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: targetCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  style: const TextStyle(color: AppColors.textPrimary),
                  decoration: InputDecoration(
                    labelText: isBn ? 'সাপ্তাহিক লক্ষ্য (খালি = নেই)' : 'Weekly target (blank = off)',
                    labelStyle: const TextStyle(color: AppColors.textSecondary),
                    filled: true,
                    fillColor: AppColors.surface2,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(
                isBn ? 'বাতিল' : 'Cancel',
                style: const TextStyle(color: AppColors.textSecondary),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.accentLime,
                foregroundColor: AppColors.textOnLime,
              ),
              onPressed: () {
                final en = enCtrl.text.trim();
                if (en.isEmpty) return;
                final LifeArea saved;
                if (existing == null) {
                  saved = widget.areaService.addArea(
                    nameEn: en,
                    nameBn: bnCtrl.text.trim(),
                    iconKey: iconKey,
                    lineStyle: lineStyle,
                  );
                } else {
                  saved = existing.copyWith(
                    nameEn: en,
                    nameBn: bnCtrl.text.trim().isEmpty ? en : bnCtrl.text.trim(),
                    iconKey: iconKey,
                    lineStyle: lineStyle,
                  );
                  widget.areaService.updateArea(saved);
                }
                final rawTarget = double.tryParse(targetCtrl.text.trim());
                if (rawTarget != null && rawTarget > 0) {
                  widget.areaService.setTarget(
                    areaId: saved.id,
                    targetType: targetType,
                    targetValue: rawTarget,
                    referenceDate: _refDate,
                  );
                } else {
                  widget.areaService.clearTarget(saved.id);
                }
                Navigator.pop(ctx);
              },
              child: Text(isBn ? 'সংরক্ষণ' : 'Save', style: AppTypography.buttonText),
            ),
          ],
        ),
      ),
    );
  }

  void _saveSnapshot() {
    final snap = widget.areaService.saveQuarterlySnapshot(
      referenceDate: _refDate,
      isBangla: widget.isBangla,
    );
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppColors.accentLime,
        content: Text(
          widget.isBangla
              ? '${snap.quarterKey} স্ন্যাপশট বইয়ে সংরক্ষিত (${snap.balanceIndexPercent}/১০০)'
              : 'Saved ${snap.quarterKey} snapshot to Book (${snap.balanceIndexPercent}/100)',
          style: const TextStyle(color: AppColors.textOnLime, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isBn = widget.isBangla;
    final report = widget.areaService.computeWeeklyReport(referenceDate: _refDate);
    final quarterKey = WeekCalendar.quarterKeyFor(_refDate);
    final comparison = widget.areaService.compareWithPreviousQuarter(quarterKey);

    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        title: Text(
          isBn ? 'জীবনের ক্ষেত্রসমূহ' : 'LIFE AREAS',
          style: AppTypography.screenTitle,
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.add, color: AppColors.accentLime),
            tooltip: isBn ? 'নতুন ক্ষেত্র' : 'Add area',
            onPressed: () => _showAreaEditorDialog(),
          ),
          IconButton(
            icon: const Icon(Icons.bookmark_add_outlined, color: AppColors.textPrimary),
            tooltip: isBn ? 'ত্রৈমাসিক স্ন্যাপশট' : 'Save quarterly snapshot',
            onPressed: _saveSnapshot,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          // Balance Index & Wheel Card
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
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      isBn ? 'ব্যালেন্স ইনডেক্স' : 'BALANCE INDEX',
                      style: AppTypography.caption,
                    ),
                    TextButton.icon(
                      onPressed: () => _showFormulaSheet(report),
                      icon: const Icon(Icons.help_outline, size: 16, color: AppColors.accentLime),
                      label: Text(
                        isBn ? 'সূত্র' : 'Formula',
                        style: const TextStyle(color: AppColors.accentLime, fontSize: 12),
                      ),
                    ),
                  ],
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      report.balanceIndex == null ? '—' : '${report.balanceIndexPercent}',
                      style: AppTypography.keyMetricLime,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      report.balanceIndex == null ? '' : '/ 100',
                      style: AppTypography.tabularNumber.copyWith(color: AppColors.textSecondary),
                    ),
                    const Spacer(),
                    Text(
                      report.weekKey,
                      style: AppTypography.caption,
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  report.balanceIndex == null
                      ? (isBn
                          ? 'ব্যালেন্স হিসাব করতে অন্তত একটি ক্ষেত্রে লক্ষ্য দিন।'
                          : 'Set at least one area target to calculate Balance Index.')
                      : (isBn
                          ? 'পেনাল্টি: -${(report.penalty * 100).round()} (সর্বনিম্ন: ${report.lowestArea?.nameBn ?? "—"}) • λ=${report.lambdaWeight}'
                          : 'Penalty: -${(report.penalty * 100).round()} (Lowest: ${report.lowestArea?.nameEn ?? "—"}) • λ=${report.lambdaWeight}'),
                  style: AppTypography.caption,
                ),
                const SizedBox(height: 16),
                if (!_showListMode) ...[
                  BalanceWheel(
                    spokes: report.spokes,
                    selectedAreaId: _selectedAreaId,
                    onSpokeTap: _showSpokeDetailSheet,
                    isBangla: isBn,
                  ),
                  const SizedBox(height: 10),
                  AreaStyleLegend(isBangla: isBn),
                ] else
                  _buildAccessibleList(report, isBn),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // View toggle + Week Start selector + Unassigned count
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ChoiceChip(
                label: Text(isBn ? 'চাকা' : 'Wheel'),
                selected: !_showListMode,
                selectedColor: AppColors.accentLime,
                backgroundColor: AppColors.surface2,
                labelStyle: TextStyle(
                  color: !_showListMode ? AppColors.textOnLime : AppColors.textPrimary,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
                onSelected: (_) => setState(() => _showListMode = false),
              ),
              ChoiceChip(
                label: Text(isBn ? 'তালিকা (TalkBack)' : 'List (TalkBack)'),
                selected: _showListMode,
                selectedColor: AppColors.accentLime,
                backgroundColor: AppColors.surface2,
                labelStyle: TextStyle(
                  color: _showListMode ? AppColors.textOnLime : AppColors.textPrimary,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
                onSelected: (_) => setState(() => _showListMode = true),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.surface2,
                  borderRadius: BorderRadius.circular(AppRadius.chip),
                  border: Border.all(color: AppColors.border),
                ),
                child: DropdownButton<int>(
                  value: widget.areaService.weekStartDay,
                  dropdownColor: AppColors.surface2,
                  underline: const SizedBox.shrink(),
                  style: const TextStyle(color: AppColors.textPrimary, fontSize: 12),
                  items: List.generate(7, (i) {
                    final wd = i + 1;
                    return DropdownMenuItem(
                      value: wd,
                      child: Text(
                        '${isBn ? "সপ্তাহ শুরু: " : "Week start: "}${WeekCalendar.weekdayLabel(wd, isBangla: isBn)}',
                      ),
                    );
                  }),
                  onChanged: (day) {
                    if (day != null) widget.areaService.setWeekStartDay(day);
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Unassigned count + one-time review prompt
          if (report.unassignedCount > 0)
            InkWell(
              borderRadius: BorderRadius.circular(AppRadius.card),
              onTap: () => AreaBackfillSheet.show(
                context,
                areaService: widget.areaService,
                isBangla: isBn,
                onApplied: (token) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      backgroundColor: AppColors.surface2,
                      content: Text(
                        isBn
                            ? '${token.changes.length}টি আইটেমে ক্ষেত্র যোগ করা হয়েছে।'
                            : 'Updated ${token.changes.length} items.',
                        style: const TextStyle(color: AppColors.textPrimary),
                      ),
                      action: SnackBarAction(
                        label: isBn ? 'আনডু' : 'UNDO',
                        textColor: AppColors.accentLime,
                        onPressed: () => widget.areaService.undoBackfill(token),
                      ),
                    ),
                  );
                },
              ),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.surface2,
                  borderRadius: BorderRadius.circular(AppRadius.card),
                  border: Border.all(color: AppColors.accentLime.withValues(alpha: 0.45)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.label_off_outlined, color: AppColors.accentLime),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isBn
                                ? 'অনির্ধারিত: ${report.unassignedCount}'
                                : 'Unassigned: ${report.unassignedCount}',
                            style: const TextStyle(
                              color: AppColors.accentLime,
                              fontWeight: FontWeight.bold,
                              fontSize: 13.5,
                            ),
                          ),
                          Text(
                            isBn
                                ? 'ব্যালেন্স হিসাবের বাইরে। ট্যাপ করে ক্ষেত্র প্রস্তাব পর্যালোচনা করুন।'
                                : 'Excluded from Balance Index. Tap to review suggestions.',
                            style: AppTypography.caption,
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right, color: AppColors.accentLime),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 16),

          // Area Cards
          ...report.spokes.map((spoke) => _buildSpokeCard(spoke, isBn)),
          const SizedBox(height: 12),

          // Opt-in Neglect Nudges
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.surface1,
              borderRadius: BorderRadius.circular(AppRadius.card),
              border: Border.all(color: AppColors.border),
            ),
            child: Material(
              type: MaterialType.transparency,
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                activeThumbColor: AppColors.textOnLime,
                activeTrackColor: AppColors.accentLime,
                title: Text(
                  isBn ? 'অবহেলা সতর্কবার্তা (সর্বোচ্চ ২/সপ্তাহ)' : 'Neglect nudges (max 2/week)',
                  style: AppTypography.body,
                ),
                subtitle: Text(
                  isBn
                      ? 'ঐচ্ছিক: দীর্ঘদিন এন্ট্রি না থাকলে নরম রিমাইন্ডার।'
                      : 'Opt-in gentle reminders when an area has no entries.',
                  style: AppTypography.caption,
                ),
                value: widget.areaService.neglectNudgesEnabled,
                onChanged: widget.areaService.setNeglectNudgesEnabled,
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Quarterly Comparison Card
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.surface1,
              borderRadius: BorderRadius.circular(AppRadius.card),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                const Icon(Icons.history_edu_outlined, color: AppColors.textSecondary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    comparison.current == null
                        ? (isBn
                            ? '$quarterKey স্ন্যাপশট এখনো সংরক্ষণ করা হয়নি।'
                            : 'No $quarterKey Book snapshot saved yet.')
                        : comparison.previous == null
                            ? (isBn
                                ? '$quarterKey: ${comparison.current!.balanceIndexPercent}/১০০ (পূর্ববর্তী ত্রৈমাসিক নেই)'
                                : '$quarterKey: ${comparison.current!.balanceIndexPercent}/100 (no prior quarter)')
                            : (isBn
                                ? '$quarterKey: ${comparison.current!.balanceIndexPercent} বনাম ${comparison.previous!.quarterKey}: ${comparison.previous!.balanceIndexPercent} (${(comparison.delta! * 100).round() >= 0 ? "+" : ""}${(comparison.delta! * 100).round()})'
                                : '$quarterKey: ${comparison.current!.balanceIndexPercent} vs ${comparison.previous!.quarterKey}: ${comparison.previous!.balanceIndexPercent} (${(comparison.delta! * 100).round() >= 0 ? "+" : ""}${(comparison.delta! * 100).round()})'),
                    style: AppTypography.bodySecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _buildAccessibleList(AreaBalanceReport report, bool isBn) {
    return Material(
      type: MaterialType.transparency,
      child: Column(
        children: report.spokes
            .map(
              (s) => Semantics(
                button: true,
                label: s.semanticsLabel(isBangla: isBn),
                onTap: () => _showSpokeDetailSheet(s),
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                  leading: Icon(resolveAreaIcon(s.area.iconKey), color: AppColors.accentLime),
                  title: Text(s.area.label(isBangla: isBn), style: AppTypography.body),
                  subtitle: Text(
                    s.hasTarget
                        ? '${s.formattedActual(isBangla: isBn)} / ${s.target!.targetValue.toStringAsFixed(0)} ${s.target!.targetType.unitLabel(isBangla: isBn)}'
                        : (isBn ? 'কোনো লক্ষ্য নেই • ${s.contributorCount}টি এন্ট্রি' : 'No target • ${s.contributorCount} entries'),
                    style: AppTypography.caption,
                  ),
                  trailing: Text(
                    s.hasTarget ? '${((s.score ?? 0) * 100).round()}%' : '—',
                    style: const TextStyle(
                      color: AppColors.accentLime,
                      fontWeight: FontWeight.bold,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  onTap: () => _showSpokeDetailSheet(s),
                ),
              ),
            )
            .toList(),
      ),
    );
  }

  Widget _buildSpokeCard(AreaSpokeMetric spoke, bool isBn) {
    final pct = spoke.hasTarget ? ((spoke.score ?? 0) * 100).round() : null;
    return Semantics(
      button: true,
      label: spoke.semanticsLabel(isBangla: isBn),
      onTap: () => _showSpokeDetailSheet(spoke),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.card),
        onTap: () => _showSpokeDetailSheet(spoke),
        child: Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.surface2,
            borderRadius: BorderRadius.circular(AppRadius.card),
            border: Border.all(
              color: _selectedAreaId == spoke.area.id ? AppColors.accentLime : AppColors.border,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(resolveAreaIcon(spoke.area.iconKey), size: 18, color: AppColors.textPrimary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      spoke.area.label(isBangla: isBn),
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  Text(
                    spoke.hasTarget
                        ? '$pct%  ${spoke.formattedActual(isBangla: isBn)}/${spoke.target!.targetValue.toStringAsFixed(spoke.target!.targetValue == spoke.target!.targetValue.roundToDouble() ? 0 : 1)}'
                        : (isBn ? '${spoke.contributorCount} এন্ট্রি' : '${spoke.contributorCount} entries'),
                    style: TextStyle(
                      color: spoke.hasTarget ? AppColors.accentLime : AppColors.textSecondary,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.pill),
                child: LinearProgressIndicator(
                  minHeight: 5,
                  value: spoke.hasTarget ? (spoke.score ?? 0) : 0,
                  backgroundColor: AppColors.surface1,
                  valueColor: const AlwaysStoppedAnimation<Color>(AppColors.accentLime),
                ),
              ),
              if (spoke.daysSinceLastEntry != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    isBn
                        ? 'শেষ এন্ট্রি: ${spoke.daysSinceLastEntry} দিন আগে • ${spoke.area.lineStyle.label(isBangla: true)}'
                        : 'Last entry: ${spoke.daysSinceLastEntry} days ago • ${spoke.area.lineStyle.label()}',
                    style: AppTypography.caption,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
