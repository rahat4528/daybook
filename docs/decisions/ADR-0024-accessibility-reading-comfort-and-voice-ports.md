# ADR-0024: Accessibility Reading Comfort, Theme Variant, and Voice Mode Ports

- **Status**: Accepted (Part 25)
- **Date**: 2026-12-30

## Context
Part 25 requires reading comfort controls, a high-contrast variant, reduced motion, large-touch mode (`56–64 dp`), simplified mode, external keyboard focus rings, deaf/hard-of-hearing alarm cues, hands-free voice mode across primary flows, and an honest Bangla dyslexia font check.

## Decisions

1. **Persist `AccessibilitySettings` inside encrypted DB `settings` table**
   - Avoids an unnecessary schema bump beyond v6 while keeping preferences encrypted at rest in `daybook_encrypted.sqlite`.

2. **High-contrast OLED variant (`#D4FF00` lime + `2.0 px` `#8C8C8C` borders + `#E5E5E5` secondary text)**
   - Preserves DayBook's pure black/white/lime palette invariant with zero extra hues.
   - Raises contrast further and visibly thickens borders and keyboard focus rings (`3.0 px` white when high-contrast is enabled).

3. **Large-touch mode uses `60 dp` minimum target size**
   - Centered in the `56–64 dp` specification; applied via `ElevatedButtonTheme`, `OutlinedButtonTheme`, `TextButtonTheme`, and `IconButtonTheme`.

4. **Do NOT promise a Bangla dyslexia font**
   - Verified OpenDyslexic (SIL OFL v1.1) and Atkinson Hyperlegible (SIL OFL) lack Bengali script coverage. Adjustable text scale, line height (`1.5` default), and letter spacing address readability honestly without shipping a misleading toggle.

5. **Port-based Hands-Free Voice Mode**
   - `SpeechInputPort` and `SpeechOutputPort` decouple flow logic (`plan`, `add_task`, `log_mood`, `alarm_dismiss` challenge) from unbundled native STT/TTS plugins, keeping typed fallback and spoken confirmation transcripts fully testable offline.

6. **Deaf/hard-of-hearing alerts never rely on sound alone**
   - `AlarmVibrationPattern` defines exact millisecond waveforms (`strong_pulse`, `sos`, `heartbeat`, `continuous_burst`). `VisualAlarmPulse` renders a high-contrast pulsing banner with `liveRegion: true` semantics and respects `reducedMotion`. Native torch blink and Android `VibrationEffect` channel bindings remain follow-up work.
