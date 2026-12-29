import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart' as sq;

import '../../core/security/database_key_manager.dart';
import '../../core/security/security_vault.dart';
import '../../data/repositories/life_admin_repository_port.dart';
import '../models/life_admin_models.dart';

/// Separate encrypted Vault database (`daybook_vault.sqlite`) gated by its OWN
/// 256-bit key (`daybook_vault_key_v1`) and separate Vault PIN (salted PBKDF2-HMAC-SHA256).
///
/// Security invariants:
/// - Stored in a SEPARATE file from `daybook_encrypted.sqlite` (zero FTS5 indexing,
///   zero AI context visibility, zero cloud sync by default).
/// - Encrypted with `sqlite3mc` in SQLCipher 4 compatibility mode (AES-256-CBC + HMAC-SHA512).
/// - Auto-lock closes the SQLite connection and removes the in-memory handle after inactivity.
/// - Never logs vault titles, secrets, PINs, or keys.
class VaultDatabase extends GeneratedDatabase {
  VaultDatabase._(super.executor);

  static Future<VaultDatabase> openEncrypted({
    required File file,
    required String hexKey,
  }) async {
    final validKey = DatabaseKeyManager.validateHexKey(hexKey);
    if (!await file.parent.exists()) {
      await file.parent.create(recursive: true);
    }
    final executor = NativeDatabase(
      file,
      setup: (sq.Database rawDb) {
        rawDb.execute("PRAGMA cipher = 'sqlcipher';");
        rawDb.execute('PRAGMA legacy = 4;');
        rawDb.execute(DatabaseKeyManager.formatPragmaKeySql(validKey));
        final mc = rawDb.select('SELECT sqlite3mc_version() AS v;');
        if (mc.isEmpty || (mc.first.values.first?.toString().trim().isEmpty ?? true)) {
          throw StateError('Vault encryption engine inactive.');
        }
        rawDb.select('SELECT count(*) FROM sqlite_master;');
        rawDb.execute('PRAGMA secure_delete = ON;');
      },
    );
    final db = VaultDatabase._(executor);
    await db.customSelect('SELECT count(*) AS c FROM sqlite_master;').getSingle();
    return db;
  }

  @override
  Iterable<TableInfo<Table, Object?>> get allTables => const [];

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await customStatement('''
CREATE TABLE IF NOT EXISTS vault_items (
  id TEXT NOT NULL PRIMARY KEY,
  item_type TEXT NOT NULL,
  expires_at INTEGER,
  raw_json TEXT NOT NULL
);''');
        },
      );
}

class VaultService {
  static const String vaultFileName = 'daybook_vault.sqlite';
  static const String vaultKeyAlias = 'daybook_vault_key_v1';
  static const String vaultPinHashAlias = 'daybook_vault_pin_hash_v1';
  static const String vaultPinSaltAlias = 'daybook_vault_pin_salt_v1';
  static const int autoLockSecondsDefault = 120;
  static const int pbkdf2Iterations = 100000;
  static int _idCounter = 0;

  final Directory? directoryOverride;
  final KeyStoragePort _keyStorage;
  final DatabaseKeyManager _keyManager;
  final VaultSecureWindowPort secureWindow;
  final int autoLockSeconds;

  VaultDatabase? _db;
  DateTime? _lastActivityAt;
  bool _cloudSyncEnabled = false; // Strictly false by default (opt-in E2EE later).

  VaultService({
    this.directoryOverride,
    KeyStoragePort? keyStorage,
    this.secureWindow = const NoOpVaultSecureWindow(),
    this.autoLockSeconds = autoLockSecondsDefault,
  })  : _keyStorage = keyStorage ?? FlutterSecureKeyStorage(),
        _keyManager = DatabaseKeyManager(
          storage: keyStorage ?? FlutterSecureKeyStorage(),
          keyAlias: vaultKeyAlias,
        );

  bool get isUnlocked => _db != null;
  bool get cloudSyncEnabled => _cloudSyncEnabled;

  void setCloudSyncOptIn(bool enabled) {
    _cloudSyncEnabled = enabled;
  }

  Future<Directory> _resolveDir() async {
    if (directoryOverride != null) return directoryOverride!;
    try {
      return await getApplicationDocumentsDirectory();
    } catch (_) {
      return Directory.current;
    }
  }

  Future<File> resolveVaultFile() async {
    final dir = await _resolveDir();
    return File(p.join(dir.path, vaultFileName));
  }

  Future<bool> hasPinConfigured() async {
    final h = await _keyStorage.read(vaultPinHashAlias);
    return h != null && h.isNotEmpty;
  }

  /// Configures or updates the separate Vault PIN using salted PBKDF2-HMAC-SHA256.
  Future<void> configurePin(String pin) async {
    if (pin.trim().length < 4) {
      throw ArgumentError('Vault PIN must be at least 4 characters.');
    }
    final salt = SecurityVault.generateRandomBytes(32);
    final hash = SecurityVault.deriveKeyPBKDF2(
      password: pin,
      salt: salt,
      iterations: pbkdf2Iterations,
    );
    await _keyStorage.write(vaultPinSaltAlias, base64Encode(salt));
    await _keyStorage.write(vaultPinHashAlias, base64Encode(hash));
  }

  Future<bool> _verifyPin(String pin) async {
    final saltB64 = await _keyStorage.read(vaultPinSaltAlias);
    final expectedB64 = await _keyStorage.read(vaultPinHashAlias);
    if (saltB64 == null || expectedB64 == null) return false;
    final salt = base64Decode(saltB64);
    final expected = base64Decode(expectedB64);
    final actual = SecurityVault.deriveKeyPBKDF2(
      password: pin,
      salt: salt,
      iterations: pbkdf2Iterations,
    );
    if (actual.length != expected.length) return false;
    int diff = 0;
    for (int i = 0; i < actual.length; i++) {
      diff |= actual[i] ^ expected[i];
    }
    return diff == 0;
  }

  /// Unlocks the Vault with its PIN, opening the separately encrypted DB and
  /// enabling `FLAG_SECURE` window protection.
  Future<bool> unlockWithPin(String pin, {DateTime? now}) async {
    final ok = await _verifyPin(pin);
    if (!ok) return false;
    final file = await resolveVaultFile();
    final key = await _keyManager.getOrCreateKey();
    _db = await VaultDatabase.openEncrypted(file: file, hexKey: key);
    _lastActivityAt = now ?? DateTime.now();
    await secureWindow.setSecureWindow(true);
    return true;
  }

  /// Locks the Vault immediately, closing the DB connection and disabling `FLAG_SECURE`.
  Future<void> lock() async {
    final db = _db;
    _db = null;
    _lastActivityAt = null;
    await secureWindow.setSecureWindow(false);
    if (db != null) {
      await db.close();
    }
  }

  /// Auto-locks if idle time exceeds [autoLockSeconds].
  Future<bool> checkAutoLock({DateTime? now}) async {
    if (_db == null || _lastActivityAt == null) return false;
    final ts = now ?? DateTime.now();
    if (ts.difference(_lastActivityAt!).inSeconds >= autoLockSeconds) {
      await lock();
      return true;
    }
    return false;
  }

  void _touch() {
    _lastActivityAt = DateTime.now();
  }

  VaultDatabase _requireUnlocked() {
    final db = _db;
    if (db == null) {
      throw StateError('Vault is locked. Unlock with Vault PIN first.');
    }
    _touch();
    return db;
  }

  Future<VaultItem> addItem({
    required String title,
    required VaultItemType type,
    required String secretValue,
    String? attachmentPath,
    DateTime? expiresAt,
    String notes = '',
  }) async {
    final db = _requireUnlocked();
    final item = VaultItem(
      id: 'vault_${DateTime.now().microsecondsSinceEpoch}_${++_idCounter}',
      title: title.trim(),
      type: type,
      secretValue: secretValue,
      attachmentPath: attachmentPath,
      expiresAt: expiresAt,
      notes: notes.trim(),
      createdAt: DateTime.now(),
    );
    await db.customStatement(
      'INSERT INTO vault_items (id, item_type, expires_at, raw_json) VALUES (?, ?, ?, ?);',
      [
        item.id,
        item.type.value,
        item.expiresAt?.millisecondsSinceEpoch,
        jsonEncode(item.toJson()),
      ],
    );
    return item;
  }

  Future<List<VaultItem>> listItems() async {
    final db = _requireUnlocked();
    final rows = await db.customSelect('SELECT raw_json FROM vault_items;').get();
    return rows
        .map((r) => VaultItem.fromJson(
              Map<String, dynamic>.from(jsonDecode(r.read<String>('raw_json')) as Map),
            ))
        .toList();
  }

  Future<void> deleteItem(String id) async {
    final db = _requireUnlocked();
    await db.customStatement('DELETE FROM vault_items WHERE id = ?;', [id]);
  }

  Future<List<VaultItem>> expiringWithinDays(int days, [DateTime? now]) async {
    final items = await listItems();
    return items.where((i) => i.isExpiringWithinDays(days, now)).toList();
  }

  /// Copies the **encrypted ciphertext file** for backup (never exports plaintext).
  Future<File?> exportEncryptedBackup(File destination) async {
    final src = await resolveVaultFile();
    if (!await src.exists()) return null;
    if (!await destination.parent.exists()) {
      await destination.parent.create(recursive: true);
    }
    return src.copy(destination.path);
  }
}
