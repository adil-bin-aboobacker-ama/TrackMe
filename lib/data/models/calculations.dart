import '../../core/utils/date_ranges.dart';
import '../../core/utils/money.dart';
import 'ledger_entry.dart';

/// Income and expense totals. There is deliberately no net or balance figure.
class CashFlow {
  const CashFlow({required this.income, required this.expense});

  final int income;
  final int expense;

  static CashFlow of(Iterable<LedgerEntry> entries, DateRange range) {
    var income = 0;
    var expense = 0;
    for (final e in entries) {
      if (e.isDeleted || !range.contains(e.date)) continue;
      switch (e.type.reportingClass) {
        case ReportingClass.income:
          income = Money.add(income, e.amount);
        case ReportingClass.expense:
          expense = Money.add(expense, e.amount);
        case ReportingClass.transfer:
          break;
      }
    }
    return CashFlow(income: income, expense: expense);
  }
}

/// Groups expense-class entries in a report. [categoryId] is null for money
/// lent and loan repayments, which are grouped by [type].
typedef ExpenseGroup = ({EntryType type, int? categoryId});

Map<ExpenseGroup, int> expenseBreakdown(
  Iterable<LedgerEntry> entries,
  DateRange range,
) {
  final result = <ExpenseGroup, int>{};
  for (final e in entries) {
    if (e.isDeleted ||
        !range.contains(e.date) ||
        e.type.reportingClass != ReportingClass.expense) {
      continue;
    }
    final key = (type: e.type, categoryId: e.categoryId);
    result[key] = Money.add(result[key] ?? 0, e.amount);
  }
  return result;
}

enum RepaymentStatus { pending, partiallyPaid, fullySettled }

/// Balance of one receivable or payable.
class LoanBalance {
  const LoanBalance({required this.original, required this.repaid});

  factory LoanBalance.from(int original, Iterable<LedgerEntry> repayments) =>
      LoanBalance(
        original: original,
        repaid: Money.sum(
          repayments.where((e) => !e.isDeleted).map((e) => e.amount),
        ),
      );

  final int original;
  final int repaid;

  int get outstanding => original - repaid;

  RepaymentStatus get status {
    if (repaid == 0) return RepaymentStatus.pending;
    return outstanding <= 0
        ? RepaymentStatus.fullySettled
        : RepaymentStatus.partiallyPaid;
  }

  bool canRepay(int amount) => amount > 0 && amount <= outstanding;
}

/// Progress of one savings goal. The saved amount may be negative.
class SavingsProgress {
  const SavingsProgress({required this.target, required this.saved});

  factory SavingsProgress.from(int target, Iterable<LedgerEntry> history) {
    var saved = 0;
    for (final e in history.where((e) => !e.isDeleted)) {
      if (e.type == EntryType.savingsDeposit) {
        saved = Money.add(saved, e.amount);
      } else if (e.type == EntryType.savingsWithdrawal) {
        saved = Money.add(saved, -e.amount);
      }
    }
    return SavingsProgress(target: target, saved: saved);
  }

  final int target;
  final int saved;

  double get percentage => target <= 0 ? 0 : saved / target * 100;

  int get remaining => Money.add(target, -saved);

  bool get isCompleted => saved >= target;
}

/// Same amount, same calendar day and same category (or person, or goal).
bool isPotentialDuplicate(
  LedgerEntry candidate,
  Iterable<LedgerEntry> existing, {
  String? candidatePerson,
  String? Function(LedgerEntry)? personOf,
}) {
  final day = DateRange.day(candidate.date);
  return existing.any((e) {
    if (e.isDeleted || e.id != null && e.id == candidate.id) return false;
    if (e.type != candidate.type ||
        e.amount != candidate.amount ||
        !day.contains(e.date)) {
      return false;
    }
    switch (e.type) {
      case EntryType.expense:
      case EntryType.income:
        return e.categoryId == candidate.categoryId;
      case EntryType.moneyLent:
      case EntryType.moneyBorrowed:
        return candidatePerson != null &&
            personOf?.call(e)?.trim().toLowerCase() ==
                candidatePerson.trim().toLowerCase();
      case EntryType.receivableRepayment:
        return e.receivableId == candidate.receivableId;
      case EntryType.payableRepayment:
        return e.payableId == candidate.payableId;
      case EntryType.savingsDeposit:
      case EntryType.savingsWithdrawal:
        return e.savingsGoalId == candidate.savingsGoalId;
    }
  });
}
