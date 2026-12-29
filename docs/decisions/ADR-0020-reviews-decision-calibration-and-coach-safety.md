# ADR-0020: Periodic Reviews, Life Chapter PDFs, Decision Calibration & Coach Safety Gating

## Status
Accepted

## Context
Part 19 adds structured reflection (weekly, monthly, quarterly reviews), Life Chapters exported as PDF, a Decision Journal with confidence-versus-outcome calibration, and an optional, experimental AI Coach behind a feature flag (`default: false`). Safety requirements mandate verified Bangladesh crisis helplines, strict refusal of medical/legal advice, PII redaction, and an honest evaluation in `docs/eval.md`.

## Decision
1. **Encrypted DB Schema v2 → v3 (`lib/data/database/daybook_database.dart`)**:
   - Adds `reviews`, `review_answers`, `chapters`, `decisions`, and `decision_reviews` tables inside `onCreate` and `onUpgrade(from < 3)`.
   - Persists `aiCoachEnabled` (default `false`) in the encrypted `settings` table.
2. **Offline Book Integration**:
   - Saving a weekly, monthly, or quarterly review writes a summary entry to `EntriesRepository` using `EntryType.manualNote` with `payload['action'] = 'period_review'` so existing exhaustive `EntryType` switches remain stable while appearing directly on the Day Page / Book timeline.
3. **Life Chapter PDF Export**:
   - Uses the existing `pdf` package (`pw.Document`) styled in OLED black/lime (or print B&W) with goals, photo reference paths, and chapter summary.
4. **Decision Calibration Math (`lib/domain/services/decision_calibration.dart`)**:
   - Outcome scores use `[0.0, 1.0]` (`0.0 = Missed`, `0.5 = Partial`, `1.0 = Happened`).
   - Brier score: mean of `(confidence / 100 - outcomeScore)^2` (lower is better; `0.0` perfect).
   - Bias: `meanConfidencePercent - meanOutcomePercent` (positive = overconfident).
   - 5 fixed bins (`0–20%`, `21–40%`, `41–60%`, `61–80%`, `81–100%`).
5. **AI Coach Safety Gating & Honest Scope (`lib/domain/services/coach_safety_service.dart`)**:
   - Strictly experimental (`default OFF`), explicitly labeled `"EXPERIMENTAL • NOT THERAPY"`.
   - Local deterministic safety gate runs BEFORE any coaching text is generated:
     - Self-harm / crisis signals across English, Bangla, and Banglish stop coaching immediately and return a short supportive message + **verified Bangladesh helplines** (`docs/helplines-bd.md`).
     - Medical/legal advice prompts return a firm refusal redirecting to qualified professionals.
   - `redactContext()` scrubs emails, BD phone numbers, 12–19 digit account/card numbers, and `password`/`pin`/`otp`/`token`/`secret` assignments before presenting reviewed context.
   - **Online LLM proxy wiring**: not yet connected to the backend in this Part; Coach currently runs deterministic safety-gated reflective planning questions offline. Connecting to a live LLM endpoint later must preserve this exact local safety gate both pre-send and post-response.

## Consequences
- Reviews, Chapters, Decisions, and calibration charts work 100% offline.
- Keyword/phrase crisis detection cannot catch every subtle or euphemistic crisis expression (documented honestly in `docs/eval.md` alongside exact prompt test results).
