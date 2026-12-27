import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/date_ranges.dart';
import '../../data/models/calculations.dart';
import '../../data/models/ledger_entry.dart';
import '../../data/models/loan.dart';
import '../../data/repositories/ledger_repository.dart';
import '../../data/repositories/loan_repository.dart';
import '../../data/repositories/savings_repository.dart';

final dashboardPeriodProvider =
    NotifierProvider<DashboardPeriodController, DateRange>(
      DashboardPeriodController.new,
    );

class DashboardPeriodController extends Notifier<DateRange> {
  @override
  DateRange build() => DateRange.month(DateTime.now());

  void month(DateTime date) => state = DateRange.month(date);
  void year(DateTime date) => state = DateRange.year(date);
  void today() => state = DateRange.day(DateTime.now());
  void set(DateRange range) => state = range;
}

class DashboardData {
  const DashboardData({
    required this.entries,
    required this.flow,
    required this.todayExpense,
    required this.receivableOutstanding,
    required this.payableOutstanding,
    required this.savingsSaved,
    required this.recent,
  });

  final List<LedgerEntry> entries;
  final CashFlow flow;
  final int todayExpense;
  final int receivableOutstanding;
  final int payableOutstanding;
  final int savingsSaved;
  final List<LedgerEntry> recent;
}

final dashboardProvider = FutureProvider.autoDispose<DashboardData>((ref) async {
  final range = ref.watch(dashboardPeriodProvider);
  final loanRepository = ref.read(loanRepositoryProvider);
  final savingsRepository = ref.read(savingsRepositoryProvider);
  final entries = await ref.read(ledgerRepositoryProvider).list();
  final flow = CashFlow.of(entries, range);
  final todayExpense = CashFlow.of(
    entries,
    DateRange.day(DateTime.now()),
  ).expense;

  var receivableOutstanding = 0;
  for (final loan in await loanRepository.list(LoanKind.receivable)) {
    final repayments = await loanRepository.repayments(
      LoanKind.receivable,
      loan.id,
    );
    receivableOutstanding += LoanBalance.from(
      loan.original,
      repayments,
    ).outstanding;
  }

  var payableOutstanding = 0;
  for (final loan in await loanRepository.list(LoanKind.payable)) {
    final repayments = await loanRepository.repayments(
      LoanKind.payable,
      loan.id,
    );
    payableOutstanding += LoanBalance.from(
      loan.original,
      repayments,
    ).outstanding;
  }

  var savingsSaved = 0;
  for (final goal in await savingsRepository.list()) {
    final progress = SavingsProgress.from(
      goal.targetAmount,
      await savingsRepository.history(goal.id),
    );
    savingsSaved += progress.saved;
  }

  final recent = entries.where((entry) => !entry.isDeleted).take(5).toList();
  return DashboardData(
    entries: entries,
    flow: flow,
    todayExpense: todayExpense,
    receivableOutstanding: receivableOutstanding,
    payableOutstanding: payableOutstanding,
    savingsSaved: savingsSaved,
    recent: recent,
  );
});
