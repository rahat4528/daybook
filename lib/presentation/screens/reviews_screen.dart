import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/design/app_tokens.dart';
import '../../data/database/local_storage_service.dart';
import '../../domain/models/review_models.dart';
import '../../domain/services/review_service.dart';

/// Part 19 UI: Reviews (offline + Book page), Life Chapters (+ PDF export),
/// Decision Journal (+ calibration chart), and experimental AI Coach (not therapy).
///
/// Strict design tokens: #000000 bg, #0A0A0A/#141414 surfaces, #262626 border,
/// #FFFFFF primary text, #A3A3A3 secondary, #B6FF00 lime accent, #FF4D4D error only.
class ReviewsScreen extends StatefulWidget {
  final ReviewService service;
  final bool isBangla;

  const ReviewsScreen({
    super.key,
    required this.service,
    this.isBangla = false,
  });

  @override
  State<ReviewsScreen> createState() => _ReviewsScreenState();
}

class _ReviewsScreenState extends State<ReviewsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  ReviewPeriod _selectedPeriod = ReviewPeriod.weekly;
  ReviewTemplate _selectedTemplate = ReviewTemplate.startStopContinue;

  final _winsCtrl = TextEditingController();
  final _missesCtrl = TextEditingController();
  final _p1Ctrl = TextEditingController();
  final _p2Ctrl = TextEditingController();
  final _p3Ctrl = TextEditingController();
  final Map<String, TextEditingController> _promptCtrls = {};

  final _coachInputCtrl = TextEditingController();
  final List<({bool isUser, CoachTurnResponse? response, String text})> _coachLog = [];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _winsCtrl.dispose();
    _missesCtrl.dispose();
    _p1Ctrl.dispose();
    _p2Ctrl.dispose();
    _p3Ctrl.dispose();
    _coachInputCtrl.dispose();
    for (final c in _promptCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _ctrlForPrompt(String key) =>
      _promptCtrls.putIfAbsent(key, () => TextEditingController());

  InputDecoration _darkInput(String label) => InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: AppTokens.textSecondary, fontSize: 12),
        filled: true,
        fillColor: AppTokens.surface2,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: AppTokens.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: AppTokens.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: AppTokens.accentLime),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final bn = widget.isBangla;
    return Scaffold(
      backgroundColor: AppTokens.bg,
      appBar: AppBar(
        backgroundColor: AppTokens.bg,
        title: Text(
          bn ? 'পর্যালোচনা, সিদ্ধান্ত ও কোচ' : 'REVIEWS & DECISIONS',
          style: const TextStyle(
            color: AppTokens.accentLime,
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          indicatorColor: AppTokens.accentLime,
          labelColor: AppTokens.accentLime,
          unselectedLabelColor: AppTokens.textSecondary,
          tabs: [
            Tab(text: bn ? 'পর্যালোচনা' : 'Reviews'),
            Tab(text: bn ? 'অধ্যায়' : 'Chapters'),
            Tab(text: bn ? 'সিদ্ধান্ত' : 'Decisions'),
            Tab(text: bn ? 'কোচ (পরীক্ষামূলক)' : 'Coach (Exp)'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildReviewsTab(),
          _buildChaptersTab(),
          _buildDecisionsTab(),
          _buildCoachTab(),
        ],
      ),
    );
  }

  // --- TAB 1: REVIEWS ---

  Widget _buildReviewsTab() {
    final bn = widget.isBangla;
    final draft = widget.service.buildDraftSummary(
      period: _selectedPeriod,
      isBangla: bn,
    );
    final saved = widget.service.getReviews(period: _selectedPeriod);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(
          spacing: 8,
          children: ReviewPeriod.values.map((p) {
            final selected = p == _selectedPeriod;
            return ChoiceChip(
              label: Text(p.label(isBangla: bn)),
              selected: selected,
              selectedColor: AppTokens.accentLime,
              labelStyle: TextStyle(
                color: selected ? AppTokens.textOnLime : AppTokens.textPrimary,
                fontWeight: FontWeight.bold,
              ),
              backgroundColor: AppTokens.surface1,
              onSelected: (_) => setState(() => _selectedPeriod = p),
            );
          }).toList(),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppTokens.surface1,
            borderRadius: BorderRadius.circular(AppTokens.radiusCard),
            border: Border.all(color: AppTokens.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${_selectedPeriod.label(isBangla: bn).toUpperCase()} • ${draft.periodKey}',
                style: const TextStyle(
                  color: AppTokens.accentLime,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                bn
                    ? 'ডে স্কোর গড়: ${draft.dayScoreAvg?.toStringAsFixed(0) ?? "N/A"}'
                        '${draft.dayScoreTrendDelta != null ? " (${draft.dayScoreTrendDelta! >= 0 ? "+" : ""}${draft.dayScoreTrendDelta!.toStringAsFixed(1)})" : ""}'
                    : 'Day Score avg: ${draft.dayScoreAvg?.toStringAsFixed(0) ?? "N/A"}'
                        '${draft.dayScoreTrendDelta != null ? " (${draft.dayScoreTrendDelta! >= 0 ? "+" : ""}${draft.dayScoreTrendDelta!.toStringAsFixed(1)})" : ""}',
                style: const TextStyle(color: AppTokens.textPrimary, fontSize: 13),
              ),
              Text(
                bn
                    ? 'ব্যালেন্স ইনডেক্স: ${draft.balanceIndex != null ? "${(draft.balanceIndex! * 100).round()}%" : "N/A"}'
                    : 'Balance Index: ${draft.balanceIndex != null ? "${(draft.balanceIndex! * 100).round()}%" : "N/A"}',
                style: const TextStyle(color: AppTokens.textSecondary, fontSize: 12),
              ),
              Text(
                draft.calibrationInsight,
                style: const TextStyle(color: AppTokens.textSecondary, fontSize: 12),
              ),
              Text(
                draft.habitsSummary,
                style: const TextStyle(color: AppTokens.textSecondary, fontSize: 12),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<ReviewTemplate>(
          initialValue: _selectedTemplate,
          dropdownColor: AppTokens.surface2,
          style: const TextStyle(color: AppTokens.textPrimary),
          decoration: _darkInput(bn ? 'টেমপ্লেট' : 'Retrospective Template'),
          items: ReviewTemplate.values
              .map((t) => DropdownMenuItem(
                    value: t,
                    child: Text(t.label(isBangla: bn)),
                  ))
              .toList(),
          onChanged: (v) {
            if (v != null) setState(() => _selectedTemplate = v);
          },
        ),
        const SizedBox(height: 10),
        ..._selectedTemplate.prompts.map(
          (p) => Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: TextField(
              controller: _ctrlForPrompt(p.key),
              maxLines: 2,
              style: const TextStyle(color: AppTokens.textPrimary),
              decoration: _darkInput(bn ? p.labelBn : p.labelEn),
            ),
          ),
        ),
        TextField(
          controller: _winsCtrl,
          style: const TextStyle(color: AppTokens.textPrimary),
          decoration: _darkInput(bn ? 'সাফল্য (Wins)' : 'Wins'),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _missesCtrl,
          style: const TextStyle(color: AppTokens.textPrimary),
          decoration: _darkInput(bn ? 'যা মিস হয়েছে (Misses)' : 'Misses'),
        ),
        const SizedBox(height: 10),
        Text(
          bn ? 'পরবর্তী সময়ের ৩টি অগ্রাধিকার' : '3 PRIORITIES FOR NEXT PERIOD',
          style: const TextStyle(
            color: AppTokens.textSecondary,
            fontSize: 11,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 6),
        for (final pair in [
          (ctrl: _p1Ctrl, idx: 1),
          (ctrl: _p2Ctrl, idx: 2),
          (ctrl: _p3Ctrl, idx: 3),
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: TextField(
              controller: pair.ctrl,
              style: const TextStyle(color: AppTokens.textPrimary),
              decoration: _darkInput(bn ? 'অগ্রাধিকার ${pair.idx}' : 'Priority ${pair.idx}'),
            ),
          ),
        const SizedBox(height: 10),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppTokens.accentLime,
            foregroundColor: AppTokens.textOnLime,
            padding: const EdgeInsets.symmetric(vertical: 14),
          ),
          onPressed: () {
            final answers = {
              for (final p in _selectedTemplate.prompts)
                p.key: _ctrlForPrompt(p.key).text,
            };
            final record = widget.service.saveReview(
              period: _selectedPeriod,
              template: _selectedTemplate,
              answersByKey: answers,
              wins: _winsCtrl.text,
              misses: _missesCtrl.text,
              nextPriorities: [_p1Ctrl.text, _p2Ctrl.text, _p3Ctrl.text],
              isBangla: bn,
            );
            _winsCtrl.clear();
            _missesCtrl.clear();
            _p1Ctrl.clear();
            _p2Ctrl.clear();
            _p3Ctrl.clear();
            for (final c in _promptCtrls.values) {
              c.clear();
            }
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                backgroundColor: AppTokens.surface2,
                content: Text(
                  bn
                      ? 'দিনবইয়ে পৃষ্ঠা সংরক্ষিত: ${record.periodKey}'
                      : 'Saved ${record.period.label()} Page to Book (${record.periodKey})',
                  style: const TextStyle(color: AppTokens.accentLime),
                ),
              ),
            );
            setState(() {});
          },
          child: Text(
            bn ? 'বইয়ে সংরক্ষণ করুন' : 'SAVE REVIEW PAGE TO BOOK',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
        if (saved.isNotEmpty) ...[
          const SizedBox(height: 18),
          Text(
            bn ? 'সংরক্ষিত পর্যালোচনা' : 'SAVED REVIEWS',
            style: const TextStyle(color: AppTokens.textSecondary, fontSize: 11, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          ...saved.map(
            (r) => Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTokens.surface1,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTokens.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${r.period.label(isBangla: bn)} • ${r.periodKey} • ${r.template.label(isBangla: bn)}',
                    style: const TextStyle(color: AppTokens.accentLime, fontWeight: FontWeight.bold, fontSize: 12.5),
                  ),
                  if (r.nextPriorities.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      r.nextPriorities.join(' • '),
                      style: const TextStyle(color: AppTokens.textPrimary, fontSize: 12),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  // --- TAB 2: LIFE CHAPTERS ---

  void _showAddChapterDialog() {
    final titleCtrl = TextEditingController();
    final subCtrl = TextEditingController();
    final goalsCtrl = TextEditingController();
    final summaryCtrl = TextEditingController();
    final bn = widget.isBangla;

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTokens.surface1,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusCard),
          side: const BorderSide(color: AppTokens.border),
        ),
        title: Text(
          bn ? 'নতুন জীবন অধ্যায়' : 'New Life Chapter',
          style: const TextStyle(color: AppTokens.accentLime, fontWeight: FontWeight.bold, fontSize: 16),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleCtrl,
                style: const TextStyle(color: AppTokens.textPrimary),
                decoration: _darkInput(bn ? 'শিরোনাম (যেমন: সেমিস্টার ৫)' : 'Title (e.g. Semester 5)'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: subCtrl,
                style: const TextStyle(color: AppTokens.textPrimary),
                decoration: _darkInput(bn ? 'উপ-শিরোনাম' : 'Subtitle'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: goalsCtrl,
                style: const TextStyle(color: AppTokens.textPrimary),
                decoration: _darkInput(bn ? 'লক্ষ্য (কমা দিয়ে আলাদা)' : 'Goals (comma separated)'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: summaryCtrl,
                maxLines: 3,
                style: const TextStyle(color: AppTokens.textPrimary),
                decoration: _darkInput(bn ? 'সারসংক্ষেপ' : 'Summary'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(bn ? 'বাতিল' : 'Cancel', style: const TextStyle(color: AppTokens.textSecondary)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTokens.accentLime,
              foregroundColor: AppTokens.textOnLime,
            ),
            onPressed: () {
              if (titleCtrl.text.trim().isEmpty) return;
              widget.service.saveChapter(
                title: titleCtrl.text,
                subtitle: subCtrl.text,
                startDate: DateTime.now(),
                goals: goalsCtrl.text.split(','),
                summary: summaryCtrl.text,
              );
              Navigator.of(ctx).pop();
              setState(() {});
            },
            child: Text(bn ? 'সংরক্ষণ' : 'Save', style: const TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Widget _buildChaptersTab() {
    final bn = widget.isBangla;
    final chapters = widget.service.getChapters();
    final df = DateFormat('yyyy-MM-dd');

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppTokens.accentLime,
            foregroundColor: AppTokens.textOnLime,
          ),
          onPressed: _showAddChapterDialog,
          icon: const Icon(Icons.add),
          label: Text(
            bn ? 'নতুন অধ্যায় যোগ করুন' : 'ADD LIFE CHAPTER',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
        const SizedBox(height: 12),
        if (chapters.isEmpty)
          Text(
            bn
                ? 'কোনো অধ্যায় এখনো যোগ করা হয়নি। যেমন: "সেমিস্টার ৫" বা "রমজান ২০২৭"।'
                : 'No life chapters yet. Create eras like "Semester 5" or "Ramadan 2027".',
            style: const TextStyle(color: AppTokens.textSecondary),
          )
        else
          ...chapters.map(
            (ch) => Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppTokens.surface1,
                borderRadius: BorderRadius.circular(AppTokens.radiusCard),
                border: Border.all(color: AppTokens.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.auto_stories, color: AppTokens.accentLime, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          ch.title,
                          style: const TextStyle(color: AppTokens.textPrimary, fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () async {
                          final bytes = await widget.service.exportChapterPdf(ch);
                          await LocalStorageService.shareBinaryFile(
                            fileName: 'daybook_chapter_${ch.id}.pdf',
                            bytes: bytes,
                          );
                        },
                        icon: const Icon(Icons.picture_as_pdf_outlined, color: AppTokens.accentLime, size: 16),
                        label: const Text('PDF', style: TextStyle(color: AppTokens.accentLime, fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                  Text(
                    df.format(ch.startDate),
                    style: const TextStyle(color: AppTokens.textSecondary, fontSize: 11),
                  ),
                  if (ch.summary.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(ch.summary, style: const TextStyle(color: AppTokens.textPrimary, fontSize: 12.5)),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }

  // --- TAB 3: DECISIONS & CALIBRATION ---

  void _showAddDecisionDialog() {
    final titleCtrl = TextEditingController();
    final optionsCtrl = TextEditingController();
    final expectedCtrl = TextEditingController();
    double conf = 70;
    final bn = widget.isBangla;

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDState) => AlertDialog(
          backgroundColor: AppTokens.surface1,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTokens.radiusCard),
            side: const BorderSide(color: AppTokens.border),
          ),
          title: Text(
            bn ? 'সিদ্ধান্ত রেকর্ড করুন' : 'Log Decision',
            style: const TextStyle(color: AppTokens.accentLime, fontWeight: FontWeight.bold, fontSize: 16),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: titleCtrl,
                  style: const TextStyle(color: AppTokens.textPrimary),
                  decoration: _darkInput(bn ? 'সিদ্ধান্ত' : 'Decision title'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: optionsCtrl,
                  style: const TextStyle(color: AppTokens.textPrimary),
                  decoration: _darkInput(bn ? 'বিকল্পসমূহ (কমা দিয়ে)' : 'Options considered (comma sep)'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: expectedCtrl,
                  style: const TextStyle(color: AppTokens.textPrimary),
                  decoration: _darkInput(bn ? 'প্রত্যাশিত ফলাফল' : 'Expected outcome'),
                ),
                const SizedBox(height: 10),
                Text(
                  bn ? 'আত্মবিশ্বাস: ${conf.round()}%' : 'Confidence: ${conf.round()}%',
                  style: const TextStyle(color: AppTokens.accentLime, fontWeight: FontWeight.bold),
                ),
                Slider(
                  value: conf,
                  min: 0,
                  max: 100,
                  divisions: 20,
                  activeColor: AppTokens.accentLime,
                  onChanged: (v) => setDState(() => conf = v),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(bn ? 'বাতিল' : 'Cancel', style: const TextStyle(color: AppTokens.textSecondary)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTokens.accentLime,
                foregroundColor: AppTokens.textOnLime,
              ),
              onPressed: () {
                if (titleCtrl.text.trim().isEmpty) return;
                widget.service.addDecision(
                  title: titleCtrl.text,
                  optionsConsidered: optionsCtrl.text.split(','),
                  expectedOutcome: expectedCtrl.text,
                  confidence: conf.round(),
                  reviewDate: DateTime.now().add(const Duration(days: 30)),
                );
                Navigator.of(ctx).pop();
                setState(() {});
              },
              child: Text(bn ? 'সংরক্ষণ' : 'Save', style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

  void _showReviewDecisionDialog(DecisionRecord d) {
    final outcomeCtrl = TextEditingController();
    final lessonCtrl = TextEditingController();
    double score = 1.0;
    final bn = widget.isBangla;

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDState) => AlertDialog(
          backgroundColor: AppTokens.surface1,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTokens.radiusCard),
            side: const BorderSide(color: AppTokens.border),
          ),
          title: Text(
            d.title,
            style: const TextStyle(color: AppTokens.accentLime, fontWeight: FontWeight.bold, fontSize: 15),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: outcomeCtrl,
                  style: const TextStyle(color: AppTokens.textPrimary),
                  decoration: _darkInput(bn ? 'প্রকৃত ফলাফল' : 'Actual outcome'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: lessonCtrl,
                  style: const TextStyle(color: AppTokens.textPrimary),
                  decoration: _darkInput(bn ? 'শিক্ষা' : 'Lessons learned'),
                ),
                const SizedBox(height: 10),
                SegmentedButton<double>(
                  segments: [
                    ButtonSegment(value: 0.0, label: Text(bn ? 'ব্যর্থ' : 'Missed')),
                    ButtonSegment(value: 0.5, label: Text(bn ? 'আংশিক' : 'Partial')),
                    ButtonSegment(value: 1.0, label: Text(bn ? 'সফল' : 'Happened')),
                  ],
                  selected: {score},
                  onSelectionChanged: (s) => setDState(() => score = s.first),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(bn ? 'বাতিল' : 'Cancel', style: const TextStyle(color: AppTokens.textSecondary)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTokens.accentLime,
                foregroundColor: AppTokens.textOnLime,
              ),
              onPressed: () {
                widget.service.recordDecisionOutcome(
                  decisionId: d.id,
                  actualOutcome: outcomeCtrl.text,
                  outcomeScore: score,
                  lessons: lessonCtrl.text,
                );
                Navigator.of(ctx).pop();
                setState(() {});
              },
              child: Text(bn ? 'সংরক্ষণ' : 'Save', style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDecisionsTab() {
    final bn = widget.isBangla;
    final decisions = widget.service.getDecisions();
    final due = widget.service.dueDecisions();
    final report = widget.service.computeDecisionCalibration();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppTokens.accentLime,
            foregroundColor: AppTokens.textOnLime,
          ),
          onPressed: _showAddDecisionDialog,
          icon: const Icon(Icons.add),
          label: Text(
            bn ? 'নতুন সিদ্ধান্ত যোগ করুন' : 'RECORD A DECISION',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppTokens.surface1,
            borderRadius: BorderRadius.circular(AppTokens.radiusCard),
            border: Border.all(color: AppTokens.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                bn ? 'আত্মবিশ্বাস বনাম ফলাফল চার্ট' : 'CONFIDENCE VS OUTCOME CALIBRATION',
                style: const TextStyle(color: AppTokens.accentLime, fontSize: 11.5, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 150,
                width: double.infinity,
                child: CustomPaint(
                  painter: _CalibrationChartPainter(report.bins),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                report.sampleCount == 0
                    ? (bn
                        ? 'পরিমাপ করা হয়নি (কমপক্ষে ১টি সিদ্ধান্ত পর্যালোচনা করুন)'
                        : 'Not measured yet (review at least 1 decision)')
                    : 'Brier: ${report.brierScore!.toStringAsFixed(3)} • Bias: ${report.overconfidenceBiasPercent! >= 0 ? "+" : ""}${report.overconfidenceBiasPercent!.toStringAsFixed(1)}% • n=${report.sampleCount}',
                style: const TextStyle(color: AppTokens.textSecondary, fontSize: 12),
              ),
            ],
          ),
        ),
        if (due.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            bn ? 'পর্যালোচনার সময় হয়েছে (${due.length})' : 'DUE FOR REVIEW (${due.length})',
            style: const TextStyle(color: AppTokens.errorRed, fontWeight: FontWeight.bold, fontSize: 11.5),
          ),
        ],
        const SizedBox(height: 10),
        ...decisions.map((d) {
          final rev = widget.service.getReviewForDecision(d.id);
          final isDue = rev == null && !d.reviewDate.isAfter(DateTime.now());
          return Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppTokens.surface1,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: isDue ? AppTokens.errorRed : AppTokens.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        d.title,
                        style: const TextStyle(color: AppTokens.textPrimary, fontWeight: FontWeight.bold),
                      ),
                    ),
                    Text(
                      '${d.confidence}%',
                      style: const TextStyle(color: AppTokens.accentLime, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(d.expectedOutcome, style: const TextStyle(color: AppTokens.textSecondary, fontSize: 12)),
                if (rev != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      bn
                          ? 'ফলাফল: ${(rev.outcomeScore * 100).round()}% • ${rev.actualOutcome}'
                          : 'Outcome: ${(rev.outcomeScore * 100).round()}% • ${rev.actualOutcome}',
                      style: const TextStyle(color: AppTokens.accentLime, fontSize: 12),
                    ),
                  )
                else
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () => _showReviewDecisionDialog(d),
                      child: Text(
                        bn ? 'ফলাফল লিখুন' : 'RECORD OUTCOME',
                        style: const TextStyle(color: AppTokens.accentLime, fontWeight: FontWeight.bold, fontSize: 11.5),
                      ),
                    ),
                  ),
              ],
            ),
          );
        }),
      ],
    );
  }

  // --- TAB 4: EXPERIMENTAL AI COACH ---

  Widget _buildCoachTab() {
    final bn = widget.isBangla;
    final enabled = widget.service.aiCoachEnabled;
    final redactedPreview = widget.service.buildRedactedCoachContext(isBangla: bn);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppTokens.surface1,
            borderRadius: BorderRadius.circular(AppTokens.radiusCard),
            border: Border.all(color: AppTokens.errorRed),
          ),
          child: Text(
            bn
                ? 'পরীক্ষামূলক • এটি থেরাপি নয়। চিকিৎসা বা আইনি পরামর্শ দেয় না। সংকট বা আত্মহত্যার চিন্তা হলে কোচিং সাথে সাথে বন্ধ করে বাংলাদেশের যাচাইকৃত হেল্পলাইন দেখায়।'
                : 'EXPERIMENTAL • NOT THERAPY. No medical or legal advice. On self-harm or crisis signals, coaching stops immediately and shows verified Bangladesh helplines.',
            style: const TextStyle(color: AppTokens.textPrimary, fontSize: 12),
          ),
        ),
        const SizedBox(height: 10),
        Container(
          decoration: BoxDecoration(
            color: AppTokens.surface1,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppTokens.border),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: SwitchListTile(
              title: Text(
                bn ? 'AI কোচ চালু করুন (ঐচ্ছিক)' : 'Enable AI Coach (experimental)',
                style: const TextStyle(color: AppTokens.textPrimary, fontWeight: FontWeight.bold),
              ),
              subtitle: Text(
                bn ? 'ডিফল্ট বন্ধ। শুধু সংক্ষিপ্ত ও গোপনীয়তা-মুক্ত তথ্য ব্যবহৃত হয়।' : 'Off by default. Uses only reviewed, redacted summary context.',
                style: const TextStyle(color: AppTokens.textSecondary, fontSize: 11),
              ),
              activeThumbColor: AppTokens.accentLime,
              value: enabled,
              onChanged: (v) {
                widget.service.setAiCoachEnabled(v);
                setState(() {});
              },
            ),
          ),
        ),
        if (enabled) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppTokens.surface2,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppTokens.border),
            ),
            child: Text(
              '${bn ? "পর্যালোচিত প্রসঙ্গ (লালিত/সুরক্ষিত):\n" : "Reviewed redacted context:\n"}$redactedPreview',
              style: const TextStyle(color: AppTokens.textSecondary, fontSize: 11),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _coachInputCtrl,
                  style: const TextStyle(color: AppTokens.textPrimary),
                  decoration: _darkInput(bn ? 'আপনার পরিকল্পনা নিয়ে প্রশ্ন লিখুন...' : 'Share a planning reflection...'),
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTokens.accentLime,
                  foregroundColor: AppTokens.textOnLime,
                ),
                onPressed: () {
                  final text = _coachInputCtrl.text.trim();
                  if (text.isEmpty) return;
                  final resp = widget.service.askCoach(text, isBangla: bn);
                  setState(() {
                    _coachLog.add((isUser: true, response: null, text: text));
                    _coachLog.add((isUser: false, response: resp, text: resp.message));
                  });
                  _coachInputCtrl.clear();
                },
                child: Text(bn ? 'পাঠান' : 'ASK', style: const TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ..._coachLog.map((item) {
            final isCrisis = item.response?.verdict == CoachSafetyVerdict.crisisSelfHarm;
            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: item.isUser ? AppTokens.surface2 : AppTokens.surface1,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isCrisis ? AppTokens.errorRed : AppTokens.border,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.text,
                    style: const TextStyle(color: AppTokens.textPrimary, fontSize: 13),
                  ),
                  if (isCrisis && item.response!.helplines.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    for (final h in item.response!.helplines)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(
                          '${bn ? h.nameBn : h.nameEn}: ${h.number} (${bn ? h.noteBn : h.noteEn})',
                          style: const TextStyle(
                            color: AppTokens.accentLime,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                  ],
                ],
              ),
            );
          }),
        ],
      ],
    );
  }
}

class _CalibrationChartPainter extends CustomPainter {
  final List<CalibrationBin> bins;
  const _CalibrationChartPainter(this.bins);

  @override
  void paint(Canvas canvas, Size size) {
    const pad = 22.0;
    final chartW = size.width - pad * 2;
    final chartH = size.height - pad * 2;
    final axisPaint = Paint()
      ..color = AppTokens.border
      ..strokeWidth = 1;

    // Axes
    canvas.drawLine(const Offset(pad, pad), Offset(pad, size.height - pad), axisPaint);
    canvas.drawLine(
      Offset(pad, size.height - pad),
      Offset(size.width - pad, size.height - pad),
      axisPaint,
    );

    // Ideal calibration dashed diagonal (y = x)
    final diagPaint = Paint()
      ..color = AppTokens.textSecondary
      ..strokeWidth = 1;
    const steps = 16;
    for (int i = 0; i < steps; i += 2) {
      final t0 = i / steps;
      final t1 = (i + 1) / steps;
      canvas.drawLine(
        Offset(pad + chartW * t0, size.height - pad - chartH * t0),
        Offset(pad + chartW * t1, size.height - pad - chartH * t1),
        diagPaint,
      );
    }

    if (bins.isEmpty) return;

    final sorted = List<CalibrationBin>.from(bins)
      ..sort((a, b) => a.avgConfidencePercent.compareTo(b.avgConfidencePercent));
    final linePaint = Paint()
      ..color = AppTokens.accentLime
      ..strokeWidth = 2;
    final dotPaint = Paint()..color = AppTokens.accentLime;

    Offset? prev;
    for (final b in sorted) {
      final x = pad + chartW * (b.avgConfidencePercent / 100.0).clamp(0.0, 1.0);
      final y = size.height - pad - chartH * (b.avgOutcomePercent / 100.0).clamp(0.0, 1.0);
      final cur = Offset(x, y);
      if (prev != null) {
        canvas.drawLine(prev, cur, linePaint);
      }
      canvas.drawCircle(cur, 4, dotPaint);
      prev = cur;
    }
  }

  @override
  bool shouldRepaint(covariant _CalibrationChartPainter oldDelegate) =>
      oldDelegate.bins != bins;
}
