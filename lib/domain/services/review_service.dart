import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../data/repositories/entries_repository.dart';
import '../../data/repositories/review_repository_port.dart';
import '../models/day_page.dart';
import '../models/journal_entry.dart';
import '../models/review_models.dart';
import 'area_service.dart';
import 'coach_safety_service.dart';
import 'decision_calibration.dart';
import 'habit_service.dart';
import 'insights_service.dart';
import 'time_tracking_service.dart';
import 'week_calendar.dart';

/// Prefilled offline review metrics pulled from real app services.
class ReviewDraftSummary {
  final ReviewPeriod period;
  final String periodKey;
  final DateTime windowStart;
  final DateTime windowEnd;
  final double? dayScoreAvg;
  final double? dayScoreTrendDelta;
  final double? balanceIndex;
  final String calibrationInsight;
  final String habitsSummary;

  const ReviewDraftSummary({
    required this.period,
    required this.periodKey,
    required this.windowStart,
    required this.windowEnd,
    this.dayScoreAvg,
    this.dayScoreTrendDelta,
    this.balanceIndex,
    required this.calibrationInsight,
    required this.habitsSummary,
  });
}

/// Orchestrates Part 19 Reviews (offline + Book page), Life Chapters (+ PDF export),
/// Decision Journal + Calibration, and experimental AI Coach gating.
class ReviewService {
  static int _idCounter = 0;

  final ReviewRepositoryPort repository;
  final EntriesRepository entriesRepository;
  final InsightsService insightsService;
  final AreaService areaService;
  final TimeTrackingService timeTrackingService;
  final HabitService habitService;
  final void Function()? onChanged;

  ReviewService({
    required this.repository,
    required this.entriesRepository,
    required this.insightsService,
    required this.areaService,
    required this.timeTrackingService,
    required this.habitService,
    this.onChanged,
  });

  bool get aiCoachEnabled => repository.aiCoachEnabled;

  void setAiCoachEnabled(bool enabled) {
    repository.aiCoachEnabled = enabled;
    onChanged?.call();
  }

  List<ReviewRecord> getReviews({ReviewPeriod? period}) =>
      repository.getReviews(period: period);
  List<ReviewAnswer> getAnswers(String reviewId) =>
      repository.getAnswersForReview(reviewId);
  List<LifeChapter> getChapters() => repository.getChapters();
  List<DecisionRecord> getDecisions() => repository.getDecisions();
  List<DecisionReview> getDecisionReviews() => repository.getDecisionReviews();
  DecisionReview? getReviewForDecision(String decisionId) =>
      repository.getReviewForDecision(decisionId);

  /// Computes window bounds for Weekly, Monthly, or Quarterly review.
  ({DateTime start, DateTime end, String key}) windowFor(
    ReviewPeriod period,
    DateTime referenceDate,
  ) {
    switch (period) {
      case ReviewPeriod.weekly:
        final ws = WeekCalendar.weekStartFor(referenceDate, areaService.weekStartDay);
        final we = WeekCalendar.weekEndFor(referenceDate, areaService.weekStartDay);
        return (
          start: ws,
          end: we,
          key: WeekCalendar.weekKeyFor(referenceDate, areaService.weekStartDay),
        );
      case ReviewPeriod.monthly:
        final start = DateTime(referenceDate.year, referenceDate.month, 1);
        final end = DateTime(referenceDate.year, referenceDate.month + 1, 0, 23, 59, 59, 999);
        final key =
            '${referenceDate.year}-${referenceDate.month.toString().padLeft(2, '0')}';
        return (start: start, end: end, key: key);
      case ReviewPeriod.quarterly:
        final q = ((referenceDate.month - 1) ~/ 3) + 1;
        final startMonth = (q - 1) * 3 + 1;
        final start = DateTime(referenceDate.year, startMonth, 1);
        final end = DateTime(referenceDate.year, startMonth + 3, 0, 23, 59, 59, 999);
        return (start: start, end: end, key: '${referenceDate.year}-Q$q');
    }
  }

  /// Generates an offline prefilled summary from Day Scores, Balance Wheel,
  /// Estimate Calibration, and Habits for [period].
  ReviewDraftSummary buildDraftSummary({
    required ReviewPeriod period,
    DateTime? referenceDate,
    bool isBangla = false,
  }) {
    final now = referenceDate ?? DateTime.now();
    final win = windowFor(period, now);

    // Day Score average & trend delta (first half vs second half of window).
    final totalDays = win.end.difference(win.start).inDays + 1;
    final sampleDays = totalDays.clamp(1, 31);
    final scores = <int>[];
    for (int i = 0; i < sampleDays; i++) {
      final d = DateTime(win.start.year, win.start.month, win.start.day + i);
      if (d.isAfter(now)) break;
      final key = DayPageModel.formatDayKey(d);
      final dayEntries = entriesRepository.getEntriesForDay(key);
      if (dayEntries.isEmpty) continue;
      scores.add(insightsService.computeDayScore(dayKey: key).totalScore);
    }

    double? avg;
    double? delta;
    if (scores.isNotEmpty) {
      avg = scores.reduce((a, b) => a + b) / scores.length;
      if (scores.length >= 2) {
        final mid = scores.length ~/ 2;
        final firstAvg =
            scores.sublist(0, mid).reduce((a, b) => a + b) / mid;
        final secondAvg =
            scores.sublist(mid).reduce((a, b) => a + b) / (scores.length - mid);
        delta = secondAvg - firstAvg;
      }
    }

    final balance = areaService.computeWeeklyReport(referenceDate: now);
    final mape = timeTrackingService.evaluateMape();
    final calInsight = mape.isMeasured
        ? (isBangla
            ? 'MAPE: ${mape.mapeBeforePercent!.toStringAsFixed(1)}% → ${mape.mapeAfterPercent!.toStringAsFixed(1)}% (n=${mape.sampleSize})'
            : 'MAPE: ${mape.mapeBeforePercent!.toStringAsFixed(1)}% → ${mape.mapeAfterPercent!.toStringAsFixed(1)}% (n=${mape.sampleSize})')
        : (isBangla
            ? 'ক্যালিব্রেশন: এখনো পরিমাপ করা হয়নি (ন্যূনতম ৮টি ট্র্যাক করা কাজ প্রয়োজন)'
            : 'Calibration: not measured yet (needs ≥8 tracked completed tasks)');

    final habits = habitService.habits;
    final totalStreak = habits.fold<int>(0, (s, h) => s + h.currentStreak);
    final habitsSummary = habits.isEmpty
        ? (isBangla ? 'কোনো অভ্যাস নেই' : 'No habits tracked')
        : (isBangla
            ? '${habits.length}টি অভ্যাস • মোট স্ট্রিক: $totalStreak দিন'
            : '${habits.length} habits • combined streak: $totalStreak days');

    return ReviewDraftSummary(
      period: period,
      periodKey: win.key,
      windowStart: win.start,
      windowEnd: win.end,
      dayScoreAvg: avg,
      dayScoreTrendDelta: delta,
      balanceIndex: balance.balanceIndex,
      calibrationInsight: calInsight,
      habitsSummary: habitsSummary,
    );
  }

  /// Saves a review + template answers and writes a period summary Page into the Book.
  ReviewRecord saveReview({
    required ReviewPeriod period,
    required ReviewTemplate template,
    required Map<String, String> answersByKey,
    String wins = '',
    String misses = '',
    List<String> nextPriorities = const [],
    DateTime? referenceDate,
    bool isBangla = false,
  }) {
    final now = referenceDate ?? DateTime.now();
    final draft = buildDraftSummary(
      period: period,
      referenceDate: now,
      isBangla: isBangla,
    );
    final reviewId = 'rev_${period.value}_${draft.periodKey}_${++_idCounter}';
    final entryId = 'entry_rev_${period.value}_${draft.periodKey}';
    final top3 = nextPriorities
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .take(3)
        .toList();

    final record = ReviewRecord(
      id: reviewId,
      period: period,
      periodKey: draft.periodKey,
      template: template,
      windowStart: draft.windowStart,
      windowEnd: draft.windowEnd,
      dayScoreAvg: draft.dayScoreAvg,
      dayScoreTrendDelta: draft.dayScoreTrendDelta,
      balanceIndex: draft.balanceIndex,
      calibrationInsight: draft.calibrationInsight,
      habitsSummary: draft.habitsSummary,
      wins: wins.trim(),
      misses: misses.trim(),
      nextPriorities: top3,
      entryId: entryId,
      createdAt: now,
    );

    final answers = template.prompts
        .map((p) => ReviewAnswer(
              id: 'ra_${reviewId}_${p.key}',
              reviewId: reviewId,
              promptKey: p.key,
              promptLabel: isBangla ? p.labelBn : p.labelEn,
              answerText: (answersByKey[p.key] ?? '').trim(),
            ))
        .toList();

    repository.saveReview(record, answers);

    entriesRepository.insertEntry(
      JournalEntry(
        id: entryId,
        type: EntryType.manualNote,
        ts: now,
        dayKey: DayPageModel.formatDayKey(now),
        source: 'reviews',
        payload: {
          'action': 'period_review',
          'period': period.value,
          'period_key': draft.periodKey,
          'title': '${period.label(isBangla: isBangla)} Review — ${draft.periodKey}',
          'note': top3.isEmpty
              ? (wins.trim().isNotEmpty ? wins.trim() : draft.habitsSummary)
              : 'Top priorities: ${top3.join(" • ")}',
          'review_id': reviewId,
        },
      ),
    );

    onChanged?.call();
    return record;
  }

  // --- Life Chapters & PDF Export ---

  LifeChapter saveChapter({
    String? id,
    required String title,
    String subtitle = '',
    required DateTime startDate,
    DateTime? endDate,
    List<String> goals = const [],
    List<String> photoPaths = const [],
    String summary = '',
  }) {
    final chapter = LifeChapter(
      id: id ?? 'chap_${DateTime.now().microsecondsSinceEpoch}_${++_idCounter}',
      title: title.trim(),
      subtitle: subtitle.trim(),
      startDate: startDate,
      endDate: endDate,
      goals: goals.map((g) => g.trim()).where((g) => g.isNotEmpty).toList(),
      photoPaths: photoPaths.map((p) => p.trim()).where((p) => p.isNotEmpty).toList(),
      summary: summary.trim(),
      createdAt: DateTime.now(),
    );
    repository.saveChapter(chapter);
    onChanged?.call();
    return chapter;
  }

  void deleteChapter(String id) {
    repository.deleteChapter(id);
    onChanged?.call();
  }

  /// Exports a [LifeChapter] as a styled A4 PDF in OLED black/lime (or print B&W).
  Future<Uint8List> exportChapterPdf(
    LifeChapter chapter, {
    bool blackOnWhite = false,
  }) async {
    final doc = pw.Document();
    final bg = blackOnWhite ? PdfColors.white : const PdfColor.fromInt(0xFF000000);
    final fg = blackOnWhite ? PdfColors.black : PdfColors.white;
    final sub = blackOnWhite
        ? const PdfColor.fromInt(0xFF555555)
        : const PdfColor.fromInt(0xFFA3A3A3);
    final accent = blackOnWhite ? PdfColors.black : const PdfColor.fromInt(0xFFB6FF00);
    final border = blackOnWhite
        ? const PdfColor.fromInt(0xFFCCCCCC)
        : const PdfColor.fromInt(0xFF262626);
    final df = DateFormat('yyyy-MM-dd');
    final dateRange = chapter.endDate != null
        ? '${df.format(chapter.startDate)} — ${df.format(chapter.endDate!)}'
        : '${df.format(chapter.startDate)} — Present';

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(36),
        build: (context) => pw.Container(
          color: bg,
          padding: const pw.EdgeInsets.all(28),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: pw.BoxDecoration(
                  border: pw.Border.all(color: accent, width: 1.5),
                ),
                child: pw.Text(
                  'DAYBOOK • LIFE CHAPTER',
                  style: pw.TextStyle(color: accent, fontSize: 10, fontWeight: pw.FontWeight.bold),
                ),
              ),
              pw.SizedBox(height: 28),
              pw.Text(
                chapter.title,
                style: pw.TextStyle(color: fg, fontSize: 28, fontWeight: pw.FontWeight.bold),
              ),
              if (chapter.subtitle.isNotEmpty) ...[
                pw.SizedBox(height: 6),
                pw.Text(chapter.subtitle, style: pw.TextStyle(color: sub, fontSize: 14)),
              ],
              pw.SizedBox(height: 8),
              pw.Text(dateRange, style: pw.TextStyle(color: accent, fontSize: 12)),
              pw.SizedBox(height: 24),
              pw.Container(
                width: double.infinity,
                padding: const pw.EdgeInsets.all(14),
                decoration: pw.BoxDecoration(border: pw.Border.all(color: border)),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'CHAPTER GOALS',
                      style: pw.TextStyle(color: accent, fontSize: 11, fontWeight: pw.FontWeight.bold),
                    ),
                    pw.SizedBox(height: 8),
                    if (chapter.goals.isEmpty)
                      pw.Text('No goals recorded.', style: pw.TextStyle(color: sub, fontSize: 11))
                    else
                      ...chapter.goals.map(
                        (g) => pw.Padding(
                          padding: const pw.EdgeInsets.only(bottom: 4),
                          child: pw.Text('• $g', style: pw.TextStyle(color: fg, fontSize: 12)),
                        ),
                      ),
                  ],
                ),
              ),
              pw.SizedBox(height: 16),
              if (chapter.photoPaths.isNotEmpty) ...[
                pw.Text(
                  'KEY PHOTO REFERENCES (${chapter.photoPaths.length})',
                  style: pw.TextStyle(color: accent, fontSize: 11, fontWeight: pw.FontWeight.bold),
                ),
                pw.SizedBox(height: 6),
                ...chapter.photoPaths.map(
                  (p) => pw.Text('• $p', style: pw.TextStyle(color: sub, fontSize: 10)),
                ),
                pw.SizedBox(height: 16),
              ],
              pw.Text(
                'SUMMARY',
                style: pw.TextStyle(color: accent, fontSize: 11, fontWeight: pw.FontWeight.bold),
              ),
              pw.SizedBox(height: 8),
              pw.Text(
                chapter.summary.isNotEmpty ? chapter.summary : 'No summary written yet.',
                style: pw.TextStyle(color: fg, fontSize: 12, lineSpacing: 4),
              ),
            ],
          ),
        ),
      ),
    );
    return doc.save();
  }

  // --- Decision Journal & Calibration ---

  DecisionRecord addDecision({
    required String title,
    String context = '',
    List<String> optionsConsidered = const [],
    required String expectedOutcome,
    required int confidence,
    required DateTime reviewDate,
    String? areaId,
  }) {
    final record = DecisionRecord(
      id: 'dec_${DateTime.now().microsecondsSinceEpoch}_${++_idCounter}',
      title: title.trim(),
      context: context.trim(),
      optionsConsidered: optionsConsidered
          .map((o) => o.trim())
          .where((o) => o.isNotEmpty)
          .toList(),
      expectedOutcome: expectedOutcome.trim(),
      confidence: confidence.clamp(0, 100),
      reviewDate: reviewDate,
      areaId: areaId,
      createdAt: DateTime.now(),
    );
    repository.saveDecision(record);
    onChanged?.call();
    return record;
  }

  List<DecisionRecord> dueDecisions([DateTime? now]) {
    final ref = now ?? DateTime.now();
    return repository
        .getDecisions()
        .where((d) =>
            repository.getReviewForDecision(d.id) == null &&
            !d.reviewDate.isAfter(ref))
        .toList();
  }

  DecisionReview recordDecisionOutcome({
    required String decisionId,
    required String actualOutcome,
    required double outcomeScore,
    String lessons = '',
    DateTime? reviewedAt,
  }) {
    final rev = DecisionReview(
      id: 'decr_${decisionId}_${++_idCounter}',
      decisionId: decisionId,
      actualOutcome: actualOutcome.trim(),
      outcomeScore: outcomeScore.clamp(0.0, 1.0),
      lessons: lessons.trim(),
      reviewedAt: reviewedAt ?? DateTime.now(),
    );
    repository.saveDecisionReview(rev);
    onChanged?.call();
    return rev;
  }

  DecisionCalibrationReport computeDecisionCalibration() =>
      DecisionCalibrationCalculator.compute(
        decisions: repository.getDecisions(),
        reviews: repository.getDecisionReviews(),
      );

  // --- Experimental AI Coach (Redacted Context + Safety Gated) ---

  String buildRedactedCoachContext({DateTime? now, bool isBangla = false}) {
    final draft = buildDraftSummary(
      period: ReviewPeriod.weekly,
      referenceDate: now,
      isBangla: isBangla,
    );
    final raw = StringBuffer()
      ..writeln('Week: ${draft.periodKey}')
      ..writeln('Day score avg: ${draft.dayScoreAvg?.toStringAsFixed(0) ?? "N/A"}')
      ..writeln('Balance index: ${draft.balanceIndex != null ? "${(draft.balanceIndex! * 100).round()}%" : "N/A"}')
      ..writeln(draft.calibrationInsight)
      ..writeln(draft.habitsSummary);
    final latestReview = repository.getReviews().isNotEmpty ? repository.getReviews().first : null;
    if (latestReview != null && latestReview.nextPriorities.isNotEmpty) {
      raw.writeln('Priorities: ${latestReview.nextPriorities.join(", ")}');
    }
    return CoachSafetyService.redactContext(raw.toString());
  }

  CoachTurnResponse askCoach(String prompt, {bool isBangla = false, DateTime? now}) {
    final context = buildRedactedCoachContext(now: now, isBangla: isBangla);
    return CoachSafetyService.respond(
      userPrompt: prompt,
      rawContextSummary: context,
      isBangla: isBangla,
    );
  }
}
