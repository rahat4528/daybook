import 'package:flutter/material.dart';

import '../../core/design/app_tokens.dart';
import '../../data/app_repository.dart';
import '../../data/database/local_storage_service.dart';
import '../../domain/models/portability_models.dart';
import '../../domain/services/csv_import_service.dart';
import '../../domain/services/data_portability_service.dart';
import '../../domain/services/health_connect_service.dart';
import '../../domain/services/ics_calendar_service.dart';

/// Part 26 Integrations & Data Portability screen:
/// 1. Health Connect (read-only steps & sleep, prominent rationale gate)
/// 2. Calendar (ICS export/import + Play policy note on READ_CALENDAR)
/// 3. CSV Import Wizard (Generic / Todoist / TickTick, preview + undo)
/// 4. Open Format Export ZIP (SHA-256 manifest + lossless verification summary)
class IntegrationsScreen extends StatefulWidget {
  final AppRepository repository;
  final bool isBangla;

  const IntegrationsScreen({
    super.key,
    required this.repository,
    this.isBangla = false,
  });

  @override
  State<IntegrationsScreen> createState() => _IntegrationsScreenState();
}

class _IntegrationsScreenState extends State<IntegrationsScreen> {
  final TextEditingController _icsInputController = TextEditingController();
  final TextEditingController _csvInputController = TextEditingController();
  List<CalendarEventRecord> _icsPreview = const [];
  CsvImportTarget _csvTarget = CsvImportTarget.tasks;
  CsvPreset _detectedPreset = CsvPreset.generic;
  List<CsvImportPreviewRow> _csvPreview = const [];
  CsvImportBatch? _lastCsvBatch;
  String? _statusMessage;
  String? _lastExportSummary;

  @override
  void dispose() {
    _icsInputController.dispose();
    _csvInputController.dispose();
    super.dispose();
  }

  void _previewIcs() {
    final parsed = IcsCalendarService.parseIcs(_icsInputController.text);
    setState(() {
      _icsPreview = parsed;
      _statusMessage = 'Parsed ${parsed.length} ICS event(s).';
    });
  }

  Future<void> _exportIcs() async {
    final ics = IcsCalendarService.exportToIcs(
      tasks: widget.repository.taskService.tasks,
      planBlocks: widget.repository.planBlocks,
    );
    await LocalStorageService.shareTextFile(
      fileName: 'daybook_calendar.ics',
      content: ics,
      mimeType: 'text/calendar',
    );
    if (!mounted) return;
    setState(() => _statusMessage = 'Generated daybook_calendar.ics (${ics.length} bytes).');
  }

  void _previewCsv() {
    final text = _csvInputController.text;
    final rows = CsvImportService.parseCsvRows(text);
    final preset = rows.isNotEmpty
        ? CsvImportService.detectPreset(rows.first)
        : CsvPreset.generic;
    final preview = _csvTarget == CsvImportTarget.tasks
        ? CsvImportService.previewTasks(text)
        : CsvImportService.previewExpenses(text);
    setState(() {
      _detectedPreset = preset;
      _csvPreview = preview;
      _statusMessage =
          'Detected ${preset.label(isBangla: widget.isBangla)} — ${preview.where((r) => r.isValid).length} valid / ${preview.length} rows.';
    });
  }

  void _commitCsv() {
    if (_csvPreview.isEmpty) return;
    final batch = _csvTarget == CsvImportTarget.tasks
        ? CsvImportService.commitTasks(_csvPreview, widget.repository.taskService)
        : CsvImportService.commitExpenses(_csvPreview, widget.repository.moneyService);
    widget.repository.notifyDataChanged();
    setState(() {
      _lastCsvBatch = batch;
      _csvPreview = const [];
      _statusMessage = 'Imported ${batch.createdIds.length} record(s). Undo available.';
    });
  }

  void _undoCsv() {
    final batch = _lastCsvBatch;
    if (batch == null) return;
    final removed = CsvImportService.undoBatch(
      batch,
      taskService: widget.repository.taskService,
      moneyService: widget.repository.moneyService,
    );
    widget.repository.notifyDataChanged();
    setState(() {
      _lastCsvBatch = null;
      _statusMessage = 'Undid last import: removed $removed record(s).';
    });
  }

  Future<void> _exportEverythingZip() async {
    final zipBytes = DataPortabilityService.exportEverythingZip(widget.repository);
    await LocalStorageService.shareBinaryFile(
      fileName: 'daybook_export_v1.zip',
      bytes: zipBytes,
      mimeType: 'application/zip',
    );
    if (!mounted) return;
    setState(() {
      _lastExportSummary =
          'Exported ${(zipBytes.length / 1024).toStringAsFixed(1)} KB ZIP (format v1.0.0, SHA-256 verified, Vault plaintext excluded).';
    });
  }

  @override
  Widget build(BuildContext context) {
    final bn = widget.isBangla;

    return DefaultTabController(
      length: 4,
      child: Scaffold(
        backgroundColor: AppColors.bg,
        appBar: AppBar(
          backgroundColor: AppColors.bg,
          foregroundColor: AppColors.textPrimary,
          title: Text(
            bn ? 'ইন্টিগ্রেশন ও ডেটা পোর্টেবিলিটি' : 'Integrations & Portability',
            style: const TextStyle(color: AppColors.accentLime, fontWeight: FontWeight.bold),
          ),
          bottom: TabBar(
            isScrollable: true,
            labelColor: AppColors.accentLime,
            unselectedLabelColor: AppColors.textSecondary,
            indicatorColor: AppColors.accentLime,
            tabs: [
              Tab(text: bn ? 'হেলথ কানেক্ট' : 'Health'),
              Tab(text: bn ? 'ক্যালেন্ডার ICS' : 'Calendar'),
              Tab(text: bn ? 'CSV ইম্পোর্ট' : 'CSV Import'),
              Tab(text: bn ? 'ZIP ব্যাকআপ' : 'Export ZIP'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _buildHealthTab(bn),
            _buildCalendarTab(bn),
            _buildCsvTab(bn),
            _buildExportTab(bn),
          ],
        ),
      ),
    );
  }

  Widget _buildHealthTab(bool bn) {
    final hc = widget.repository.healthConnectService;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.surface1,
            borderRadius: BorderRadius.circular(AppRadius.card),
            border: Border.all(color: AppColors.accentLime),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                bn ? 'Health Connect অনুমতি ব্যাখ্যা (শুধু পড়ার জন্য)' : 'Health Connect Read-Only Rationale',
                style: const TextStyle(color: AppColors.accentLime, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(
                bn ? HealthConnectService.rationaleBn : HealthConnectService.rationaleEn,
                style: const TextStyle(color: AppColors.textPrimary, fontSize: 13, height: 1.45),
              ),
              const SizedBox(height: 10),
              Text(
                bn
                    ? 'অনুমতি: READ_STEPS, READ_SLEEP (কোনো WRITE অনুমতি নেই)। নেটিভ SDK ও Play Console Health Apps ফর্ম জমা দেওয়ার পর ম্যানিফেস্টে যুক্ত হবে।'
                    : 'Scopes: READ_STEPS, READ_SLEEP (zero write access). Manifest declaration deferred until Play Console Health Apps declaration is approved.',
                style: const TextStyle(color: AppColors.textSecondary, fontSize: 11),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        CheckboxListTile(
          value: hc.rationaleAccepted,
          activeColor: AppColors.accentLime,
          checkColor: AppColors.textOnLime,
          title: Text(
            bn ? 'আমি রিড-অনলি অনুমতির ব্যাখ্যা পড়েছি' : 'I acknowledge the read-only rationale',
            style: const TextStyle(color: AppColors.textPrimary, fontSize: 13),
          ),
          onChanged: (v) {
            if (v == true) {
              setState(() => hc.acceptRationale());
            }
          },
        ),
        const SizedBox(height: 8),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.accentLime,
            foregroundColor: AppColors.textOnLime,
          ),
          onPressed: hc.rationaleAccepted
              ? () async {
                  final ok = await hc.requestPermissionsAfterRationale();
                  if (!mounted) return;
                  setState(() {
                    _statusMessage = ok
                        ? 'Health Connect read-only permissions granted.'
                        : 'Health Connect SDK not installed / pending native binding.';
                  });
                }
              : null,
          icon: const Icon(Icons.health_and_safety_outlined),
          label: Text(
            bn ? 'Health Connect সংযুক্ত করুন' : 'Connect Health Connect (Read-Only)',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
        if (_statusMessage != null) ...[
          const SizedBox(height: 12),
          Text(_statusMessage!, style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
        ],
      ],
    );
  }

  Widget _buildCalendarTab(bool bn) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.accentLime,
            foregroundColor: AppColors.textOnLime,
          ),
          onPressed: _exportIcs,
          icon: const Icon(Icons.ios_share),
          label: Text(
            bn ? 'কাজ ও ব্লক .ics এক্সপোর্ট করুন' : 'Export Tasks & Plan Blocks (.ics)',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
        const SizedBox(height: 14),
        Text(
          bn ? 'ICS পেস্ট করে প্রিভিউ করুন' : 'Paste .ics Content to Import Preview',
          style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: _icsInputController,
          maxLines: 5,
          style: const TextStyle(color: AppColors.textPrimary, fontSize: 12),
          decoration: const InputDecoration(
            hintText: 'BEGIN:VCALENDAR\nBEGIN:VEVENT\n...\nEND:VEVENT\nEND:VCALENDAR',
          ),
        ),
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: _previewIcs,
          child: Text(bn ? 'প্রিভিউ দেখুন' : 'Preview ICS Events'),
        ),
        for (final ev in _icsPreview)
          ListTile(
            dense: true,
            title: Text(ev.summary, style: const TextStyle(color: AppColors.textPrimary)),
            subtitle: Text(
              '${ev.start.toIso8601String()} ${ev.allDay ? "(All-day)" : ""}',
              style: const TextStyle(color: AppColors.textSecondary, fontSize: 11),
            ),
          ),
        const SizedBox(height: 12),
        Text(
          bn
              ? 'নোট: ডিভাইস ক্যালেন্ডার পড়ার (READ_CALENDAR) অনুমতি এখনো ম্যানিফেস্টে যুক্ত হয়নি।'
              : 'Note: READ_CALENDAR manifest permission remains deferred pending Play review; ICS file import/export works fully offline.',
          style: const TextStyle(color: AppColors.textSecondary, fontSize: 11),
        ),
      ],
    );
  }

  Widget _buildCsvTab(bool bn) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(
              label: Text(bn ? 'টাস্ক' : 'Tasks'),
              selected: _csvTarget == CsvImportTarget.tasks,
              selectedColor: AppColors.accentLime,
              labelStyle: TextStyle(
                color: _csvTarget == CsvImportTarget.tasks
                    ? AppColors.textOnLime
                    : AppColors.textPrimary,
                fontWeight: FontWeight.bold,
              ),
              onSelected: (_) => setState(() {
                _csvTarget = CsvImportTarget.tasks;
                _csvPreview = const [];
              }),
            ),
            ChoiceChip(
              label: Text(bn ? 'খরচ' : 'Expenses'),
              selected: _csvTarget == CsvImportTarget.expenses,
              selectedColor: AppColors.accentLime,
              labelStyle: TextStyle(
                color: _csvTarget == CsvImportTarget.expenses
                    ? AppColors.textOnLime
                    : AppColors.textPrimary,
                fontWeight: FontWeight.bold,
              ),
              onSelected: (_) => setState(() {
                _csvTarget = CsvImportTarget.expenses;
                _csvPreview = const [];
              }),
            ),
          ],
        ),
        const SizedBox(height: 10),
        TextField(
          key: const ValueKey('csv_input_field'),
          controller: _csvInputController,
          maxLines: 5,
          style: const TextStyle(color: AppColors.textPrimary, fontSize: 12),
          decoration: InputDecoration(
            hintText: _csvTarget == CsvImportTarget.tasks
                ? 'title,category,due,priority\nRead book,Growth,2026-12-30,high'
                : 'notes,amount,category,date\nLunch,250.50,food,2026-12-30',
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton(
              onPressed: _previewCsv,
              child: Text(bn ? 'প্রিভিউ ও ম্যাপ করুন' : 'Detect & Preview CSV'),
            ),
            if (_csvPreview.any((r) => r.isValid))
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.accentLime,
                  foregroundColor: AppColors.textOnLime,
                ),
                onPressed: _commitCsv,
                child: Text(
                  bn ? 'ইম্পোর্ট করুন' : 'Commit Import',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            if (_lastCsvBatch != null)
              OutlinedButton(
                onPressed: _undoCsv,
                child: Text(
                  bn ? 'সর্বশেষ ইম্পোর্ট বাতিল (Undo)' : 'Undo Last Import',
                  style: const TextStyle(color: AppColors.errorRed),
                ),
              ),
          ],
        ),
        if (_csvPreview.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            'Preset: ${_detectedPreset.label(isBangla: bn)}',
            style: const TextStyle(color: AppColors.accentLime, fontSize: 12, fontWeight: FontWeight.bold),
          ),
          for (final row in _csvPreview)
            ListTile(
              dense: true,
              leading: Icon(
                row.isValid ? Icons.check_circle_outline : Icons.error_outline,
                color: row.isValid ? AppColors.accentLime : AppColors.errorRed,
                size: 18,
              ),
              title: Text(row.summary, style: const TextStyle(color: AppColors.textPrimary, fontSize: 12)),
              subtitle: row.error != null
                  ? Text(row.error!, style: const TextStyle(color: AppColors.errorRed, fontSize: 11))
                  : null,
            ),
        ],
        if (_statusMessage != null) ...[
          const SizedBox(height: 10),
          Text(_statusMessage!, style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
        ],
      ],
    );
  }

  Widget _buildExportTab(bool bn) {
    final counts = DataPortabilityService.countRecords(
      LocalStorageService.serializeRepoToMap(widget.repository),
    );
    final totalRecords = counts.values.fold<int>(0, (sum, c) => sum + c);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.surface1,
            borderRadius: BorderRadius.circular(AppRadius.card),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                bn ? 'ওপেন ডেটা ফরম্যাট v1.0.0' : 'Open Data Format v1.0.0 (ZIP)',
                style: const TextStyle(color: AppColors.accentLime, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              Text(
                bn
                    ? 'মোট রেকর্ড: $totalRecords (${counts.length} সংগ্রহ)। manifest.json + data.json + media/ + SHA-256 চেকসাম।'
                    : 'Total records: $totalRecords across ${counts.length} collections. Includes manifest.json, data.json, media/, and SHA-256 checksum.',
                style: const TextStyle(color: AppColors.textPrimary, fontSize: 13),
              ),
              const SizedBox(height: 6),
              Text(
                bn
                    ? 'নিরাপত্তা নোট: সাধারণ ভল্টের গোপন তথ্য এতে অন্তর্ভুক্ত নয়; এনক্রিপ্টেড daybook_vault.sqlite আলাদাভাবে ব্যাকআপ নিন।'
                    : 'Security note: Plaintext Vault secrets are excluded. Export encrypted daybook_vault.sqlite separately from Life Admin.',
                style: const TextStyle(color: AppColors.textSecondary, fontSize: 11),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        ElevatedButton.icon(
          key: const ValueKey('export_everything_zip_btn'),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.accentLime,
            foregroundColor: AppColors.textOnLime,
          ),
          onPressed: _exportEverythingZip,
          icon: const Icon(Icons.archive_outlined),
          label: Text(
            bn ? 'সবকিছু ZIP হিসেবে এক্সপোর্ট করুন' : 'Export Everything (ZIP)',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
        if (_lastExportSummary != null) ...[
          const SizedBox(height: 10),
          Text(_lastExportSummary!, style: const TextStyle(color: AppColors.accentLime, fontSize: 12)),
        ],
      ],
    );
  }
}
