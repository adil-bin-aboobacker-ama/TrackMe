import 'package:fintrack/core/notifications/notification_times.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('expense reminder is at 9 PM local time', () {
    expect(
      nextExpenseReminder(DateTime(2026, 12, 27, 20)),
      DateTime(2026, 12, 27, 21),
    );
    expect(
      nextExpenseReminder(DateTime(2026, 12, 31, 21)),
      DateTime(2027, 1, 1, 21),
    );
  });

  test('monthly summary is on the last day, including February', () {
    expect(
      nextMonthlySummary(DateTime(2027, 2, 1)),
      DateTime(2027, 2, 28, 20),
    );
    expect(
      nextMonthlySummary(DateTime(2028, 2, 1)),
      DateTime(2028, 2, 29, 20),
    );
    expect(
      nextMonthlySummary(DateTime(2026, 12, 31, 20)),
      DateTime(2027, 1, 31, 20),
    );
  });
}
