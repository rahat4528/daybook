import 'dart:async';
import 'package:flutter/foundation.dart';
import '../models/day_page.dart';
import '../models/focus_session.dart';
import '../models/journal_entry.dart';
import '../../data/repositories/entries_repository.dart';

class FocusService extends ChangeNotifier {
  FocusState _state = FocusState.idle;
  int _targetSeconds = 25 * 60;
  int _secondsRemaining = 25 * 60;
  int _interruptions = 0;
  String? _currentTaskId;
  String _currentTaskTitle = 'General Deep Work';
  String? _currentAreaId;
  FocusSoundscape _soundscape = FocusSoundscape.silence;
  Timer? _timer;
  DateTime? _sessionStartedAt;
  final List<FocusSession> _sessions = [];

  // Flip-to-Focus settings
  bool isFlipToFocusEnabled = true;
  bool _isFaceDown = false;

  /// Optional hook invoked when a session completes (wired to Part 17 Time Tracking).
  void Function(FocusSession session)? onSessionCompleted;

  FocusState get state => _state;
  int get targetSeconds => _targetSeconds;
  int get secondsRemaining => _secondsRemaining;
  int get interruptions => _interruptions;
  String? get currentTaskId => _currentTaskId;
  String get currentTaskTitle => _currentTaskTitle;
  String? get currentAreaId => _currentAreaId;
  List<FocusSession> get sessions => List.unmodifiable(_sessions);
  FocusSoundscape get soundscape => _soundscape;
  bool get isFaceDown => _isFaceDown;
  int get totalFocusMinutesToday => (_targetSeconds - _secondsRemaining) ~/ 60;

  double get progressFraction {
    if (_targetSeconds == 0) return 0.0;
    return 1.0 - (_secondsRemaining / _targetSeconds);
  }

  String get timeFormatted {
    final m = (_secondsRemaining ~/ 60).toString().padLeft(2, '0');
    final s = (_secondsRemaining % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  void configureSession({
    String? taskId,
    String? taskTitle,
    String? areaId,
    int targetMinutes = 25,
    FocusSoundscape soundscape = FocusSoundscape.silence,
  }) {
    if (_state == FocusState.running) return;
    _currentTaskId = taskId;
    _currentTaskTitle = taskTitle ?? 'General Deep Work';
    _currentAreaId = areaId;
    _targetSeconds = targetMinutes * 60;
    _secondsRemaining = _targetSeconds;
    _soundscape = soundscape;
    _interruptions = 0;
    notifyListeners();
  }

  void restoreSession(FocusSession session) {
    final existingIdx = _sessions.indexWhere((s) => s.id == session.id);
    if (existingIdx >= 0) {
      _sessions[existingIdx] = session;
    } else {
      _sessions.add(session);
    }
    notifyListeners();
  }

  void replaceAllSessions(List<FocusSession> items) {
    _sessions
      ..clear()
      ..addAll(items);
    notifyListeners();
  }

  bool updateSessionArea(String sessionId, String? areaId) {
    final idx = _sessions.indexWhere((s) => s.id == sessionId);
    if (idx == -1) return false;
    final current = _sessions[idx];
    _sessions[idx] = areaId == null
        ? current.copyWith(clearAreaId: true)
        : current.copyWith(areaId: areaId);
    notifyListeners();
    return true;
  }

  void setSoundscape(FocusSoundscape soundscape) {
    _soundscape = soundscape;
    notifyListeners();
  }

  void start() {
    if (_state == FocusState.running) return;
    _state = FocusState.running;
    _sessionStartedAt ??= DateTime.now();

    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_secondsRemaining > 0) {
        _secondsRemaining--;
        notifyListeners();
      } else {
        _timer?.cancel();
        _state = FocusState.completed;
        notifyListeners();
      }
    });
    notifyListeners();
  }

  void pause() {
    if (_state != FocusState.running) return;
    _timer?.cancel();
    _state = FocusState.paused;
    _interruptions++;
    notifyListeners();
  }

  void resume() {
    if (_state == FocusState.paused) {
      start();
    }
  }

  void reset() {
    _timer?.cancel();
    _state = FocusState.idle;
    _secondsRemaining = _targetSeconds;
    _interruptions = 0;
    _sessionStartedAt = null;
    notifyListeners();
  }

  /// Completes the session and writes it into the single event log.
  FocusSession completeSession({required EntriesRepository entriesRepo}) {
    _timer?.cancel();
    _state = FocusState.completed;

    final actualMins = (_targetSeconds - _secondsRemaining) ~/ 60;
    final dayKey = DayPageModel.formatDayKey(DateTime.now());

    final session = FocusSession(
      id: 'focus_${DateTime.now().microsecondsSinceEpoch}',
      taskId: _currentTaskId,
      taskTitle: _currentTaskTitle,
      targetMinutes: _targetSeconds ~/ 60,
      actualMinutes: actualMins > 0 ? actualMins : 1,
      interruptions: _interruptions,
      soundscape: _soundscape,
      wasCompleted: _secondsRemaining == 0,
      dayKey: dayKey,
      areaId: _currentAreaId,
      startedAt: _sessionStartedAt ?? DateTime.now(),
      endedAt: DateTime.now(),
    );

    _sessions.add(session);

    entriesRepo.insertEntry(JournalEntry(
      id: 'entry_focus_${session.id}',
      type: EntryType.focusSession,
      ts: DateTime.now(),
      payload: {
        'sessionId': session.id,
        'taskId': session.taskId,
        'taskTitle': session.taskTitle,
        'actualMinutes': session.actualMinutes,
        'interruptions': session.interruptions,
        'qualityScore': session.qualityScore,
        if (_currentAreaId != null) 'area_id': _currentAreaId,
      },
      dayKey: dayKey,
      source: 'focus_zone',
    ));

    onSessionCompleted?.call(session);
    notifyListeners();
    return session;
  }

  /// Evaluates accelerometer coordinates for the "Flip-to-Focus" feature.
  /// When z < -8.5 m/s² and |x| < 3.0 and |y| < 3.0, the phone is resting face down.
  bool evaluateAccelerometer({
    required double x,
    required double y,
    required double z,
  }) {
    if (!isFlipToFocusEnabled) return false;

    final faceDown = z < -8.5 && x.abs() < 3.0 && y.abs() < 3.0;
    if (faceDown != _isFaceDown) {
      _isFaceDown = faceDown;
      if (_isFaceDown && (_state == FocusState.idle || _state == FocusState.paused)) {
        // Flipping phone face down automatically begins/resumes deep focus
        start();
      } else if (!_isFaceDown && _state == FocusState.running) {
        // Picking up the phone pauses the timer and logs an interruption
        pause();
      }
      notifyListeners();
    }
    return _isFaceDown;
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
