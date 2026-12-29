# ADR-0027: On-Device AI Voice Diary, Offline Tool Router, and Auto-Categorization

- **Status**: Accepted (Part 24 — Experimental, behind default-OFF flags)
- **Date**: 2026-12-30

## Context
Part 24 introduces experimental on-device AI capabilities behind opt-in feature flags: Voice Diary transcription, an offline fixed-tool fallback router (RAM-gated), on-device auto-categorization trained strictly on the user's history, receipt extraction honoring ADR-0022, and a unified AI controls screen.

## Voice Diary Options Comparison (Offline Speech Packs vs. Small Whisper-Class Model)

| Criterion | OS Offline Speech Packs (Android `SpeechRecognizer`) | Small Whisper-Class Model (`whisper.cpp` / ONNX `tiny`/`base`) |
| --- | --- | --- |
| App binary / download size | Small (OS-managed pack; exact device size **not measured**) | Large (~75 MB `tiny` to ~145 MB `base` quantized; exact DayBook bundle **not measured**) |
| Bangla (`bn-BD`) accuracy (WER on 30 recorded clips) | **not measured** | **not measured** |
| English accuracy (WER on 30 recorded clips) | **not measured** | **not measured** |
| Latency / tokens per second on target Android phone | **not measured** | **not measured** |
| Battery impact / thermal behavior | **not measured** | **not measured** |
| Privacy | On-device when offline pack enforced; OS-dependent | Fully self-contained on-device; zero network calls |
| Current DayBook status | `UnavailableVoiceDiaryPort` with **typed fallback always active** | Not bundled yet (requires user-recorded 30 BN + 30 EN eval clips first) |

## Decisions

1. **All experimental flags default `false`**
   - Stored in encrypted `settings['onDeviceAiFlags']` (`OnDeviceAiFlags`). With all flags off, routing, categorization, receipt extraction, and voice diary hooks are no-ops.

2. **Fixed-tool allowlist + RAM gate (`minRamGbForOfflineModel = 4`)**
   - `OfflineToolRouter` emits ONLY tool names in `AssistantToolEngine.allowlistedTools` and forces `requiresConfirmation: true` for destructive/proposal tools and prompt injections.
   - Devices below the configured RAM threshold degrade gracefully to manual controls rather than OOM-crashing on local model weights.

3. **Suggestion-only Naive Bayes auto-categorizer**
   - `OnDeviceAutoCategorizer` trains strictly on local `TaskItem` titles/notes (`>= 3` samples) and returns `AutoCategorySuggestion?` — never silently modifies user tasks.

4. **Receipt extraction respects ADR-0022**
   - Digits/English extraction only; detects Bengali Unicode (`\u0980-\u09FF`) and displays a manual-verification caveat because ML Kit Text Recognition v2 does not cover Bengali.
