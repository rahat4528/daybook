# ADR-0016: Life Areas, Balance Index Formula, Locale Week Start, and v2 JSON Persistence

- **Status:** Accepted
- **Date:** 2026-12-29
- **Context:** Part 15 — Life Areas and Balance Wheel (DayBook v3 Expansion)

---

## 1. Decision Summary

1. **Named Neglect Penalty Weight (`lambda = 0.25`)**
   - For each active area $i$ that has an active weekly target $T_i > 0$:
     $$s_i = \min\!\left(\frac{\text{actual}_i}{T_i},\ 1.0\right)$$
   - Untargeted areas are rendered as dotted reference spokes on the balance wheel and **excluded** from the Balance Index mean and minimum.
   - Untagged items (`area_id == null`) are **excluded** from the Balance Index and displayed separately as `"Unassigned: N"`.
   - Let $S = \{s_1, \dots, s_k\}$ with $k \ge 1$, $\bar{S} = \frac{1}{k}\sum s_i$, and $s_{\min} = \min(S)$.
   - Penalty and Balance Index:
     $$\text{penalty} = \lambda \cdot (\bar{S} - s_{\min}), \qquad \lambda = 0.25$$
     $$\text{BalanceIndex} = \operatorname{clamp}(\bar{S} - \text{penalty},\ 0.0,\ 1.0)$$
   - Displayed as a `0–100` integer in the UI alongside the raw penalty and the lowest-scoring area name.
   - **Properties**:
     - Bounded strictly in $[0.0, 1.0]$.
     - Zero penalty when all targeted areas score equally or when $k = 1$.
     - Monotonically non-decreasing in every individual $s_i$: since $\lambda = 0.25 \le 1$, increasing any non-minimum score shifts $\bar{S}$ by $+\frac{1-\lambda}{k}\delta > 0$, and increasing the unique minimum score shifts both $\bar{S}$ and $s_{\min}$ positively.
   - **Immutability of History**: Every `AreaSnapshot` stores `lambda_weight` (and `week_start_day`) so changing `lambda` later never rewrites historical quarterly snapshots.

2. **Locale-Aware `week_start_day` & Deterministic `week_key`**
   - We verified week-start data directly against both the bundled `intl-0.20.3` package and Unicode CLDR `weekData`:
     - **`intl-0.20.3` (`lib/src/data/dates/symbols/bn.json`)**: `bn_BD.json` is not bundled separately; `bn_BD` falls back to `bn.json`, which defines `"FIRSTDAYOFWEEK": 6` (0-indexed with Monday = 0, so `6` = **Sunday**) and `"WEEKENDRANGE": [5, 6]`. Note: the `bn.json` weekend range `[5, 6]` is an upstream `intl` fallback discrepancy because Bangladesh's official weekend is **Friday and Saturday** (`[4, 5]`).
     - **Unicode CLDR `weekData` (`BD`)**: `firstDay = "sun"` (**Sunday**).
     - `en_US`: `FIRSTDAYOFWEEK = 6` (**Sunday**).
     - `en_GB`: `FIRSTDAYOFWEEK = 0` (**Monday**).
   - Default `week_start_day` uses Dart's `DateTime.weekday` numbering (`1` = Monday ... `7` = Sunday), derived from `intl`'s `FIRSTDAYOFWEEK`:
     `dartWeekday = intlFirstDayOfWeek + 1` → **`7` (Sunday)** for `bn_BD`, `bn`, and `en_US`; **`1` (Monday)** for `en_GB`.
   - Users can override `week_start_day` to **any** day (`1..7`) in Settings or Life Areas.
   - **`week_key` Derivation**: ISO week numbers assume Monday start and suffer week-52/53 ambiguity across year boundaries. Instead, `week_key` is derived directly from the local calendar date of the week's first day plus the start day:
     $$\text{daysSinceStart} = (\text{date.weekday} - \text{weekStartDay} + 7) \bmod 7$$
     $$\text{weekStart} = \text{date} - \text{daysSinceStart}$$
     $$\text{week\_key} = \texttt{YYYY-MM-DD\_d<weekStartDay>}$$
     Example: for `2026-12-31` (Thursday) with `week_start_day = 7` (Sunday), `weekStart = 2026-12-27`, so `2026-12-27` through `2027-01-02` all share `week_key = "2026-12-27_d7"`. Zero collisions across year boundaries or mid-week start-day changes.

3. **Estimated Hours Transparency (Pre-Part 17)**
   - Until Part 17 introduces real `time_entries`, weekly `hours_per_week` sums actual minutes from `focus_sessions`, falling back to `estimated_minutes` of completed tasks only when no focus session references that task (preventing double-counting).
   - Whenever any portion of an area's hours comes from task estimates, `AreaMetric.hasEstimatedHours = true` and the UI **and** TalkBack label explicitly include `"≈ estimated"` (Bangla: `"≈ আনুমানিক"`).

4. **Non-Destructive Backfill Policy**
   - Seeded demo records map by category to default `area_id`.
   - Existing real user items imported from `v1` stay `area_id = NULL` (no silent mutation).
   - A one-time review sheet (`"Suggest areas for N untagged items"`) supports bulk apply, per-item editing, and undo.
   - New items get a prefilled, editable suggestion derived from category.

5. **Repository Ports & Atomic `v1 → v2` JSON Migration**
   - All Part 15 domain logic and UI talk through `AreaRepositoryPort` / `AppStateStorePort` interfaces rather than calling `LocalStorageService` directly, allowing the planned **Storage Foundation** (Drift + SQLCipher + FTS5) to replace the JSON store cleanly after Part 16 and before Part 17.
   - On migration from `v1 → v2`, `daybook_state_v1.json` is first copied to `daybook_state_v1.json.bak`, migrated JSON is written to a `.tmp` file (`flush: true`), and then renamed atomically over the state file. Corrupted JSON fails safe without overwriting the source file and preserves the backup.

---

## 2. Consequences

- **Positive**: Culturally accurate default week start for Bangladesh; immutable historical snapshots; full accessibility via TalkBack semantics and linear list toggle; zero silent mutation of user data; clean port boundary ready for Drift + SQLCipher.
- **Negative / Known Gap**: Until the Storage Foundation part completes, `daybook_state_v1.json` (schema v2) remains **unencrypted on disk**. This is stated plainly in `docs/threat-model.md` and `README.md`.
