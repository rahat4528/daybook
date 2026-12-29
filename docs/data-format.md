# DayBook Open Data Format Specification (`v1.0.0`)

DayBook exports user data in a human-readable, documented, versioned ZIP archive so you can inspect, back up, or migrate everything without vendor lock-in.

## 1. Archive Layout (`daybook_export_v1.zip`)

```text
daybook_export_v1.zip
├── manifest.json     # Format version, DB schema version, SHA-256 checksum, per-collection counts
├── data.json         # Complete versioned JSON snapshot of all non-Vault collections + settings
├── README.txt        # Human-readable format summary
└── media/            # Optional attachments (photos, audio clips, receipt images)
    └── <safe-relative-path>
```

> **Vault Security Exclusion**: Plaintext items from the Life Admin Vault (`daybook_vault.sqlite`) are **never** written into `data.json`. Export the encrypted `daybook_vault.sqlite` file separately via Life Admin (`VaultService.exportEncryptedBackup`).

---

## 2. `manifest.json` Schema (`formatVersion: "1.0.0"`)

```json
{
  "formatVersion": "1.0.0",
  "dbSchemaVersion": 6,
  "appVersion": "1.0.0",
  "exportedAt": "2026-12-30T02:00:00.000",
  "dataSha256": "<lowercase hex sha256 of raw UTF-8 data.json bytes>",
  "recordCounts": {
    "entries": 500,
    "tasks": 100,
    "transactions": 50
  },
  "mediaPaths": [
    "receipts/charger.jpg"
  ],
  "vaultExclusionNote": "Plaintext Vault secrets are excluded. Export encrypted daybook_vault.sqlite separately."
}
```

### Integrity & Safety Rules
1. **SHA-256 Verification**: Importers hash the raw bytes of `data.json` and abort if the digest does not match `manifest.dataSha256`.
2. **Path Sanitization (Zip-Slip Guard)**: Every archive entry path rejects leading `/`, Windows drive letters (`C:`), `.`, and `..` segments.
3. **Decompression Limits**: Per-entry limit `64 MB`, total uncompressed limit `256 MB`.
4. **Lossless Verification**: After hydrating into a fresh `AppRepository`, importers recount every collection and verify exact equality against `manifest.recordCounts` and presence of every path in `manifest.mediaPaths`.

---

## 3. `data.json` Collections (`dbSchemaVersion: 6`)

| Top-level key | Type | Domain Part | Notes |
| --- | --- | --- | --- |
| `version` | `int` | Core | Legacy JSON origin version (`3`) |
| `savedAt` | `ISO-8601 string` | Core | Export/save timestamp |
| `settings` | `object` | Core, 15–18, 25 | Language, city, wake/sleep, `weekStartDay`, `nightstandSettings`, `accessibilitySettings`, etc. |
| `entries` | `array<JournalEntry>` | Part 0–2 | Single event log (`id`, `type`, `ts`, `day_key`, `payload_json`, `source`, …) |
| `tasks` | `array<TaskItem>` | Part 3 | Tasks, subtasks, recurrences, optional `areaId` |
| `goals` | `array<GoalItem>` | Part 3 | Goals & milestones |
| `alarms` | `array<AlarmItem>` | Part 4, 21 | Wake Quest & medicine reminder alarms |
| `planBlocks` | `array<DailyPlanBlock>` | Part 3 | Time blocks |
| `chatMessages`, `memories` | `array` | Part 8 | Local assistant chat & memory vault |
| `habits`, `habitLogs`, `focusSessions` | `array` | Part 7 | Habits, completion logs, focus timers |
| `transactions`, `dharRecords`, `people` | `array` | Part 9 | Integer paisa ledger, loans, circles |
| `notes` | `array<RichNote>` | Part 2 | Rich notes |
| `courses`, `exams`, `assignments` | `array` | Part 10 | Student mode records |
| `areas`, `areaTargets`, `areaSnapshots`, `areaNudgeLog` | `array` | Part 15 | Life Areas & Balance Wheel |
| `modes`, `modeSchedules`, `rules`, `ruleRuns` | `array` | Part 16 | Modes & sandboxed automations |
| `timeEntries`, `calibrationStats` | `array` | Part 17 | Time tracking & estimate calibration |
| `reviews`, `reviewAnswers`, `chapters`, `decisions`, `decisionReviews` | `array` | Part 19 | Reviews, Life Chapters, Decision Journal |
| `places`, `placeEvents`, `commuteStats` | `array` | Part 20 | On-device saved places & commute medians |
| `subscriptions`, `packs`, `medicineSchedules`, `doseLogs`, `warranties`, `trips`, `tripItems` | `array` | Part 21 | Life Admin (non-Vault) |
| `routines`, `routineSteps`, `routineRuns` | `array` | Part 18 | Routine templates & crash-recoverable runs |

---

## 4. Compatibility & Versioning Policy
- Patch bumps (`1.0.x`): documentation/clarification only.
- Minor bumps (`1.x.0`): additive optional keys or collections; older importers ignore unknown keys safely.
- Major bumps (`x.0.0`): breaking schema renames or removals requiring an explicit migration transformer.
