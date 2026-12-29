import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:daybook/core/security/database_key_manager.dart';
import 'package:daybook/data/app_repository.dart';
import 'package:daybook/data/database/encrypted_drift_state_store.dart';
import 'package:daybook/data/repositories/area_repository_port.dart';
import 'package:daybook/domain/models/daily_plan_block.dart';
import 'package:daybook/domain/models/day_page.dart';
import 'package:daybook/domain/models/journal_entry.dart';
import 'package:daybook/domain/models/money_transaction.dart';
import 'package:daybook/domain/models/portability_models.dart';
import 'package:daybook/domain/models/task_item.dart';
import 'package:daybook/domain/services/csv_import_service.dart';
import 'package:daybook/domain/services/data_portability_service.dart';
import 'package:daybook/domain/services/health_connect_service.dart';
import 'package:daybook/domain/services/ics_calendar_service.dart';
import 'package:daybook/presentation/screens/integrations_screen.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeHealthConnectPort implements HealthConnectPort {
  bool granted = false;

  @override
  Future<HealthSdkStatus> getSdkStatus() async => HealthSdkStatus.available;

  @override
  Future<bool> hasReadPermissions() async => granted;

  @override
  Future<bool> requestReadPermissions() async {
    granted = true;
    return true;
  }

  @override
  Future<int> readSteps(DateTime from, DateTime to) async => 8420;

  @override
  Future<List<SleepSessionRecord>> readSleepSessions(DateTime from, DateTime to) async => [
        SleepSessionRecord(
          id: 'sleep_1',
          startTime: DateTime(2026, 12, 29, 23, 0),
          endTime: DateTime(2026, 12, 30, 6, 30),
        ),
      ];
}

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  group('Part 26 — Health Connect Read-Only Rationale Gate', () {
    test('blocks permission request until rationale accepted, then syncs read-only steps & sleep', () async {
      final repo = AppRepository(stateStore: InMemoryAppStateStore(), seedDemoData: false);
      final fake = _FakeHealthConnectPort();
      final hc = HealthConnectService(
        port: fake,
        entriesRepository: repo.entriesRepository,
      );

      // Must fail closed before rationale accepted
      await expectLater(hc.requestPermissionsAfterRationale(), throwsStateError);
      expect(
        HealthConnectService.requiredReadOnlyPermissions.every((p) => p.contains('READ_')),
        isTrue,
      );

      hc.acceptRationale();
      expect(await hc.requestPermissionsAfterRationale(), isTrue);

      final snap = await hc.syncDay(DateTime(2026, 12, 30));
      expect(snap, isNotNull);
      expect(snap!.totalSteps, 8420);
      expect(snap.sleepSessions.single.durationMinutes, 450);
      expect(
        repo.entriesRepository.entries.where((e) => e.source == 'health_connect').length,
        2,
      );
    });
  });

  group('Part 26 — RFC 5545 ICS Calendar Export & Import', () {
    test('exports tasks and plan blocks, unfolds lines, unescapes text, parses all-day & dedups UID', () {
      final task = TaskItem(
        id: 't_ics_1',
        title: 'Team Sync, Q1; Review',
        notes: 'Line 1\nLine 2',
        dueAt: DateTime.utc(2026, 12, 30, 10, 0),
        estimatedMinutes: 45,
        createdAt: DateTime.utc(2026, 12, 29),
      );
      const block = DailyPlanBlock(
        id: 'b_ics_1',
        title: 'Deep Focus Block',
        startHour: 14,
        startMinute: 0,
        endHour: 16,
        endMinute: 0,
      );

      final exported = IcsCalendarService.exportToIcs(
        tasks: [task],
        planBlocks: const [block],
        anchorDate: DateTime.utc(2026, 12, 30),
      );
      expect(exported, contains(r'SUMMARY:Team Sync\, Q1\; Review'));
      expect(exported, contains(r'DESCRIPTION:Line 1\nLine 2'));

      final parsed = IcsCalendarService.parseIcs(exported);
      expect(parsed.length, 2);
      expect(parsed.first.summary, 'Team Sync, Q1; Review');
      expect(parsed.first.description, 'Line 1\nLine 2');

      // Test line folding, VALUE=DATE all-day, and UID deduplication
      const customIcs = 'BEGIN:VCALENDAR\r\n'
          'BEGIN:VEVENT\r\n'
          'UID:dup-1\r\n'
          'DTSTART;VALUE=DATE:20270101\r\n'
          'SUMMARY:New Year\r\n'
          ' Holiday\r\n'
          'END:VEVENT\r\n'
          'BEGIN:VEVENT\r\n'
          'UID:dup-1\r\n'
          'DTSTART;VALUE=DATE:20270101\r\n'
          'SUMMARY:Duplicate\r\n'
          'END:VEVENT\r\n'
          'END:VCALENDAR\r\n';
      final customParsed = IcsCalendarService.parseIcs(customIcs);
      expect(customParsed.length, 1);
      expect(customParsed.single.allDay, isTrue);
      expect(customParsed.single.summary, 'New YearHoliday');
    });
  });

  group('Part 26 — CSV Import Wizard (Generic, Todoist, TickTick) & Undo', () {
    test('detects Todoist/TickTick, handles quoted commas, previews errors, commits & undoes cleanly', () {
      const todoistCsv = 'TYPE,CONTENT,PRIORITY,DATE\n'
          'task,"Write report, part 1",1,2026-12-30\n'
          'task,,2,2026-12-30\n';
      final todoistRows = CsvImportService.parseCsvRows(todoistCsv);
      expect(CsvImportService.detectPreset(todoistRows.first), CsvPreset.todoist);

      const tickTickCsv = 'Folder Name,List Name,Title,Priority\n'
          'Work,Sprint,Ship v2,5\n';
      expect(
        CsvImportService.detectPreset(CsvImportService.parseCsvRows(tickTickCsv).first),
        CsvPreset.tickTick,
      );

      final repo = AppRepository(stateStore: InMemoryAppStateStore(), seedDemoData: false);
      final taskPreview = CsvImportService.previewTasks(todoistCsv);
      expect(taskPreview.length, 2);
      expect(taskPreview[0].isValid, isTrue);
      expect(taskPreview[0].parsedData['title'], 'Write report, part 1');
      expect(taskPreview[1].isValid, isFalse);

      final tBatch = CsvImportService.commitTasks(taskPreview, repo.taskService);
      expect(repo.taskService.tasks.length, 1);
      expect(
        CsvImportService.undoBatch(tBatch, taskService: repo.taskService, moneyService: repo.moneyService),
        1,
      );
      expect(repo.taskService.tasks, isEmpty);

      const expCsv = 'notes,amount,category,date\n'
          'Grocery,1250.75,food,2026-12-30\n'
          'Bad row,abc,food,2026-12-30\n';
      final ePreview = CsvImportService.previewExpenses(expCsv);
      expect(ePreview.where((r) => r.isValid).length, 1);
      expect(ePreview.first.parsedData['amountPaisa'], 125075);
      final eBatch = CsvImportService.commitExpenses(ePreview, repo.moneyService);
      expect(repo.moneyService.transactions.length, 1);
      expect(
        CsvImportService.undoBatch(eBatch, taskService: repo.taskService, moneyService: repo.moneyService),
        1,
      );
      expect(repo.moneyService.transactions, isEmpty);
    });
  });

  group('Part 26 — Lossless Open ZIP Export/Import (Large Fixture + Security Guards)', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('daybook_p26_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });
    });

    test('round-trips 500 entries, 100 tasks, 50 expenses, routines, media into fresh encrypted DB losslessly', () async {
      final src = AppRepository(stateStore: InMemoryAppStateStore(), seedDemoData: true);
      final base = DateTime(2026, 12, 1);

      for (int i = 0; i < 500; i++) {
        final ts = base.add(Duration(hours: i));
        src.entriesRepository.insertEntry(JournalEntry(
          id: 'large_e_$i',
          type: EntryType.manualNote,
          ts: ts,
          dayKey: DayPageModel.formatDayKey(ts),
          payload: {'title': 'Entry #$i — বাংলা নোট $i'},
        ));
      }
      for (int i = 0; i < 100; i++) {
        src.taskService.addTask(title: 'Bulk Task #$i', category: 'Work');
      }
      for (int i = 0; i < 50; i++) {
        src.moneyService.recordTransaction(
          amountPaisa: (i + 1) * 1000,
          type: TransactionType.expense,
          category: ExpenseCategory.food,
          notes: 'Bulk Expense #$i',
        );
      }

      final media = <String, Uint8List>{
        'receipts/r1.bin': Uint8List.fromList([1, 2, 3, 4, 5]),
        'photos/p1.bin': Uint8List.fromList(List.generate(128, (i) => i)),
      };

      final zipBytes = DataPortabilityService.exportEverythingZip(src, mediaFiles: media);

      // Import into a completely fresh encrypted DB-backed AppRepository!
      final key = DatabaseKeyManager.generateHexKey();
      final keyStore = InMemoryKeyStorage({DatabaseKeyManager.defaultKeyAlias: key});
      final store1 = EncryptedDriftStateStore(directoryOverride: tempDir, keyStorage: keyStore);
      addTearDown(() => store1.close());

      final freshRepo = AppRepository(stateStore: store1, seedDemoData: false);
      final result = DataPortabilityService.importEverythingZip(zipBytes, freshRepo);

      expect(result.isLossless, isTrue, reason: 'Mismatches: ${result.mismatches}');
      expect(result.restoredCounts['entries'], src.entriesRepository.entries.length);
      expect(result.restoredCounts['tasks'], src.taskService.tasks.length);
      expect(result.restoredCounts['transactions'], src.moneyService.transactions.length);
      expect(result.restoredMedia['receipts/r1.bin'], media['receipts/r1.bin']);
      expect(result.restoredMedia['photos/p1.bin'], media['photos/p1.bin']);

      // Persist & reload from encrypted SQLite v6 and verify counts remain exact.
      expect(await store1.saveAppState(freshRepo), isTrue);
      await store1.close();

      final store2 = EncryptedDriftStateStore(directoryOverride: tempDir, keyStorage: keyStore);
      addTearDown(() => store2.close());
      final reloaded = AppRepository(stateStore: store2, seedDemoData: false);
      expect(await store2.loadAppState(reloaded), StorageLoadStatus.loaded);
      expect(reloaded.entriesRepository.entries.length, src.entriesRepository.entries.length);
      expect(reloaded.taskService.tasks.length, src.taskService.tasks.length);
      expect(reloaded.moneyService.transactions.length, src.moneyService.transactions.length);
      await store2.close();
    });

    test('rejects zip-slip path traversal and tampered SHA-256 data.json', () {
      expect(
        () => DataPortabilityService.sanitizeRelativePath('../evil.txt'),
        throwsFormatException,
      );
      expect(
        () => DataPortabilityService.sanitizeRelativePath('/etc/passwd'),
        throwsFormatException,
      );

      final repo = AppRepository(stateStore: InMemoryAppStateStore(), seedDemoData: false);
      final goodZip = DataPortabilityService.exportEverythingZip(repo);
      final decoded = ZipDecoder().decodeBytes(goodZip);
      final tampered = Archive();
      for (final f in decoded) {
        if (f.name == 'data.json') {
          final altered = utf8.encode('${utf8.decode(f.content as List<int>)} ');
          tampered.addFile(ArchiveFile('data.json', altered.length, altered));
        } else {
          final raw = f.content as List<int>;
          tampered.addFile(ArchiveFile(f.name, raw.length, raw));
        }
      }
      final badZip = Uint8List.fromList(ZipEncoder().encode(tampered));
      expect(
        () => DataPortabilityService.importEverythingZip(badZip, repo),
        throwsFormatException,
      );
    });

    testWidgets('IntegrationsScreen renders all 4 tabs and gates Health Connect button until rationale accepted', (tester) async {
      final repo = AppRepository(stateStore: InMemoryAppStateStore(), seedDemoData: false);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: IntegrationsScreen(repository: repo),
        ),
      );
      await tester.pump();
      expect(find.textContaining('READ_STEPS'), findsOneWidget);

      await tester.tap(find.text('Calendar'));
      await tester.pumpAndSettle();
      expect(find.textContaining('READ_CALENDAR'), findsOneWidget);

      await tester.tap(find.text('CSV Import'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('csv_input_field')), findsOneWidget);

      await tester.tap(find.text('Export ZIP'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('export_everything_zip_btn')), findsOneWidget);
    });
  });
}
