# ADR-0019: Time Tracking, Idle Detection & Shrunk-Median Estimate Calibration

## Status
Accepted

## Context
Through Part 15 (Life Areas) and Part 16 (Modes & Automations), weekly area hours fell back to task `estimated_minutes` (`"≈ estimated"`) whenever no `FocusSession` was linked. Part 17 introduces real tracked `time_entries`, weekly area time budgets, an overlay timeline ("Where did my time go"), and statistically grounded estimate calibration without silently mutating user estimates.

## Decision
1. **Encrypted Database Schema v1 → v2 (`lib/data/database/daybook_database.dart`)**:
   - Adds `time_entries(id, task_id, area_id, start_ts, end_ts, source, raw_json)` and `calibration_stats(bucket_key, sample_count, shrunk_factor, raw_json)` inside `MigrationStrategy.onUpgrade` (`from < 2`) and `onCreate`.
   - Active timer state (`activeTimer`), configurable `timeIdleThresholdMinutes` (default `45`), `useCalibratedDurationsInPlanner` (default `false`), and `areaWeeklyBudgetsMinutes` persist in the encrypted `settings` table.
2. **No Duplicate Counting with Focus Sessions**:
   - `FocusService.completeSession` invokes `timeTrackingService.recordFromFocusSession(session)` idempotently (`id = 'te_focus_${session.id}'`).
   - `BalanceCalculator` skips `TimeEntrySource.focus` records whose `FocusSession` is already present, counts `timer`/`manual` `time_entries` as real tracked minutes, and clears the `"≈ estimated"` fallback for any task with real `time_entries`.
3. **Idle Prompting (Offline-Safe, No Extra Permissions)**:
   - In-app idle check compares `now - activeTimer.lastConfirmedAt >= idleThresholdMinutes`.
   - Users choose **Keep going** (resets `lastConfirmedAt`) or **Stop at idle cutoff** (`lastConfirmedAt + idleThresholdMinutes`, flagged `idleFlagged: true`) so forgotten overnight timers do not distort calibration.
   - Deliberately avoids exact alarms or background foreground-service polling for idle checks (Play policy conservative default).
4. **Estimate Calibration Formula (`lib/domain/services/estimate_calibrator.dart`)**:
   - Grouping key: `(area_id ?? lower(category), size_bucket)` where `small <= 20m`, `medium 21..45m`, `large > 45m`.
   - Ratio: `actual_minutes / estimated_minutes`, clamped to `[0.25, 4.0]` to limit extreme outlier distortion.
   - Rolling window: last `maxWindow = 30` completed tasks with real tracked `time_entries` (`actual > 0`, `estimate > 0`).
   - Minimum sample gate: **`n >= 8`** before showing suggestions or applying planner calibration.
   - Shrinkage toward `1.0`: `w = n / (n + 5)`, `factor = w * median + (1 - w) * 1.0`.
   - **Never silent**: suggestions render inline on tasks and in the Calibration screen with explicit Apply + Undo. Auto-planner uses calibrated durations **only** when the user enables `"Use calibrated durations"`.
5. **Honest Out-of-Sample MAPE Evaluation**:
   - Walks completed samples chronologically; evaluates `APE = |actual - predicted| / actual` strictly on samples that already had `>= 8` prior tasks in the same bucket (zero data leakage).
   - When `evaluatedCount == 0`, returns `isMeasured: false` and displays `"Not measured"` instead of inventing accuracy numbers.

## Consequences
- Encrypted `time_entries` replace task estimate fallbacks cleanly in the Balance Wheel (resolving Amendment B).
- `time_entries` and `calibration_stats` remain excluded from AI context unless explicitly approved.
- Background OS push notification for `"Still working?"` while app is force-closed is deferred (in-app idle banner/check is implemented now).
