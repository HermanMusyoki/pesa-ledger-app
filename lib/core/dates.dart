/// Transaction dates are calendar dates (no time, no time zone), stored as
/// ISO strings `YYYY-MM-DD` so they sort correctly and month filters are
/// simple string ranges.
library;

String toIsoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

DateTime parseIsoDate(String iso) {
  final parts = iso.split('-');
  return DateTime(
    int.parse(parts[0]),
    int.parse(parts[1]),
    int.parse(parts[2]),
  );
}

String todayIso([DateTime? now]) => toIsoDate(now ?? DateTime.now());

/// A calendar month, e.g. November 2026.
class Month implements Comparable<Month> {
  const Month(this.year, this.month);

  factory Month.of(DateTime d) => Month(d.year, d.month);

  factory Month.ofIso(String iso) => Month.of(parseIsoDate(iso));

  final int year;
  final int month;

  /// First day of this month, inclusive (`YYYY-MM-01`).
  String get startIso => toIsoDate(DateTime(year, month, 1));

  /// First day of the next month, exclusive.
  String get endIsoExclusive => toIsoDate(DateTime(year, month + 1, 1));

  bool containsIso(String iso) =>
      iso.compareTo(startIso) >= 0 && iso.compareTo(endIsoExclusive) < 0;

  Month get previous => Month.of(DateTime(year, month - 1, 1));
  Month get next => Month.of(DateTime(year, month + 1, 1));

  @override
  int compareTo(Month other) =>
      year != other.year ? year - other.year : month - other.month;

  @override
  bool operator ==(Object other) =>
      other is Month && other.year == year && other.month == month;

  @override
  int get hashCode => Object.hash(year, month);

  @override
  String toString() => '$year-${month.toString().padLeft(2, '0')}';
}
