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
| Real `time_entries` replacing task-estimate fallback | Part 17 | Until then, task `estimated_minutes` fallback is explicitly labeled `"≈ estimated"` |
| Routine player (`start_routine` automation action) | Part 18 | Port must report `"Unavailable until Part 18"` |
| Geofences & Saved Places (`place_arrive`/`place_leave` triggers & mode source) | Part 20 | Port must report `"Unavailable until Part 20"` |
| `READ_CALENDAR` permission, `calendar_event_start` trigger, `calendar_keyword` mode source | Part 26 | Enum values kept in schema; manifest omits `READ_CALENDAR` until Part 26 |
| Local encryption at rest (Drift + `sqlite3mc` SQLCipher 4 compat + FTS5) | Storage Foundation (done) | APK `libsqlite3mc.so` bundling verified; real-device Keystore test pending |
