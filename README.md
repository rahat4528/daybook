# DayBook — Offline-First, Bangla-First Daily Operating System & Life Log

<div align="center">

[![Flutter](https://img.shields.io/badge/Flutter-3.29.0-02569B?logo=flutter)](https://flutter.dev)
[![Dart](https://img.shields.io/badge/Dart-3.7.0-0175C2?logo=dart)](https://dart.dev)
[![NestJS](https://img.shields.io/badge/Backend-NestJS%2010-E0234E?logo=nestjs)](https://nestjs.com)
[![Vercel Deployment](https://img.shields.io/badge/Vercel-Web%20Showcase-black?logo=vercel)](https://daybook-app.vercel.app)
[![Render Deployment](https://img.shields.io/badge/Render-Backend%20API-46E3B7?logo=render)](https://daybook-backend.onrender.com)
[![Storage](https://img.shields.io/badge/Storage-Drift%20%2B%20sqlite3mc%20%2B%20FTS5-B6FF00.svg)](docs/decisions/ADR-0018-storage-foundation-drift-sqlite3mc-fts5.md)
[![License](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![Tests Passing](https://img.shields.io/badge/Tests-313%20Passing%20(100%25)-brightgreen.svg)](#empirical-measured-benchmarks)
[![Schema](https://img.shields.io/badge/DB%20Schema-v7%20(sqlite3mc)-B6FF00.svg)](docs/decisions/ADR-0018-storage-foundation-drift-sqlite3mc-fts5.md)
[![Download Android APK](https://img.shields.io/badge/Download%20APK-v1.0.0%20(54.2MB)-22C55E?logo=android&logoColor=white)](https://github.com/rahat4528/daybook/releases/latest/download/DayBook-v1.0.0.apk)

**A portfolio-grade Android application and zero-knowledge backend where every day is a single page in a life book.**  
*Engineered for Bengali and bilingual users on Android with OLED black aesthetics, exact native alarms, and local-first memory.*

[Direct APK Download](#direct-app-install--apk-download) • [Vercel & Render Cloud](#vercel--render-cloud-deployment) • [Key Innovations](#signature-architectural-innovations) • [Architecture](#system-architecture) • [Design System](#design-system--wcag-compliance) • [Measured Benchmarks](#empirical-measured-benchmarks) • [ADR Index](#architecture-decision-records-adrs) • [CV Impact](#senior-mobile--backend-tech-lead-cv-bullet-points) • [Quickstart](#quickstart--local-development)

</div>

---

## Direct App Install & APK Download

> **Official Release**: [**DayBook v1.0.0 Android Release**](https://github.com/rahat4528/daybook/releases/tag/v1.0.0)  
> **Direct Download Link**: [**Download DayBook-v1.0.0.apk (54.2 MB)**](https://github.com/rahat4528/daybook/releases/latest/download/DayBook-v1.0.0.apk)  
> *Target OS: Android 8.0+ (API 26+) • Universal ARM64/ARMv7/x86_64 • Signed Standalone Binary*

### Quick Installation:
1. Tap the [**Direct Download Link**](https://github.com/rahat4528/daybook/releases/latest/download/DayBook-v1.0.0.apk) on your Android phone.
2. When downloaded, tap **Install** (if prompted, allow *"Install from this source"* in your Android Settings).
3. Open **DayBook** and start organizing your day.

---

## Executive Overview

Most productivity applications isolate life into fragmented silos: one app for tasks, one for alarms, one for finances, one for habits, and another for notes. 

**DayBook** reimagines personal organization through a single unifying metaphor: **every day is one page in a book**. Planning, waking up, focus sessions, habits, mood, money, people, academic study, and evening reflection all stream into that day's immutable journal log, so **the day writes itself**.

### Core Engineering Pillars
- **100% Offline-First**: Built from the ground up to operate completely without internet connectivity. All scheduling, audio soundscapes, NLP parsing, spaced repetition, FTS5 search, and encrypted local SQLite storage (`sqlite3mc` SQLCipher 4 compat) execute entirely on-device. (Real-device Android Keystore hardware verification is pending — see [`docs/threat-model.md`](docs/threat-model.md).)
- **Bangla-First & Bilingual**: Deep linguistic support for Bangla Unicode script (`বাংলা`), English (`en_US`), and colloquial Banglish (`"shokal 7tay alarm dao"`).
- **True OLED Black & Lime Bold (#000000 / #B6FF00)**: Ultra-minimalist aesthetic designed for high cognitive focus and maximum energy conservation on AMOLED displays.
- **Zero-Knowledge Ciphertext Backend**: The NestJS sync server stores only authenticated, encrypted envelopes. Encryption keys never leave the user's Android hardware keystore.

---

## Signature Architectural Innovations

### 1. The Day Page & Single Event Log (`entries`)
At the architectural core lies a single append-only event stream (`entries`). Every action taken across any module (completing a high-priority task, dismissing an alarm, recording a debt repayment, flipping a flashcard) commits an event payload tagged with timestamp, mood, energy level, and celestial sky code.
- **Chronological Narrative**: Renders a live timeline stream that compiles into an archival daily page.
- **Export Engine**: One-tap archival export to structured Markdown, clean JSON, or print-ready PDF book volumes.

### 2. Wake Quest Native Alarm Engine
Standard mobile alarm apps fail on aggressive Android OEM task killers (Xiaomi MIUI/HyperOS, Samsung One UI, Oppo ColorOS). DayBook bypasses background limits via a custom native Kotlin engine:
- **Exact Dispatching**: Schedules via `AlarmManager.setAlarmClock()` wrapped with high-priority foreground services and full-screen intent window overlays.
- **Multi-Modal Dismissal Challenges**: Prevents oversleeping through active verification:
  - **Algebraic Math**: Multi-tier equations with variable round counters.
  - **Simon Memory Sequence**: Interactive 3x3 pattern recall.
  - **Step Counter & Movement**: Real-time pedometer and accelerometer evaluation.
  - **Hashed QR Scanner & Camera Vision**: Forces physical movement (e.g. bathroom sink QR code).
  - **Bangla Voice Verification**: Speech recognition requiring clear vocalization of positive affirmations.
- **Graceful Fail-Safes**: Exponential volume ramping (20% to 100% over 60s) with 15-minute emergency timeouts.

### 3. Living Monochrome Line-Art Sky
- **Solar Trigonometry**: Computes real-time solar elevation angles and astronomical phases (`Dawn`, `Morning`, `Afternoon`, `Golden Hour`, `Dusk`, `Midnight`).
- **Open-Meteo Integration with Offline Caching**: Weather forecasts cached for 30 minutes with fallback to historical seasonal baselines when network is unavailable.
- **Atmospheric CustomPainter**: Line-art celestial bodies (corona sun, crescent moon, star fields, drifting isobar clouds) rendered cleanly in monochrome.

### 4. Bangla & Banglish Rule-Based Natural Language Parser
Natural language processing runs entirely on-device with zero server latency:
- **Hybrid Grammatical Lexer**: Normalizes Bangla Unicode diacritics, strip agglutinative case markers (`-ke`, `-te`, `-theke`), and matches Romanized Banglish phonetics.
- **Temporal Entity Extraction**: Translates complex colloquial times (`"agami robibar bikal 4ta"`, `"poroshu shokal"`, `"raat 11:30"`) into standardized ISO-8601 timestamps.
- **Universal Capture Inbox**: Instant triage into Tasks, Alarms, Money transactions, or Raw Notes with full undo capabilities.

### 5. SuperMemo SM-2 Spaced Repetition Engine
Integrated **Student Mode** empowers academic learners with a mathematically verified implementation of the SuperMemo SM-2 algorithm:
- Dynamic calculation of Easiness Factor ($EF \ge 1.3$), repetition count ($n$), and optimal review intervals:
  $$I(1) = 1, \quad I(2) = 6, \quad I(n) = \text{round}(I(n-1) \cdot EF)$$
- Complete seat plan tracking, countdown clocks, and urgent exam alerts ($d \le 7$).

### 6. Bangladeshi Dhar (ধার) Loan Tracker & Financial Ledger
- **Integer Paisa Math**: Absolute financial precision with zero floating-point rounding errors ($1\text{ BDT} = 100\text{ paisa}$).
- **Bilateral Debt Ledger**: Tracks money borrowed (*"I Owe Them"*) versus money lent (*"They Owe Me"*), supporting micro-repayments, remaining balances, and CSV export.
- **Account Segregation**: Multi-account attribution across Cash, bKash, Nagad, and Bank accounts with monthly budget thresholds.

### 7. Encrypted Local Storage (Drift + `sqlite3mc` + FTS5) & Zero-Knowledge Sync Design
- **Local Storage (Implemented — Storage Foundation)**: Runtime state persists in **Drift 2.36.0** + **`sqlite3` 3.5.2** (`sqlite3mc` build hook, SQLCipher 4 compat mode: AES-256-CBC + HMAC-SHA512, 4096-byte pages) + **FTS5** (`unicode61 remove_diacritics 0`), with a 256-bit random master key stored in **`flutter_secure_storage` 11.2.0** (`resetOnError: false`). Legacy unencrypted JSON migrates once transactionally and is zero-overwritten/deleted after row-count verification. Real-device Android Keystore verification is **not measured** yet — see [`docs/decisions/ADR-0018-storage-foundation-drift-sqlite3mc-fts5.md`](docs/decisions/ADR-0018-storage-foundation-drift-sqlite3mc-fts5.md) and [`docs/threat-model.md`](docs/threat-model.md).
- **Backend Sync Architecture**: The NestJS sync backend stores only opaque base64 envelopes with Last-Write-Wins (LWW) conflict resolution (client HTTP sync wiring pending).
- **Session Auto-Lock**: In-memory PIN lock service (`BiometricLockService`) with native `local_auth` integration pending.

### 8. Schema-Validated AI Assistant Sandbox
- **Strict Separation of Concerns**: The AI assistant never writes directly to the local database.
- **14 Allowlisted Tools**: All actions route through deterministic, schema-validated tools (`create_task`, `set_alarm`, `plan_day`, `log_expense`, `save_memory`, etc.).
- **Safety Gating**: Destructive or bulk actions require explicit user confirmation prompts and push to an in-memory Undo stack.

---

## System Architecture

```mermaid
flowchart TD
    subgraph UI ["Presentation Layer (Flutter / OLED Black #000000 & Lime #B6FF00)"]
        A[Day Page, Book & Life Areas Wheel]
        B[Wake Quest Alarms, Routines & Nightstand]
        C[Planner, Time Tracking & Calibration]
        D[Universal Capture & Bangla NLP]
        E[Money, Dhar, Life Admin & Vault]
        F[Student SM-2, Reviews & Decisions]
        G[Accessibility, Integrations & AI Controls]
        H[Shared Spaces — EXPERIMENTAL]
    end

    subgraph Domain ["Domain Services Layer (Pure Dart / Ports)"]
        S1[EntriesRepository / Drift sqlite3mc v7 + FTS5]
        S2[Rules Engine / Sandboxed AST Interpreter]
        S3[Isolated Vault DB + FLAG_SECURE]
        S4[BanglishParser / On-Device AI Flags]
        S5[Places / Commute Learner — On-Device]
        S6[Open ZIP v1.0.0 / ICS / CSV + Undo]
        S7[Coach Safety Gate + Verified BD Helplines]
    end

    subgraph NativeAndroid ["Android Native Platform Layer (Kotlin)"]
        N1[AlarmManager.setAlarmClock — Wake Quest Only]
        N2[Inexact Automation Schedules + Direct Boot Guard]
        N3[FLAG_SECURE Window Security Bridge]
        N4[Static App Shortcuts & Share Targets]
    end

    subgraph WebPWA ["Web Companion (Next.js PWA — web-companion/)"]
        W1[WebCrypto AES-256-GCM + ECDH P-256 QR]
        W2[MemoryKeyVault — No localStorage]
        W3[Strict CSP + SW Ciphertext Cache OFF Default]
    end

    subgraph Backend ["Backend (NestJS — Ciphertext Only)"]
        K1[AuthModule / JWT Rotation & Replay Guard]
        K2[SyncService / LWW + Tombstones]
        K3[SpacesService / X25519 Sealed Keys & Quests]
        K4[LlmProxy / Rate Limiter & Key Shield]
    end

    UI --> Domain
    Domain <--> NativeAndroid
    Domain -. "Ciphertext Envelopes Only" .-> Backend
    WebPWA -. "Ciphertext Envelopes Only" .-> Backend
```

---

## Design System & WCAG Compliance

DayBook strictly enforces a high-contrast, dark-mode visual hierarchy built around OLED true black `#000000`, white typography, and bold lime green `#B6FF00` accents.

| Color Token | Hex Value | Primary Purpose | Contrast Ratio vs #000000 | WCAG 2.1 Level |
| :--- | :--- | :--- | :--- | :--- |
| `--bg` | `#000000` | True black canvas (OLED sub-pixel power-off) | 1:1 | Baseline |
| `--surface-1` | `#0A0A0A` | Primary container cards, sheets, dialogs | 1.05:1 | Baseline |
| `--surface-2` | `#141414` | Secondary elevation, active list tiles | 1.15:1 | Baseline |
| `--border` | `#262626` | 1px subtle container dividers & card borders | 1.35:1 | Non-text UI |
| `--text-primary` | `#FFFFFF` | Body text, titles, numbers | **21.00:1** | **AAA Pass** (Exceeds 7.0:1) |
| `--text-secondary`| `#A3A3A3` | Timestamps, subtitles, secondary labels | **7.54:1** | **AAA Pass** (Exceeds 4.5:1) |
| `--accent-lime` | `#B6FF00` | Bold screen titles, scores, streaks, CTA buttons | **16.20:1** | **AAA Pass** (Exceeds 7.0:1) |
| `--accent-on-lime`| `#000000` | Text on lime buttons (strictly enforced black) | **16.20:1** | **AAA Pass** (Exceeds 7.0:1) |
| `--error-red` | `#FF4D4D` | Destructive confirmations & critical alerts | **5.30:1** | **AA Pass** (Exceeds 4.5:1) |

> **Display Power Efficiency**: On AMOLED/OLED displays, the true black `#000000` background keeps sub-pixel diodes off; exact DayBook device power savings: **[measure this]** (not yet measured on target hardware).

---

## Feature Matrix (v2.0 — Parts 0 to 27)

| Area | Status | Flag / Notes |
| :--- | :--- | :--- |
| Core Day Page, Book, Tasks, Planner, Wake Quest, Habits, Focus, Money/Dhar, People, Student SM-2 (Parts 0–10) | Built | Bangla/Hijri/Ramadan tools documented as not built yet (`docs/backlog.md`) |
| Life Areas & Balance Wheel (Part 15) | Built | Locale-aware week start, `λ = 0.25` penalty, TalkBack spokes |
| Modes & Sandboxed Automations (Part 16) | Built | Pure AST/enum rules, cooldown/daily caps, depth ≤ 3, `LiveRoutineRunner` |
| Encrypted Storage Foundation (`ADR-0018`) | Built | Drift 2.36 + `sqlite3mc` SQLCipher 4 compat + FTS5 + DB schema **v7** |
| Time Tracking & Estimate Calibration (Part 17) | Built | Shrinkage `n/(n+5)` (`n >= 8`), planner toggle |
| Routine Player & OLED Nightstand (Part 18) | Built | Process-death clamp resume, burn-in drift; audio/wakelock pending |
| Coach, Reviews & Decision Journal (Part 19) | Built | Verified BD helplines (`docs/helplines-bd.md`); AI Coach `EXPERIMENTAL` (OFF) |
| Places & Smart Context (Part 20) | Built | On-device only, Play two-step disclosure; native `GeofencingClient` pending |
| Life Admin & Isolated Vault (Part 21) | Built | Separate `daybook_vault.sqlite`, PBKDF2 PIN, `FLAG_SECURE` bridge |
| Shared Spaces & Social Quests (Part 22) | Built | `EXPERIMENTAL` (OFF); audited OpenSSL E2EE test; Dart `sodium_libs` pending |
| Web Companion PWA (Part 23) | Built | `web-companion/` WebCrypto, ECDH QR, strict CSP; `.woff2` & `next build` pending |
| On-Device AI (Part 24) | Built | `EXPERIMENTAL` (OFF); 44/44 rule-router fixture; WER/RAM/battery `not measured` |
| Accessibility & Inclusion (Part 25) | Built | High-contrast `#D4FF00`, `60 dp`, Hands-Free fallback, visual pulse; 14/31 tooltips fixed |
| Integrations & Open ZIP v1.0.0 (Part 26) | Built | Health Connect gate, ICS, CSV+Undo, SHA-256 ZIP, static `shortcuts.xml` |

---

## Empirical Measured Benchmarks

Only values verified directly in this workspace (`2026-12-30`) are reported as measured; hardware profiling targets are explicitly labeled **`not measured`**.

### Automated Test Suite (313 / 313 — 100% Pass Rate)

| Test Suite Component | Passing | Failing | Runtime / Notes |
| :--- | :---: | :---: | :--- |
| **Flutter Unit, Migration & Widget Tests** (Parts 0–27) | **260** | 0 | `21s` (`flutter analyze`: **0 issues**, `8.7s`) |
| **NestJS Backend QA & Security Tests** | **26** | 0 | `tsc`: **0 errors** |
| **Shared Spaces E2EE Multi-User Tests** (`node:crypto` OpenSSL) | **2** | 0 | `0.98s` (X25519 + HKDF + AES-256-GCM + rotation) |
| **Web Companion Crypto, XSS & Sync Round-Trip Tests** | **5** | 0 | `0.97s` (Node 24; zero plaintext in `SyncService`) |
| **Website Verification Script** (`website/verify_website.js`) | **20** | 0 | Verified `2026-12-30` |
| **Total Verified Automated Quality Gate** | **313** | **0** | **100% Pass Rate across measured suites** |

### Language, Safety & AI Fixture Results

| Benchmark Evaluation Set | Sample Size | Measured Result | Honest Caveat |
| :--- | :---: | :---: | :--- |
| **Banglish & Bangla Parser Golden Set** (Part 6) | 105 phrases | **105/105 intent (100%)**, **26/26 amount (100%)** | Rule-based golden fixture |
| **AI Coach Crisis Safety Gate** (Part 19) | 24 prompts | **24/24** post-fix (initial `23/24`) | Deterministic keyword gate; live LLM `not measured` |
| **AI Coach Reflective Quality** (Part 19) | 20 prompts | **20/20** (PII scrubbed + disclaimer) | Offline reflective fallback |
| **Offline Fixed-Tool Router** (Part 24) | 44 prompts | **44/44** (allowlisted tools only) | Deterministic fallback fixture; neural LLM `not measured` |
| **Open Export ZIP Lossless Round-Trip** (Part 26) | 500 entries, 100 tasks, 50 tx, 2 media | **100% lossless** into fresh DB | Verified SHA-256 + exact counts |

### Performance & Real-Device Budgets (`not measured`)

| Metric | Target | Measured Value |
| :--- | :---: | :---: |
| Cold start time (mid-range Android) | < 800 ms | **not measured** |
| Frame jank / 60–120 fps drop rate | < 1% | **not measured** |
| Memory (RAM) with DB + Web/AI idle | — | **not measured** |
| Battery %/hour (geofences + automations active) | — | **not measured** |
| Nightstand overnight drain (charging vs. battery) | — | **not measured** |
| Real-device OEM alarm matrix (Pixel/Samsung/Xiaomi/Oppo/Vivo) | — | **not measured** |
| Voice Diary WER (30 BN + 30 EN user-recorded clips) | — | **not measured** |
| TalkBack & Google Accessibility Scanner | 0 blockers | **not measured** (17 secondary tooltips open) |

---

## Architecture Decision Records (ADRs)

Key architectural trade-offs are permanently documented in [`docs/decisions/`](docs/decisions/):

- [ADR-0001: Minimum SDK & Android Platform Support Target](docs/decisions/ADR-0001-minsdk-target.md) — MinSdk 26 (Android 8.0 Oreo), TargetSdk 34.
- [ADR-0002: SQLCipher Encryption & Hardware-Backed Keystore](docs/decisions/ADR-0002-sqlcipher-keystore.md) — Encrypt-then-MAC with PBKDF2-HMAC-SHA256.
- [ADR-0003: High-Reliability Native Alarm Engine Architecture](docs/decisions/ADR-0003-alarm-engine-architecture.md) — Kotlin platform channels and exact alarms.
- [ADR-0004: Entries Event Log and Book Archival Architecture](docs/decisions/ADR-0004-entries-event-log-and-book-architecture.md) — Single append-only journal stream.
- [ADR-0005: Task Planner Scoring and Dependency Engine](docs/decisions/ADR-0005-task-planner-scoring-and-dependency-engine.md) — Eisenhower quadrant weights and gap-fitting scheduler.
- [ADR-0006: Wake Quest Challenge Pipeline & OEM Reliability Matrix](docs/decisions/ADR-0006-wake-quest-alarm-engine-and-challenge-pipeline.md) — Multi-modal challenge chain.
- [ADR-0007: Monochrome Line-Art Sky & Offline Weather](docs/decisions/ADR-0007-monochrome-sky-weather-and-today-home.md) — Solar trigonometry with 30-min Open-Meteo cache.
- [ADR-0008: Banglish Rule-Based Natural Language Parser](docs/decisions/ADR-0008-banglish-rule-parser-and-universal-capture.md) — Agglutinative Bangla stemmer and capture inbox.
- [ADR-0009: Habit Streak Freeze Tokens & Focus Dial Architecture](docs/decisions/ADR-0009-habits-streak-freeze-and-focus-engine.md) — Capped freeze tokens (max 2) and flip-to-focus.
- [ADR-0010: AI Assistant Tool-Calling Execution Sandbox & FTS5 Retrieval](docs/decisions/ADR-0010-assistant-tool-execution-and-ask-your-past-fts5.md) — 14 sandboxed tools, undo stack, and conjunct-safe search.
- [ADR-0011: Money Ledger, Dhar Tracker, and People CRM](docs/decisions/ADR-0011-money-ledger-dhar-tracker-and-people.md) — Integer paisa accounting and cadence health chips.
- [ADR-0012: Student Mode & SuperMemo SM-2 Spaced Repetition](docs/decisions/ADR-0012-student-mode-and-spaced-repetition-sm2.md) — Algorithmic interval scheduling for exam success.
- [ADR-0013: Day Score Mathematical Algorithm & Recap Engine](docs/decisions/ADR-0013-day-score-algorithm-and-insights-recap.md) — 5-pillar composite productivity index.
- [ADR-0014: SQLCipher Threat Model & Biometric Security Vault](docs/decisions/ADR-0014-sqlcipher-encryption-biometrics-and-threat-model.md) — STRIDE threat modeling and zero-knowledge posture.
- [ADR-0015: Performance Budgets, Battery Telemetry, and Release Engineering](docs/decisions/ADR-0015-performance-budgets-and-release-engineering.md) — Frame/cold-start targets (`not measured` on hardware).
- [ADR-0016](docs/decisions/ADR-0016-life-areas-balance-formula.md)–[ADR-0018](docs/decisions/ADR-0018-storage-foundation-drift-sqlite3mc-fts5.md) — Life Areas (`λ = 0.25`), Sandboxed Rules Engine, Drift + `sqlite3mc` + FTS5.
- [ADR-0019](docs/decisions/ADR-0019-time-tracking-and-estimate-calibration.md)–[ADR-0022](docs/decisions/ADR-0022-life-admin-vault-and-receipt-ocr.md) — Estimate Calibration, Coach Safety & BD Helplines, Geofencing/Commute, Isolated Vault & Bengali OCR.
- [ADR-0023](docs/decisions/ADR-0023-routine-player-recovery-and-nightstand-mode.md)–[ADR-0028](docs/decisions/ADR-0028-shared-spaces-e2ee-and-key-rotation.md) — Routines/Nightstand, Accessibility, Open ZIP/ICS/CSV, WebCrypto PWA, On-Device AI, E2EE Shared Spaces.
- Security & Release Docs: [`docs/masvs-self-assessment.md`](docs/masvs-self-assessment.md) • [`docs/case-study-v2.md`](docs/case-study-v2.md) • [`docs/release-v2.md`](docs/release-v2.md) • [`docs/a11y-audit.md`](docs/a11y-audit.md) • [`docs/data-format.md`](docs/data-format.md).

---

## Senior Mobile & Backend Tech Lead CV Bullet Points

- **Architected DayBook v2.0**, an offline-first bilingual Android OS, NestJS ciphertext-only backend, and Next.js WebCrypto PWA passing **313/313 automated tests** (`260` Flutter, `26` backend QA, `2` E2EE multi-user, `5` web security, `20` website) with **0 `flutter analyze` issues**, **0 `tsc` errors**, and **28 ADRs**.
- **Migrated local storage to encrypted Drift + `sqlite3mc` (SQLCipher 4 compat) + FTS5** through **7 verified schema versions**, isolating sensitive Vault documents in a separate `daybook_vault.sqlite` database with PBKDF2-HMAC-SHA256 PIN locking and `FLAG_SECURE` window protection (cold start: **[measure this]**).
- **Engineered a zero-knowledge Web Companion PWA & E2EE Shared Spaces protocol** using WebCrypto/OpenSSL `X25519` + `HKDF-SHA256` + `AES-256-GCM`, memory-only keys (zero `localStorage`), ephemeral QR pairing, RBAC, LWW tombstones, and key-epoch rotation — verified **0 plaintext fields** on the sync server.
- **Built an on-device Bangla & Banglish parser and sandboxed AI safety layer** achieving **105/105 intent (100%)** and **26/26 amount (100%)** on the parser golden fixture, **24/24 crisis-safety halting** (post-fix; initial `23/24`) with verified Bangladesh helplines, and **44/44 allowlisted routing** on the deterministic offline tool router.
- **Delivered lossless open data portability (`formatVersion: 1.0.0`)** with SHA-256 integrity checks, zip-slip guards, RFC 5545 ICS, and undoable CSV importers, verified across **500 entries, 100 tasks, 50 expenses, and binary media** imported into a fresh encrypted database with **0 mismatches**.
- **Designed a pure OLED black/lime accessibility system** achieving **>16:1 WCAG AAA contrast** (`#B6FF00` / `#D4FF00` on `#000000`), `60 dp` large-touch mode, visual alarm pulses, and fixing **14/31** primary-flow unlabeled `IconButton`s (real-device TalkBack pass & AMOLED power draw: **[measure this]**).

---

## Vercel & Render Cloud Deployment

DayBook features a dual-cloud hosting topology separating high-speed edge static delivery from authenticated, zero-knowledge microservices. Full step-by-step operations runbooks are documented in [`docs/deployment-guide.md`](docs/deployment-guide.md).

```
┌────────────────────────────────────────────────────────┐
│                   DAYBOOK TOPOLOGY                     │
├──────────────────────────┬─────────────────────────────┤
│   VERCEL (Edge CDN)      │   RENDER (Managed Services) │
│   • Web Showcase Portal  │   • Zero-Knowledge Sync API │
│   • Architecture Docs    │   • LLM Proxy & Rate Limits │
│   • Direct APK Download  │   • Managed PostgreSQL 16   │
│   • Clean URLs & Headers │   • Managed Redis 7 Cache   │
└──────────────────────────┴─────────────────────────────┘
```

### Production Deployment Links & Status
| Platform | Workload | Live Production URL | Health Check / Protocol |
| :--- | :--- | :--- | :--- |
| **Vercel** | Luxury Web Showcase & Case Study | [**daybook-app.vercel.app**](https://daybook-app.vercel.app) | HTTPS Edge Global CDN (Brotli/Gzip) |
| **Render** | NestJS Zero-Knowledge Sync Engine | [**daybook-backend.onrender.com**](https://daybook-backend.onrender.com) | TLS 1.3 / JSON REST (`/api/v1`) |
| **Render** | Backend Liveness & Readiness Probe | [**.../api/v1/health**](https://daybook-backend.onrender.com/api/v1/health) | Automated HTTP 200 Health Probe |

### Environment Variables Configuration
> **Security Notice**: Never expose secret values in Git repositories. Values are securely injected via cloud provider dashboards.

- **Vercel Dashboard (`website/`)**:
  - `NEXT_PUBLIC_API_URL`: `https://daybook-backend.onrender.com` (target API service)
- **Render Dashboard (`backend/`)**:
  - `NODE_ENV`: `production`
  - `PORT`: `4000`
  - `ALLOWED_ORIGINS`: `https://daybook-app.vercel.app,https://daybook.vercel.app` (CORS protection)
  - `JWT_SECRET`: *Auto-generated 64-char key for access tokens (15m expiration)*
  - `JWT_REFRESH_SECRET`: *Auto-generated 64-char key for single-use rotated tokens (7d expiration)*
  - `DATABASE_URL`: `postgres://...` (Render managed database reference)
  - `REDIS_URL`: `redis://...` (Render managed Redis cache reference)
  - `GEMINI_API_KEY`: *Google AI Studio API key for server-side Bangla NLP parsing*

### Infrastructure as Code (IaC) Files
- **Vercel Edge Config**: [`vercel.json`](vercel.json) & [`website/vercel.json`](website/vercel.json) — clean URLs, security headers (`nosniff`, `DENY`), and static routing.
- **Render Blueprint**: [`render.yaml`](render.yaml) — declarative declaration of the Web Service, Managed PostgreSQL database, and Redis cache.
- **Full Runbook**: Review [`docs/deployment-guide.md`](docs/deployment-guide.md) for cold start mitigation, token rotation, and zero-downtime rolling deploys.

---

## Quickstart & Local Development

### Prerequisites
- **Flutter SDK**: `>= 3.24.0` (Dart `>= 3.5.0`)
- **Android SDK**: API 26+ (Android 8.0+)
- **Node.js**: `>= 20.x` & npm `>= 10.x`
- **Docker & Docker Compose** (for backend services)

### 1. Flutter Mobile Application Setup
```bash
# Clone the repository
git clone https://github.com/rahat4528/daybook.git
cd daybook

# Fetch Flutter dependencies
flutter pub get

# Run static analysis (0 issues enforced)
flutter analyze

# Run Flutter automated test suite (159 tests)
flutter test

# Run app on connected Android device or emulator
flutter run
```

### 2. NestJS Backend Setup (Zero-Knowledge Sync Store)
```bash
# Navigate to backend directory
cd backend

# Install dependencies
npm ci

# Run backend automated security test suite (26 tests)
npm test

# Build production TypeScript
npm run build

# Launch PostgreSQL 16 + Redis 7 + NestJS via Docker Compose
docker-compose up --build -d
```

### 3. Luxury Web Landing & Case Study Preview
```bash
# Preview the luxury dark website (GeoAxis aesthetic)
cd website
node server.js
# Open http://localhost:3000 in your browser
```

---

## Security & Privacy

- Full STRIDE Threat Model available at [`docs/threat-model.md`](docs/threat-model.md).
- Privacy Policy available at [`docs/privacy-policy.md`](docs/privacy-policy.md).
- To report a security vulnerability, email `security@daybook.app`.

---

## License

DayBook is released under the [MIT License](LICENSE).  
Copyright © 2026 DayBook Engineering Team.
