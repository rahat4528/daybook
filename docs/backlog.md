# DayBook Known Gaps & Expansion Backlog

This document honestly tracks what is implemented today versus what is planned or deferred, so no partial feature is presented as complete.

---

## 1. Storage Foundation (Hard Prerequisite: after Part 16, before Part 17)

- **Current state**: [`lib/data/database/tables.dart`](../lib/data/database/tables.dart) holds declarative SQLite DDL specs, while runtime persistence uses **unencrypted JSON** via `LocalStorageService` (`daybook_state_v1.json`, bumped to schema `v2` in Part 15 and `v3` in Part 16 with `.bak` backup and atomic temp-file rename).
- **Planned work**: Replace the JSON adapter behind the repository ports (`AreaRepositoryPort`, etc.) with real **Drift + SQLCipher + SQLite FTS5** backed by Android Keystore key wrapping.
- **Hard gate**: Must ship **before Part 17** and is a mandatory prerequisite for **Part 20 (Places / Location)** and **Part 21 (Encrypted Vault)**.
- **Until then**: Do not claim local data-at-rest encryption is active in UI, README, or store listings.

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
| Local encryption at rest (Drift + SQLCipher + FTS5) | Storage Foundation (post-Part 16) | Required before Parts 17, 20, 21 |
