import '../../core/enums/task_priority.dart';
import '../models/money_transaction.dart';
import '../models/portability_models.dart';
import 'money_service.dart';
import 'task_service.dart';

/// RFC 4180-aware CSV importer for Tasks & Expenses (generic, Todoist, TickTick)
/// with validated preview and one-tap undo batch tracking (Part 26).
class CsvImportService {
  static int _batchCounter = 0;

  /// Parses CSV text handling quoted fields, embedded commas, and escaped `""` quotes.
  static List<List<String>> parseCsvRows(String input) {
    final rows = <List<String>>[];
    var row = <String>[];
    final field = StringBuffer();
    bool inQuotes = false;

    for (int i = 0; i < input.length; i++) {
      final ch = input[i];
      if (inQuotes) {
        if (ch == '"') {
          if (i + 1 < input.length && input[i + 1] == '"') {
            field.write('"');
            i++;
          } else {
            inQuotes = false;
          }
        } else {
          field.write(ch);
        }
      } else {
        if (ch == '"') {
          inQuotes = true;
        } else if (ch == ',') {
          row.add(field.toString().trim());
          field.clear();
        } else if (ch == '\r' || ch == '\n') {
          if (ch == '\r' && i + 1 < input.length && input[i + 1] == '\n') {
            i++;
          }
          row.add(field.toString().trim());
          field.clear();
          if (row.any((c) => c.isNotEmpty)) {
            rows.add(row);
          }
          row = <String>[];
        } else {
          field.write(ch);
        }
      }
    }
    row.add(field.toString().trim());
    if (row.any((c) => c.isNotEmpty)) {
      rows.add(row);
    }
    return rows;
  }

  /// Auto-detects common task-app export headers (Todoist / TickTick / Generic).
  static CsvPreset detectPreset(List<String> headers) {
    final lower = headers.map((h) => h.toLowerCase()).toList();
    if (lower.contains('type') && lower.contains('content') && lower.contains('priority')) {
      return CsvPreset.todoist;
    }
    if (lower.contains('folder name') && lower.contains('list name') && lower.contains('title')) {
      return CsvPreset.tickTick;
    }
    return CsvPreset.generic;
  }

  /// Infers default column mapping from header row.
  static CsvColumnMapping suggestMapping(List<String> headers, CsvImportTarget target) {
    final lower = headers.map((h) => h.toLowerCase()).toList();
    int? findFirst(List<String> candidates) {
      for (final c in candidates) {
        final idx = lower.indexOf(c);
        if (idx != -1) return idx;
      }
      return null;
    }

    if (target == CsvImportTarget.tasks) {
      return CsvColumnMapping(
        titleOrNoteColumn: findFirst(['title', 'content', 'task', 'name']) ?? 0,
        dateColumn: findFirst(['due', 'due date', 'date', 'due_date']),
        categoryColumn: findFirst(['category', 'list name', 'project', 'section']),
        priorityColumn: findFirst(['priority']),
      );
    }
    return CsvColumnMapping(
      titleOrNoteColumn: findFirst(['notes', 'note', 'description', 'title', 'memo']) ?? 0,
      amountColumn: findFirst(['amount', 'amount_bdt', 'cost', 'price', 'total']) ?? 1,
      dateColumn: findFirst(['date', 'timestamp', 'day']),
      categoryColumn: findFirst(['category', 'type', 'tag']),
    );
  }

  static List<CsvImportPreviewRow> previewTasks(
    String csvText, {
    CsvColumnMapping? mappingOverride,
  }) {
    final rows = parseCsvRows(csvText);
    if (rows.length < 2) return const [];
    final headers = rows.first;
    final map = mappingOverride ?? suggestMapping(headers, CsvImportTarget.tasks);
    final previews = <CsvImportPreviewRow>[];

    for (int i = 1; i < rows.length; i++) {
      final r = rows[i];
      String cell(int? idx) => (idx != null && idx >= 0 && idx < r.length) ? r[idx] : '';
      final title = cell(map.titleOrNoteColumn);
      if (title.isEmpty) {
        previews.add(CsvImportPreviewRow(
          rowNumber: i + 1,
          isValid: false,
          summary: '(empty)',
          error: 'Missing task title',
          parsedData: const {},
        ));
        continue;
      }
      final rawDue = cell(map.dateColumn);
      final dueAt = rawDue.isNotEmpty ? DateTime.tryParse(rawDue) : null;
      final category = cell(map.categoryColumn).isNotEmpty ? cell(map.categoryColumn) : 'General';
      final prioRaw = cell(map.priorityColumn).toLowerCase();
      final priority = (prioRaw == '1' || prioRaw == 'high' || prioRaw == 'urgent' || prioRaw == '5')
          ? TaskPriority.urgentImportant
          : TaskPriority.importantNotUrgent;
      previews.add(CsvImportPreviewRow(
        rowNumber: i + 1,
        isValid: true,
        summary: '$title ($category)',
        parsedData: {
          'title': title,
          'category': category,
          'dueAt': dueAt?.toIso8601String(),
          'priority': priority.index,
        },
      ));
    }
    return previews;
  }

  static List<CsvImportPreviewRow> previewExpenses(
    String csvText, {
    CsvColumnMapping? mappingOverride,
  }) {
    final rows = parseCsvRows(csvText);
    if (rows.length < 2) return const [];
    final headers = rows.first;
    final map = mappingOverride ?? suggestMapping(headers, CsvImportTarget.expenses);
    final previews = <CsvImportPreviewRow>[];

    for (int i = 1; i < rows.length; i++) {
      final r = rows[i];
      String cell(int? idx) => (idx != null && idx >= 0 && idx < r.length) ? r[idx] : '';
      final note = cell(map.titleOrNoteColumn);
      final rawAmount = cell(map.amountColumn).replaceAll(RegExp(r'[^0-9.\-]'), '');
      final parsedBdt = double.tryParse(rawAmount);
      if (parsedBdt == null || parsedBdt <= 0) {
        previews.add(CsvImportPreviewRow(
          rowNumber: i + 1,
          isValid: false,
          summary: note.isEmpty ? '(invalid)' : note,
          error: 'Invalid positive amount: "${cell(map.amountColumn)}"',
          parsedData: const {},
        ));
        continue;
      }
      final amountPaisa = (parsedBdt * 100).round();
      final rawDate = cell(map.dateColumn);
      final date = (rawDate.isNotEmpty ? DateTime.tryParse(rawDate) : null) ?? DateTime.now();
      final catRaw = cell(map.categoryColumn).toLowerCase();
      final category = ExpenseCategory.values.firstWhere(
        (c) => c.name.toLowerCase() == catRaw,
        orElse: () => ExpenseCategory.other,
      );
      previews.add(CsvImportPreviewRow(
        rowNumber: i + 1,
        isValid: true,
        summary: '${note.isEmpty ? category.label() : note} — ৳${parsedBdt.toStringAsFixed(2)}',
        parsedData: {
          'notes': note,
          'amountPaisa': amountPaisa,
          'date': date.toIso8601String(),
          'category': category.index,
        },
      ));
    }
    return previews;
  }

  static CsvImportBatch commitTasks(
    List<CsvImportPreviewRow> rows,
    TaskService taskService,
  ) {
    final createdIds = <String>[];
    for (final row in rows.where((r) => r.isValid)) {
      final d = row.parsedData;
      final task = taskService.addTask(
        title: d['title'] as String,
        category: d['category'] as String? ?? 'General',
        dueAt: d['dueAt'] != null ? DateTime.tryParse(d['dueAt'] as String) : null,
        priority: TaskPriority.values[(d['priority'] as int?) ?? 1],
      );
      createdIds.add(task.id);
    }
    return CsvImportBatch(
      id: 'csv_t_${++_batchCounter}',
      target: CsvImportTarget.tasks,
      createdIds: createdIds,
      importedAt: DateTime.now(),
    );
  }

  static CsvImportBatch commitExpenses(
    List<CsvImportPreviewRow> rows,
    MoneyService moneyService,
  ) {
    final createdIds = <String>[];
    for (final row in rows.where((r) => r.isValid)) {
      final d = row.parsedData;
      final tx = moneyService.recordTransaction(
        amountPaisa: d['amountPaisa'] as int,
        type: TransactionType.expense,
        category: ExpenseCategory.values[(d['category'] as int?) ?? ExpenseCategory.other.index],
        notes: d['notes'] as String? ?? '',
        date: d['date'] != null ? DateTime.tryParse(d['date'] as String) : null,
      );
      createdIds.add(tx.id);
    }
    return CsvImportBatch(
      id: 'csv_e_${++_batchCounter}',
      target: CsvImportTarget.expenses,
      createdIds: createdIds,
      importedAt: DateTime.now(),
    );
  }

  /// Reverts every record created by [batch] (one-tap undo).
  static int undoBatch(
    CsvImportBatch batch, {
    required TaskService taskService,
    required MoneyService moneyService,
  }) {
    int removed = 0;
    for (final id in batch.createdIds) {
      final ok = batch.target == CsvImportTarget.tasks
          ? taskService.deleteTask(id)
          : moneyService.deleteTransaction(id);
      if (ok) removed++;
    }
    return removed;
  }
}
