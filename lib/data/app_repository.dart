import 'package:flutter/material.dart';
import '../core/enums/core_enums.dart';
import '../core/enums/task_priority.dart';
import '../domain/models/task_item.dart';
import '../domain/models/subtask_item.dart';
import '../domain/models/alarm_item.dart';
import '../domain/models/daily_plan_block.dart';
import '../domain/models/chat_and_memory.dart';
import '../domain/models/weather_and_briefing.dart';
import '../domain/services/task_service.dart';
import '../domain/services/memory_vault_service.dart';
import 'repositories/entries_repository.dart';
import 'repositories/tasks_and_goals_repository.dart';
import 'repositories/area_repository_port.dart';
import 'repositories/life_admin_repository_port.dart';
import 'repositories/mode_rule_repository_port.dart';
import 'repositories/place_repository_port.dart';
import 'repositories/review_repository_port.dart';
import 'repositories/routine_repository_port.dart';
import 'repositories/space_repository_port.dart';
import 'repositories/time_tracking_repository_port.dart';
import '../domain/models/automation_rule.dart';
import '../domain/models/accessibility_settings.dart';
import '../domain/models/habit_item.dart';
import '../domain/models/life_area.dart';
import '../domain/models/mode_model.dart';
import '../domain/models/on_device_ai_models.dart';
import '../domain/models/rich_note.dart';
import '../domain/services/area_service.dart';
import '../domain/services/hands_free_voice_service.dart';
import '../domain/services/health_connect_service.dart';
import '../domain/services/mode_service.dart';
import '../domain/services/life_admin_service.dart';
import '../domain/services/on_device_ai_service.dart';
import '../domain/services/rule_interpreter.dart';
import '../domain/services/vault_service.dart';
import '../domain/services/place_service.dart';
import '../domain/services/review_service.dart';
import '../domain/services/routine_service.dart';
import '../domain/services/time_tracking_service.dart';
import '../domain/services/week_calendar.dart';
import '../domain/services/inbox_service.dart';
import '../domain/services/habit_service.dart';
import '../domain/services/focus_service.dart';
import '../domain/services/wellness_service.dart';
import '../domain/services/assistant_tool_engine.dart';
import '../domain/services/ai_assistant_service.dart';
import '../domain/services/money_service.dart';
import '../domain/services/dhar_service.dart';
import '../domain/services/people_service.dart';
import '../domain/services/student_service.dart';
import '../domain/services/insights_service.dart';
import '../core/security/biometric_lock_service.dart';
import '../domain/models/money_transaction.dart';
import '../domain/models/dhar_record.dart';
import '../domain/models/person_item.dart';
import 'database/local_storage_service.dart';
import '../domain/services/trip_service.dart';
import '../domain/services/link_saver_service.dart';
import '../domain/services/habit_notification_service.dart';
import '../domain/services/nfc_routine_service.dart';
import '../domain/services/heart_rate_service.dart';

class AppRepository extends ChangeNotifier {
  final TaskService taskService = TaskService();
  final MemoryVaultService memoryVaultService = MemoryVaultService();
  final EntriesRepository entriesRepository = EntriesRepository();
  final TasksAndGoalsRepository tasksAndGoalsRepository = TasksAndGoalsRepository();
  final InboxService inboxService = InboxService();
  final HabitService habitService = HabitService();
  final FocusService focusService = FocusService();
  final WellnessService wellnessService = WellnessService();
  final MoneyService moneyService = MoneyService();
  final DharService dharService = DharService();
  final PeopleService peopleService = PeopleService();
  final StudentService studentService = StudentService();
  final BiometricLockService lockService = BiometricLockService();
  late final AreaRepositoryPort areaRepository;
  late final ModeRepositoryPort modeRepository;
  late final RuleRepositoryPort ruleRepository;
  late final LifeAdminRepositoryPort lifeAdminRepository;
  late final PlaceRepositoryPort placeRepository;
  late final ReviewRepositoryPort reviewRepository;
  late final RoutineRepositoryPort routineRepository;
  late final SpaceRepositoryPort spaceRepository;
  late final TimeTrackingRepositoryPort timeTrackingRepository;
  late final AppStateStorePort stateStore;
  late final AreaService areaService;
  late final ModeService modeService;
  late final RuleInterpreter ruleInterpreter;
  late final LifeAdminService lifeAdminService;
  late final VaultService vaultService;
  late final PlaceService placeService;
  late final ReviewService reviewService;
  late final RoutineService routineService;
  late final HandsFreeVoiceService handsFreeVoiceService;
  late final HealthConnectService healthConnectService;
  late final OnDeviceAiService onDeviceAiService;
  late final TimeTrackingService timeTrackingService;
  late final InsightsService insightsService;
  late final AssistantToolEngine assistantToolEngine;
  late final AIAssistantService aiAssistantService;
  late final TripService tripService;
  late final LinkSaverService linkSaverService;
  late final HabitNotificationService habitNotificationService;
  late final NfcRoutineService nfcRoutineService;
  late final HeartRateService heartRateService;

  final Map<String, RichNote> _notes = {};
  List<RichNote> get notes => _notes.values.toList();

  List<AlarmItem> alarms = [];
  List<DailyPlanBlock> planBlocks = [];
  List<ChatMessage> chatMessages = [];
  WeatherState weatherState = WeatherState(lastUpdated: DateTime.now());
  StorageLoadStatus? lastStorageStatus;

  // Settings
  bool isBangla = false;
  ThemeMode themeMode = ThemeMode.system;
  int wakeHour = 6;
  int wakeMinute = 30;
  int sleepHour = 23;
  int sleepMinute = 0;
  String selectedCity = 'Dhaka';
  AccessibilitySettings accessibilitySettings = const AccessibilitySettings();
  OnDeviceAiFlags onDeviceAiFlags = const OnDeviceAiFlags();

  AppRepository({
    AreaRepositoryPort? areaRepository,
    ModeRepositoryPort? modeRepository,
    RuleRepositoryPort? ruleRepository,
    LifeAdminRepositoryPort? lifeAdminRepository,
    PlaceRepositoryPort? placeRepository,
    ReviewRepositoryPort? reviewRepository,
    RoutineRepositoryPort? routineRepository,
    SpaceRepositoryPort? spaceRepository,
    TimeTrackingRepositoryPort? timeTrackingRepository,
    DndControllerPort? dndController,
    VaultSecureWindowPort? vaultSecureWindow,
    VaultService? vaultService,
    AppStateStorePort? stateStore,
    bool seedDemoData = true,
  }) {
    this.areaRepository = areaRepository ??
        InMemoryAreaRepository(
          weekStartDay: WeekCalendar.defaultWeekStartDayFallback('bn_BD'),
        );
    this.modeRepository = modeRepository ?? InMemoryModeRepository();
    this.ruleRepository = ruleRepository ?? InMemoryRuleRepository();
    this.lifeAdminRepository = lifeAdminRepository ?? InMemoryLifeAdminRepository();
    this.placeRepository = placeRepository ?? InMemoryPlaceRepository();
    this.reviewRepository = reviewRepository ?? InMemoryReviewRepository();
    this.routineRepository = routineRepository ?? InMemoryRoutineRepository();
    this.spaceRepository = spaceRepository ?? InMemorySpaceRepository();
    this.timeTrackingRepository =
        timeTrackingRepository ?? InMemoryTimeTrackingRepository();
    this.stateStore = stateStore ?? const LocalStorageService();

    areaService = AreaService(
      repository: this.areaRepository,
      taskService: taskService,
      habitService: habitService,
      tasksAndGoalsRepository: tasksAndGoalsRepository,
      focusService: focusService,
      moneyService: moneyService,
      entriesRepository: entriesRepository,
      notesReader: () => _notes.values.toList(),
      noteAreaUpdater: updateNoteArea,
      timeEntriesReader: () => this.timeTrackingRepository.getTimeEntries(),
      onChanged: notifyDataChanged,
    );
    timeTrackingService = TimeTrackingService(
      repository: this.timeTrackingRepository,
      taskService: taskService,
      areaRepository: this.areaRepository,
      onChanged: notifyDataChanged,
    );
    focusService.onSessionCompleted = (session) {
      timeTrackingService.recordFromFocusSession(session);
    };
    final placeSource = LocalPlaceEventSource(this.placeRepository);
    modeService = ModeService(
      repository: this.modeRepository,
      entriesRepository: entriesRepository,
      habitService: habitService,
      placeEventSource: placeSource,
      onChanged: notifyDataChanged,
      onModeSwitched: (modeId, source) {
        final now = DateTime.now();
        ruleInterpreter.dispatchEvent(
          RuleEvent(
            eventId: 'evt_mode_${now.microsecondsSinceEpoch}',
            type: RuleTriggerType.modeChanged,
            payload: {'mode_id': modeId, 'source': source},
            timestamp: now,
          ),
          RuleEvaluationSnapshot(
            now: now,
            activeModeId: modeId,
          ),
        );
      },
    );
    routineService = RoutineService(
      repository: this.routineRepository,
      entriesRepository: entriesRepository,
      onChanged: notifyDataChanged,
    );
    handsFreeVoiceService = HandsFreeVoiceService(
      taskService: taskService,
      entriesRepository: entriesRepository,
      alarmsReader: () => alarms,
      onChanged: notifyDataChanged,
    );
    healthConnectService = HealthConnectService(
      entriesRepository: entriesRepository,
      onChanged: notifyDataChanged,
    );
    onDeviceAiService = OnDeviceAiService(
      entriesRepository: entriesRepository,
      addNote: addNote,
    );
    ruleInterpreter = RuleInterpreter(
      ruleRepository: this.ruleRepository,
      modeService: modeService,
      taskService: taskService,
      focusService: focusService,
      entriesRepository: entriesRepository,
      placeEventSource: placeSource,
      routineRunner: LiveRoutineRunner(routineService),
      dndController: dndController,
      onChanged: notifyDataChanged,
    );
    lifeAdminService = LifeAdminService(
      repository: this.lifeAdminRepository,
      moneyService: moneyService,
      alarmsReader: () => alarms,
      alarmsWriter: updateAlarms,
      onChanged: notifyDataChanged,
    );
    this.vaultService = vaultService ??
        VaultService(
          secureWindow: vaultSecureWindow ?? const NoOpVaultSecureWindow(),
        );
    placeService = PlaceService(
      repository: this.placeRepository,
      entriesRepository: entriesRepository,
      modeService: modeService,
      ruleInterpreter: ruleInterpreter,
      onChanged: notifyDataChanged,
    );
    assistantToolEngine = AssistantToolEngine(appRepository: this);
    aiAssistantService = AIAssistantService(
      appRepository: this,
      toolEngine: assistantToolEngine,
    );
    insightsService = InsightsService(
      entriesRepo: entriesRepository,
      tasksRepo: tasksAndGoalsRepository,
      focusService: focusService,
      habitService: habitService,
    );
    reviewService = ReviewService(
      repository: this.reviewRepository,
      entriesRepository: entriesRepository,
      insightsService: insightsService,
      areaService: areaService,
      timeTrackingService: timeTrackingService,
      habitService: habitService,
      onChanged: notifyDataChanged,
    );
    tripService = TripService(entriesRepo: entriesRepository);
    linkSaverService = LinkSaverService(entriesRepo: entriesRepository);
    habitNotificationService = HabitNotificationService(
      habitService: habitService,
      entriesRepo: entriesRepository,
    );
    nfcRoutineService = NfcRoutineService(entriesRepo: entriesRepository);
    heartRateService = HeartRateService(entriesRepo: entriesRepository);
    if (seedDemoData) {
      _initializeSeedData();
    }
  }

  void addNote(RichNote note) {
    _notes[note.id] = note;
    notifyDataChanged();
  }

  void updateNoteArea(String noteId, String? areaId) {
    final existing = _notes[noteId];
    if (existing == null) return;
    _notes[noteId] = areaId == null
        ? existing.copyWith(clearAreaId: true)
        : existing.copyWith(areaId: areaId);
  }

  void replaceAllNotes(List<RichNote> items) {
    _notes
      ..clear()
      ..addEntries(items.map((n) => MapEntry(n.id, n)));
  }

  void toggleLanguage() {
    isBangla = !isBangla;
    notifyListeners();
  }

  void setThemeMode(ThemeMode mode) {
    themeMode = mode;
    notifyListeners();
  }

  void updateAccessibilitySettings(AccessibilitySettings settings) {
    accessibilitySettings = settings;
    notifyDataChanged();
  }

  void updateOnDeviceAiFlags(OnDeviceAiFlags flags) {
    onDeviceAiFlags = flags;
    notifyDataChanged();
  }

  void updateAlarms(List<AlarmItem> newAlarms) {
    alarms = List.from(newAlarms);
    notifyListeners();
  }

  void updatePlanBlocks(List<DailyPlanBlock> newBlocks) {
    planBlocks = List.from(newBlocks);
    notifyListeners();
  }

  void addChatMessage(ChatMessage msg) {
    chatMessages.add(msg);
    notifyListeners();
  }

  void notifyDataChanged() {
    savePersistedData();
    notifyListeners();
  }

  Future<void> loadPersistedData() async {
    final status = await stateStore.loadAppState(this);
    lastStorageStatus = status;
    if (status == StorageLoadStatus.notFound) {
      // Fresh install: seed defaults and persist immediately via active stateStore.
      if (areaRepository.getAreas(includeArchived: true).isEmpty) {
        areaRepository.replaceAllAreas(LifeArea.defaults());
      }
      if (modeRepository.getModes().isEmpty) {
        modeRepository.replaceAllModes(DayBookMode.presets());
      }
      if (routineRepository.getRoutines().isEmpty) {
        routineService.ensureTemplatePackSeeded();
      }
      await stateStore.saveAppState(this);
    } else if (status == StorageLoadStatus.corrupted) {
      // Fail safe: DO NOT overwrite the corrupted file or its .bak backup.
      notifyListeners();
      return;
    }
    notifyListeners();
  }

  void savePersistedData() {
    stateStore.saveAppState(this);
  }

  void _initializeSeedData() {
    final now = DateTime.now();

    // 0. Seed default Life Areas (Part 15), Modes presets (Part 16), & Routines (Part 18)
    areaRepository.replaceAllAreas(LifeArea.defaults(now: now));
    modeRepository.replaceAllModes(DayBookMode.presets(now: now));
    routineService.ensureTemplatePackSeeded(now: now);
    final currentWeek = WeekCalendar.weekKeyFor(now, areaRepository.weekStartDay);
    areaRepository.setTarget(AreaTarget(
      id: 'at_seed_health',
      areaId: LifeArea.healthId,
      targetType: AreaTargetType.touchesPerWeek,
      targetValue: 7,
      effectiveFromWeek: currentWeek,
      createdAt: now,
    ));
    areaRepository.setTarget(AreaTarget(
      id: 'at_seed_study_work',
      areaId: LifeArea.studyWorkId,
      targetType: AreaTargetType.hoursPerWeek,
      targetValue: 10,
      effectiveFromWeek: currentWeek,
      createdAt: now,
    ));
    areaRepository.setTarget(AreaTarget(
      id: 'at_seed_money',
      areaId: LifeArea.moneyId,
      targetType: AreaTargetType.touchesPerWeek,
      targetValue: 4,
      effectiveFromWeek: currentWeek,
      createdAt: now,
    ));
    areaRepository.setTarget(AreaTarget(
      id: 'at_seed_growth',
      areaId: LifeArea.growthId,
      targetType: AreaTargetType.touchesPerWeek,
      targetValue: 5,
      effectiveFromWeek: currentWeek,
      createdAt: now,
    ));
    areaRepository.setTarget(AreaTarget(
      id: 'at_seed_family',
      areaId: LifeArea.familyId,
      targetType: AreaTargetType.touchesPerWeek,
      targetValue: 3,
      effectiveFromWeek: currentWeek,
      createdAt: now,
    ));

    // 1. Seed Tasks
    taskService.loadTasks([
      TaskItem(
        id: 'task_seed_1',
        title: 'Review Daybook Architecture & Platform Channels',
        notes: 'Verify Kotlin AlarmManager and on-device ML Vision hooks',
        category: 'Work',
        areaId: LifeArea.studyWorkId,
        priority: TaskPriority.urgentImportant,
        estimatedMinutes: 45,
        dueAt: DateTime(now.year, now.month, now.day, 18, 0),
        createdAt: now.subtract(const Duration(hours: 2)),
        subtasks: const [
          SubtaskItem(id: 'st_1', title: 'Check AlarmReceiver broadcast intent', isCompleted: true),
          SubtaskItem(id: 'st_2', title: 'Verify Wakelock foreground service', isCompleted: true),
          SubtaskItem(id: 'st_3', title: 'Unit test Math & Memory challenges', isCompleted: false),
        ],
      ),
      TaskItem(
        id: 'task_seed_2',
        title: 'Complete 30-minute English or Bangla Journal Entry',
        notes: 'Reflect on morning productivity and energy levels',
        category: 'Personal',
        areaId: LifeArea.growthId,
        priority: TaskPriority.importantNotUrgent,
        estimatedMinutes: 30,
        dueAt: DateTime(now.year, now.month, now.day, 21, 0),
        createdAt: now.subtract(const Duration(hours: 1)),
      ),
      TaskItem(
        id: 'task_seed_3',
        title: 'Drink 2.5 Liters of Water',
        category: 'Health',
        areaId: LifeArea.healthId,
        priority: TaskPriority.neither,
        estimatedMinutes: 10,
        status: TaskStatus.completed,
        completedAt: now,
        createdAt: now.subtract(const Duration(hours: 5)),
      ),
    ]);

    // 2. Seed Alarms
    alarms = [
      AlarmItem(
        id: 'alarm_primary',
        label: 'Wake Quest: Focus Ascent',
        hour: wakeHour,
        minute: wakeMinute,
        isEnabled: true,
        challengeType: AlarmChallengeType.math,
        difficulty: ChallengeDifficulty.hard,
        minSteps: 30,
        snoozeAllowed: true,
      ),
      const AlarmItem(
        id: 'alarm_power_nap',
        label: 'Afternoon Recharge (20m)',
        hour: 14,
        minute: 30,
        isEnabled: false,
        challengeType: AlarmChallengeType.math,
        difficulty: ChallengeDifficulty.easy,
        snoozeAllowed: true,
      ),
    ];

    // 3. Seed Plan Blocks
    planBlocks = const [
      DailyPlanBlock(
        id: 'block_morning_routine',
        title: 'Morning Awakening & Wake Quest',
        startHour: 6,
        startMinute: 30,
        endHour: 7,
        endMinute: 30,
        category: 'Routine',
      ),
      DailyPlanBlock(
        id: 'block_deep_work_1',
        title: 'Deep Architecture & Kotlin Alarm Engine',
        startHour: 9,
        startMinute: 0,
        endHour: 12,
        endMinute: 0,
        category: 'Focus',
      ),
      DailyPlanBlock(
        id: 'block_rest',
        title: 'Lunch, Rest & Sunlight Walk',
        startHour: 12,
        startMinute: 30,
        endHour: 13,
        endMinute: 30,
        category: 'Rest',
      ),
    ];

    // 4. Seed Memory Vault
    memoryVaultService.loadMemories([
      PersonalMemory(
        id: 'mem_seed_1',
        key: 'preferred_wake_time',
        value: '6:30 AM wake with Math challenge',
        kind: MemoryKind.preference,
        isPinned: true,
        createdAt: now.subtract(const Duration(days: 3)),
      ),
      PersonalMemory(
        id: 'mem_seed_2',
        key: 'focus_work_rhythm',
        value: 'Peak cognitive energy between 9:00 AM and 1:00 PM',
        kind: MemoryKind.fact,
        isPinned: true,
        createdAt: now.subtract(const Duration(days: 2)),
      ),
      PersonalMemory(
        id: 'mem_seed_3',
        key: 'current_goal',
        value: 'Ship complete Daybook application with high reliability',
        kind: MemoryKind.preference,
        isPinned: false,
        createdAt: now.subtract(const Duration(days: 1)),
      ),
    ]);

    // 5. Seed Assistant Chat
    chatMessages = [
      ChatMessage(
        id: 'msg_welcome',
        sender: MessageSender.assistant,
        content: 'Welcome to Daybook! শুভ সকাল। I am your personal life operating system. Your tasks, smart alarms, and daily plan are synchronized locally and ready for action.',
        timestamp: now.subtract(const Duration(minutes: 10)),
      ),
    ];

    // 6. Seed Simulated Month for Part 2 Verification
    entriesRepository.seedSimulatedMonth(now.year, now.month);

    // 7. Seed Active Habits for Part 7
    habitService.saveHabit(
      HabitItem(
        id: 'habit_water',
        name: 'Daily Hydration (2.5L)',
        nameBn: 'পানি পান (২.৫ লিটার)',
        glyph: '💧',
        targetValue: 2500,
        unit: 'ml',
        currentStreak: 5,
        longestStreak: 12,
        freezeTokens: 1,
        areaId: LifeArea.healthId,
        createdAt: now.subtract(const Duration(days: 30)),
      ),
    );
    habitService.saveHabit(
      HabitItem(
        id: 'habit_read',
        name: 'Read 15 Pages',
        nameBn: 'বই পড়া (১৫ পৃষ্ঠা)',
        glyph: '📖',
        targetValue: 15,
        unit: 'pages',
        currentStreak: 7,
        longestStreak: 14,
        freezeTokens: 2,
        areaId: LifeArea.growthId,
        createdAt: now.subtract(const Duration(days: 20)),
      ),
    );
    habitService.saveHabit(
      HabitItem(
        id: 'habit_workout',
        name: 'Morning Workout & Stretch',
        nameBn: 'সকালের ব্যায়াম ও স্ট্রেচিং',
        glyph: '⚡',
        targetValue: 30,
        unit: 'mins',
        currentStreak: 3,
        longestStreak: 9,
        freezeTokens: 0,
        areaId: LifeArea.healthId,
        createdAt: now.subtract(const Duration(days: 15)),
      ),
    );

    // 8. Seed Money & Dhar & People for Part 9
    // People
    final ammu = peopleService.addPerson(
      name: 'Ammu',
      relationship: PersonRelationship.family,
      phone: '+8801711000001',
      cadenceDays: 1,
      lastContactedAt: now,
      birthday: DateTime(now.year, now.month, (now.day + 5) % 28 + 1),
      notes: 'Remember to ask about her health and morning tea.',
    );

    final tanvir = peopleService.addPerson(
      name: 'Tanvir Ahmed',
      relationship: PersonRelationship.friend,
      phone: '+8801812000002',
      cadenceDays: 14,
      lastContactedAt: now.subtract(const Duration(days: 4)),
      giftIdeas: ['Flutter Architecture Book', 'Mechanical Keyboard switch puller'],
      notes: 'Colleague on mobile app project.',
    );

    peopleService.addPerson(
      name: 'Dr. Hasan',
      relationship: PersonRelationship.mentor,
      phone: '+8801913000003',
      cadenceDays: 30,
      lastContactedAt: now.subtract(const Duration(days: 35)),
      notes: 'Academic supervisor and tech advisor. Follow up on thesis publication.',
    );

    // Money Transactions (Paisa precision)
    moneyService.recordTransaction(
      amountPaisa: 4500000, // ৳45,000.00
      type: TransactionType.income,
      category: ExpenseCategory.salary,
      account: AccountLabel.bank,
      notes: 'Monthly Software Consulting Retainer',
      date: now.subtract(const Duration(days: 3)),
      areaId: LifeArea.moneyId,
      entriesRepo: entriesRepository,
    );

    moneyService.recordTransaction(
      amountPaisa: 185050, // ৳1,850.50
      type: TransactionType.expense,
      category: ExpenseCategory.food,
      account: AccountLabel.bkash,
      notes: 'Bazaar & Fresh produce grocery',
      date: now.subtract(const Duration(days: 1)),
      areaId: LifeArea.moneyId,
      entriesRepo: entriesRepository,
    );

    moneyService.recordTransaction(
      amountPaisa: 62000, // ৳620.00
      type: TransactionType.expense,
      category: ExpenseCategory.education,
      account: AccountLabel.cash,
      notes: 'Reference books & stationery',
      date: now,
      areaId: LifeArea.studyWorkId,
      entriesRepo: entriesRepository,
    );

    // Dhar Records
    final dharTanvir = dharService.addRecord(
      personId: tanvir.id,
      personName: tanvir.name,
      amountPaisa: 500000, // ৳5,000 lent to Tanvir
      direction: DharDirection.theyOweMe,
      dueDate: now.add(const Duration(days: 10)),
      notes: 'Emergency medical expense advance',
      entriesRepo: entriesRepository,
    );

    // Partial repayment of ৳2,000 from Tanvir
    dharService.recordRepayment(
      recordId: dharTanvir.id,
      amountPaisa: 200000, // ৳2,000.00 repaid
      note: 'bKash cash-in installment',
      entriesRepo: entriesRepository,
    );

    dharService.addRecord(
      personId: ammu.id,
      personName: 'Uncle Karim',
      amountPaisa: 150000, // ৳1,500 borrowed from Uncle Karim
      direction: DharDirection.iOweThem,
      dueDate: now.add(const Duration(days: 7)),
      notes: 'Hardware component delivery cash',
      entriesRepo: entriesRepository,
    );

    // 9. Seed Student Mode & Flashcards for Part 10
    final cse411 = studentService.addCourse(
      code: 'CSE 411',
      title: 'Compiler Design',
      creditHours: 3.0,
      instructor: 'Dr. Hasan',
      room: 'UB 704',
      semester: 'Spring 2026',
    );

    studentService.addCourse(
      code: 'CSE 321',
      title: 'Operating Systems',
      creditHours: 3.0,
      instructor: 'Dr. Ahmed',
      room: 'UB 802',
      semester: 'Spring 2026',
    );

    // Upcoming urgent exam (in 4 days)
    studentService.addExam(
      courseId: cse411.id,
      courseCode: cse411.code,
      title: 'Midterm Examination',
      examDate: now.add(const Duration(days: 4)),
      room: 'Exam Hall 2',
      seatNumber: 'Row 4, Seat 12',
      syllabus: 'Lexical analysis, CFG, LL(1) and LR(0) parsing tables',
      entriesRepo: entriesRepository,
    );

    studentService.addAssignment(
      courseId: cse411.id,
      title: 'LL(1) Parser Implementation in Dart/C++',
      dueAt: now.add(const Duration(days: 2)),
      weightPercentage: 15.0,
      notes: 'Submit zipped source code with test grammar cases on LMS.',
    );

    // Flashcard Deck with SM-2 spaced repetition cards
    final deck = studentService.createDeck(
      title: 'OS & Concurrency Concepts',
      courseId: cse411.id,
      description: 'Core concepts for technical interview & semester exam',
    );

    studentService.addFlashcard(
      deckId: deck.id,
      front: 'What is the critical section problem?',
      back: 'A code segment that accesses shared resources (variables, files) that must not be concurrently executed by more than one process.',
      hint: 'মিউটেক্স ও সেমাফোর দিয়ে সমাধান নিশ্চিত করা হয়',
    );

    studentService.addFlashcard(
      deckId: deck.id,
      front: 'List the 4 Coffman conditions required for Deadlock.',
      back: '1. Mutual Exclusion\n2. Hold and Wait\n3. No Preemption\n4. Circular Wait',
      hint: 'চারটি শর্ত পূরণ হলেই কেবল ডেডলক সৃষ্টি হতে পারে',
    );
  }
}
