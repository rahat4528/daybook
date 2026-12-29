# ADR-0022: Isolated Encrypted Vault & Receipt OCR Script Support (Bengali)

## Status
Accepted

## Context
Part 21 adds sensitive document storage (Vault), subscriptions/packs/bills, reminder-only medicine alarms, warranties/receipts, and offline Trips. Two critical architectural decisions required verification:
1. **Vault key & storage isolation**: sensitive ID copies, passports, certificates, and tickets must never share plaintext space, FTS5 indexes, or AI context with general DayBook data.
2. **Receipt OCR for Bangladesh**: Google ML Kit Text Recognition v2 script coverage must be checked before choosing an OCR engine.

## Verification — ML Kit Text Recognition v2 (2026)
Official Google ML Kit Text Recognition v2 documentation (`developers.google.com`) ships **only 5 script bundles**:
- **Latin** (English and Latin-script languages)
- **Chinese**
- **Devanagari** (Hindi, Marathi, Nepali)
- **Japanese**
- **Korean**

**Bengali (`বাংলা`) script is NOT supported** by ML Kit Text Recognition v2 (though Bengali is supported in ML Kit Language Identification and Translation).

### Receipt OCR Options Compared
| Option | Bengali Support | Binary / Model Size Impact | Offline | Verdict |
| :--- | :--- | :--- | :---: | :--- |
| **A. Manual entry (default)** | Full (user types Bangla/English) | 0 MB | Yes | **Selected default for v2** |
| **B. ML Kit Latin only (digits + English)** | None (fails on Bangla receipts) | ~4–10 MB per ABI | Yes | Optional future helper for English POS receipts only |
| **C. Tesseract with `ben.traineddata`** | Yes (mixed accuracy on crumpled thermal paper) | ~12–25 MB + native lib | Yes | Deferred opt-in downloadable pack (ADR follow-up; measure WER first) |

## Decision
1. **Separate Vault Database (`daybook_vault.sqlite`)**:
   - Uses a **separate 256-bit key** (`daybook_vault_key_v1`) stored in `flutter_secure_storage` v11+ (`resetOnError: false`).
   - Gated by a **separate Vault PIN** derived with salted PBKDF2-HMAC-SHA256 (`100,000` iterations, 32-byte random salt, constant-time comparison).
   - Auto-lock closes the SQLite handle and clears Android `FLAG_SECURE` after inactivity (default `120s`).
   - Zero cloud sync by default (`cloudSyncEnabled = false`); backups copy the encrypted ciphertext file directly.
   - Excluded from `daybook_encrypted.sqlite`, FTS5 (`entries_fts`, `notes_fts`, `tasks_fts`), and AI context.
2. **Android `FLAG_SECURE`**:
   - Implemented in `MainActivity.kt` (`com.daybook.daybook/window_security`) and toggled automatically when Vault unlocks/locks.
3. **Medicine Reminders**:
   - Strictly reminder-only: creates standard `AlarmItem` records so reminders reuse the existing Wake Quest alarm engine reliability path. Prominent EN/BN disclaimer warns that DayBook provides no dosing advice or interaction checks.
4. **Encrypted DB Schema v4 → v5**:
   - Adds `subscriptions`, `packs`, `medicine_schedules`, `dose_logs`, `warranties`, `trips`, and `trip_items` to `daybook_encrypted.sqlite` (NO `vault_items` table there).
5. **Receipt OCR**:
   - Defaults to manual entry with receipt photo attachment references; no broken Bengali ML Kit promise is shipped.

## Consequences
- Vault ciphertext isolation is proven on disk in automated tests (`test/part21_life_admin_test.dart`).
- Native `local_auth` biometric unlock for Vault (alongside Vault PIN), interactive add forms inside Bills/Medicine/Warranties/Trips UI tabs, and optional downloadable OCR pack remain follow-up work.
