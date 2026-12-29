# ADR-0021: Saved Places, Geofence Cap, Commute Learning & Prominent Disclosure

## Status
Accepted

## Context
Part 20 introduces context awareness via user-defined Saved Places (`home`, `campus`, `work`, `mosque`, `market`), arrive/leave transitions feeding entries/automations/Modes, learned commute durations with rain-adjusted `"Leave now"` reminders, an optional on-device Day Map deletable per day, and a Google Play-compliant two-step location disclosure flow.

## Decision
1. **No Continuous Location Tracking & No `FOREGROUND_SERVICE_LOCATION`**:
   - Per Google Play 2026 policy, geofencing **must NOT** use a Location Foreground Service. When native Android geofencing is bound (`play-services-location` `GeofencingClient` + `BroadcastReceiver` + `PendingIntent`), only OS-managed arrive/leave transitions are used.
   - `ACCESS_BACKGROUND_LOCATION` stays **deferred from `AndroidManifest.xml`** until the Play Console Permissions Declaration Form, demo video, and updated privacy policy URL are ready for submission.
2. **Hard 100-Geofence Platform Cap**:
   - Android enforces a maximum of **100 active geofences per app per user** (`GEOFENCE_TOO_MANY_GEOFENCES`).
   - `PlaceService.selectActiveGeofences()` prioritizes enabled places by `visitCount DESC, lastVisitedAt DESC`, capped strictly at `100`.
3. **Encrypted DB Schema v3 → v4 (`lib/data/database/daybook_database.dart`)**:
   - Adds `places`, `place_events`, and `commute_stats` inside `onCreate` and `onUpgrade(from < 4)`.
   - All location visits remain strictly on-device, encrypted at rest, never uploaded, and excluded from AI context.
   - `deleteDayMapForDay(dayKey)` deletes both `place_events` and matching Day Map entries for that day and recomputes `commute_stats`.
4. **Commute Learning & `"Leave now"` Math (`lib/domain/services/commute_learner.dart`)**:
   - Pairs each `leave(A)` followed within `4 hours` by `arrive(B)` (`A != B`).
   - Groups by `(fromPlaceId, toPlaceId, timeBucket)` (`morning`, `midday`, `evening`, `night`) and takes the median duration.
   - `"Leave now"` = `arrivalDeadline - (learnedDuration + userBuffer + (isRaining ? rainAdjustment : 0))`.
5. **Two-Step Prominent Disclosure & Independent Denial**:
   - Foreground disclosure must be accepted before background disclosure can be accepted (`PlaceService.acceptBackgroundDisclosure()` returns `false` otherwise).
   - Denying location permissions leaves Saved Places, manual check-in/out, commute learning, `"Leave now"` calculations, Day Map, and Part 16 rule/mode tests working independently.

## Consequences
- Domain logic, encrypted persistence, Part 16 `LocalPlaceEventSource` wiring, UI, and Play policy disclosures are complete and tested offline.
- Native Android `play-services-location` `GeofencingClient` integration and real-device indoor/transit/reboot/battery measurements remain **pending / not measured**.
