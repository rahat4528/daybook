import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Storage-agnostic port for hardware-backed secret storage.
abstract class KeyStoragePort {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

/// Android Keystore / OS keychain adapter backed by `flutter_secure_storage` v11+.
///
/// NOTE: Uses modern native Android Keystore RSA-OAEP + AES-GCM ciphers.
/// The legacy `encryptedSharedPreferences` flag is intentionally NOT used
/// (deprecated with Jetpack Security Crypto).
/// `resetOnError: false` prevents a transient Keystore glitch from silently
/// deleting the database master key and locking out user data permanently.
class FlutterSecureKeyStorage implements KeyStoragePort {
  final FlutterSecureStorage _storage;

  FlutterSecureKeyStorage({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(
                resetOnError: false,
                migrateOnAlgorithmChange: true,
              ),
            );

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// Deterministic in-memory key store for unit and widget tests only.
class InMemoryKeyStorage implements KeyStoragePort {
  final Map<String, String> _values = {};

  InMemoryKeyStorage([Map<String, String>? seed]) {
    if (seed != null) {
      _values.addAll(seed);
    }
  }

  @override
  Future<String?> read(String key) async => _values[key];

  @override
  Future<void> write(String key, String value) async {
    _values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    _values.remove(key);
  }
}

/// Manages the 256-bit random master key for DayBook's encrypted local database.
///
/// Security invariants:
/// - Key is 32 CSPRNG bytes (`Random.secure()`), encoded as 64 lowercase hex chars.
/// - Key is NEVER logged, NEVER stored in SQLite/JSON, and NEVER interpolated
///   into SQL without strict hex validation.
/// - Uses raw key literal syntax `x'<64hex>'` so full 256-bit entropy is fed
///   directly to SQLite3MultipleCiphers / SQLCipher mode.
class DatabaseKeyManager {
  static const String defaultKeyAlias = 'daybook_db_master_key_v1';
  static const int keyByteLength = 32;
  static const int hexKeyLength = keyByteLength * 2;
  static final RegExp _hex64Pattern = RegExp(r'^[0-9a-f]{64}$');

  final KeyStoragePort _storage;
  final String keyAlias;

  DatabaseKeyManager({
    KeyStoragePort? storage,
    this.keyAlias = defaultKeyAlias,
  }) : _storage = storage ?? FlutterSecureKeyStorage();

  /// Generates a fresh 256-bit CSPRNG key encoded as 64 lowercase hex chars.
  static String generateHexKey([Random? random]) {
    final rng = random ?? Random.secure();
    final buf = StringBuffer();
    for (int i = 0; i < keyByteLength; i++) {
      buf.write(rng.nextInt(256).toRadixString(16).padLeft(2, '0'));
    }
    return buf.toString();
  }

  /// Validates that [hexKey] is strictly 64 lowercase hexadecimal characters.
  static bool isValidHexKey(String hexKey) => _hex64Pattern.hasMatch(hexKey);

  /// Throws [ArgumentError] if [hexKey] fails strict validation.
  static String validateHexKey(String hexKey) {
    final normalized = hexKey.toLowerCase();
    if (!isValidHexKey(normalized)) {
      throw ArgumentError(
        'Database master key must be exactly $hexKeyLength hexadecimal characters.',
      );
    }
    return normalized;
  }

  /// Formats a validated 256-bit hex key for `PRAGMA key`.
  static String formatPragmaKeySql(String hexKey) {
    final valid = validateHexKey(hexKey);
    return "PRAGMA key = \"x'$valid'\";";
  }

  /// Returns whether a key currently exists in secure storage.
  Future<bool> hasKey() async {
    final existing = await _storage.read(keyAlias);
    return existing != null && existing.isNotEmpty;
  }

  /// Reads the existing valid key, or generates and persists a new one if absent.
  ///
  /// Throws [StateError] if a stored key exists but is malformed — failing closed
  /// instead of overwriting it and silently stranding an encrypted database.
  Future<String> getOrCreateKey() async {
    final existing = await _storage.read(keyAlias);
    if (existing != null && existing.isNotEmpty) {
      if (!isValidHexKey(existing.toLowerCase())) {
        throw StateError(
          'Stored database master key is malformed; refusing to overwrite.',
        );
      }
      return existing.toLowerCase();
    }

    final generated = generateHexKey();
    await _storage.write(keyAlias, generated);
    return generated;
  }

  /// Deletes the stored key (for explicit destructive account/device reset only).
  Future<void> deleteKeyForReset() => _storage.delete(keyAlias);
}
