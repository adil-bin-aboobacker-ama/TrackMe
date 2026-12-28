import 'package:intl/intl.dart';

import 'date_ranges.dart';

enum PeriodKind { day, week, month, lastThreeMonths, year, custom }

/// The period that Home, Expenses, Income and History are showing.
class Period {
  const Period(this.kind, this.range);

  factory Period.day(DateTime d) => Period(PeriodKind.day, DateRange.day(d));

  factory Period.week(DateTime d) => Period(PeriodKind.week, DateRange.week(d));

  factory Period.month(DateTime d) =>
      Period(PeriodKind.month, DateRange.month(d));

  factory Period.year(DateTime d) => Period(PeriodKind.year, DateRange.year(d));

  /// The month of [d] and the two before it.
  factory Period.lastThreeMonths(DateTime d) => Period(
    PeriodKind.lastThreeMonths,
    DateRange(DateTime(d.year, d.month - 2), DateTime(d.year, d.month + 1)),
  );

  /// Both [first] and [last] are included.
  factory Period.custom(DateTime first, DateTime last) => Period(
    PeriodKind.custom,
    DateRange(
      DateTime(first.year, first.month, first.day),
      DateTime(last.year, last.month, last.day + 1),
    ),
  );

  final PeriodKind kind;
  final DateRange range;

  DateTime get firstDay => range.start;

  DateTime get lastDay =>
      DateTime(range.end.year, range.end.month, range.end.day - 1);

  /// The period [steps] away. Ranges that are not one day, week, month or year
  /// move to the month before or after their start.
  Period shift(int steps) {
    final s = range.start;
    return switch (kind) {
      PeriodKind.day => Period.day(DateTime(s.year, s.month, s.day + steps)),
      PeriodKind.week => Period.week(
        DateTime(s.year, s.month, s.day + 7 * steps),
      ),
      PeriodKind.year => Period.year(DateTime(s.year + steps)),
      PeriodKind.month ||
      PeriodKind.lastThreeMonths ||
      PeriodKind.custom => Period.month(DateTime(s.year, s.month + steps)),
    };
  }

  /// Whether the next period has started; there are no future entries.
  bool canGoForward(DateTime now) => !shift(1).range.start.isAfter(now);

  String label(DateTime now) {
    final first = firstDay;
    final last = lastDay;
    switch (kind) {
      case PeriodKind.day:
        if (range.contains(now)) return 'Today';
        return DateFormat('d MMM yyyy').format(first);
      case PeriodKind.month:
        return DateFormat('MMMM yyyy').format(first);
      case PeriodKind.year:
        return '${first.year}';
      case PeriodKind.week:
      case PeriodKind.lastThreeMonths:
      case PeriodKind.custom:
        final full = DateFormat('d MMM yyyy');
        if (first == last) return full.format(first);
        final start = first.year == last.year
            ? DateFormat('d MMM').format(first)
            : full.format(first);
        return '$start – ${full.format(last)}';
    }
  }

  /// Heading for the total spent or received in this period.
  String spentLabel(DateTime now) {
    final current = range.contains(now);
    return switch (kind) {
      PeriodKind.day => current ? 'Spent today' : 'Spent that day',
      PeriodKind.week => current ? 'Spent this week' : 'Spent that week',
      PeriodKind.month =>
        'Spent in ${DateFormat('MMMM').format(range.start)}',
      PeriodKind.year => 'Spent in ${range.start.year}',
      PeriodKind.lastThreeMonths => 'Spent in last 3 months',
      PeriodKind.custom => 'Spent in selected dates',
    };
  }
}
