import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';

import '../../data/app_repository.dart';
import '../../data/database/daybook_database.dart';
import '../../data/database/local_storage_service.dart';
import '../models/portability_models.dart';

/// Open-format versioned JSON + `"Export everything"` ZIP service (Part 26).
///
/// Bundle structure:
/// - `manifest.json`: formatVersion (`1.0.0`), DB schemaVersion (`6`), SHA-256 of `data.json`, exact record counts, media paths.
/// - `data.json`: complete serialized `AppRepository` snapshot (excluding plaintext Vault secrets).
/// - `media/<path>`: optional user media attachments (photos, audio, receipts).
/// - `README.txt`: human-readable schema guide.
class DataPortabilityService {
  static const int maxEntryBytes = 64 * 1024 * 1024; // 64 MB per entry bomb guard.
  static const int maxTotalBytes = 256 * 1024 * 1024; // 256 MB total guard.

  /// Counts every list collection in a serialized DayBook map for lossless verification.
  static Map<String, int> countRecords(Map<String, dynamic> data) {
    final counts = <String, int>{};
    for (final entry in data.entries) {
      if (entry.value is List) {
        counts[entry.key] = (entry.value as List).length;
      }
    }
    return counts;
  }

  /// Validates archive paths to prevent zip-slip directory traversal attacks.
  static String sanitizeRelativePath(String rawPath) {
    final normalized = rawPath.replaceAll('\\', '/').trim();
    if (normalized.isEmpty ||
        normalized.startsWith('/') ||
        RegExp(r'^[A-Za-z]:').hasMatch(normalized)) {
      throw FormatException('Unsafe absolute path in export/import bundle: "$rawPath"');
    }
    final segments = normalized.split('/');
    for (final seg in segments) {
      if (seg == '..' || seg.isEmpty || seg == '.') {
        throw FormatException('Unsafe path segment in export/import bundle: "$rawPath"');
      }
    }
    return segments.join('/');
  }

  /// Exports all active DayBook collections, settings, and optional media bytes into a ZIP.
  static Uint8List exportEverythingZip(
    AppRepository repo, {
    Map<String, Uint8List> mediaFiles = const {},
    DateTime? now,
  }) {
    final dataMap = LocalStorageService.serializeRepoToMap(repo);
    final dataJson = jsonEncode(dataMap);
    final dataBytes = Uint8List.fromList(utf8.encode(dataJson));
    final dataHash = sha256.convert(dataBytes).toString();
    final counts = countRecords(dataMap);

    final sanitizedMediaKeys = <String>[];
    final archive = Archive();

    archive.addFile(ArchiveFile('data.json', dataBytes.length, dataBytes));

    for (final entry in mediaFiles.entries) {
      final safeRel = sanitizeRelativePath(entry.key);
      final archivePath = 'media/$safeRel';
      sanitizedMediaKeys.add(safeRel);
      final bytes = entry.value;
      archive.addFile(ArchiveFile(archivePath, bytes.length, bytes));
    }
    sanitizedMediaKeys.sort();

    final manifest = ExportBundleManifest(
      formatVersion: ExportBundleManifest.currentFormatVersion,
      dbSchemaVersion: DayBookDatabase.currentSchemaVersion,
      exportedAt: now ?? DateTime.now(),
      dataSha256: dataHash,
      recordCounts: counts,
      mediaPaths: sanitizedMediaKeys,
    );
    final manifestBytes = Uint8List.fromList(utf8.encode(jsonEncode(manifest.toJson())));
    archive.addFile(ArchiveFile('manifest.json', manifestBytes.length, manifestBytes));

    final readmeBytes = Uint8List.fromList(
      utf8.encode(
        'DayBook Open Export Bundle v${ExportBundleManifest.currentFormatVersion}\n'
        'DB Schema Version: ${DayBookDatabase.currentSchemaVersion}\n'
        'See docs/data-format.md for the versioned JSON schema.\n'
        'Note: Plaintext Vault secrets are excluded; export encrypted daybook_vault.sqlite separately.\n',
      ),
    );
    archive.addFile(ArchiveFile('README.txt', readmeBytes.length, readmeBytes));

    final encoded = ZipEncoder().encode(archive);
    return Uint8List.fromList(encoded);
  }

  /// Imports an export ZIP into [targetRepo] with SHA-256 verification, zip-slip protection,
  /// and exact per-collection count verification proving lossless round-trip restoration.
  static ImportRoundTripResult importEverythingZip(
    Uint8List zipBytes,
    AppRepository targetRepo,
  ) {
    final archive = ZipDecoder().decodeBytes(zipBytes);
    int totalExtracted = 0;

    ArchiveFile? manifestFile;
    ArchiveFile? dataFile;
    final media = <String, Uint8List>{};

    for (final file in archive) {
      if (!file.isFile) continue;
      final safeName = sanitizeRelativePath(file.name);
      final content = file.content as List<int>;
      if (content.length > maxEntryBytes) {
        throw FormatException('Archive entry exceeds size limit: $safeName');
      }
      totalExtracted += content.length;
      if (totalExtracted > maxTotalBytes) {
        throw const FormatException('Archive exceeds maximum uncompressed size limit.');
      }

      if (safeName == 'manifest.json') {
        manifestFile = file;
      } else if (safeName == 'data.json') {
        dataFile = file;
      } else if (safeName.startsWith('media/')) {
        final rel = safeName.substring('media/'.length);
        media[rel] = Uint8List.fromList(content);
      }
    }

    if (manifestFile == null || dataFile == null) {
      throw const FormatException('Invalid DayBook bundle: missing manifest.json or data.json.');
    }

    final manifestMap = Map<String, dynamic>.from(
      jsonDecode(utf8.decode(manifestFile.content as List<int>)) as Map,
    );
    final manifest = ExportBundleManifest.fromJson(manifestMap);

    final dataBytes = Uint8List.fromList(dataFile.content as List<int>);
    final actualHash = sha256.convert(dataBytes).toString();
    if (manifest.dataSha256.isNotEmpty && actualHash != manifest.dataSha256) {
      throw const FormatException(
        'Bundle integrity check failed: data.json SHA-256 checksum mismatch.',
      );
    }

    final dataMap = Map<String, dynamic>.from(
      jsonDecode(utf8.decode(dataBytes)) as Map,
    );
    LocalStorageService.hydrateRepoFromMap(targetRepo, dataMap);

    final restoredMap = LocalStorageService.serializeRepoToMap(targetRepo);
    final restoredCounts = countRecords(restoredMap);

    final mismatches = <String, String>{};
    for (final expected in manifest.recordCounts.entries) {
      final actual = restoredCounts[expected.key] ?? 0;
      if (actual != expected.value) {
        mismatches[expected.key] = 'expected ${expected.value}, got $actual';
      }
    }
    for (final expectedMedia in manifest.mediaPaths) {
      if (!media.containsKey(expectedMedia)) {
        mismatches['media/$expectedMedia'] = 'missing from archive';
      }
    }

    return ImportRoundTripResult(
      manifest: manifest,
      restoredCounts: restoredCounts,
      restoredMedia: media,
      mismatches: mismatches,
    );
  }
}
