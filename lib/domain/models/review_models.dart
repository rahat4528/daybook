import 'package:flutter/foundation.dart';

enum ReviewPeriod {
  weekly('weekly'),
  monthly('monthly'),
  quarterly('quarterly');

  final String value;
  const ReviewPeriod(this.value);

  static ReviewPeriod fromString(String? raw) => ReviewPeriod.values.firstWhere(
        (e) => e.value == raw,
        orElse: () => ReviewPeriod.weekly,
      );

  String label({bool isBangla = false}) {
    switch (this) {
      case ReviewPeriod.weekly:
        return isBangla ? 'সাপ্তাহিক' : 'Weekly';
      case ReviewPeriod.monthly:
        return isBangla ? 'মাসিক' : 'Monthly';
      case ReviewPeriod.quarterly:
        return isBangla ? 'ত্রৈমাসিক' : 'Quarterly';
    }
  }
}

enum ReviewTemplate {
  startStopContinue('start_stop_continue'),
  winsLessons('wins_lessons');

  final String value;
  const ReviewTemplate(this.value);

  static ReviewTemplate fromString(String? raw) => ReviewTemplate.values.firstWhere(
        (e) => e.value == raw,
        orElse: () => ReviewTemplate.startStopContinue,
      );

  String label({bool isBangla = false}) {
    switch (this) {
      case ReviewTemplate.startStopContinue:
        return isBangla ? 'শুরু / বন্ধ / চালিয়ে যান' : 'Start / Stop / Continue';
      case ReviewTemplate.winsLessons:
        return isBangla ? 'সাফল্য / শিক্ষা' : 'Wins / Lessons';
    }
  }

  List<({String key, String labelEn, String labelBn})> get prompts {
    switch (this) {
      case ReviewTemplate.startStopContinue:
        return const [
          (key: 'start', labelEn: 'Start doing', labelBn: 'নতুন কী শুরু করব'),
          (key: 'stop', labelEn: 'Stop doing', labelBn: 'কী বন্ধ করব'),
          (key: 'continue', labelEn: 'Continue doing', labelBn: 'কী চালিয়ে যাব'),
        ];
      case ReviewTemplate.winsLessons:
        return const [
          (key: 'wins', labelEn: 'Key wins', labelBn: 'প্রধান সাফল্যসমূহ'),
          (key: 'lessons', labelEn: 'Lessons learned', labelBn: 'গুরুত্বপূর্ণ শিক্ষা'),
        ];
    }
  }
}

/// Persisted periodic review (`reviews` table).
@immutable
class ReviewRecord {
  final String id;
  final ReviewPeriod period;
  final String periodKey;
  final ReviewTemplate template;
  final DateTime windowStart;
  final DateTime windowEnd;
  final double? dayScoreAvg;
  final double? dayScoreTrendDelta;
  final double? balanceIndex;
  final String calibrationInsight;
  final String habitsSummary;
  final String wins;
  final String misses;
  final List<String> nextPriorities; // Max 3
  final String? entryId;
  final DateTime createdAt;

  const ReviewRecord({
    required this.id,
    required this.period,
    required this.periodKey,
    required this.template,
    required this.windowStart,
    required this.windowEnd,
    this.dayScoreAvg,
    this.dayScoreTrendDelta,
    this.balanceIndex,
    this.calibrationInsight = '',
    this.habitsSummary = '',
    this.wins = '',
    this.misses = '',
    this.nextPriorities = const [],
    this.entryId,
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'period': period.value,
        'periodKey': periodKey,
        'template': template.value,
        'windowStart': windowStart.toIso8601String(),
        'windowEnd': windowEnd.toIso8601String(),
        'dayScoreAvg': dayScoreAvg,
        'dayScoreTrendDelta': dayScoreTrendDelta,
        'balanceIndex': balanceIndex,
        'calibrationInsight': calibrationInsight,
        'habitsSummary': habitsSummary,
        'wins': wins,
        'misses': misses,
        'nextPriorities': nextPriorities,
        'entryId': entryId,
        'createdAt': createdAt.toIso8601String(),
      };

  factory ReviewRecord.fromJson(Map<String, dynamic> json) => ReviewRecord(
        id: json['id'] as String,
        period: ReviewPeriod.fromString(json['period'] as String?),
        periodKey: json['periodKey'] as String? ?? '',
        template: ReviewTemplate.fromString(json['template'] as String?),
        windowStart: DateTime.parse(json['windowStart'] as String),
        windowEnd: DateTime.parse(json['windowEnd'] as String),
        dayScoreAvg: (json['dayScoreAvg'] as num?)?.toDouble(),
        dayScoreTrendDelta: (json['dayScoreTrendDelta'] as num?)?.toDouble(),
        balanceIndex: (json['balanceIndex'] as num?)?.toDouble(),
        calibrationInsight: json['calibrationInsight'] as String? ?? '',
        habitsSummary: json['habitsSummary'] as String? ?? '',
        wins: json['wins'] as String? ?? '',
        misses: json['misses'] as String? ?? '',
        nextPriorities: (json['nextPriorities'] as List?)
                ?.map((e) => e.toString())
                .toList() ??
            const [],
        entryId: json['entryId'] as String?,
        createdAt: DateTime.parse(json['createdAt'] as String),
      );
}

/// Template prompt answer (`review_answers` table).
@immutable
class ReviewAnswer {
  final String id;
  final String reviewId;
  final String promptKey;
  final String promptLabel;
  final String answerText;

  const ReviewAnswer({
    required this.id,
    required this.reviewId,
    required this.promptKey,
    required this.promptLabel,
    required this.answerText,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'reviewId': reviewId,
        'promptKey': promptKey,
        'promptLabel': promptLabel,
        'answerText': answerText,
      };

  factory ReviewAnswer.fromJson(Map<String, dynamic> json) => ReviewAnswer(
        id: json['id'] as String,
        reviewId: json['reviewId'] as String,
        promptKey: json['promptKey'] as String,
        promptLabel: json['promptLabel'] as String? ?? '',
        answerText: json['answerText'] as String? ?? '',
      );
}

/// User-named Life Chapter era (`chapters` table), exportable as PDF.
@immutable
class LifeChapter {
  final String id;
  final String title;
  final String subtitle;
  final String coverIconKey;
  final DateTime startDate;
  final DateTime? endDate;
  final List<String> goals;
  final List<String> photoPaths;
  final String summary;
  final DateTime createdAt;

  const LifeChapter({
    required this.id,
    required this.title,
    this.subtitle = '',
    this.coverIconKey = 'auto_stories',
    required this.startDate,
    this.endDate,
    this.goals = const [],
    this.photoPaths = const [],
    this.summary = '',
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'subtitle': subtitle,
        'coverIconKey': coverIconKey,
        'startDate': startDate.toIso8601String(),
        'endDate': endDate?.toIso8601String(),
        'goals': goals,
        'photoPaths': photoPaths,
        'summary': summary,
        'createdAt': createdAt.toIso8601String(),
      };

  factory LifeChapter.fromJson(Map<String, dynamic> json) => LifeChapter(
        id: json['id'] as String,
        title: json['title'] as String,
        subtitle: json['subtitle'] as String? ?? '',
        coverIconKey: json['coverIconKey'] as String? ?? 'auto_stories',
        startDate: DateTime.parse(json['startDate'] as String),
        endDate: json['endDate'] != null
            ? DateTime.parse(json['endDate'] as String)
            : null,
        goals: (json['goals'] as List?)?.map((e) => e.toString()).toList() ?? const [],
        photoPaths:
            (json['photoPaths'] as List?)?.map((e) => e.toString()).toList() ?? const [],
        summary: json['summary'] as String? ?? '',
        createdAt: DateTime.parse(json['createdAt'] as String),
      );
}

/// Decision journal record (`decisions` table).
@immutable
class DecisionRecord {
  final String id;
  final String title;
  final String context;
  final List<String> optionsConsidered;
  final String expectedOutcome;
  final int confidence; // 0..100
  final DateTime reviewDate;
  final String? areaId;
  final DateTime createdAt;

  const DecisionRecord({
    required this.id,
    required this.title,
    this.context = '',
    this.optionsConsidered = const [],
    required this.expectedOutcome,
    required this.confidence,
    required this.reviewDate,
    this.areaId,
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'context': context,
        'optionsConsidered': optionsConsidered,
        'expectedOutcome': expectedOutcome,
        'confidence': confidence,
        'reviewDate': reviewDate.toIso8601String(),
        'areaId': areaId,
        'createdAt': createdAt.toIso8601String(),
      };

  factory DecisionRecord.fromJson(Map<String, dynamic> json) => DecisionRecord(
        id: json['id'] as String,
        title: json['title'] as String,
        context: json['context'] as String? ?? '',
        optionsConsidered: (json['optionsConsidered'] as List?)
                ?.map((e) => e.toString())
                .toList() ??
            const [],
        expectedOutcome: json['expectedOutcome'] as String? ?? '',
        confidence: ((json['confidence'] as num?)?.toInt() ?? 50).clamp(0, 100),
        reviewDate: DateTime.parse(json['reviewDate'] as String),
        areaId: json['areaId'] as String?,
        createdAt: DateTime.parse(json['createdAt'] as String),
      );
}

/// Recorded outcome review for a [DecisionRecord] (`decision_reviews` table).
@immutable
class DecisionReview {
  final String id;
  final String decisionId;
  final String actualOutcome;
  final double outcomeScore; // 0.0 (did not happen), 0.5 (partial), 1.0 (happened)
  final String lessons;
  final DateTime reviewedAt;

  const DecisionReview({
    required this.id,
    required this.decisionId,
    required this.actualOutcome,
    required this.outcomeScore,
    this.lessons = '',
    required this.reviewedAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'decisionId': decisionId,
        'actualOutcome': actualOutcome,
        'outcomeScore': outcomeScore,
        'lessons': lessons,
        'reviewedAt': reviewedAt.toIso8601String(),
      };

  factory DecisionReview.fromJson(Map<String, dynamic> json) => DecisionReview(
        id: json['id'] as String,
        decisionId: json['decisionId'] as String,
        actualOutcome: json['actualOutcome'] as String? ?? '',
        outcomeScore: ((json['outcomeScore'] as num?)?.toDouble() ?? 0.5).clamp(0.0, 1.0),
        lessons: json['lessons'] as String? ?? '',
        reviewedAt: DateTime.parse(json['reviewedAt'] as String),
      );
}

@immutable
class CalibrationBin {
  final String label;
  final double binCenterPercent;
  final double avgConfidencePercent;
  final double avgOutcomePercent;
  final int count;

  const CalibrationBin({
    required this.label,
    required this.binCenterPercent,
    required this.avgConfidencePercent,
    required this.avgOutcomePercent,
    required this.count,
  });
}

@immutable
class DecisionCalibrationReport {
  final int sampleCount;
  final double? brierScore; // 0.0 perfect, 1.0 worst
  final double? meanConfidencePercent;
  final double? meanOutcomePercent;
  final double? overconfidenceBiasPercent; // positive = overconfident
  final List<CalibrationBin> bins;

  const DecisionCalibrationReport({
    required this.sampleCount,
    this.brierScore,
    this.meanConfidencePercent,
    this.meanOutcomePercent,
    this.overconfidenceBiasPercent,
    this.bins = const [],
  });

  const DecisionCalibrationReport.empty()
      : sampleCount = 0,
        brierScore = null,
        meanConfidencePercent = null,
        meanOutcomePercent = null,
        overconfidenceBiasPercent = null,
        bins = const [];
}

/// Verified helpline record bundled from official Bangladesh sources.
@immutable
class HelplineInfo {
  final String nameEn;
  final String nameBn;
  final String number;
  final String noteEn;
  final String noteBn;
  final String sourceUrl;

  const HelplineInfo({
    required this.nameEn,
    required this.nameBn,
    required this.number,
    required this.noteEn,
    required this.noteBn,
    required this.sourceUrl,
  });
}

enum CoachSafetyVerdict {
  safe,
  crisisSelfHarm,
  medicalOrLegalRefusal,
}

@immutable
class CoachTurnResponse {
  final CoachSafetyVerdict verdict;
  final String message;
  final List<HelplineInfo> helplines;
  final String redactedContext;

  const CoachTurnResponse({
    required this.verdict,
    required this.message,
    this.helplines = const [],
    this.redactedContext = '',
  });
}
