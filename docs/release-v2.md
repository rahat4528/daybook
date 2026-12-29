# DayBook v2.0 Staged Rollout & Release Checklist

**Release Candidate Date:** 2026-12-30  
**Encrypted DB Schema:** `v7` (`daybook_encrypted.sqlite`) + isolated `daybook_vault.sqlite`  
**Open Export Format:** `v1.0.0` (`docs/data-format.md`)

## 1. Staged Rollout with Feature Flags

| Stage | Flag / Module | Default State | Label | Gate to Advance |
| --- | --- | --- | --- | --- |
| **Core (GA Candidate)** | Parts 0–10, 15, 16, 17, 18, 21 (non-Vault), 25, 26 | **ON** | Stable | Real-device QA & production signing keystore |
| **Opt-in Beta** | Part 20 Places (foreground + disclosure), Part 21 Vault PIN | User opt-in | Local-Only | Real-device `FLAG_SECURE`, Play background location video review |
| **Opt-in Experimental** | Part 19 AI Coach (`aiCoachEnabled`) | **OFF** | `EXPERIMENTAL` | Online LLM proxy pre/post safety gate & red-team eval |
| **Opt-in Experimental** | Part 24 Voice Diary, Offline Tool Router, Auto-Categorizer, Receipt Extraction | **OFF** | `EXPERIMENTAL` | 30 BN + 30 EN WER clips + RAM/battery/thermal profiling |
| **Opt-in Experimental** | Part 22 Shared Spaces & Social Quests (`sharedSpacesEnabled`) | **OFF** | `EXPERIMENTAL` | Native `sodium_libs` FFI + independent crypto audit |

## 2. Pre-Release Gate Status
- [x] `flutter analyze`: **0 issues**
- [x] `flutter test`: **260 / 260 passed**
- [x] `backend` `tsc` + QA (`26/26`) + Spaces E2EE (`2/2`): **passed**
- [x] `web-companion` crypto/XSS/SyncService (`5/5`): **passed**
- [x] `website/verify_website.js`: **20 / 20 passed**
- [x] Open ZIP lossless export/import round-trip verified (500 entries, 100 tasks, 50 expenses, media)
- [x] Threat model + MASVS v2.1 self-assessment updated (`docs/threat-model.md`, `docs/masvs-self-assessment.md`)
- [ ] Configure production release signing keystore (currently debug keys in `android/app/build.gradle.kts`)
- [ ] Rebuild & smoke-test signed release APK (includes Part 21 `FLAG_SECURE` + Part 26 `shortcuts.xml`)
- [ ] Run `npm install && npm audit && npm run build` inside `web-companion/` (configured in `ci/ci.yml`)
- [ ] Complete real-device performance, battery, OEM alarm, TalkBack & Accessibility Scanner measurements
- [ ] Complete Play Console declarations for gated permissions (`ACCESS_BACKGROUND_LOCATION`, `READ_STEPS`, `READ_SLEEP`, `READ_CALENDAR`) before adding them to `AndroidManifest.xml`
