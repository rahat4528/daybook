# ADR-0025: Integrations, ICS/CSV Importers, and Open Lossless ZIP Format

- **Status**: Accepted (Part 26)
- **Date**: 2026-12-30

## Context
Part 26 requires read-only Health Connect integration (steps & sleep) with Play policy compliance, RFC 5545 ICS calendar import/export, generic + task-app CSV import wizards with preview and undo, a documented open ZIP export format (`formatVersion: "1.0.0"`) including media with lossless round-trip verification, and Android App Shortcuts consistent with Inbox capture.

## Decisions

1. **Direct `archive: ^4.0.0` dependency**
   - `archive 4.6.0` was already installed transitively via `pdf`; promoting it to a direct dependency adds zero binary bloat and provides standard ZIP encoding/decoding without shelling out or platform plugins.

2. **Open Export Format v1.0.0 with SHA-256 & zip-slip/bomb defenses**
   - Bundles `manifest.json` + `data.json` + `media/` + `README.txt`.
   - Enforces SHA-256 verification on `data.json`, rejects traversal paths (`..`, leading `/`, drive prefixes), and caps per-entry (`64 MB`) and total (`256 MB`) sizes.
   - Plaintext Vault secrets are excluded intentionally (documented in `docs/data-format.md` and UI).

3. **Defer Health Connect & `READ_CALENDAR` manifest declarations until Play Console review**
   - Google Play requires completing the Health Apps declaration form (`Policy > App content > Health apps`), Organization Account verification for health-category apps, prominent in-app rationale, and an active privacy policy link before shipping `READ_STEPS` / `READ_SLEEP`.
   - `HealthConnectService` enforces accepting `rationaleEn`/`rationaleBn` before calling the port (strictly read-only, zero write permissions).
   - `READ_CALENDAR` stays deferred in `AndroidManifest.xml` while RFC 5545 ICS export/import handles calendar portability completely offline.

4. **Android App Shortcuts**
   - Added static `res/xml/shortcuts.xml` (`inbox_capture`, `today_page`, `start_focus`) alongside existing `ACTION_SEND` share targets (`text/plain`, `image/*`).
   - Note: `MainActivity` intent-action deep-link routing into the exact Flutter screen on shortcut tap remains a native/Flutter follow-up hook.
