import 'package:flutter/material.dart';

import '../../core/design/app_tokens.dart';
import '../../core/design/app_typography.dart';
import '../../domain/models/automation_rule.dart';
import '../../domain/services/rule_interpreter.dart';
import '../../domain/services/rule_templates.dart';
import 'rule_builder_sheet.dart';

class RulesScreen extends StatefulWidget {
  final RuleInterpreter interpreter;
  final bool isBangla;

  const RulesScreen({
    super.key,
    required this.interpreter,
    this.isBangla = false,
  });

  @override
  State<RulesScreen> createState() => _RulesScreenState();
}

class _RulesScreenState extends State<RulesScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    widget.interpreter.addListener(_onChanged);
  }

  @override
  void dispose() {
    widget.interpreter.removeListener(_onChanged);
    _tabController.dispose();
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final isBn = widget.isBangla;
    final paused = widget.interpreter.automationsPaused;
    final rules = widget.interpreter.ruleRepository.getRules();
    final runs = widget.interpreter.ruleRepository.getRuleRuns(limit: 50);
    final templates = RuleTemplates.all();

    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        title: Text(
          isBn ? 'নিয়ম ও অটোমেশন' : 'AUTOMATIONS',
          style: AppTypography.screenTitle,
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.add, color: AppColors.accentLime),
            tooltip: isBn ? 'নতুন নিয়ম' : 'New rule',
            onPressed: () => RuleBuilderSheet.show(
              context,
              interpreter: widget.interpreter,
              isBangla: isBn,
              onSave: (rule) => widget.interpreter.ruleRepository.saveRule(rule),
            ),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: AppColors.accentLime,
          labelColor: AppColors.accentLime,
          unselectedLabelColor: AppColors.textSecondary,
          tabs: [
            Tab(text: isBn ? 'নিয়ম (${rules.length})' : 'Rules (${rules.length})'),
            Tab(text: isBn ? 'টেমপ্লেট (${templates.length})' : 'Templates (${templates.length})'),
            Tab(text: isBn ? 'লগ (${runs.length})' : 'Run Log (${runs.length})'),
          ],
        ),
      ),
      body: Column(
        children: [
          // Global Pause All Automations master switch
          Container(
            margin: const EdgeInsets.all(AppSpacing.md),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: paused ? AppColors.errorSurface : AppColors.surface1,
              borderRadius: BorderRadius.circular(AppRadius.card),
              border: Border.all(color: paused ? AppColors.errorRed : AppColors.border),
            ),
            child: Material(
              type: MaterialType.transparency,
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                activeThumbColor: AppColors.textOnLime,
                activeTrackColor: AppColors.errorRed,
                title: Text(
                  isBn ? 'সব অটোমেশন স্থগিত করুন' : 'PAUSE ALL AUTOMATIONS',
                  style: TextStyle(
                    color: paused ? AppColors.errorRed : AppColors.textPrimary,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
                subtitle: Text(
                  paused
                      ? (isBn ? 'সকল নিয়ম সাময়িকভাবে বন্ধ আছে।' : 'All rules halted (zero actions).')
                      : (isBn ? 'সব সক্রিয় নিয়ম চলছে।' : 'Enabled rules run within safety limits.'),
                  style: AppTypography.caption,
                ),
                value: paused,
                onChanged: widget.interpreter.setAutomationsPaused,
              ),
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildRulesList(rules, isBn),
                _buildTemplatesList(templates, isBn),
                _buildRunLog(runs, isBn),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRulesList(List<AutomationRule> rules, bool isBn) {
    if (rules.isEmpty) {
      return Center(
        child: Text(
          isBn ? 'কোনো নিয়ম নেই। টেমপ্লেট থেকে যোগ করুন।' : 'No rules yet. Pick a template or tap +.',
          style: AppTypography.bodySecondary,
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      itemCount: rules.length,
      itemBuilder: (_, i) {
        final r = rules[i];
        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.surface2,
            borderRadius: BorderRadius.circular(AppRadius.card),
            border: Border.all(color: r.enabled ? AppColors.border : AppColors.surface1),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      r.label(isBangla: isBn),
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  Switch(
                    value: r.enabled,
                    activeThumbColor: AppColors.textOnLime,
                    activeTrackColor: AppColors.accentLime,
                    onChanged: (v) {
                      widget.interpreter.ruleRepository.saveRule(r.copyWith(enabled: v));
                      setState(() {});
                    },
                  ),
                ],
              ),
              Text(
                '${r.trigger.type.label(isBangla: isBn)} • ${r.cooldownMinutes}m cooldown • ${r.maxRunsPerDay}/day',
                style: AppTypography.caption,
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () {
                      final report = widget.interpreter.dryRun(
                        r,
                        RuleEvaluationSnapshot(
                          now: DateTime.now(),
                          activeModeId: widget.interpreter.modeService.activeMode?.id,
                        ),
                      );
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          backgroundColor: AppColors.surface2,
                          content: Text('Dry-Run: ${report.reason}',
                              style: const TextStyle(color: AppColors.accentLime)),
                        ),
                      );
                    },
                    child: Text(isBn ? 'ড্রাই-রান' : 'Dry-Run',
                        style: const TextStyle(color: AppColors.accentLime, fontSize: 12)),
                  ),
                  TextButton(
                    onPressed: () => RuleBuilderSheet.show(
                      context,
                      interpreter: widget.interpreter,
                      existing: r,
                      isBangla: isBn,
                      onSave: (updated) {
                        widget.interpreter.ruleRepository.saveRule(updated);
                        setState(() {});
                      },
                    ),
                    child: Text(isBn ? 'সম্পাদনা' : 'Edit',
                        style: const TextStyle(color: AppColors.textPrimary, fontSize: 12)),
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete_outline, color: AppColors.errorRed, size: 18),
                    onPressed: () {
                      widget.interpreter.ruleRepository.deleteRule(r.id);
                      setState(() {});
                    },
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildTemplatesList(List<AutomationRule> templates, bool isBn) {
    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      itemCount: templates.length,
      itemBuilder: (_, i) {
        final tpl = templates[i];
        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.surface1,
            borderRadius: BorderRadius.circular(AppRadius.card),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(tpl.label(isBangla: isBn),
                        style: const TextStyle(
                            color: AppColors.textPrimary,
                            fontWeight: FontWeight.bold,
                            fontSize: 13.5)),
                    Text(
                      '${tpl.trigger.type.label(isBangla: isBn)} • ${tpl.cooldownMinutes}m • max ${tpl.maxRunsPerDay}/day',
                      style: AppTypography.caption,
                    ),
                  ],
                ),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.accentLime,
                  foregroundColor: AppColors.textOnLime,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                ),
                onPressed: () {
                  widget.interpreter.ruleRepository.saveRule(
                    tpl.copyWith(id: 'rule_${DateTime.now().microsecondsSinceEpoch}'),
                  );
                  setState(() {});
                  _tabController.animateTo(0);
                },
                child: Text(isBn ? 'যোগ' : 'Use', style: AppTypography.buttonText),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildRunLog(List<RuleRunRecord> runs, bool isBn) {
    if (runs.isEmpty) {
      return Center(
        child: Text(
          isBn ? 'এখনো কোনো নিয়ম চলেনি।' : 'No rule runs recorded yet.',
          style: AppTypography.bodySecondary,
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      itemCount: runs.length,
      itemBuilder: (_, i) {
        final r = runs[i];
        final isError = r.status == RuleRunStatus.blockedLoop ||
            r.status == RuleRunStatus.blockedDepth ||
            r.status == RuleRunStatus.blockedPermission ||
            r.status == RuleRunStatus.failed;
        return Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.surface1,
            borderRadius: BorderRadius.circular(AppRadius.chip),
            border: Border.all(color: isError ? AppColors.errorRed : AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${r.status.value.toUpperCase()} • ${r.ruleId} (depth ${r.chainDepth})',
                style: TextStyle(
                  color: isError ? AppColors.errorRed : AppColors.accentLime,
                  fontWeight: FontWeight.bold,
                  fontSize: 11.5,
                ),
              ),
              Text(r.reason, style: AppTypography.bodySecondary),
            ],
          ),
        );
      },
    );
  }
}
