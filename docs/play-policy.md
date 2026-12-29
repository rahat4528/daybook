# Google Play Policy & Android Permission Declarations

This document tracks every sensitive Android permission/API used or deferred by DayBook, along with its justification and Play Console declaration status.

---

## 1. Active Permissions in `AndroidManifest.xml`

| Permission / API | Used By | Policy Justification | Play Console Declaration |
| --- | --- | --- | --- |
| `INTERNET` | Open-Meteo weather updates & future sync | Standard normal permission; no user-facing prompt | None required |
| `SCHEDULE_EXACT_ALARM` / `USE_EXACT_ALARM` | **Wake Quest alarms ONLY** (`AlarmPlatformChannel.kt`) | Alarm clock is a core user-facing feature requiring `AlarmManager.setAlarmClock()`. **Never used for Part 16 automations or mode schedules** (Amendment D). | Declare exact alarm use case (Alarm Clock app) |
| `USE_FULL_SCREEN_INTENT` | Wake Quest ringing screen (`AlarmActivity`) | Core alarm clock functionality on locked screen | Full-screen intent declaration (Android 14+ alarm clock) |
| `FOREGROUND_SERVICE` + `FOREGROUND_SERVICE_MEDIA_PLAYBACK` | `AlarmForegroundService` | Plays alarm audio reliably with volume ramp while ringing | Foreground service type: `mediaPlayback` |
| `POST_NOTIFICATIONS` | Wake Quest, reminders, opt-in nudges, automation `show_notification` | Runtime permission (Android 13+); app works if denied | Standard runtime disclosure |
| `RECEIVE_BOOT_COMPLETED` | `BootCompletedReceiver` | Re-arms Wake Quest alarms (target) and **inexact** Part 16 schedules after reboot/time/timezone change | Standard manifest permission |
| `WAKE_LOCK` / `VIBRATE` | Wake Quest alarm ringing | Keeps CPU awake during active ringing | Standard normal permission |
| `ACCESS_NOTIFICATION_POLICY` *(Part 16)* | Optional `set_dnd` automation action (`AutomationPlatformChannel.kt`) | Special app access granted manually by user in **Do Not Disturb access** settings. Only toggles priority/all interruption filter when an automation runs. Denying it only blocks `set_dnd` (`blocked_permission`); all other features work normally. | Document in privacy policy & in-app rationale |

---

## 2. Amendment D — Exact vs. Inexact Alarm Separation

- **Wake Quest alarms**: use `AlarmManager.setAlarmClock()` (exact, user-visible alarm icon).
- **Part 16 `schedule` rule triggers & `mode_schedules`**: use **inexact** `AlarmManager.setAndAllowWhileIdle()` (and/or WorkManager when migrated in Storage Foundation). Exact alarm APIs must NOT be used for routine background automation.

---

## 3. Deferred Permissions (NOT in `AndroidManifest.xml` yet)

| Permission / API | Deferred To | Reason |
| --- | --- | --- |
| `READ_CALENDAR` | Part 26 | `calendar_event_start` trigger and `calendar_keyword` mode source remain enum-reserved and marked `"Coming in Part 26"` |
| `ACCESS_BACKGROUND_LOCATION` | Part 20 | Requires prominent in-app disclosure, privacy policy update, and Play Console review video before adding |
| Health Connect read permissions (steps, sleep) | Part 26 | Requires Play Console Health Connect declaration & data safety form |
| `UsageStats` | Not currently used | Do not add without explicit ADR & Play Console justification |
