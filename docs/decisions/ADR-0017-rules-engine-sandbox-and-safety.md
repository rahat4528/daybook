# ADR-0017: Sandboxed Automation Rules Engine, Safety Caps & Inexact Scheduling

- **Status:** Accepted
- **Date:** 2026-12-29
- **Context:** Part 16 — Modes and Automations (DayBook v3 Expansion)

---

## 1. Decision Summary

1. **Sandboxed AST Interpreter (No Dynamic Code, No Regexes)**
   - Rules conform to a strict versioned JSON schema (`schema_version: 1`) validated by [`RuleSchemaValidator`](../../lib/domain/services/rule_schema_validator.dart).
   - Unknown keys, unknown trigger/condition/action types, oversized strings (`> 200` chars), `> 10` conditions, `> 5` actions, and non-allowlisted `open_screen` routes are rejected.
   - Zero `eval`, zero dynamic code loading, zero shell execution, and zero regular expressions (avoids ReDoS on untrusted rule text or AI proposals).

2. **Mandatory Loop, Depth, Cooldown & Cap Guards**
   - `cooldown_minutes >= 1` and `1 <= max_runs_per_day <= 50` are **mandatory** schema constraints.
   - `MAX_CHAIN_DEPTH = 3`: every secondary event increments `depth + 1` and copies `visitedRuleIds` (plus the emitting `rule.id`).
   - Direct (`A → A`) and indirect (`A → B → A`) cycles are flagged via save-time DFS warning **and** hard-blocked at runtime with `status = 'blocked_loop'`.
   - Global kill-switch (`automations_paused`) halts all evaluations immediately (`status = 'skipped_paused'`).
   - Every evaluation attempt writes an audit entry to `rule_runs` with a machine status and human-readable reason.

3. **AI `create_rule` Proposal-Only Gate**
   - `create_rule` is listed in both `AssistantToolEngine.allowlistedTools` (17 total) and `proposalOnlyTools`.
   - It validates the JSON proposal via `RuleSchemaValidator.validateJson` (including cycle detection) and **always** returns `ToolCallStatus.proposed` (`needsConfirmation: true`). It never saves a rule until the user explicitly approves.

4. **Auto-Switch Confirmation Policy (First 3 Prompts)**
   - Every `ModeSchedule` tracks `auto_switch_confirm_count` and `auto_switch_policy` (`ask | auto_allow | auto_deny`).
   - The first 3 times an auto-switch fires, the user is prompted for confirmation. On the 3rd decision, the policy locks to `auto_allow` or `auto_deny` (user-editable later).

5. **Inexact Alarms by Default (Amendment D) & Deferred Ports**
   - Schedule triggers and mode schedules use **inexact** `AlarmManager.setAndAllowWhileIdle(...)` via `AutomationPlatformChannel.kt`, re-armed on `BOOT_COMPLETED`, `LOCKED_BOOT_COMPLETED`, `TIME_SET`, `TIMEZONE_CHANGED`, and `MY_PACKAGE_REPLACED`.
   - Exact `AlarmManager.setAlarmClock()` stays strictly reserved for **Wake Quest** alarms.
   - `ACCESS_NOTIFICATION_POLICY` (Do Not Disturb special access) is optional and user-granted in Settings; denial logs `blocked_permission` without crashing.
   - `READ_CALENDAR` (`calendar_event_start` trigger and `calendar_keyword` mode source) is **deferred to Part 26** and omitted from `AndroidManifest.xml`.
   - `place_arrive`/`place_leave` (Part 20) and `start_routine` (Part 18) use typed adapter ports that honestly report `"Unavailable"` until those Parts ship.
   - Ramadan Mode preset includes an explicit UI label `"Ramadan tools not built yet"` — no faked Sehri/Iftar data.

6. **Atomic `v2 → v3` JSON Migration**
   - Local storage remains **unencrypted JSON** until the **Storage Foundation** (Drift + SQLCipher + FTS5) part ships after Part 16 and before Part 17.
   - `LocalStorageService` backs up to `.bak`, writes migrated `v3` data to `.tmp`, and renames atomically.

---

## 2. Consequences

- **Positive**: Deterministic, auditable, crash-safe rules engine with strong runaway prevention and Play-policy-friendly inexact scheduling.
- **Negative / Known Gap**: Real-device reboot testing and idle battery telemetry are **not measured** yet; local storage remains unencrypted JSON until Storage Foundation.
