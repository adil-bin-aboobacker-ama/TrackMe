/// A half-open period: [start] is included, [end] is not.
class DateRange {
  const DateRange(this.start, this.end);

  /// One calendar day.
  factory DateRange.day(DateTime d) => DateRange(
        DateTime(d.year, d.month, d.day),
        DateTime(d.year, d.month, d.day + 1),
      );

  /// Monday to Sunday.
  factory DateRange.week(DateTime d) {
    final monday = d.day - (d.weekday - DateTime.monday);
    return DateRange(
      DateTime(d.year, d.month, monday),
      DateTime(d.year, d.month, monday + 7),
    );
  }

  factory DateRange.month(DateTime d) =>
      DateRange(DateTime(d.year, d.month), DateTime(d.year, d.month + 1));

  factory DateRange.year(DateTime d) =>
      DateRange(DateTime(d.year), DateTime(d.year + 1));

  final DateTime start;
  final DateTime end;

  bool contains(DateTime d) => !d.isBefore(start) && d.isBefore(end);
}
