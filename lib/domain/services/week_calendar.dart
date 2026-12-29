import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';

/// Locale-aware week boundary and quarter calculations.
///
/// Week start day uses Dart's [DateTime.weekday] numbering:
/// 1 = Monday, 2 = Tuesday, ..., 6 = Saturday, 7 = Sunday.
///
/// Verified against `intl-0.20.3` and Unicode CLDR `weekData`:
/// - `bn_BD` falls back to `bn.json` in `intl`, which has `FIRSTDAYOFWEEK = 6`
///   (0 = Monday .. 6 = Sunday => **Sunday = 7**). CLDR `weekData` for territory
///   `BD` also defines `firstDay = "sun"` (**Sunday = 7**).
/// - `en_US`: `FIRSTDAYOFWEEK = 6` => **Sunday = 7**.
/// - `en_GB`: `FIRSTDAYOFWEEK = 0` => **Monday = 1**.
class WeekCalendar {
  const WeekCalendar._();

  static const int minWeekday = DateTime.monday; // 1
  static const int maxWeekday = DateTime.sunday; // 7

  /// Asynchronous resolver backed directly by `package:intl` locale data.
  static Future<int> resolveDefaultWeekStartDay(String localeTag) async {
    final normalized = _normalizeLocaleTag(localeTag);
    try {
      await initializeDateFormatting(normalized);
      final symbols = DateFormat.yMd(normalized).dateSymbols;
      return _intlFirstDayToDartWeekday(symbols.FIRSTDAYOFWEEK);
    } catch (_) {
      final base = normalized.split('_').first;
      try {
        await initializeDateFormatting(base);
        final symbols = DateFormat.yMd(base).dateSymbols;
        return _intlFirstDayToDartWeekday(symbols.FIRSTDAYOFWEEK);
      } catch (_) {
        return defaultWeekStartDayFallback(normalized);
      }
    }
  }

  /// Synchronous fallback aligned with verified `intl-0.20.3` + CLDR `weekData`.
  static int defaultWeekStartDayFallback(String localeTag) {
    final normalized = _normalizeLocaleTag(localeTag);
    // Try initialized symbols first if available.
    try {
      final symbols = DateFormat.yMd(normalized).dateSymbols;
      return _intlFirstDayToDartWeekday(symbols.FIRSTDAYOFWEEK);
    } catch (_) {
      // Fall through to verified locale defaults.
    }

    if (normalized == 'bn_BD' || normalized.startsWith('bn')) {
      // Verified: intl bn.json FIRSTDAYOFWEEK=6 (Sunday), CLDR BD firstDay="sun".
      return DateTime.sunday;
    }
    if (normalized == 'en_US') {
      return DateTime.sunday;
    }
    if (normalized == 'en_GB' || normalized.startsWith('de') || normalized.startsWith('fr')) {
      return DateTime.monday;
    }
    if (normalized.startsWith('ar')) {
      return DateTime.saturday;
    }
    return DateTime.sunday;
  }

  static int _intlFirstDayToDartWeekday(int intlFirstDay) {
    // intl DateSymbols uses 0 = Monday .. 6 = Sunday.
    // Dart DateTime.weekday uses 1 = Monday .. 7 = Sunday.
    return ((intlFirstDay % 7) + 7) % 7 + 1;
  }

  static String _normalizeLocaleTag(String raw) => raw.replaceAll('-', '_').trim();

  static void _validateStartDay(int weekStartDay) {
    if (weekStartDay < minWeekday || weekStartDay > maxWeekday) {
      throw ArgumentError.value(
        weekStartDay,
        'weekStartDay',
        'Must be between 1 (Monday) and 7 (Sunday).',
      );
    }
  }

  /// Returns local midnight for the first day of the week containing [date].
  static DateTime weekStartFor(DateTime date, int weekStartDay) {
    _validateStartDay(weekStartDay);
    final localDay = DateTime(date.year, date.month, date.day);
    final daysSinceStart = (localDay.weekday - weekStartDay + 7) % 7;
    return DateTime(localDay.year, localDay.month, localDay.day - daysSinceStart);
  }

  /// Returns local end-of-day (23:59:59.999) for the last day of the week containing [date].
  static DateTime weekEndFor(DateTime date, int weekStartDay) {
    final start = weekStartFor(date, weekStartDay);
    return DateTime(start.year, start.month, start.day + 6, 23, 59, 59, 999);
  }

  /// Returns a collision-free, year-boundary-safe `week_key` derived from
  /// the chosen [weekStartDay]: `YYYY-MM-DD_d<weekStartDay>`.
  static String weekKeyFor(DateTime date, int weekStartDay) {
    final start = weekStartFor(date, weekStartDay);
    final y = start.year.toString().padLeft(4, '0');
    final m = start.month.toString().padLeft(2, '0');
    final d = start.day.toString().padLeft(2, '0');
    return '$y-$m-${d}_d$weekStartDay';
  }

  /// Parses the [DateTime] week start back from a `week_key`.
  static DateTime? parseWeekStartFromKey(String weekKey) {
    final parts = weekKey.split('_d');
    if (parts.isEmpty) return null;
    return DateTime.tryParse(parts.first);
  }

  /// Returns the [count] preceding week start dates strictly before the week of [referenceDate],
  /// ordered oldest to newest.
  static List<DateTime> previousWeekStarts(DateTime referenceDate, int weekStartDay, int count) {
    final currentStart = weekStartFor(referenceDate, weekStartDay);
    return List.generate(count, (idx) {
      final weeksAgo = count - idx;
      return DateTime(currentStart.year, currentStart.month, currentStart.day - (weeksAgo * 7));
    });
  }

  static bool isInWindow(DateTime value, DateTime start, DateTime end) {
    return !value.isBefore(start) && !value.isAfter(end);
  }

  /// Quarter key formatted as `YYYY-Qn` (e.g., `2026-Q4`).
  static String quarterKeyFor(DateTime date) {
    final quarter = ((date.month - 1) ~/ 3) + 1;
    return '${date.year}-Q$quarter';
  }

  /// Returns the immediately preceding quarter key (e.g., `2026-Q1` -> `2025-Q4`).
  static String previousQuarterKey(String quarterKey) {
    final match = RegExp(r'^(\d{4})-Q([1-4])$').firstMatch(quarterKey);
    if (match == null) {
      throw FormatException('Invalid quarter key: $quarterKey');
    }
    final year = int.parse(match.group(1)!);
    final quarter = int.parse(match.group(2)!);
    if (quarter == 1) {
      return '${year - 1}-Q4';
    }
    return '$year-Q${quarter - 1}';
  }

  static String weekdayLabel(int dartWeekday, {bool isBangla = false}) {
    switch (dartWeekday) {
      case DateTime.monday:
        return isBangla ? 'সোমবার' : 'Monday';
      case DateTime.tuesday:
        return isBangla ? 'মঙ্গলবার' : 'Tuesday';
      case DateTime.wednesday:
        return isBangla ? 'বুধবার' : 'Wednesday';
      case DateTime.thursday:
        return isBangla ? 'বৃহস্পতিবার' : 'Thursday';
      case DateTime.friday:
        return isBangla ? 'শুক্রবার' : 'Friday';
      case DateTime.saturday:
        return isBangla ? 'শনিবার' : 'Saturday';
      case DateTime.sunday:
        return isBangla ? 'রবিবার' : 'Sunday';
      default:
        return isBangla ? 'রবিবার' : 'Sunday';
    }
  }
}
