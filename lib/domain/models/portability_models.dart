import 'package:flutter/foundation.dart';

enum HealthSdkStatus {
  available('available'),
  notInstalled('not_installed'),
  unsupported('unsupported');

  final String value;
  const HealthSdkStatus(this.value);
}

@immutable
class SleepSessionRecord {
  final String id;
  final DateTime startTime;
  final DateTime endTime;
  final String title;

  const SleepSessionRecord({
    required this.id,
    required this.startTime,
    required this.endTime,
    this.title = 'Sleep Session',
  });

  int get durationMinutes => endTime.difference(startTime).inMinutes;

  Map<String, dynamic> toJson() => {
        'id': id,
        'startTime': startTime.toIso8601String(),
        'endTime': endTime.toIso8601String(),
        'title': title,
        'durationMinutes': durationMinutes,
      };
}

@immutable
class HealthDataSnapshot {
  final DateTime from;
  final DateTime to;
  final int totalSteps;
  final List<SleepSessionRecord> sleepSessions;
  final String source;

  const HealthDataSnapshot({
    required this.from,
    required this.to,
    required this.totalSteps,
    required this.sleepSessions,
    this.source = 'health_connect',
  });
}

@immutable
class CalendarEventRecord {
  final String uid;
  final String summary;
  final String description;
  final String location;
  final DateTime start;
  final DateTime end;
  final bool allDay;

  const CalendarEventRecord({
    required this.uid,
    required this.summary,
    this.description = '',
    this.location = '',
    required this.start,
    required this.end,
    this.allDay = false,
  });
}

enum CsvImportTarget { tasks, expenses }

enum CsvPreset {
  generic('generic'),
  todoist('todoist'),
  tickTick('ticktick');

  final String value;
  const CsvPreset(this.value);

  String label({bool isBangla = false}) {
    switch (this) {
      case CsvPreset.generic:
        return isBangla ? 'সাধারণ CSV' : 'Generic CSV';
      case CsvPreset.todoist:
        return 'Todoist Export';
      case CsvPreset.tickTick:
        return 'TickTick Export';
    }
  }
}

@immutable
class CsvColumnMapping {
  final int titleOrNoteColumn;
  final int? amountColumn;
  final int? dateColumn;
  final int? categoryColumn;
  final int? priorityColumn;

  const CsvColumnMapping({
    required this.titleOrNoteColumn,
    this.amountColumn,
    this.dateColumn,
    this.categoryColumn,
    this.priorityColumn,
  });
}

@immutable
class CsvImportPreviewRow {
  final int rowNumber;
  final bool isValid;
  final String summary;
  final String? error;
  final Map<String, dynamic> parsedData;

  const CsvImportPreviewRow({
    required this.rowNumber,
    required this.isValid,
    required this.summary,
    this.error,
    required this.parsedData,
  });
}

@immutable
class CsvImportBatch {
  final String id;
  final CsvImportTarget target;
  final List<String> createdIds;
  final DateTime importedAt;

  const CsvImportBatch({
    required this.id,
    required this.target,
    required this.createdIds,
    required this.importedAt,
  });
}

@immutable
class ExportBundleManifest {
  static const String currentFormatVersion = '1.0.0';

  final String formatVersion;
  final int dbSchemaVersion;
  final String appVersion;
  final DateTime exportedAt;
  final String dataSha256;
  final Map<String, int> recordCounts;
  final List<String> mediaPaths;
  final String vaultExclusionNote;

  const ExportBundleManifest({
    this.formatVersion = currentFormatVersion,
    required this.dbSchemaVersion,
    this.appVersion = '1.0.0',
    required this.exportedAt,
    required this.dataSha256,
    required this.recordCounts,
    required this.mediaPaths,
    this.vaultExclusionNote =
        'Plaintext Vault secrets are excluded. Export encrypted daybook_vault.sqlite separately.',
  });

  Map<String, dynamic> toJson() => {
        'formatVersion': formatVersion,
        'dbSchemaVersion': dbSchemaVersion,
        'appVersion': appVersion,
        'exportedAt': exportedAt.toIso8601String(),
        'dataSha256': dataSha256,
        'recordCounts': recordCounts,
        'mediaPaths': mediaPaths,
        'vaultExclusionNote': vaultExclusionNote,
      };

  factory ExportBundleManifest.fromJson(Map<String, dynamic> json) =>
      ExportBundleManifest(
        formatVersion: json['formatVersion'] as String? ?? currentFormatVersion,
        dbSchemaVersion: (json['dbSchemaVersion'] as num?)?.toInt() ?? 1,
        appVersion: json['appVersion'] as String? ?? '1.0.0',
        exportedAt: DateTime.parse(json['exportedAt'] as String),
        dataSha256: json['dataSha256'] as String? ?? '',
        recordCounts: (json['recordCounts'] as Map? ?? const {}).map(
          (k, v) => MapEntry(k.toString(), (v as num).toInt()),
        ),
        mediaPaths: (json['mediaPaths'] as List? ?? const [])
            .map((e) => e.toString())
            .toList(),
        vaultExclusionNote: json['vaultExclusionNote'] as String? ?? '',
      );
}

@immutable
class ImportRoundTripResult {
  final ExportBundleManifest manifest;
  final Map<String, int> restoredCounts;
  final Map<String, Uint8List> restoredMedia;
  final Map<String, String> mismatches;

  const ImportRoundTripResult({
    required this.manifest,
    required this.restoredCounts,
    required this.restoredMedia,
    required this.mismatches,
  });

  bool get isLossless => mismatches.isEmpty;
}
