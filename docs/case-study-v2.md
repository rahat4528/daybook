# DayBook Case Study v2 — Offline-First, Zero-Knowledge Life OS

## Problem Statement
Modern productivity stacks fracture personal context across separate cloud apps (tasks, alarms, finance, habits, notes, calendar), exposing intimate daily data to servers and failing bilingual Bangla/English users when offline.

## Engineering Approach (v1.0 → v2.0 Expansion)
DayBook unifies every domain around an append-only event log (`entries`) and grew in **v2.0** across **13 modular, ADR-backed Parts** (`ADR-0016` to `ADR-0028`):

1. **Encrypted Storage Foundation (`ADR-0018`)**: Replaced legacy JSON storage with **Drift 2.36 + `sqlite3mc` (SQLCipher 4 compat)** + FTS5 (`unicode61 remove_diacritics 0`) and `flutter_secure_storage` v11 (`resetOnError: false`). Upgraded cleanly through **schema v7** with transactional migration verification.
2. **Life Areas, Balance Wheel & Time Calibration (`ADR-0016`, `ADR-0019`)**: Configurable week-start days (`bn_BD` aware), neglect penalty balance formula (`λ = 0.25`), actual-vs-estimate shrinkage calibration (`n/(n+5)`, minimum `n=8`).
3. **Sandboxed No-Code Automations (`ADR-0017`)**: Pure AST/enum rules engine (zero `eval`), mandatory cooldowns/daily caps, chain depth ≤ 3, DFS cycle checks, global pause switch, and `LiveRoutineRunner` integration.
4. **On-Device Places & Isolated Vault (`ADR-0021`, `ADR-0022`)**: Max-100 OS geofence plan without `FOREGROUND_SERVICE_LOCATION`; separate `daybook_vault.sqlite` with distinct key, 100k PBKDF2 PIN, auto-lock handle close, and `FLAG_SECURE` bridge; honest ADR documenting ML Kit's lack of Bengali OCR.
5. **Multilingual Coach Safety, Accessibility & Open Portability (`ADR-0020`, `ADR-0024`, `ADR-0025`)**: Crisis-halting safety gate with verified Bangladesh helplines (`24/24` post-fix), OLED high-contrast `#D4FF00` / `60 dp` / visual alarm pulse, static audit fixing 14/31 primary-flow unlabeled `IconButton`s, and SHA-256 lossless ZIP format (`docs/data-format.md`, verified across 500 entries + 100 tasks + 50 expenses + binary media).
6. **Zero-Knowledge Web Companion & E2EE Shared Spaces (`ADR-0026`, `ADR-0028`)**: Next.js PWA running PBKDF2/AES-256-GCM and ECDH P-256 QR pairing strictly in JS memory (`localStorage` never used), plus ciphertext-only NestJS Spaces enforcing `2–8` members, RBAC, LWW tombstones, and key epoch rotation (`X25519 + HKDF-SHA256 + AES-256-GCM`).

## Verified Results (Measured 2026-12-30)
- **313 / 313 automated tests passing (100%)**: 260 Flutter + 26 Backend QA + 2 Spaces E2EE + 5 Web Companion + 20 Website.
- **0 static analysis issues** (`flutter analyze`) & **0 TypeScript errors** (`backend` `tsc`).
- **105/105 intent (100%) & 26/26 amount (100%)** on the Part 6 Banglish/Bangla parser golden fixture.
- **24/24 safety (initial 23/24) & 20/20 reflective coaching** on Part 19 deterministic fixture.
- **44/44 allowlisted routing** on Part 24 deterministic rule-router fixture.

## Honest Gaps (`[measure this]`)
- Cold start latency, UI frame jank, RAM usage, AMOLED power draw, and battery %/hour (geofences, automations, overnight Nightstand) have **not** yet been measured on physical Android devices.
- Real-device TalkBack, Accessibility Scanner, `FLAG_SECURE`, StrongBox/TEE, OEM alarm reliability matrix, and 30 BN + 30 EN Voice Diary WER clips remain pending hardware/recording runs.
- Independent third-party cryptographic audit & production release keystore signing are required prior to Play Store general availability.
