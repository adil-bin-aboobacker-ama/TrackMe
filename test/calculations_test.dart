import 'package:fintrack/core/utils/date_ranges.dart';
import 'package:fintrack/core/utils/money.dart';
import 'package:fintrack/core/validation/validators.dart';
import 'package:fintrack/data/models/calculations.dart';
import 'package:fintrack/data/models/ledger_entry.dart';
import 'package:flutter_test/flutter_test.dart';

LedgerEntry entry(
  EntryType type,
  int amount, {
  DateTime? date,
  int? categoryId,
  DateTime? deletedAt,
}) =>
    LedgerEntry(
      type: type,
      amount: amount,
      date: date ?? DateTime(2026, 12, 15, 10),
      categoryId: categoryId,
      deletedAt: deletedAt,
    );

void main() {
  final december = DateRange.month(DateTime(2026, 12, 15));

  group('money', () {
    test('uses Indian digit grouping', () {
      expect(Money.format(0), '₹0');
      expect(Money.format(1250), '₹1,250');
      expect(Money.format(100000), '₹1,00,000');
      expect(Money.format(12345678), '₹1,23,45,678');
      expect(Money.format(-100000), '-₹1,00,000');
    });

    test('accepts whole rupees only', () {
      expect(Validators.parseAmount('500'), 500);
      expect(Validators.parseAmount('1,00,000'), 100000);
      for (final bad in ['500.50', '-5', '0', '', 'abc', '9' * 30]) {
        expect(Validators.parseAmount(bad), isNull, reason: bad);
      }
    });

    test('refuses to overflow', () {
      expect(
        () => Money.add(9223372036854775807, 1),
        throwsStateError,
      );
    });
  });

  test('rejects future dates', () {
    final now = DateTime(2026, 12, 27, 12);
    expect(Validators.notFuture(now, now: now), isNull);
    expect(
      Validators.notFuture(now.add(const Duration(minutes: 1)), now: now),
      isNotNull,
    );
  });

  group('cash flow', () {
    test('classifies every movement once and excludes savings', () {
      final flow = CashFlow.of([
        entry(EntryType.income, 1),
        entry(EntryType.moneyBorrowed, 2),
        entry(EntryType.receivableRepayment, 4),
        entry(EntryType.expense, 8),
        entry(EntryType.moneyLent, 16),
        entry(EntryType.payableRepayment, 32),
        entry(EntryType.savingsDeposit, 64),
        entry(EntryType.savingsWithdrawal, 128),
      ], december);
      expect(flow.income, 7);
      expect(flow.expense, 56);
    });

    test('ignores deleted entries', () {
      final flow = CashFlow.of(
        [entry(EntryType.expense, 5, deletedAt: DateTime(2026, 12, 16))],
        december,
      );
      expect(flow.expense, 0);
    });

    test('breaks expenses down by category', () {
      final result = expenseBreakdown([
        entry(EntryType.expense, 10, categoryId: 1),
        entry(EntryType.expense, 15, categoryId: 1),
        entry(EntryType.moneyLent, 7),
        entry(EntryType.income, 99, categoryId: 12),
      ], december);
      expect(result[(type: EntryType.expense, categoryId: 1)], 25);
      expect(result[(type: EntryType.moneyLent, categoryId: null)], 7);
      expect(result.length, 2);
    });
  });

  group('periods', () {
    test('a day ends at midnight', () {
      final day = DateRange.day(DateTime(2026, 12, 31, 8));
      expect(day.contains(DateTime(2026, 12, 31, 23, 59, 59)), isTrue);
      expect(day.contains(DateTime(2027)), isFalse);
    });

    test('a week runs Monday to Sunday across years', () {
      final week = DateRange.week(DateTime(2027, 1, 3)); // Sunday
      expect(week.start, DateTime(2026, 12, 28));
      expect(week.end, DateTime(2027, 1, 4));
    });

    test('month and year boundaries', () {
      expect(DateRange.month(DateTime(2028, 2, 10)).end, DateTime(2028, 3));
      expect(december.end, DateTime(2027));
      expect(DateRange.year(DateTime(2026, 6)).contains(DateTime(2027)),
          isFalse);
    });
  });

  test('loan balance and status follow repayments', () {
    LoanBalance balance(List<int> paid) => LoanBalance.from(
          1000,
          [for (final a in paid) entry(EntryType.receivableRepayment, a)],
        );
    expect(balance([]).status, RepaymentStatus.pending);
    expect(balance([400]).status, RepaymentStatus.partiallyPaid);
    expect(balance([400]).outstanding, 600);
    expect(balance([400]).canRepay(601), isFalse);
    expect(balance([400, 600]).status, RepaymentStatus.fullySettled);
  });

  test('savings progress may go negative', () {
    final progress = SavingsProgress.from(1000, [
      entry(EntryType.savingsDeposit, 200),
      entry(EntryType.savingsWithdrawal, 500),
    ]);
    expect(progress.saved, -300);
    expect(progress.percentage, -30);
    expect(progress.remaining, 1300);
    expect(progress.isCompleted, isFalse);
  });

  test('detects potential duplicates', () {
    final saved = [entry(EntryType.expense, 50, categoryId: 1)];
    expect(
      isPotentialDuplicate(entry(EntryType.expense, 50, categoryId: 1), saved),
      isTrue,
    );
    expect(
      isPotentialDuplicate(entry(EntryType.expense, 50, categoryId: 2), saved),
      isFalse,
    );
  });
}
