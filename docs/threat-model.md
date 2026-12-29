# DayBook Threat Model & Security Posture

> [!WARNING]
> **Current Implementation Reality (Plainly Stated):** Local app data is **currently stored unencrypted in JSON** (`daybook_state_v1.json`, schema v3) via `LocalStorageService`. Real **Drift + SQLCipher + SQLite FTS5** encrypted-at-rest storage is **NOT wired yet** and is scheduled as a mandatory **Storage Foundation** part after Part 16 and before Part 17 (and is a hard prerequisite for Part 20 location data and Part 21 Vault). Do not rely on DayBook for high-sensitivity secret storage until that migration ships and is verified.

## 1. Executive Summary
DayBook is designed for an **offline-first, zero-trust** security posture. The sections below distinguish **currently active controls** from **target architecture controls** pending the Storage Foundation migration.

---

## 2. Assets & Current vs. Target Storage Posture

| Asset | Sensitivity | Current Storage (Implemented) | Target Protection (Storage Foundation / Future) |
|---|---|---|---|
| Single Event Log (`entries`) | Tier 1 (Critical) | **Unencrypted JSON** (`daybook_state_v1.json`) | SQLCipher AES-256 encrypted SQLite DB |
| Master Encryption Key | Tier 1 (Critical) | Not yet provisioned on disk | Hardware-backed Android Keystore (TEE / StrongBox) |
| User Passphrase & PIN | Tier 1 (Critical) | Hashed in memory (`SecurityVault.computeSHA256`) | PBKDF2-HMAC-SHA256 (100,000 iterations) + Keystore |
| Money & Dhar Records | Tier 2 (High) | **Unencrypted JSON** (`daybook_state_v1.json`) | Keystore-wrapped SQLCipher DB |
| Student Records & Notes | Tier 2 (High) | **Unencrypted JSON** (`daybook_state_v1.json`) | Keystore-wrapped SQLCipher DB |
| Life Areas, Targets, Snapshots & Nudge Log (Part 15) | Tier 2 (High) | **Unencrypted JSON** (`daybook_state_v1.json`) | Keystore-wrapped SQLCipher DB; **excluded from AI context unless explicitly approved** |
| Modes, Mode Schedules, Rules & Run Logs (Part 16) | Tier 2 (High) | **Unencrypted JSON** (`daybook_state_v1.json`) + inexact schedule prefs (`daybook_automation_prefs`) | Keystore-wrapped SQLCipher DB; rules run in zero-eval sandbox with loop/depth/cooldown caps |
| JSON Migration Backups (`.bak`) | Tier 1 (Critical) | **Unencrypted JSON copy** created before `v1 → v2` / `v2 → v3` migration and retained on corruption | Deleted/re-encrypted during Storage Foundation migration |
| AI Chat Context | Tier 2 (High) | Local in-memory / unencrypted JSON | PII Redaction Engine (card/password scrubbing) |
| Cloud Sync Payloads | Tier 1 (Critical) | NestJS backend has ciphertext-only sync logic (in-memory store; Flutter client not yet wired) | Client-side AEAD ciphertext in PostgreSQL |

---

## 3. Threat Actors & Adversary Profiles

1. **Physical Device Thief (Opportunistic)**: Snatching an unlocked or sleeping phone in public transit.
   - *Current gap*: `daybook_state_v1.json` and `.bak` backups are readable as plaintext if device storage is compromised. `BiometricLockService` exists, but native `local_auth` integration and `FLAG_SECURE` are not yet wired.
   - *Target mitigation*: Hardware-backed biometric lock + `FLAG_SECURE` + SQLCipher.
2. **Forensic Investigator / Extractor (Targeted)**: Physical possession of device with USB debugging or extraction tools.
   - *Current gap*: Unencrypted JSON provides **no protection** against forensic extraction.
   - *Target mitigation*: Full SQLCipher database encryption wrapped by Android Keystore.
3. **Malicious Cloud Host / Compromised Backend**: Adversary accessing backend storage.
   - *Design control*: Zero-knowledge ciphertext sync endpoints accept blind base64 envelopes only (no decryption keys leave device).
4. **Prompt Injection / Malicious AI Persona**: Malicious input attempting to execute unauthorized code or mutate data.
   - *Control*: Fixed schema tool allowlist in `AssistantToolEngine` (currently 17 tools including proposal-only `create_rule`; no raw SQL, shell, or `eval`). Confirmation gate for destructive & rule-proposal calls. Undo stack.
5. **Part 15 — Life Area / Behavioral Profiling & Backup Leakage**:
   - *Risk*: Area allocations (`Faith`, `Health`, `Money`, `Family`) and quarterly balance snapshots reveal sensitive routines and personal priorities.
   - *Current mitigation*: Area records and quarterly snapshots stay strictly on-device and are **excluded from AI context** unless the user explicitly opts in. Neglect nudges are **opt-in** (default off) and capped at **2 per week**. `v1 → v2` migration uses `.bak` backup + temp write + atomic rename, and corrupted files fail safe without overwriting user data.
   - *Residual risk*: Stored unencrypted in JSON until Storage Foundation ships.
6. **Part 16 — Automation Abuse, Rule Loops & DND Misuse**:
   - *Risk*: Runaway trigger loops draining battery/spamming notifications, crafted rule JSON injecting arbitrary code or routes, silent AI rule creation, or unintended Do Not Disturb silencing of important calls.
   - *Current mitigation*: Pure enum/AST interpreter (zero `eval`, zero regexes); strict `RuleSchemaValidator` allowlist (incl. `open_screen` route allowlist, bounded string lengths ≤ 200 chars); mandatory `cooldown_minutes >= 1` and `1 <= max_runs_per_day <= 50`; `MAX_CHAIN_DEPTH = 3` + runtime `visitedRuleIds` loop blocking + save-time DFS cycle warning; global `"Pause all automations"` kill-switch; AI `create_rule` strictly proposal-only (`needsConfirmation: true`); `set_dnd` requires user-granted `ACCESS_NOTIFICATION_POLICY` special access; `READ_CALENDAR` omitted until Part 26; `BootCompletedReceiver` uses inexact scheduling only.
   - *Residual risk*: `rule_runs` and `mode_schedules` stay unencrypted in JSON / `SharedPreferences` until Storage Foundation ships.

---

## 4. STRIDE Threat Analysis

| Threat (STRIDE) | Attack Vector | Current Status / Control |
|---|---|---|
| **S**poofing | Attacker impersonating user on device | PIN lock service exists; native BiometricPrompt pending |
| **T**ampering | Corrupted or tampered JSON state file | Atomic temp-file write + `.bak` backup; corrupted JSON fails safe without destroying backup. AEAD page integrity pending SQLCipher |
| **R**epudiation | User denies creating an entry | Single event log (`entries`) with timestamps; hash chain pending |
| **I**nformation Disclosure | Plaintext exposure in local JSON / `.bak` | **OPEN GAP**: JSON & `.bak` are currently unencrypted; resolved in Storage Foundation (Drift + SQLCipher) |
| **D**enial of Service | OEM battery killer killing alarms or runaway rule loops | Wake Quest uses foreground service; Part 16 enforces cooldowns, daily caps, chain depth ≤ 3, loop guard, global pause switch, and inexact alarms |
| **E**levation of Privilege | AI assistant attempting arbitrary DB writes | Tool execution sandbox; fixed allowlist; schema validation |

---

## 5. Cryptographic Primitives Reference

- **Implemented helper (`lib/core/security/security_vault.dart`)**: PBKDF2-HMAC-SHA256 key derivation and custom stream/MAC wrapper (to be replaced by audited AES-256-GCM / SQLCipher native libraries during Storage Foundation — do not treat custom primitives as production-audited).
- **Target standard (Storage Foundation)**: SQLCipher 4.x (4096-byte page size, HMAC-SHA512 integrity) with Android Keystore key wrapping (`KeyGenParameterSpec`), and audited AEAD (AES-256-GCM or libsodium XChaCha20-Poly1305) for sync envelopes.
