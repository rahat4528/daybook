# ADR-0023: Routine Player Process-Death Recovery and Nightstand Mode

- **Status**: Accepted (Part 18)
- **Date**: 2026-12-29

## Context
Part 18 adds a step-by-step Routine Player (with interruptions/process-death resume, adaptive short mode, streaks, template pack, and live Part 16 `start_routine` integration) plus an OLED Nightstand Mode.

## Decisions

1. **Persisted `routine_runs` snapshot for crash/interruption recovery**
   - Every active run persists `activeSteps`, `currentStepIndex`, `remainingStepSeconds`, `elapsedCurrentStepSeconds`, `stepActuals`, `status`, and `lastTickAt` inside encrypted `daybook_encrypted.sqlite` (schema v6).
   - On resume after a call, app switch, or OS process death (`resumeAfterProcessDeath(now)`), elapsed wall-clock time is deducted from `remainingStepSeconds` and **clamped at `0` for the current step** rather than silently fast-forwarding through the entire routine. This guarantees the user never misses steps silently while away.
   - `RoutinesScreen` observes `WidgetsBindingObserver` (`AppLifecycleState.resumed`) so returning from a phone call or task switch reconciles timers immediately.

2. **Adaptive "short version" uses explicit `isEssential` flags**
   - When running late, launching a routine in short mode executes only steps where `isEssential == true`, preserving step order and user edits.

3. **Part 16 `start_routine` integration via `LiveRoutineRunner`**
   - `AppRepository` now wires `LiveRoutineRunner(routineService)` into `RuleInterpreter`, replacing Part 16's `UnavailableRoutineRunner` stub.

4. **OLED Nightstand burn-in drift & honest hardware gaps**
   - Pure `#000000` background with dim lime clock (`opacity = brightness`, clamped `0.08..1.0`).
   - `NightstandSettings.burnInOffsetForMinute(minuteOfDay)` computes a smooth Lissajous shift (`dx = sin(a) * 20`, `dy = cos(2a) * 28`) every minute.
   - Sleep soundscapes and charging-only wake-lock preferences persist in encrypted settings, but **bundled audio assets, native fade-out audio playback, and native charging wake-lock plugins are NOT yet added**. Both UI and backlog disclose this plainly rather than simulating playback.

5. **Real-device measurements deferred**
   - Overnight battery drain (charging vs. on battery) and physical call/process-death interruption tests are marked `not measured` until run on target Android hardware.
