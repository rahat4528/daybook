import '../models/daily_plan_block.dart';
import '../models/portability_models.dart';
import '../models/task_item.dart';

/// Pure RFC 5545 ICS calendar exporter and importer (Part 26).
class IcsCalendarService {
  /// Exports dated [tasks] and [planBlocks] as an RFC 5545 `VCALENDAR` string.
  static String exportToIcs({
    required List<TaskItem> tasks,
    required List<DailyPlanBlock> planBlocks,
    DateTime? anchorDate,
    String calendarName = 'DayBook',
  }) {
    final anchor = anchorDate ?? DateTime.now();
    final buf = StringBuffer()
      ..writeln('BEGIN:VCALENDAR')
      ..writeln('VERSION:2.0')
      ..writeln('PRODID:-//DayBook//Personal Life OS//EN')
      ..writeln('CALSCALE:GREGORIAN')
      ..writeln('X-WR-CALNAME:${escapeText(calendarName)}');

    for (final task in tasks) {
      if (task.dueAt == null) continue;
      final start = task.dueAt!;
      final end = start.add(Duration(minutes: task.estimatedMinutes.clamp(5, 480)));
      buf
        ..writeln('BEGIN:VEVENT')
        ..writeln('UID:daybook-task-${task.id}@daybook.local')
        ..writeln('DTSTAMP:${_formatUtc(anchor)}')
        ..writeln('DTSTART:${_formatUtc(start)}')
        ..writeln('DTEND:${_formatUtc(end)}')
        ..writeln('SUMMARY:${escapeText(task.title)}')
        ..writeln('DESCRIPTION:${escapeText(task.notes)}')
        ..writeln('END:VEVENT');
    }

    for (final block in planBlocks) {
      final start = DateTime(anchor.year, anchor.month, anchor.day, block.startHour, block.startMinute);
      final end = DateTime(anchor.year, anchor.month, anchor.day, block.endHour, block.endMinute);
      buf
        ..writeln('BEGIN:VEVENT')
        ..writeln('UID:daybook-block-${block.id}@daybook.local')
        ..writeln('DTSTAMP:${_formatUtc(anchor)}')
        ..writeln('DTSTART:${_formatUtc(start)}')
        ..writeln('DTEND:${_formatUtc(end)}')
        ..writeln('SUMMARY:${escapeText(block.title)}')
        ..writeln('CATEGORIES:${escapeText(block.category)}')
        ..writeln('END:VEVENT');
    }

    buf.writeln('END:VCALENDAR');
    return buf.toString();
  }

  /// Parses RFC 5545 `VEVENT` entries from an `.ics` payload, handling line unfolding,
  /// escaped characters (`\n`, `\,`, `\;`, `\\`), UTC timestamps, and `VALUE=DATE`.
  static List<CalendarEventRecord> parseIcs(String icsContent) {
    final unfolded = _unfoldLines(icsContent);
    final events = <CalendarEventRecord>[];
    final seenUids = <String>{};

    bool inEvent = false;
    final props = <String, ({String params, String value})>{};

    for (final line in unfolded) {
      final upper = line.toUpperCase();
      if (upper == 'BEGIN:VEVENT') {
        inEvent = true;
        props.clear();
        continue;
      }
      if (upper == 'END:VEVENT') {
        if (inEvent) {
          final startProp = props['DTSTART'];
          final endProp = props['DTEND'];
          if (startProp != null) {
            final parsedStart = _parseIcsDate(startProp.value, startProp.params);
            if (parsedStart != null) {
              final parsedEnd = endProp != null
                  ? (_parseIcsDate(endProp.value, endProp.params)?.date ??
                      parsedStart.date.add(const Duration(hours: 1)))
                  : parsedStart.date.add(
                      parsedStart.allDay ? const Duration(days: 1) : const Duration(hours: 1),
                    );
              final uid = (props['UID']?.value ?? 'ics_${events.length}').trim();
              if (seenUids.add(uid)) {
                events.add(
                  CalendarEventRecord(
                    uid: uid,
                    summary: unescapeText(props['SUMMARY']?.value ?? '(Untitled Event)'),
                    description: unescapeText(props['DESCRIPTION']?.value ?? ''),
                    location: unescapeText(props['LOCATION']?.value ?? ''),
                    start: parsedStart.date,
                    end: parsedEnd,
                    allDay: parsedStart.allDay,
                  ),
                );
              }
            }
          }
        }
        inEvent = false;
        props.clear();
        continue;
      }
      if (!inEvent) continue;
      final colonIdx = line.indexOf(':');
      if (colonIdx <= 0) continue;
      final head = line.substring(0, colonIdx);
      final value = line.substring(colonIdx + 1);
      final semiIdx = head.indexOf(';');
      final name = (semiIdx == -1 ? head : head.substring(0, semiIdx)).toUpperCase();
      final params = semiIdx == -1 ? '' : head.substring(semiIdx + 1).toUpperCase();
      props[name] = (params: params, value: value);
    }

    return events;
  }

  /// Unfolds RFC 5545 folded lines (`CRLF` followed by space or tab).
  static List<String> _unfoldLines(String raw) {
    final lines = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n').split('\n');
    final unfolded = <String>[];
    for (final line in lines) {
      if ((line.startsWith(' ') || line.startsWith('\t')) && unfolded.isNotEmpty) {
        unfolded[unfolded.length - 1] += line.substring(1);
      } else if (line.isNotEmpty) {
        unfolded.add(line);
      }
    }
    return unfolded;
  }

  static String _formatUtc(DateTime dt) {
    final u = dt.toUtc();
    String p2(int v) => v.toString().padLeft(2, '0');
    return '${u.year.toString().padLeft(4, '0')}${p2(u.month)}${p2(u.day)}T'
        '${p2(u.hour)}${p2(u.minute)}${p2(u.second)}Z';
  }

  static ({DateTime date, bool allDay})? _parseIcsDate(String raw, String params) {
    final v = raw.trim();
    if (params.contains('VALUE=DATE') || RegExp(r'^\d{8}$').hasMatch(v)) {
      if (v.length < 8) return null;
      final y = int.tryParse(v.substring(0, 4));
      final m = int.tryParse(v.substring(4, 6));
      final d = int.tryParse(v.substring(6, 8));
      if (y == null || m == null || d == null) return null;
      return (date: DateTime(y, m, d), allDay: true);
    }
    final match = RegExp(r'^(\d{4})(\d{2})(\d{2})T(\d{2})(\d{2})(\d{2})(Z?)$').firstMatch(v);
    if (match == null) return null;
    final y = int.parse(match.group(1)!);
    final mo = int.parse(match.group(2)!);
    final d = int.parse(match.group(3)!);
    final h = int.parse(match.group(4)!);
    final mi = int.parse(match.group(5)!);
    final s = int.parse(match.group(6)!);
    final isUtc = match.group(7) == 'Z';
    return (
      date: isUtc ? DateTime.utc(y, mo, d, h, mi, s).toLocal() : DateTime(y, mo, d, h, mi, s),
      allDay: false,
    );
  }

  static String escapeText(String input) => input
      .replaceAll('\\', '\\\\')
      .replaceAll('\r\n', r'\n')
      .replaceAll('\n', r'\n')
      .replaceAll(',', r'\,')
      .replaceAll(';', r'\;');

  static String unescapeText(String input) => input
      .replaceAll(r'\n', '\n')
      .replaceAll(r'\N', '\n')
      .replaceAll(r'\,', ',')
      .replaceAll(r'\;', ';')
      .replaceAll(r'\\', '\\');
}
