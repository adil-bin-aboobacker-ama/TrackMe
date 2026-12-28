import 'package:fintrack/core/utils/date_codec.dart';
import 'package:fintrack/core/utils/period.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2027, 1, 1, 10);

  test('months step across a year boundary and never into the future', () {
    final january = Period.month(now);
    expect(january.shift(-1).range.start, DateTime(2026, 12));
    expect(january.canGoForward(now), isFalse);
    expect(january.shift(-1).canGoForward(now), isTrue);
  });

  test('last 3 months spans the current month and two before', () {
    final period = Period.lastThreeMonths(now);
    expect(period.firstDay, DateTime(2026, 11));
    expect(period.lastDay, DateTime(2027, 1, 31));
    expect(period.shift(-1).range.start, DateTime(2026, 10));
  });

  test('a custom range includes both chosen days', () {
    final period = Period.custom(
      DateTime(2026, 12, 30),
      DateTime(2026, 12, 31),
    );
    expect(period.range.contains(DateTime(2026, 12, 31, 23, 59)), isTrue);
    expect(period.range.contains(DateTime(2027)), isFalse);
    expect(period.label(now), '30 Dec – 31 Dec 2026');
  });

  test('date headings', () {
    expect(DateCodec.heading(now, now), 'Today');
    expect(DateCodec.heading(DateTime(2026, 12, 31), now), 'Yesterday');
    expect(DateCodec.heading(DateTime(2027, 2, 3), now), '3 Feb');
    expect(DateCodec.heading(DateTime(2026, 12, 26), now), '26 Dec 2026');
  });
}
