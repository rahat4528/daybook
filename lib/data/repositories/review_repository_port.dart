import '../../domain/models/review_models.dart';

/// Storage-agnostic port for Part 19 Reviews, Life Chapters, Decisions, and Coach flag.
abstract class ReviewRepositoryPort {
  List<ReviewRecord> getReviews({ReviewPeriod? period});
  void saveReview(ReviewRecord review, List<ReviewAnswer> answers);
  List<ReviewAnswer> getAnswersForReview(String reviewId);
  List<ReviewAnswer> getAllAnswers();
  void replaceAllReviews(List<ReviewRecord> reviews, List<ReviewAnswer> answers);

  List<LifeChapter> getChapters();
  void saveChapter(LifeChapter chapter);
  void deleteChapter(String id);
  void replaceAllChapters(List<LifeChapter> chapters);

  List<DecisionRecord> getDecisions();
  void saveDecision(DecisionRecord decision);
  void deleteDecision(String id);
  void replaceAllDecisions(List<DecisionRecord> decisions);

  List<DecisionReview> getDecisionReviews();
  DecisionReview? getReviewForDecision(String decisionId);
  void saveDecisionReview(DecisionReview review);
  void replaceAllDecisionReviews(List<DecisionReview> reviews);

  bool get aiCoachEnabled;
  set aiCoachEnabled(bool value);
}

class InMemoryReviewRepository implements ReviewRepositoryPort {
  final Map<String, ReviewRecord> _reviews = {};
  final List<ReviewAnswer> _answers = [];
  final Map<String, LifeChapter> _chapters = {};
  final Map<String, DecisionRecord> _decisions = {};
  final Map<String, DecisionReview> _decisionReviewsByDecisionId = {};
  bool _aiCoachEnabled;

  InMemoryReviewRepository({this._aiCoachEnabled = false});

  @override
  List<ReviewRecord> getReviews({ReviewPeriod? period}) {
    final items = period == null
        ? _reviews.values.toList()
        : _reviews.values.where((r) => r.period == period).toList();
    items.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return items;
  }

  @override
  void saveReview(ReviewRecord review, List<ReviewAnswer> answers) {
    _reviews[review.id] = review;
    _answers.removeWhere((a) => a.reviewId == review.id);
    _answers.addAll(answers);
  }

  @override
  List<ReviewAnswer> getAnswersForReview(String reviewId) =>
      _answers.where((a) => a.reviewId == reviewId).toList();

  @override
  List<ReviewAnswer> getAllAnswers() => List.unmodifiable(_answers);

  @override
  void replaceAllReviews(List<ReviewRecord> reviews, List<ReviewAnswer> answers) {
    _reviews
      ..clear()
      ..addEntries(reviews.map((r) => MapEntry(r.id, r)));
    _answers
      ..clear()
      ..addAll(answers);
  }

  @override
  List<LifeChapter> getChapters() => _chapters.values.toList()
    ..sort((a, b) => b.startDate.compareTo(a.startDate));

  @override
  void saveChapter(LifeChapter chapter) {
    _chapters[chapter.id] = chapter;
  }

  @override
  void deleteChapter(String id) {
    _chapters.remove(id);
  }

  @override
  void replaceAllChapters(List<LifeChapter> chapters) {
    _chapters
      ..clear()
      ..addEntries(chapters.map((c) => MapEntry(c.id, c)));
  }

  @override
  List<DecisionRecord> getDecisions() => _decisions.values.toList()
    ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  @override
  void saveDecision(DecisionRecord decision) {
    _decisions[decision.id] = decision;
  }

  @override
  void deleteDecision(String id) {
    _decisions.remove(id);
    _decisionReviewsByDecisionId.remove(id);
  }

  @override
  void replaceAllDecisions(List<DecisionRecord> decisions) {
    _decisions
      ..clear()
      ..addEntries(decisions.map((d) => MapEntry(d.id, d)));
  }

  @override
  List<DecisionReview> getDecisionReviews() =>
      _decisionReviewsByDecisionId.values.toList()
        ..sort((a, b) => b.reviewedAt.compareTo(a.reviewedAt));

  @override
  DecisionReview? getReviewForDecision(String decisionId) =>
      _decisionReviewsByDecisionId[decisionId];

  @override
  void saveDecisionReview(DecisionReview review) {
    _decisionReviewsByDecisionId[review.decisionId] = review;
  }

  @override
  void replaceAllDecisionReviews(List<DecisionReview> reviews) {
    _decisionReviewsByDecisionId
      ..clear()
      ..addEntries(reviews.map((r) => MapEntry(r.decisionId, r)));
  }

  @override
  bool get aiCoachEnabled => _aiCoachEnabled;

  @override
  set aiCoachEnabled(bool value) {
    _aiCoachEnabled = value;
  }
}
