# DayBook Threat Model & Security Posture

> [!NOTE]
> **Current Implementation Reality (Updated — Storage Foundation):** Runtime app state in `lib/main.dart` now persists in **Drift + SQLite3MultipleCiphers (`sqlite3mc`, SQLCipher 4 compat) + SQLite FTS5** (`daybook_encrypted.sqlite`), with the 256-bit master key managed via `flutter_secure_storage` v11+ (Android Keystore RSA-OAEP + AES-GCM, `resetOnError: false`). Disk-file encryption, wrong-key fail-closed opens, FTS5 search, legacy JSON migration, and Android debug APK bundling of `libsqlite3mc.so` (`arm64-v8a`, `armeabi-v7a`, `x86_64`) are verified. **Not yet measured on physical Android hardware:** StrongBox/TEE Keystore isolation, `local_auth` native biometric prompt, and `FLAG_SECURE`.

## 1. Executive Summary
DayBook is designed for an **offline-first, zero-trust** security posture. The sections below distinguish **currently active controls** from **target architecture controls** pending the Storage Foundation migration.

---

## 2. Assets & Current vs. Target Storage Posture

| Asset | Sensitivity | Current Storage (Implemented) | Remaining Gap / Next Step |
|---|---|---|---|
| Single Event Log (`entries`) | Tier 1 (Critical) | **Encrypted** (`daybook_encrypted.sqlite`, `sqlite3mc` SQLCipher 4 compat + FTS5) | Verify runtime Keystore open on physical Android device |
| Master Encryption Key | Tier 1 (Critical) | 256-bit CSPRNG hex key in `flutter_secure_storage` v11+ (`resetOnError: false`, RSA-OAEP + AES-GCM) | Real-device StrongBox/TEE verification not measured |
| User Passphrase & PIN | Tier 1 (Critical) | Hashed in memory (`SecurityVault.computeSHA256`) | Native `local_auth` BiometricPrompt + salted Argon2/PBKDF2 PIN storage pending |
| Money & Dhar Records | Tier 2 (High) | **Encrypted** in `daybook_encrypted.sqlite` | None at local DB layer |
| Student Records & Notes | Tier 2 (High) | **Encrypted** in `daybook_encrypted.sqlite` + FTS5 triggers | None at local DB layer |
| Life Areas, Targets, Snapshots & Nudge Log (Part 15) | Tier 2 (High) | **Encrypted** in `daybook_encrypted.sqlite`; **excluded from AI context unless explicitly approved** | None at local DB layer |
| Modes, Mode Schedules, Rules & Run Logs (Part 16) | Tier 2 (High) | **Encrypted** in `daybook_encrypted.sqlite`; non-sensitive schedule IDs/times mirrored in `daybook_automation_prefs` (`SharedPreferences`) | Keep schedule payload free of sensitive text; Direct Boot unlock guard added (real-device test pending) |
| Time Entries & Calibration Stats (Part 17) | Tier 2 (High) | **Encrypted** in `daybook_encrypted.sqlite` (schema v2); **excluded from AI context unless explicitly approved** | None at local DB layer |
| Reviews, Chapters, Decisions & Coach Flag (Part 19) | Tier 1 (Critical) | **Encrypted** in `daybook_encrypted.sqlite` (schema v3); AI Coach experimental flag defaults **OFF**; PII redactor scrubs emails/phones/cards/secrets before context display | Keyword safety classifier cannot catch all subtle crisis phrasing; online LLM wiring must keep pre/post safety gates |
| Saved Places, Place Events & Commute Stats (Part 20) | Tier 1 (Critical) | **Encrypted** in `daybook_encrypted.sqlite` (schema v4); **on-device only, NEVER uploaded**, excluded from AI context; per-day Day Map deletion removes events & entries; no continuous tracking or `FOREGROUND_SERVICE_LOCATION` | Native `GeofencingClient` & `ACCESS_BACKGROUND_LOCATION` manifest declaration pending Play review |
| Life Admin Vault (`vault_items`, Part 21) | Tier 0 (Highest) | **Separate encrypted DB** (`daybook_vault.sqlite`, `sqlite3mc` SQLCipher 4 compat) with **separate key** (`daybook_vault_key_v1`) + **separate Vault PIN** (salted PBKDF2-HMAC-SHA256, 100k rounds, constant-time verify), `FLAG_SECURE` bridge, auto-lock (120s closes handle), **no cloud sync**, excluded from FTS5 & AI; backups stay encrypted ciphertext | Real-device `FLAG_SECURE` & `local_auth` biometric unlock not yet measured |
| Subscriptions, Packs, Meds, Warranties & Trips (Part 21) | Tier 2 (High) | **Encrypted** in `daybook_encrypted.sqlite` (schema v5); medicine reminders display clear no-dosing-advice disclaimer | Real-device medicine alarm matrix test not yet measured |
| Routines, Steps, Runs & Nightstand Settings (Part 18) | Tier 2 (High) | **Encrypted** in `daybook_encrypted.sqlite` (schema v6); excluded from AI context unless explicitly approved; `DndControllerPort` requires user-granted `ACCESS_NOTIFICATION_POLICY` | Real-device process-death recovery & overnight battery drain not yet measured |
| Accessibility & Hands-Free Preferences (Part 25) | Tier 3 (Low–Medium) | **Encrypted** in `daybook_encrypted.sqlite` `settings` table; Hands-Free voice transcripts processed locally (no cloud upload); typed alarm fallback avoids mic requirement | Native STT/TTS plugins and Android torch/vibration channels not yet added |
| Open Export ZIP & Health Connect Imports (Part 26) | Tier 1 (Critical) | **SHA-256** integrity check on `data.json`; **zip-slip** path sanitization; decompression bomb limits (`64 MB`/entry, `256 MB` total); **plaintext Vault secrets excluded**; Health Connect strictly read-only (`READ_STEPS`, `READ_SLEEP`) behind prominent rationale gate | Exported ZIP files themselves are **unencrypted open format** for portability — warn users to store backups safely (and encrypt `daybook_vault.sqlite` separately) |
| Web Companion PWA (`web-companion/`, Part 23) | Tier 1 (Critical) | All encryption/decryption runs strictly in browser WebCrypto (`extractable: false`); ECDH P-256 + HKDF ephemeral QR pairing; `MemoryKeyVault` (no `localStorage`/`sessionStorage`/`IndexedDB`), 15m idle timeout + Lock button; strict CSP (`script-src 'self'`, `font-src 'self'`, `frame-ancestors 'none'`); zero third-party scripts; offline ciphertext SW cache **OFF by default**; verified **zero plaintext** in `SyncService` | Drop self-hosted Bangla `.woff2` files into `public/fonts/`; add per-request CSP nonces in Next.js middleware for SSR hydration; run `npm audit` in CI |
| On-Device AI Flags & Local Models (Part 24) | Tier 2 (High) | **All experimental flags default `false`**; Voice Diary audio stays strictly local (no upload); `OfflineToolRouter` emits allowlisted tools only, enforces RAM gate, and requires confirmation on destructive/injection inputs; `OnDeviceAutoCategorizer` trains strictly locally and never silently edits tasks; receipt extraction uses digits/English only (ADR-0022) | Local Whisper/STT weights, real-device RAM/battery/thermal measurements, and 30+30 clip WER eval pending |
| Shared Spaces & Social Quests (`spaces`, Part 22) | Tier 1 (Critical) | **Encrypted** in `daybook_encrypted.sqlite` (schema v7); server stores ciphertext & membership metadata only; per-space 256-bit key sealed via **X25519 + HKDF-SHA256 + AES-256-GCM** (no custom primitives); out-of-band 60-digit safety number; role enforcement (`owner`/`editor`/`viewer`); key epoch rotation on member removal; quests share streak/completion only — **never entries**; flagged **EXPERIMENTAL** (default OFF) | Removed members retain copies of data they already decrypted prior to rotation; native `libsodium`/`sodium_libs` Flutter FFI binding pending external audit |
| Legacy JSON Files (`.json` / `.bak` / `.tmp`) | Tier 1 (Critical) | One-time verified import into `daybook_encrypted.sqlite`, then zero-overwritten and deleted | Corrupted legacy files kept untouched for recovery; NAND wear-leveling cannot guarantee physical erasure |
| AI Chat Context | Tier 2 (High) | **Encrypted** in `daybook_encrypted.sqlite` | PII Redaction Engine (card/password scrubbing) pending |
| Cloud Sync Payloads | Tier 1 (Critical) | NestJS backend has ciphertext-only sync logic (in-memory store; Flutter client not yet wired) | Client-side AEAD ciphertext sync wiring pending |

---

## 3. Threat Actors & Adversary Profiles

1. **Physical Device Thief (Opportunistic)**: Snatching an unlocked or sleeping phone in public transit.
   - *Active mitigation*: `daybook_encrypted.sqlite` is encrypted at rest (`sqlite3mc` SQLCipher 4 compat) with a 256-bit key in `flutter_secure_storage` v11+; `PRAGMA secure_delete = ON`.
   - *Remaining gap*: `BiometricLockService` exists, but native `local_auth` integration and `FLAG_SECURE` are not yet wired.
2. **Forensic Investigator / Extractor (Targeted)**: Physical possession of device with USB debugging or extraction tools.
   - *Active mitigation*: Disk DB bytes contain zero plaintext English/Bangla strings; unkeyed and wrong-key opens fail closed. Legacy JSON is zero-overwritten and deleted after verified import.
   - *Remaining gap*: Real-device StrongBox/TEE verification is not yet measured; NAND flash wear-leveling cannot guarantee physical erasure of prior legacy JSON blocks; corrupted legacy JSON stays plaintext if migration fails safe.
3. **Malicious Cloud Host / Compromised Backend**: Adversary accessing backend storage.
   - *Design control*: Zero-knowledge ciphertext sync endpoints accept blind base64 envelopes only (no decryption keys leave device).
4. **Prompt Injection / Malicious AI Persona**: Malicious input attempting to execute unauthorized code or mutate data.
   - *Control*: Fixed schema tool allowlist in `AssistantToolEngine` (currently 17 tools including proposal-only `create_rule`; no raw SQL, shell, or `eval`). Confirmation gate for destructive & rule-proposal calls. Undo stack.
5. **Part 15 — Life Area / Behavioral Profiling & Backup Leakage**:
   - *Risk*: Area allocations (`Faith`, `Health`, `Money`, `Family`) and quarterly balance snapshots reveal sensitive routines and personal priorities.
   - *Current mitigation*: Area records and quarterly snapshots stay strictly on-device and are **excluded from AI context** unless the user explicitly opts in. Neglect nudges are **opt-in** (default off) and capped at **2 per week**. `v1 → v2` migration uses `.bak` backup + temp write + atomic rename, and corrupted files fail safe without overwriting user data.
   - *Residual risk*: Encrypted at rest locally once Storage Foundation ships; real-device Android Keystore verification still pending.
6. **Part 16 — Automation Abuse, Rule Loops & DND Misuse**:
   - *Risk*: Runaway trigger loops draining battery/spamming notifications, crafted rule JSON injecting arbitrary code or routes, silent AI rule creation, or unintended Do Not Disturb silencing of important calls.
   - *Current mitigation*: Pure enum/AST interpreter (zero `eval`, zero regexes); strict `RuleSchemaValidator` allowlist (incl. `open_screen` route allowlist, bounded string lengths ≤ 200 chars); mandatory `cooldown_minutes >= 1` and `1 <= max_runs_per_day <= 50`; `MAX_CHAIN_DEPTH = 3` + runtime `visitedRuleIds` loop blocking + save-time DFS cycle warning; global `"Pause all automations"` kill-switch; AI `create_rule` strictly proposal-only (`needsConfirmation: true`); `set_dnd` requires user-granted `ACCESS_NOTIFICATION_POLICY` special access; `READ_CALENDAR` omitted until Part 26; `BootCompletedReceiver` uses inexact scheduling only.
   - *Residual risk*: `rule_runs` and `mode_schedules` are encrypted in `daybook_encrypted.sqlite`; only non-sensitive schedule IDs/times live in `SharedPreferences` (`daybook_automation_prefs`).

---

## 4. STRIDE Threat Analysis

| Threat (STRIDE) | Attack Vector | Current Status / Control |
|---|---|---|
| **S**poofing | Attacker impersonating user on device | PIN lock service exists; native BiometricPrompt pending |
| **T**ampering | Corrupted or tampered DB/JSON state file | Authenticated SQLCipher 4 compat pages (HMAC-SHA512 per 4096-byte page); legacy JSON uses atomic temp-file write + `.bak` backup and fails safe on corruption |
| **R**epudiation | User denies creating an entry | Single event log (`entries`) with timestamps; hash chain pending |
| **I**nformation Disclosure | Plaintext exposure on device disk | **Active control**: `daybook_encrypted.sqlite` (`sqlite3mc`) + `flutter_secure_storage` v11+; verified zero plaintext bytes in Windows tests. **Open gap**: real-device Keystore verification, `FLAG_SECURE`, and NAND flash caveat for shredded legacy JSON |
| **D**enial of Service | OEM battery killer killing alarms or runaway rule loops | Wake Quest uses foreground service; Part 16 enforces cooldowns, daily caps, chain depth ≤ 3, loop guard, global pause switch, and inexact alarms |
| **E**levation of Privilege | AI assistant attempting arbitrary DB writes | Tool execution sandbox; fixed allowlist; schema validation |

---

## 6. Web Companion Security Checklist (Part 23)

- [x] Passphrase and derived keys **never** sent to server (`ZeroKnowledgeSyncClient` transmits `SyncBlobDto` ciphertext only)
- [x] All encryption/decryption uses audited standard WebCrypto (`PBKDF2-HMAC-SHA256`, `AES-256-GCM`, `ECDH P-256` + `HKDF-SHA256`)
- [x] Keys created with `extractable: false` and held strictly in JS memory (`MemoryKeyVault`, zero `localStorage`/`sessionStorage`/`IndexedDB`)
- [x] Idle session timeout (`15 min`) and instant **Lock Now** button wipe memory state
- [x] Ephemeral QR pairing validates schema, `https:`/`http:` URL scheme, `EC P-256` key curve, and expiry timestamp
- [x] Strict security headers (`Content-Security-Policy`, `X-Frame-Options: DENY`, `X-Content-Type-Options: nosniff`, `Referrer-Policy: no-referrer`)
- [x] Zero third-party scripts or external font CDNs
- [x] Automated XSS escaping & static scan verifying zero `dangerouslySetInnerHTML` (`web-companion/tests/web-companion.test.mjs`)
- [x] Offline Service Worker ciphertext cache strictly **OFF by default**
- [x] End-to-end round-trip verified against real `SyncService` with **zero plaintext** stored server-side
- [ ] Self-hosted Bangla `.woff2` binary font files added to `web-companion/public/fonts/`
- [ ] Next.js SSR per-request CSP nonce middleware for production hosting
- [ ] Flutter phone-side camera QR scanner screen wired to `WebCompanionPairingService` + Dart ECDH package

---

## 7. Second Security Review — Shared Spaces & Social Quests (Part 22)

**Review Date:** 2026-12-30  
**Scope:** Pre-implementation review of [`ADR-0028`](decisions/ADR-0028-shared-spaces-e2ee-and-key-rotation.md), NestJS `SpacesService` ciphertext store, and X25519/AES-256-GCM key rotation protocol.

| Check | Status | Notes / Residual Risk |
| --- | --- | --- |
| No custom cryptographic primitives | Pass | Reference protocol uses audited OpenSSL X25519 + HKDF-SHA256 + AES-256-GCM (`node:crypto`). Dart service uses `SpaceCryptoPort` (no hand-rolled ciphers). |
| Per-space random 256-bit key + per-member sealing | Pass | Random 32-byte key sealed uniquely per member public key with ephemeral X25519 key pair. |
| Out-of-band MITM protection | Pass | 60-digit safety number derived deterministically from sorted member public keys. |
| Key rotation on member removal | Pass (with documented limit) | Bumps `key_epoch`, re-seals new key only to remaining members; **honest caveat:** removed member retains previously decrypted epoch data. |
| Server zero-plaintext invariant | Pass | Server stores `ivBase64`, `ciphertextBase64`, `macTagBase64`, `aad`, `epoch`, `isTombstone`, and membership metadata only. |
| Authorization / RBAC (`owner`, `editor`, `viewer`) | Pass | Server rejects item writes by `viewer`, rejects removals/rotations/delete-space by non-`owner`, enforces `2–8` member cap. |
| Social Quest privacy boundary | Pass | Only `streakCount`, `completedToday`, and shared `timerEndsAt` accepted; entries never leave device. |
| UI feature flag until external review | Pass | Marked **EXPERIMENTAL** and defaults **OFF**. |
| Native Flutter `sodium_libs` FFI binding | Open | Needed before enabling Shared Spaces in production Android builds; unit tests verify protocol via audited OpenSSL in Node 24. |
| Independent third-party crypto audit | Open | Mandatory before removing the `EXPERIMENTAL` label. |

---

## 5. Cryptographic Primitives Reference

- **Local DB encryption (Storage Foundation, active)**: `sqlite3` `3.5.2` built with `sqlite3mc` hook in SQLCipher 4 compatibility mode (`PRAGMA cipher = 'sqlcipher'; PRAGMA legacy = 4;`, 4096-byte pages, AES-256-CBC + HMAC-SHA512), 256-bit `Random.secure()` raw key (`x'<64hex>'`), stored via `flutter_secure_storage` `11.2.0` (`AndroidOptions(resetOnError: false, migrateOnAlgorithmChange: true)`). See [`ADR-0018`](decisions/ADR-0018-storage-foundation-drift-sqlite3mc-fts5.md).
- **Helper (`lib/core/security/security_vault.dart`)**: PBKDF2-HMAC-SHA256 helper and legacy custom stream/MAC wrapper — **do not** use custom primitives for production sync envelopes; use audited AEAD (AES-256-GCM or libsodium XChaCha20-Poly1305) when client sync wiring ships.
