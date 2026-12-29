import 'package:flutter/material.dart';

import '../../core/design/app_tokens.dart';
import '../../core/design/app_typography.dart';
import '../../domain/models/automation_rule.dart';
import '../../domain/models/mode_model.dart';
import '../../domain/services/rule_interpreter.dart';
import '../../domain/services/rule_schema_validator.dart';

class RuleBuilderSheet extends StatefulWidget {
  final RuleInterpreter interpreter;
  final AutomationRule? existing;
  final bool isBangla;
  final ValueChanged<AutomationRule> onSave;

  const RuleBuilderSheet({
    super.key,
    required this.interpreter,
    this.existing,
    this.isBangla = false,
    required this.onSave,
  });

  static Future<void> show(
    BuildContext context, {
    required RuleInterpreter interpreter,
    AutomationRule? existing,
    bool isBangla = false,
    required ValueChanged<AutomationRule> onSave,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface1,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.sheet)),
        side: BorderSide(color: AppColors.border),
      ),
      builder: (_) => RuleBuilderSheet(
        interpreter: interpreter,
        existing: existing,
        isBangla: isBangla,
        onSave: onSave,
      ),
    );
  }

  @override
  State<RuleBuilderSheet> createState() => _RuleBuilderSheetState();
}

class _RuleBuilderSheetState extends State<RuleBuilderSheet> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _nameBnCtrl;
  late final TextEditingController _cooldownCtrl;
  late final TextEditingController _capCtrl;
  late RuleTriggerType _triggerType;
  late List<RuleCondition> _conditions;
  late List<RuleAction> _actions;
  DryRunReport? _dryRunReport;
  List<String> _validationErrors = const [];

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    _nameCtrl = TextEditingController(text: ex?.name ?? '');
    _nameBnCtrl = TextEditingController(text: ex?.nameBn ?? '');
    _cooldownCtrl = TextEditingController(text: (ex?.cooldownMinutes ?? 60).toString());
    _capCtrl = TextEditingController(text: (ex?.maxRunsPerDay ?? 3).toString());
    _triggerType = ex?.trigger.type ?? RuleTriggerType.chargerConnected;
    _conditions = List<RuleCondition>.from(ex?.conditions ?? const []);
    _actions = List<RuleAction>.from(
      ex?.actions ??
          const [
            RuleAction(
              type: RuleActionType.showNotification,
              params: {'title': 'Rule triggered'},
            ),
          ],
    );
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _nameBnCtrl.dispose();
    _cooldownCtrl.dispose();
    _capCtrl.dispose();
    super.dispose();
  }

  AutomationRule _draftRule() {
    final now = DateTime.now();
    return AutomationRule(
      id: widget.existing?.id ?? 'rule_${now.microsecondsSinceEpoch}',
      name: _nameCtrl.text.trim(),
      nameBn: _nameBnCtrl.text.trim().isEmpty ? null : _nameBnCtrl.text.trim(),
      enabled: widget.existing?.enabled ?? true,
      trigger: RuleTrigger(
        type: _triggerType,
        params: _triggerType == RuleTriggerType.schedule
            ? {'time': '21:00'}
            : (_triggerType == RuleTriggerType.dayScoreThreshold
                ? {'op': 'lte', 'threshold': 40}
                : const {}),
      ),
      conditions: _conditions,
      actions: _actions,
      cooldownMinutes: int.tryParse(_cooldownCtrl.text.trim()) ?? 0,
      maxRunsPerDay: int.tryParse(_capCtrl.text.trim()) ?? 0,
      createdBy: widget.existing?.createdBy ?? 'user',
      createdAt: widget.existing?.createdAt ?? now,
      updatedAt: now,
    );
  }

  void _runDryRun() {
    final draft = _draftRule();
    final check = RuleSchemaValidator.validate(
      draft,
      existingRules: widget.interpreter.ruleRepository.getRules(),
    );
    setState(() {
      _validationErrors = check.errors;
      _dryRunReport = check.isValid
          ? widget.interpreter.dryRun(
              draft,
              RuleEvaluationSnapshot(
                now: DateTime.now(),
                activeModeId: widget.interpreter.modeService.activeMode?.id,
              ),
            )
          : null;
    });
  }

  void _save() {
    final draft = _draftRule();
    final check = RuleSchemaValidator.validate(
      draft,
      existingRules: widget.interpreter.ruleRepository.getRules(),
    );
    if (!check.isValid) {
      setState(() => _validationErrors = check.errors);
      return;
    }
    widget.onSave(draft);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final isBn = widget.isBangla;
    final draft = _draftRule();
    final warnings = RuleSchemaValidator.detectCycles(
      draft,
      widget.interpreter.ruleRepository.getRules(),
    );

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      maxChildSize: 0.95,
      minChildSize: 0.5,
      builder: (_, scrollCtrl) => SingleChildScrollView(
        controller: scrollCtrl,
        padding: EdgeInsets.only(
          left: AppSpacing.md,
          right: AppSpacing.md,
          top: AppSpacing.md,
          bottom: MediaQuery.of(context).viewInsets.bottom + AppSpacing.lg,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
              ),
            ),
            Text(
              widget.existing == null
                  ? (isBn ? 'নতুন নিয়ম তৈরি করুন' : 'NEW AUTOMATION RULE')
                  : (isBn ? 'নিয়ম সম্পাদনা' : 'EDIT AUTOMATION RULE'),
              style: AppTypography.screenTitle,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _nameCtrl,
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: InputDecoration(
                labelText: 'Rule Name (EN)',
                labelStyle: const TextStyle(color: AppColors.textSecondary),
                filled: true,
                fillColor: AppColors.surface2,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _nameBnCtrl,
              style: const TextStyle(color: AppColors.textPrimary, height: 1.5),
              decoration: InputDecoration(
                labelText: 'নিয়মের নাম (বাংলা)',
                labelStyle: const TextStyle(color: AppColors.textSecondary),
                filled: true,
                fillColor: AppColors.surface2,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
            const SizedBox(height: 16),

            // 1. WHEN (Trigger)
            Text(isBn ? '১. কখন (ট্রিগার)' : '1. WHEN (Trigger)',
                style: AppTypography.sectionHeader),
            const SizedBox(height: 8),
            DropdownButtonFormField<RuleTriggerType>(
              initialValue: _triggerType,
              isExpanded: true,
              dropdownColor: AppColors.surface2,
              style: const TextStyle(color: AppColors.textPrimary, fontSize: 13),
              decoration: InputDecoration(
                filled: true,
                fillColor: AppColors.surface2,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              ),
              items: RuleTriggerType.values
                  .map((t) => DropdownMenuItem(
                        value: t,
                        child: Text(t.label(isBangla: isBn)),
                      ))
                  .toList(),
              onChanged: (v) {
                if (v != null) setState(() => _triggerType = v);
              },
            ),
            const SizedBox(height: 16),

            // 2. ONLY IF (Conditions)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(isBn ? '২. কেবল যদি (শর্তসমূহ)' : '2. ONLY IF (Conditions)',
                    style: AppTypography.sectionHeader),
                TextButton.icon(
                  onPressed: _conditions.length >= AutomationRule.maxConditions
                      ? null
                      : () {
                          setState(() {
                            _conditions.add(const RuleCondition(
                              type: RuleConditionType.timeWindow,
                              params: {'start': '21:30', 'end': '02:00'},
                            ));
                          });
                        },
                  icon: const Icon(Icons.add, color: AppColors.accentLime, size: 16),
                  label: Text(isBn ? 'শর্ত' : 'Add',
                      style: const TextStyle(color: AppColors.accentLime)),
                ),
              ],
            ),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: _conditions.asMap().entries.map((entry) {
                return Chip(
                  backgroundColor: AppColors.surface2,
                  side: const BorderSide(color: AppColors.border),
                  label: Text(
                    '${entry.value.type.label(isBangla: isBn)}: ${entry.value.params}',
                    style: const TextStyle(color: AppColors.textPrimary, fontSize: 11),
                  ),
                  onDeleted: () => setState(() => _conditions.removeAt(entry.key)),
                  deleteIconColor: AppColors.textSecondary,
                );
              }).toList(),
            ),
            const SizedBox(height: 16),

            // 3. THEN (Actions)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(isBn ? '৩. তাহলে (অ্যাকশন)' : '3. THEN (Actions, max 5)',
                    style: AppTypography.sectionHeader),
                TextButton.icon(
                  onPressed: _actions.length >= AutomationRule.maxActions
                      ? null
                      : () {
                          setState(() {
                            _actions.add(const RuleAction(
                              type: RuleActionType.switchMode,
                              params: {'mode_id': DayBookMode.restDayId},
                            ));
                          });
                        },
                  icon: const Icon(Icons.add, color: AppColors.accentLime, size: 16),
                  label: Text(isBn ? 'অ্যাকশন' : 'Add',
                      style: const TextStyle(color: AppColors.accentLime)),
                ),
              ],
            ),
            ..._actions.asMap().entries.map((entry) {
              return Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: AppColors.surface2,
                  borderRadius: BorderRadius.circular(AppRadius.chip),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${entry.key + 1}. ${entry.value.type.label(isBangla: isBn)}',
                        style: AppTypography.body,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, size: 16, color: AppColors.textSecondary),
                      onPressed: _actions.length <= 1
                          ? null
                          : () => setState(() => _actions.removeAt(entry.key)),
                    ),
                  ],
                ),
              );
            }),
            const SizedBox(height: 16),

            // 4. Safety Limits (mandatory)
            Text(isBn ? '৪. নিরাপত্তা সীমা (বাধ্যতামূলক)' : '4. SAFETY LIMITS (mandatory)',
                style: AppTypography.sectionHeader),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _cooldownCtrl,
                    keyboardType: TextInputType.number,
                    style: const TextStyle(color: AppColors.textPrimary),
                    decoration: InputDecoration(
                      labelText: isBn ? 'কুলডাউন (মিনিট, ≥১)' : 'Cooldown min (>=1)',
                      filled: true,
                      fillColor: AppColors.surface2,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _capCtrl,
                    keyboardType: TextInputType.number,
                    style: const TextStyle(color: AppColors.textPrimary),
                    decoration: InputDecoration(
                      labelText: isBn ? 'সর্বোচ্চ রান/দিন (১–৫০)' : 'Max runs/day (1-50)',
                      filled: true,
                      fillColor: AppColors.surface2,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              isBn
                  ? 'চেইন সীমা: গভীরতা ≤ ৩ • লুপ গার্ড চালু'
                  : 'Chain limit: Depth <= ${RuleInterpreter.maxChainDepth} • Loop guard ON',
              style: AppTypography.caption,
            ),

            // Cycle warning or validation errors (the ONLY errorRed slot)
            if (warnings.isNotEmpty || _validationErrors.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.errorSurface,
                  borderRadius: BorderRadius.circular(AppRadius.chip),
                  border: Border.all(color: AppColors.errorRed),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ..._validationErrors.map(
                      (e) => Text('• $e',
                          style: const TextStyle(color: AppColors.errorRed, fontSize: 12)),
                    ),
                    ...warnings.map(
                      (w) => Text('⚠ $w',
                          style: const TextStyle(color: AppColors.errorRed, fontSize: 12)),
                    ),
                  ],
                ),
              ),
            ],

            // Dry-run preview box
            if (_dryRunReport != null) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.surface2,
                  borderRadius: BorderRadius.circular(AppRadius.card),
                  border: Border.all(color: AppColors.accentLime.withValues(alpha: 0.6)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isBn
                          ? 'ড্রাই-রান প্রিভিউ (কোনো পরিবর্তন হয়নি)'
                          : 'DRY-RUN PREVIEW (no changes made)',
                      style: const TextStyle(
                        color: AppColors.accentLime,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(_dryRunReport!.reason, style: AppTypography.bodySecondary),
                    ..._dryRunReport!.conditionChecks.map(
                      (c) => Text(
                        '${c.passed ? "PASS" : "FAIL"} — ${c.detail}',
                        style: TextStyle(
                          color: c.passed ? AppColors.accentLime : AppColors.errorRed,
                          fontSize: 11.5,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Would run: ${_dryRunReport!.predictedActions.join(', ')}',
                      style: AppTypography.caption,
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: AppColors.border),
                      foregroundColor: AppColors.textPrimary,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.button),
                      ),
                    ),
                    onPressed: _runDryRun,
                    child: Text(isBn ? 'ড্রাই-রান' : 'Dry-Run'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.accentLime,
                      foregroundColor: AppColors.textOnLime,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.button),
                      ),
                    ),
                    onPressed: _save,
                    child: Text(isBn ? 'নিয়ম সংরক্ষণ' : 'Save Rule',
                        style: AppTypography.buttonText),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
