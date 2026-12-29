import 'dart:io';

import 'package:daybook/core/design/accessible_theme.dart';
import 'package:daybook/core/design/app_tokens.dart';
import 'package:daybook/core/security/database_key_manager.dart';
import 'package:daybook/data/app_repository.dart';
import 'package:daybook/data/database/encrypted_drift_state_store.dart';
import 'package:daybook/data/repositories/area_repository_port.dart';
import 'package:daybook/domain/models/accessibility_settings.dart';
import 'package:daybook/domain/models/alarm_item.dart';
import 'package:daybook/domain/services/hands_free_voice_service.dart';
import 'package:daybook/presentation/screens/accessibility_screen.dart';
import 'package:daybook/presentation/widgets/visual_alarm_pulse.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  group('Part 25 — Contrast, Theme & Vibration Patterns', () {
    test('standard and high-contrast lime accents exceed WCAG AAA contrast on OLED black', () {
      final std = ContrastAuditHelper.contrastRatio(AppColors.accentLime, AppColors.bg);
      final high = ContrastAuditHelper.contrastRatio(AccessibleTheme.highContrastLime, AppColors.bg);
      final onLime = ContrastAuditHelper.contrastRatio(AppColors.textOnLime, AppColors.accentLime);
      expect(std, greaterThan(16.0));
      expect(high, greaterThan(std));
      expect(onLime, greaterThan(16.0));
    });

    test('AccessibleTheme enforces high-contrast borders, brighter lime, and 60dp large-touch mode', () {
      const settings = AccessibilitySettings(
        highContrast: true,
        largeTouchMode: true,
        lineHeightMultiplier: 1.8,
        letterSpacing: 0.8,
        keyboardFocusRings: true,
      );
      final theme = AccessibleTheme.buildTheme(settings);
      expect(theme.colorScheme.primary, AccessibleTheme.highContrastLime);
      expect(theme.dividerTheme.thickness, 2.0);
      expect(settings.minTouchTargetDp, 60.0);
      final minSize = theme.elevatedButtonTheme.style!.minimumSize!.resolve({});
      expect(minSize, const Size(60, 60));
      expect(theme.textTheme.bodyMedium?.height, 1.8);
      expect(theme.textTheme.bodyMedium?.letterSpacing, 0.8);
      expect(theme.navigationBarTheme.height, 88);
    });

    test('all deaf/hard-of-hearing vibration patterns have valid alternating wait/vibrate arrays', () {
      for (final p in AlarmVibrationPattern.values) {
        final arr = p.patternMs;
        expect(arr.length, greaterThanOrEqualTo(4));
        expect(arr.first, 0);
        expect(arr.skip(1).every((ms) => ms > 0), isTrue);
      }
    });
  });

  group('Part 25 — Hands-Free Voice Service (4 Primary Flows + Typed Fallback)', () {
    test('executes plan, add task, log mood, and alarm dismissal challenge in EN and BN', () async {
      final repo = AppRepository(stateStore: InMemoryAppStateStore(), seedDemoData: false);
      repo.alarms = const [AlarmItem(id: 'a1', hour: 6, minute: 30, label: 'Morning Wake')];
      final spoken = <String>[];
      final voice = HandsFreeVoiceService(
        taskService: repo.taskService,
        entriesRepository: repo.entriesRepository,
        alarmsReader: () => repo.alarms,
        speechOutput: UnavailableSpeechOutput(spokenLog: spoken),
      );

      // 1. Hear today's plan
      final plan = await voice.executeCommand("today's plan");
      expect(plan.intent, 'plan');
      expect(plan.succeeded, isTrue);
      expect(plan.spokenConfirmation, contains('Next alarm'));

      // 2. Add task (EN & BN)
      final addedEn = await voice.executeCommand('add task Read accessibility docs');
      expect(addedEn.succeeded, isTrue);
      expect(repo.taskService.tasks.any((t) => t.title == 'Read accessibility docs'), isTrue);

      final addedBn = await voice.executeCommand('কাজ যোগ করো পানি পান', isBangla: true);
      expect(addedBn.succeeded, isTrue);
      expect(addedBn.spokenConfirmation, contains('পানি পান'));

      // 3. Log mood
      final mood = await voice.executeCommand('log mood calm');
      expect(mood.intent, 'log_mood');
      expect(mood.succeeded, isTrue);
      expect(
        repo.entriesRepository.entries.any((e) => e.payload['mood'] == 'calm'),
        isTrue,
      );

      // 4. Alarm challenge with typed fallback (wrong then right)
      final ch = voice.createAlarmChallenge(seed: 5);
      final bad = await voice.verifyAlarmChallenge(
        challenge: ch,
        spokenOrTypedAnswer: '999',
      );
      expect(bad.succeeded, isFalse);
      final ok = await voice.verifyAlarmChallenge(
        challenge: ch,
        spokenOrTypedAnswer: ch.expectedAnswer,
      );
      expect(ok.succeeded, isTrue);
      expect(spoken.length, 6);
    });
  });

  group('Part 25 — Encrypted Persistence Round-Trip & Widget Tests', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('daybook_p25_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });
    });

    test('AccessibilitySettings persist cleanly in encrypted DB v6 settings table', () async {
      final key = DatabaseKeyManager.generateHexKey();
      final keyStore = InMemoryKeyStorage({DatabaseKeyManager.defaultKeyAlias: key});

      final store1 = EncryptedDriftStateStore(directoryOverride: tempDir, keyStorage: keyStore);
      addTearDown(() => store1.close());
      final repo1 = AppRepository(stateStore: store1, seedDemoData: false);
      repo1.updateAccessibilitySettings(
        const AccessibilitySettings(
          textScaleFactor: 1.4,
          lineHeightMultiplier: 1.85,
          letterSpacing: 0.6,
          highContrast: true,
          reducedMotion: true,
          largeTouchMode: true,
          simplifiedMode: true,
          deafFriendlyAlarms: true,
          alarmVibrationPattern: AlarmVibrationPattern.sos,
        ),
      );
      expect(await store1.saveAppState(repo1), isTrue);
      await store1.close();

      final store2 = EncryptedDriftStateStore(directoryOverride: tempDir, keyStorage: keyStore);
      addTearDown(() => store2.close());
      final repo2 = AppRepository(stateStore: store2, seedDemoData: false);
      expect(await store2.loadAppState(repo2), StorageLoadStatus.loaded);
      final loaded = repo2.accessibilitySettings;
      expect(loaded.textScaleFactor, 1.4);
      expect(loaded.lineHeightMultiplier, 1.85);
      expect(loaded.highContrast, isTrue);
      expect(loaded.reducedMotion, isTrue);
      expect(loaded.largeTouchMode, isTrue);
      expect(loaded.simplifiedMode, isTrue);
      expect(loaded.deafFriendlyAlarms, isTrue);
      expect(loaded.alarmVibrationPattern, AlarmVibrationPattern.sos);
      await store2.close();
    });

    testWidgets('AccessibilityScreen renders all 3 tabs, dyslexia disclosure, typed voice command & VisualAlarmPulse', (tester) async {
      final repo = AppRepository(stateStore: InMemoryAppStateStore(), seedDemoData: false);
      var latest = repo.accessibilitySettings;

      await tester.pumpWidget(
        MaterialApp(
          theme: AccessibleTheme.buildTheme(latest),
          home: AccessibilityScreen(
            initialSettings: latest,
            onSettingsChanged: (next) => latest = next,
            voiceService: repo.handsFreeVoiceService,
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Reading Comfort Preview'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.textContaining('OpenDyslexic'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.textContaining('do not cover Bengali conjuncts'), findsOneWidget);

      await tester.tap(find.text('Hands-Free'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('a11y_voice_input')), 'add task Buy milk');
      await tester.tap(find.text('Run'));
      await tester.pump();
      expect(find.textContaining('Added task: Buy milk'), findsOneWidget);

      await tester.tap(find.text('Deaf Alarms'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byType(VisualAlarmPulse), findsOneWidget);
      expect(find.textContaining('Strong Pulse'), findsWidgets);
    });
  });
}
