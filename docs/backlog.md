# DayBook Known Gaps & Expansion Backlog

This document honestly tracks what is implemented today versus what is planned or deferred, so no partial feature is presented as complete.

---

## 1. Storage Foundation (SHIPPED — Post-Part 16, Pre-Part 17)

- **Status**: **Implemented** (verified in Windows `flutter test` and Android debug APK bundling of `libsqlite3mc.so`; real-device Android Keystore runtime still **not measured**).
- **Stack**: `drift 2.36.0`, `sqlite3 3.5.2` with `hooks.user_defines.sqlite3.source: sqlite3mc` (SQLCipher 4 compat), FTS5 (`unicode61 remove_diacritics 0` with `LIKE` fallback), and `flutter_secure_storage 11.2.0` (`resetOnError: false`). See [`ADR-0018`](decisions/ADR-0018-storage-foundation-drift-sqlite3mc-fts5.md).
- **Migration**: One-time ACID import from `daybook_state_v1.json` (v1/v2/v3) with row-count verification before zero-overwriting and deleting plaintext `.json`, `.bak`, and `.tmp`. Corrupted legacy files fail safe and are preserved.
- **Follow-up normalization**: Domain collections currently store indexed relational columns + lossless `raw_json`; Parts 17, 20, and 21 will add dedicated normalized tables via `MigrationStrategy.onUpgrade`.

---

## 2. Part 10 Partial Completion Gap (Calendar, Prayer & Ramadan)

Part 10 is only **partially built** in this repository:

| Sub-feature | Status | Evidence / Notes |
| --- | --- | --- |
| Student Mode (courses, assignments, exams) | Built | `lib/domain/services/student_service.dart`, `lib/presentation/screens/student_screen.dart` |
| SuperMemo SM-2 flashcards | Built | `lib/domain/services/student_service.dart` |
| Bangla (Bengali) calendar | **Not built** | Deferred — not implemented in `lib/` |
| Hijri calendar | **Not built** | Deferred — not implemented in `lib/` |
| Prayer times | **Not built** | Deferred — not implemented in `lib/` |
| Ramadan mode (Sehri / Iftar tools) | **Not built** | Do not fake Sehri/Iftar data; Part 16 Ramadan Mode preset must display `"Ramadan tools not built yet"` |
| Bangladesh public holidays | **Not built** | Deferred — not implemented in `lib/` |

---

## 3. Deferred Expansion Dependencies

| Item | Deferred To | Notes |
| --- | --- | --- |
| Real `time_entries` replacing task-estimate fallback | Part 17 (done) | `time_entries` override `"≈ estimated"` in `BalanceCalculator`; background OS idle push while force-closed deferred |
| AI Coach online LLM proxy endpoint | Part 19 follow-up | Offline safety gate, PII redaction, verified BD helplines & reflective fallback are built; live NestJS LLM proxy wiring pending behind experimental flag |
| Routine player (`start_routine` automation action) | Part 18 (done) | `LiveRoutineRunner` wired into Part 16 `RuleInterpreter` + DB v6 (`routines`, `routine_steps`, `routine_runs`) + `RoutinesScreen` & `NightstandScreen`; **not yet added**: bundled sleep soundscape audio assets, native audio fade-out playback, native charging-only wakelock plugin (`wakelock_plus` / Kotlin charging listener); **not measured**: real-device call/process-death recovery & overnight Nightstand battery drain (charging vs. on battery) |
| Geofences & Saved Places (`place_arrive`/`place_leave` triggers & mode source) | Part 20 (logic/DB/UI done) | Wired to Part 16 `LocalPlaceEventSource` + DB v4 + disclosure flow; native Android `play-services-location` `GeofencingClient` binding, `ACCESS_BACKGROUND_LOCATION` Play submission, and real-device indoor/transit/reboot/battery tests pending |
| Vault biometrics & Life Admin UI forms | Part 21 follow-up | Isolated `daybook_vault.sqlite`, PBKDF2 PIN, `FLAG_SECURE` bridge, DB v5, disclaimers & service APIs built; native `local_auth` biometric unlock and modal add forms for Bills/Meds/Warranties/Trips UI tabs remain follow-up work |
| `READ_CALENDAR` permission, `calendar_event_start` trigger, `calendar_keyword` mode source | Part 26 *(deferred from manifest)* | Offline RFC 5545 ICS import/export built; live device-calendar read (`READ_CALENDAR`) deferred until optional Play review |
| Local encryption at rest (Drift + `sqlite3mc` SQLCipher 4 compat + FTS5) | Storage Foundation (done) | APK `libsqlite3mc.so` bundling verified; real-device Keystore test pending |
| Accessibility remaining 17 secondary `IconButton` tooltips, native STT/TTS, torch & `VibrationEffect` channels | Part 25 follow-up | Core reading comfort, high-contrast theme, `60 dp` large-touch, simplified mode, focus rings, `VisualAlarmPulse`, Hands-Free typed fallback, and 14 primary-flow tooltips done; real-device TalkBack & Accessibility Scanner **not measured** |
| Health Connect native SDK, shortcut deep-link intent routing & live `READ_CALENDAR` | Part 26 follow-up | Open JSON/ZIP format (`docs/data-format.md`, SHA-256, zip-slip guard, lossless round-trip test), ICS codec, CSV Todoist/TickTick/generic importer with undo, `HealthConnectService` rationale gate, and static `shortcuts.xml` done; native Android Health Connect binding & `MainActivity` shortcut-action routing pending |
| Web Companion bundled `.woff2` Bangla fonts, SSR CSP nonces & live QR camera UI | Part 23 follow-up | Next.js PWA (`web-companion/`), WebCrypto AES-256-GCM + ECDH P-256 pairing, `MemoryKeyVault`, strict CSP, SW cache off by default, Dart pairing payload service, CI audit job, XSS + real `SyncService` zero-plaintext round-trip tests done |
| On-Device AI model weights, 30+30 audio WER eval, RAM/battery/thermal profiling | Part 24 follow-up | Experimental default-OFF flags, Voice Diary typed fallback, RAM-gated allowlisted `OfflineToolRouter` (44-prompt EN/BN/Banglish eval), local Naive Bayes auto-categorizer, ADR-0022 receipt extractor, and unified AI Settings screen done; real Whisper/STT weights & device telemetry **not measured** |
| Shared Spaces native `libsodium` FFI binding & independent third-party crypto audit | Part 22 follow-up | ADR-0028 & second security review written first, NestJS ciphertext-only `SpacesService`/`SpacesController`, audited OpenSSL X25519+HKDF+AES-256-GCM multi-user tests (add/RBAC/LWW/tombstone/remove+rotate/8-cap/quests privacy), DB v7, and `EXPERIMENTAL` default-OFF UI done |
