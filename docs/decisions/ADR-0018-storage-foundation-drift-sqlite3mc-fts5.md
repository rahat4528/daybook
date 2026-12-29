# ADR-0018: Storage Foundation — Drift, SQLite3MultipleCiphers (`sqlite3mc`), FTS5 & Secure Key Storage

## Status
Accepted (supersedes the `sqlcipher_flutter_libs` and `EncryptedSharedPreferences` package choices noted in ADR-0002)

## Context
Through Part 16, DayBook persisted runtime state in unencrypted JSON (`daybook_state_v1.json`, schema v3) behind repository ports (`AppStateStorePort`, `AreaRepositoryPort`, `ModeRepositoryPort`, `RuleRepositoryPort`). Encrypted at-rest storage and real SQLite FTS5 are hard prerequisites before Part 17 (Time Tracking), Part 20 (Places / Location), and Part 21 (Encrypted Vault).

Package verification against 2026 pub.dev releases surfaced two major ecosystem shifts:
1. **`sqlcipher_flutter_libs` is superseded** by Dart build hooks in `sqlite3` 3.x (`hooks.user_defines.sqlite3.source: sqlite3mc`), which downloads SHA-256-pinned precompiled **SQLite3MultipleCiphers** binaries across Android, iOS, Windows, Linux, macOS, and WASM without duplicate native SQLite symbol conflicts.
2. **Jetpack Security `EncryptedSharedPreferences` is deprecated**; `flutter_secure_storage` v11+ uses native Android Keystore RSA-OAEP (`RSA/ECB/OAEPWithSHA-256AndMGF1Padding`) key wrapping + AES-GCM (`AES/GCM/NoPadding`) storage encryption directly.

## Decision
1. **Dependencies**:
   - `drift: ^2.32.0` (resolved `2.36.0`)
   - `sqlite3: ^3.0.0` (resolved `3.5.2`) with `hooks.user_defines.sqlite3.source: sqlite3mc`
   - `flutter_secure_storage: ^11.0.0` (resolved `11.2.0`)
   - `path: ^1.9.1`
2. **Database Engine (`lib/data/database/daybook_database.dart`)**:
   - Real Drift `GeneratedDatabase` over `NativeDatabase` with strict open-time security invariants:
     1. `PRAGMA cipher = 'sqlcipher';` and `PRAGMA legacy = 4;` (SQLCipher 4 compatible AES-256-CBC + HMAC-SHA512 + 4096-byte pages) execute FIRST.
     2. `PRAGMA key = "x'<64hex>'";` runs BEFORE any schema read/write or FTS5 initialization.
     3. Verify active encryption via `SELECT sqlite3mc_version();` + `PRAGMA cipher;` (with `PRAGMA cipher_version;` fallback if swapped to official SQLCipher). **Fail closed** (`StateError`) if inactive.
     4. Execute an immediate probe query (`SELECT count(*) FROM sqlite_master;`) so wrong keys throw at open time.
     5. Enforce `PRAGMA foreign_keys = ON;`, `PRAGMA secure_delete = ON;`, and `PRAGMA journal_mode = WAL;` (file-backed DBs).
3. **Key Management (`lib/core/security/database_key_manager.dart`)**:
   - 32 bytes from `Random.secure()` encoded as 64 lowercase hex characters (`x'<64hex>'` raw key entropy, zero SQL string escaping).
   - Stored via `KeyStoragePort` (`FlutterSecureKeyStorage` in production, `InMemoryKeyStorage` in tests).
   - Explicitly sets `AndroidOptions(resetOnError: false, migrateOnAlgorithmChange: true)` so transient Keystore errors **never** silently wipe the master key and strand user data.
   - Malformed stored keys fail closed (`StateError`) instead of being overwritten.
4. **Full-Text Search (FTS5)**:
   - Virtual tables `entries_fts`, `notes_fts`, and `tasks_fts` using `tokenize = 'unicode61 remove_diacritics 0'` to preserve Bangla vowel signs, synchronized automatically via `AFTER INSERT/UPDATE/DELETE` triggers.
   - `DayBookFtsSearchService.buildSafeMatchQuery` strips FTS5 operators and quotes every token as a prefix phrase (`"tok"*`) to prevent FTS5 syntax errors and query injection.
   - **Bangla caveat**: `unicode61` indexes whitespace/punctuation-delimited Bangla tokens accurately, not infix substrings inside compound/agglutinative words. When FTS5 returns zero hits, `search()` falls back to parameterized `LIKE ... ESCAPE '\'` and tags `matchSource: 'like_fallback'`.
5. **Relational Storage & One-Time JSON Migration (`lib/data/database/encrypted_drift_state_store.dart`)**:
   - Stores settings and all 25 active domain collections in indexed SQLite tables with lossless `raw_json` columns (avoiding silent field drops during iterative Parts 17–26; future Parts add normalized columns/tables via `MigrationStrategy.onUpgrade`).
   - Serializes saves via an async write chain inside a single ACID `db.transaction(...)`.
   - On first boot when `daybook_state_v1.json` exists and `legacy_json_migrated_at` is unset: reads/migrates JSON (`v1 -> v2 -> v3`) via `LocalStorageService.readAndMigrateLegacyJson`, imports all rows transactionally, verifies **exact row-count parity** across all 25 domain tables, records migration metadata, and only then zero-overwrites and deletes plaintext `.json`, `.bak`, and `.tmp` files.
   - Corrupted legacy JSON files fail safe (`StorageLoadStatus.corrupted`) and are preserved untouched alongside `.bak`.
   - **Flash storage honesty caveat**: Overwriting plaintext files with zero bytes before `delete()` lowers casual recovery risk but cannot guarantee physical erasure on NAND flash with wear leveling.

## Consequences
- Plaintext JSON persistence is replaced at runtime by encrypted `daybook_encrypted.sqlite` in `lib/main.dart` (`DayBookApp`).
- `LocalStorageService` remains solely for legacy JSON migration reads, Share Sheet export helpers, and v1→v2→v3 migration regression tests.
- Real-device Android Keystore StrongBox/TEE behavior, cold-start latency, and query latency remain **not measured** until tested on physical Android hardware. Android debug APK bundling of `libsqlite3mc.so` (`arm64-v8a`, `armeabi-v7a`, `x86_64`) is verified.
