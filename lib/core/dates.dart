/// Date helpers. All dates are local calendar days (no time part).
DateTime dayOnly(DateTime d) => DateTime(d.year, d.month, d.day);
DateTime today() => dayOnly(DateTime.now());

String dayKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
DateTime parseDayKey(String s) {
  final p = s.split('-');
  return DateTime(int.parse(p[0]), int.parse(p[1]), int.parse(p[2]));
}

/// 'yyyy-MM'
String monthKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}';
DateTime parseMonthKey(String s) {
  final p = s.split('-');
  return DateTime(int.parse(p[0]), int.parse(p[1]));
}

DateTime monthStart(DateTime d) => DateTime(d.year, d.month);
DateTime monthEnd(DateTime d) => DateTime(d.year, d.month + 1, 0);
int daysInMonth(DateTime d) => DateTime(d.year, d.month + 1, 0).day;
DateTime addMonths(DateTime d, int n) {
  final m = DateTime(d.year, d.month + n);
  final day = d.day.clamp(1, daysInMonth(m));
  return DateTime(m.year, m.month, day);
}

/// Whole months from a to b (by calendar month, ignoring days).
int monthsBetween(DateTime a, DateTime b) =>
    (b.year - a.year) * 12 + (b.month - a.month);

bool sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// Inclusive date range.
class DateRange {
  final DateTime start;
  final DateTime end;
  DateRange(DateTime s, DateTime e)
      : start = dayOnly(s),
        end = dayOnly(e);
  factory DateRange.month(DateTime d) =>
      DateRange(monthStart(d), monthEnd(d));
  bool contains(DateTime d) {
    final x = dayOnly(d);
    return !x.isBefore(start) && !x.isAfter(end);
  }

  int get days => end.difference(start).inDays + 1;
  bool get isSingleMonth =>
      start.day == 1 &&
      start.year == end.year &&
      start.month == end.month &&
      end.day == daysInMonth(end);

  /// The same-length range immediately before (whole previous month for a month).
  DateRange previous() {
    if (isSingleMonth) return DateRange.month(addMonths(start, -1));
    final len = days;
    return DateRange(start.subtract(Duration(days: len)),
        start.subtract(const Duration(days: 1)));
  }

  @override
  bool operator ==(Object other) =>
      other is DateRange && other.start == start && other.end == end;
  @override
  int get hashCode => Object.hash(start, end);
}
