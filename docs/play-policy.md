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
| `READ_CALENDAR` | Part 26 *(deferred from manifest)* | ICS import/export works offline without permissions; only add `READ_CALENDAR` if optional live device-calendar sync is shipped with runtime disclosure |
| `ACCESS_BACKGROUND_LOCATION` | Part 20 *(manifest declaration deferred until Play Console video review)* | **Two-step prominent in-app disclosure implemented in `PlacesScreen` (`Permissions` tab)**; zero continuous location tracking; max 100 OS-managed `GeofencingClient` geofences prioritized by visit count; **NO `FOREGROUND_SERVICE_LOCATION`** (disallowed for geofencing by Play policy). Before adding to `AndroidManifest.xml`, submit Play Console Permissions Declaration Form + demo video + updated Privacy Policy. |
| Health Connect read-only (`android.permission.health.READ_STEPS`, `android.permission.health.READ_SLEEP`) | Part 26 *(manifest declaration deferred until Play Health Apps declaration)* | Strictly **read-only** (zero `WRITE_*` permissions); prominent in-app rationale gate implemented in `HealthConnectService` & `IntegrationsScreen`. Before adding to `AndroidManifest.xml` & binding native SDK: (1) complete Play Console **Policy > App content > Health apps** declaration, (2) verify **Organization Account** status if categorized as health, (3) publish Privacy Policy explicitly detailing local Health Connect handling, (4) map every declared scope directly to visible UI. |
| `UsageStats` | Not currently used | Do not add without explicit ADR & Play Console justification |
