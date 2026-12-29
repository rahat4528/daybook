# DayBook Accessibility & Inclusion Audit (Part 25)

**Audit Date:** 2026-12-30  
**Scope:** Automated static code audit across all **46** files under `lib/presentation/` + theme/contrast verification.  
**Real-Device TalkBack:** **not measured** (requires physical Android device/emulator with TalkBack enabled).  
**Google Accessibility Scanner:** **not measured** (requires Android device/emulator).

---

## 1. Automated Static Audit Results (`IconButton` labels)

| Metric | Before Part 25 | After Part 25 | Notes |
| --- | ---: | ---: | --- |
| UI files scanned (`lib/presentation`) | 44 | 46 | Added `accessibility_screen.dart` & `visual_alarm_pulse.dart` |
| Total `IconButton(` occurrences | 75 | 75 | Heuristic static scan (`-Context 0,8` for `tooltip:`) |
| Missing `tooltip:` (TalkBack "Unlabeled button" risk) | **31** | **17** | **14 fixed** in core primary flows |

### Fixed in Part 25 (14 Primary-Flow Buttons)
- `lib/presentation/screens/alarm_screen.dart` (3 fixed: close dialog, add alarm, delete alarm)
- `lib/presentation/screens/tasks_screen.dart` (3 fixed: close sheet, add subtask, add task)
- `lib/presentation/screens/book_screen.dart` (3 fixed: previous month, next month, clear search/filter)
- `lib/presentation/screens/planner_screen.dart` (1 fixed: remove plan block)
- `lib/presentation/screens/assistant_screen.dart` (1 fixed: send message)
- `lib/presentation/screens/wake_quest_screen.dart` (1 fixed: test voice challenge match)
- `lib/presentation/widgets/task_card.dart` (2 fixed: mark complete/blocked, expand/collapse subtasks)

### Open Remaining Items (17 Secondary / Modal Buttons)
Not blockers for unit/static gates, tracked for follow-up sweep before real-device TalkBack sign-off:
- `alarm_health_screen.dart:119`
- `life_admin_screen.dart:330`
- `links_screen.dart:342`, `:364`
- `modes_screen.dart:404`, `:448`
- `money_screen.dart:79`
- `rules_screen.dart:225`
- `rule_builder_sheet.dart:327`
- `security_lock_screen.dart:154`, `:162`
- `sleep_tracker_screen.dart:106`
- `time_tracking_screen.dart:521`
- `trips_screen.dart:570`
- `briefing_sheets.dart:42`, `:176`
- `task_card.dart:247` (confirm whether nested/secondary delete button or scan line shift)

---

## 2. Color Contrast & Theme Verification
Computed via `ContrastAuditHelper.contrastRatio` (WCAG 2.1 relative luminance formula):
- Standard accent `#B6FF00` on `#000000`: verified **> 16:1** (tested in `part25_accessibility_test.dart`, WCAG AAA).
- High-contrast accent `#D4FF00` on `#000000`: verified **> 18:1** (WCAG AAA) with thicker borders (`2.0 px`) and boosted secondary text (`#E5E5E5`).
- Black label `#000000` on `#B6FF00` / `#D4FF00`: verified **> 16:1** (WCAG AAA).
- No information conveyed by color alone: categories use icons/labels; deaf/hard-of-hearing alarms pair vibration patterns + large visual pulse (`VisualAlarmPulse` with `liveRegion: true`).

---

## 3. Bangla Dyslexia Font Verification
- Checked **OpenDyslexic** (SIL OFL v1.1) and **Atkinson Hyperlegible** (SIL OFL): **neither supports Bengali script**, conjuncts (*jukto-borno*), or vowel matras.
- No widely distributed standalone SIL OFL Bengali dyslexia font was verified.
- **Decision**: DayBook does **not** ship or promise a dyslexia font toggle for Bangla. Instead, reading comfort exposes adjustable text scale (`0.85x–2.0x`), line height (`1.2–2.2`, default `1.5`), and letter spacing (`0.0–2.0 px`), and recommends **Noto Sans Bengali** (SIL OFL) for future bundled fonts.

---

## 4. Real-Device Primary Flow Checklist (Pending Hardware)

| Primary Flow | TalkBack Status | Notes |
| --- | --- | --- |
| Today home & quick capture | not measured | Tooltips & Simplified Mode wired |
| Add/complete/expand task | not measured | Primary `IconButton` tooltips fixed |
| Planner add/remove block | not measured | Remove block tooltip fixed |
| Book month navigation & filter | not measured | Prev/Next/Clear tooltips fixed |
| Alarm create/delete & visual pulse | not measured | Tooltips + `VisualAlarmPulse` live region added |
| Hands-Free voice commands | not measured | Typed fallback + spoken confirmation strings active; native STT/TTS plugins not bundled yet |
| External keyboard `Tab` focus rings | not measured | `OrderedTraversalPolicy` + lime/white focus rings wired in `AccessibleTheme` |

---

## 5. Hardware & Native Plugin Gaps (Honest Disclosure)
- Native Android **Speech-to-Text (`speech_to_text`)** and **Text-to-Speech (`flutter_tts`)** plugins are not yet added to `pubspec.yaml`; Hands-Free Voice Mode runs via `SpeechInputPort` / `SpeechOutputPort` with working typed fallback and spoken confirmation transcripts.
- Native Android **camera torch / flashlight blink** (`CameraManager.setTorchMode`) and **custom vibration waveforms** (`VibrationEffect.createWaveform`) are not yet wired via Kotlin MethodChannel; exact millisecond arrays (`AlarmVibrationPattern.patternMs`) and visual pulse are implemented.
