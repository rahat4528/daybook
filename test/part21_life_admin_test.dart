import 'dart:convert';
import 'dart:io';

import 'package:daybook/core/security/database_key_manager.dart';
import 'package:daybook/data/app_repository.dart';
import 'package:daybook/data/database/daybook_database.dart';
import 'package:daybook/data/database/encrypted_drift_state_store.dart';
import 'package:daybook/data/repositories/area_repository_port.dart';
import 'package:daybook/data/repositories/life_admin_repository_port.dart';
import 'package:daybook/domain/models/life_admin_models.dart';
import 'package:daybook/domain/services/life_admin_service.dart';
import 'package:daybook/domain/services/vault_service.dart';
import 'package:daybook/presentation/screens/life_admin_screen.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as sq;

class _SpySecureWindow implements VaultSecureWindowPort {
  final List<bool> states = [];

  @override
  Future<void> setSecureWindow(bool enabled) async {
    states.add(enabled);
  }
}

bool _containsBytes(List<int> haystack, List<int> needle) {
  for (int i = 0; i <= haystack.length - needle.length; i++) {
    bool ok = true;
    for (int j = 0; j < needle.length; j++) {
      if (haystack[i + j] != needle[j]) {
        ok = false;
        break;
      }
    }
    if (ok) return true;
  }
  return false;
}

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  group('Part 21 — Encrypted Vault Isolation, Auto-Lock, FLAG_SECURE & Ciphertext Backup', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('daybook_p21_vault_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });
    });

    test('Vault keeps zero plaintext on disk/backups, enforces PIN, FLAG_SECURE, and auto-lock', () async {
      final keyStore = InMemoryKeyStorage();
      final secureWin = _SpySecureWindow();
      final vault = VaultService(
        directoryOverride: tempDir,
        keyStorage: keyStore,
        secureWindow: secureWin,
        autoLockSeconds: 60,
      );
      addTearDown(() => vault.lock());

      expect(vault.cloudSyncEnabled, isFalse);
      expect(await vault.hasPinConfigured(), isFalse);
      await vault.configurePin('4829');
      expect(await vault.hasPinConfigured(), isTrue);

      // Wrong PIN denied
      expect(await vault.unlockWithPin('0000'), isFalse);
      expect(vault.isUnlocked, isFalse);

      // Locked operations throw
      await expectLater(vault.listItems(), throwsStateError);

      // Correct PIN unlocks + enables FLAG_SECURE
      expect(await vault.unlockWithPin('4829'), isTrue);
      expect(secureWin.states.last, isTrue);

      const secretDoc = 'PASSPORT_A099988877_TOP_SECRET';
      await vault.addItem(
        title: 'Bangladesh Passport',
        type: VaultItemType.passport,
        secretValue: secretDoc,
        expiresAt: DateTime.now().add(const Duration(days: 30)),
      );
      final t0 = DateTime.now();
      expect((await vault.expiringWithinDays(60, t0)).length, 1);

      // Auto-lock closes DB & clears FLAG_SECURE after idle timeout
      expect(await vault.checkAutoLock(now: t0.add(const Duration(seconds: 30))), isFalse);
      expect(await vault.checkAutoLock(now: t0.add(const Duration(seconds: 65))), isTrue);
      expect(vault.isUnlocked, isFalse);
      expect(secureWin.states.last, isFalse);

      // Disk file AND backup copy MUST contain zero plaintext
      final vaultFile = await vault.resolveVaultFile();
      expect(await vaultFile.exists(), isTrue);
      final raw = await vaultFile.readAsBytes();
      expect(_containsBytes(raw, utf8.encode(secretDoc)), isFalse);
      expect(_containsBytes(raw, utf8.encode('Bangladesh Passport')), isFalse);

      final backupFile = File(p.join(tempDir.path, 'vault_backup.sqlite'));
      await vault.exportEncryptedBackup(backupFile);
      expect(_containsBytes(await backupFile.readAsBytes(), utf8.encode(secretDoc)), isFalse);

      // Unkeyed raw open fails closed
      final rawConn = sq.sqlite3.open(vaultFile.path);
      try {
        expect(
          () => rawConn.select('SELECT count(*) FROM sqlite_master;'),
          throwsA(isA<sq.SqliteException>()),
        );
      } finally {
        rawConn.close();
      }
    });
  });

  group('Part 21 — Subscriptions, Bills Calendar, Medicine Alarms, Warranties & Trips', () {
    test('monthly paisa totals, ledger links, bills calendar, medicine alarms, and trips work', () {
      final repo = AppRepository(stateStore: InMemoryAppStateStore(), seedDemoData: false);
      final now = DateTime(2026, 12, 29);

      // Monthly ৳500 + Yearly ৳1200 (= ৳100/mo) => ৳600/mo = 60,000 paisa
      repo.lifeAdminService.addSubscription(
        name: 'Cloud Backup',
        costPaisa: 50000,
        cycle: BillingCycle.monthly,
        nextRenewalDate: now.add(const Duration(days: 5)),
      );
      repo.lifeAdminService.addSubscription(
        name: 'Domain Renewal',
        costPaisa: 120000,
        cycle: BillingCycle.yearly,
        nextRenewalDate: now.add(const Duration(days: 20)),
      );
      expect(repo.lifeAdminService.monthlySubscriptionsTotalPaisa, 60000);
      expect(repo.moneyService.transactions.length, 2);

      repo.lifeAdminService.addPack(
        name: 'GP Data Pack',
        costPaisa: 39900,
        expiryDate: now.add(const Duration(days: 10)),
        allowanceLabel: '30 GB',
      );
      repo.lifeAdminService.addWarranty(
        itemName: 'Laptop Charger',
        purchaseDate: now.subtract(const Duration(days: 300)),
        warrantyEndDate: now.add(const Duration(days: 30)),
        receiptPhotoPath: 'receipts/charger.jpg',
      );
      final cal = repo.lifeAdminService.buildBillsCalendar(horizonDays: 60, now: now);
      expect(cal.length, 4);

      // Medicine reminders reuse Wake Quest AlarmItem list
      final med = repo.lifeAdminService.addMedicineReminder(
        name: 'Vitamin D',
        timesHhmm: const ['08:30', '20:30'],
      );
      expect(med.linkedAlarmIds.length, 2);
      expect(repo.alarms.length, 2);
      expect(repo.alarms.first.label, contains('Vitamin D'));
      final dose = repo.lifeAdminService.confirmDose(
        scheduleId: med.id,
        scheduledTimeHhmm: '08:30',
        taken: true,
      );
      expect(dose.taken, isTrue);
      expect(repo.lifeAdminService.doseLogsFor(med.id).length, 1);

      // Offline trip with packing template, budget link & Vault doc ref
      final trip = repo.lifeAdminService.createTripPlan(
        title: 'Sylhet Tour',
        destination: 'Sylhet',
        startDate: now.add(const Duration(days: 7)),
        endDate: now.add(const Duration(days: 10)),
        budgetPaisa: 1500000,
        linkedVaultItemIds: const ['vault_1'],
        packingTemplateKey: 'weekend',
      );
      expect(repo.lifeAdminService.packingItemsFor(trip.id).length, 5);
      repo.lifeAdminService.recordTripExpense(
        tripId: trip.id,
        amountPaisa: 250000,
        notes: 'Train tickets',
      );
      expect(repo.lifeAdminService.trips.single.spentPaisa, 250000);
      expect(repo.moneyService.transactions.length, 4);
    });
  });

  group('Part 21 — Encrypted DB v4->v5 Upgrade & Widget Smoke Test', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('daybook_p21_db_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });
    });

    test('upgrades v4 encrypted DB to v5 without adding vault_items to main DB', () async {
      final dbFile = File(p.join(tempDir.path, DayBookDatabase.databaseFileName));
      final key = DatabaseKeyManager.generateHexKey();

      final rawDb = sq.sqlite3.open(dbFile.path);
      rawDb.execute("PRAGMA cipher = 'sqlcipher';");
      rawDb.execute('PRAGMA legacy = 4;');
      rawDb.execute(DatabaseKeyManager.formatPragmaKeySql(key));
      for (final stmt in [
        ...DayBookDatabase.schemaV1Statements,
        ...DayBookDatabase.schemaV2MigrationStatements,
        ...DayBookDatabase.schemaV3MigrationStatements,
        ...DayBookDatabase.schemaV4MigrationStatements,
      ]) {
        rawDb.execute(stmt);
      }
      rawDb.execute('PRAGMA user_version = 4;');
      rawDb.close();

      final db = await DayBookDatabase.openEncryptedFile(file: dbFile, hexKey: key);
      addTearDown(() => db.close());
      final tables = await db
          .customSelect("SELECT name FROM sqlite_master WHERE type = 'table';")
          .get();
      final names = tables.map((r) => r.read<String>('name')).toSet();
      expect(names, containsAll([
        'subscriptions',
        'packs',
        'medicine_schedules',
        'dose_logs',
        'warranties',
        'trips',
        'trip_items',
      ]));
      // Vault must NOT exist inside the general DayBook database!
      expect(names.contains('vault_items'), isFalse);
      await db.close();

      final keyStore = InMemoryKeyStorage({DatabaseKeyManager.defaultKeyAlias: key});
      final store1 = EncryptedDriftStateStore(directoryOverride: tempDir, keyStorage: keyStore);
      addTearDown(() => store1.close());
      final repo1 = AppRepository(stateStore: store1, seedDemoData: false);
      repo1.lifeAdminService.addSubscription(
        name: 'Internet',
        costPaisa: 100000,
        nextRenewalDate: DateTime(2027, 1, 5),
      );
      expect(await store1.saveAppState(repo1), isTrue);
      await store1.close();

      final store2 = EncryptedDriftStateStore(directoryOverride: tempDir, keyStorage: keyStore);
      addTearDown(() => store2.close());
      final repo2 = AppRepository(stateStore: store2, seedDemoData: false);
      expect(await store2.loadAppState(repo2), StorageLoadStatus.loaded);
      expect(repo2.lifeAdminService.subscriptions.single.name, 'Internet');
      await store2.close();
    });

    testWidgets('LifeAdminScreen renders all 5 tabs and displays visible disclaimers', (tester) async {
      final repo = AppRepository(
        stateStore: InMemoryAppStateStore(),
        vaultService: VaultService(keyStorage: InMemoryKeyStorage()),
        seedDemoData: false,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: LifeAdminScreen(
            service: repo.lifeAdminService,
            vaultService: repo.vaultService,
          ),
        ),
      );
      await tester.pump();
      expect(find.text('LIFE ADMIN'), findsOneWidget);
      expect(find.textContaining('daybook_vault.sqlite'), findsOneWidget);

      await tester.tap(find.text('Bills'));
      await tester.pumpAndSettle();
      expect(find.text('MONTHLY SUBSCRIPTIONS TOTAL'), findsOneWidget);

      await tester.tap(find.text('Medicine'));
      await tester.pumpAndSettle();
      expect(find.text(LifeAdminService.medicineDisclaimerEn), findsOneWidget);

      await tester.tap(find.text('Warranties'));
      await tester.pumpAndSettle();
      expect(find.textContaining('does not cover Bengali script'), findsOneWidget);

      await tester.tap(find.text('Trips'));
      await tester.pumpAndSettle();
      expect(find.text('No offline trip plans yet.'), findsOneWidget);
    });
  });
}
