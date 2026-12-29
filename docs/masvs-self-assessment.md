# DayBook OWASP MASVS v2.1 Self-Assessment (Release v2.0)

**Assessment Date:** 2026-12-30  
**Scope:** Self-assessment only (NOT an independent third-party audit). Status reflects code verified in this repository.

| Category | Control | Status | Evidence / Open Gap |
| --- | --- | --- | --- |
| **MASVS-STORAGE** | Encrypted primary database at rest | Partial / Verified in tests | `daybook_encrypted.sqlite` (`sqlite3mc` SQLCipher 4 compat, 256-bit key in `flutter_secure_storage` v11 `resetOnError: false`). Real-device Android Keystore StrongBox/TEE test **not measured**. |
| **MASVS-STORAGE** | Sensitive Vault isolated separately | Partial / Verified in tests | `daybook_vault.sqlite` with separate key (`daybook_vault_key_v1`), PBKDF2-HMAC-SHA256 100k PIN, auto-lock closing DB handle, excluded from FTS5/AI/ZIP. Real-device test pending. |
| **MASVS-STORAGE** | Screen capture protection on Vault | Wired | `MainActivity.kt` `FLAG_SECURE` bridge (`com.daybook.daybook/window_security`). Real-device screenshot block **not measured**. |
| **MASVS-CRYPTO** | Audited cryptographic primitives only | Pass (Web/Backend/DB) / Open (Dart Spaces) | DB uses `sqlite3mc`; Web Companion uses WebCrypto `AES-256-GCM` + `ECDH P-256`; Spaces reference uses OpenSSL `X25519` + `HKDF-SHA256` + `AES-256-GCM`. Dart `sodium_libs` FFI binding for Spaces + legacy `security_vault.dart` cleanup remain open. |
| **MASVS-AUTH** | Biometric / PIN unlock & token rotation | Partial | Backend JWT refresh replay defense tested (`26/26`); Vault PBKDF2 PIN verified; native `local_auth` BiometricPrompt wiring remains pending. |
| **MASVS-NETWORK** | Zero-knowledge ciphertext transport & CSP | Pass (Tests) | `SyncService` & `SpacesService` store zero plaintext; Web Companion sets strict CSP (`script-src 'self'`, `frame-ancestors 'none'`). Production SSR CSP nonces pending. |
| **MASVS-PLATFORM** | Minimum required permissions & Play policy | Pass (Manifest) | `READ_CALENDAR`, `ACCESS_BACKGROUND_LOCATION`, `FOREGROUND_SERVICE_LOCATION`, `READ_STEPS`, and `READ_SLEEP` are intentionally omitted from `AndroidManifest.xml` until Play Console declarations complete (`docs/play-policy.md`). |
| **MASVS-CODE** | Zero-eval rules engine & XSS / Zip-Slip guards | Pass | `RuleInterpreter` uses pure AST/enum eval; Web Companion verified zero `dangerouslySetInnerHTML`/`localStorage` API calls; ZIP import enforces SHA-256 + path traversal & bomb limits. Release APK currently uses debug signing config (`build.gradle.kts`) — **must switch to production keystore before store upload**. |
| **MASVS-RESILIENCE** | Crash-safe migrations & recovery | Pass | Verified DB upgrades `v1→v2→v3→v4→v5→v6→v7`, corrupted JSON fail-safe, `BootCompletedReceiver` Direct Boot guard, `resumeAfterProcessDeath` routine clamp. |
| **MASVS-PRIVACY** | Local-only defaults, crisis safety & disclaimers | Pass | Places never uploaded; AI Coach, On-Device AI flags, and Shared Spaces default **OFF**; verified BD crisis helplines (`docs/helplines-bd.md`); medical/OCR disclaimers visible. |

## Priority Gaps Before Play Store / Public Production Launch
1. Configure a production Android **release signing keystore** (currently debug signing in `android/app/build.gradle.kts`).
2. Complete real-device testing: Keystore StrongBox/TEE, `FLAG_SECURE`, `local_auth`, OEM alarm matrix, geofence battery drain, TalkBack & Accessibility Scanner.
3. Wire native `sodium_libs` FFI + complete an **independent cryptographic audit** before removing `EXPERIMENTAL` from Shared Spaces.
4. Add per-request CSP nonces in `web-companion/` SSR middleware and run `npm audit` in CI.
5. Replace/deprecate any custom helper wrappers in `lib/core/security/security_vault.dart` before enabling production mobile sync.
