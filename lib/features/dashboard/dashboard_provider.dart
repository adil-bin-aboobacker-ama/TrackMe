import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/date_ranges.dart';
import '../../core/utils/money.dart';
import '../../data/models/calculations.dart';
import '../../data/models/ledger_entry.dart';
import '../../data/models/loan.dart';
import '../../data/repositories/category_repository.dart';
import '../../data/repositories/dashboard_layout_repository.dart';
import '../../data/repositories/ledger_repository.dart';
import '../../data/repositories/loan_repository.dart';
import '../../data/repositories/savings_repository.dart';

final dashboardLayoutProvider =
    FutureProvider.autoDispose<List<DashboardSectionPreference>>(
      (ref) => ref.read(dashboardLayoutRepositoryProvider).load(),
    );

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
    this.savingsTarget = 0,
    this.categoryNames = const {},
    this.entryNames = const {},
  });

  final List<LedgerEntry> entries;
  final CashFlow flow;
  final int todayExpense;
  final int receivableOutstanding;
  final int payableOutstanding;
  final int savingsSaved;
  final List<LedgerEntry> recent;
  final int savingsTarget;
  final Map<int, String> categoryNames;

  /// Person or goal name for loan and savings entries, by entry id.
  final Map<int, String> entryNames;
}

final dashboardProvider = FutureProvider.autoDispose<DashboardData>((
  ref,
) async {
  final range = ref.watch(dashboardPeriodProvider);
  final loanRepository = ref.read(loanRepositoryProvider);
  final savingsRepository = ref.read(savingsRepositoryProvider);
  final categoryRepository = ref.read(categoryRepositoryProvider);
  final entries = await ref.read(ledgerRepositoryProvider).list();
  final categories = await categoryRepository.list(includeArchived: true);
  final flow = CashFlow.of(entries, range);
  final todayExpense = CashFlow.of(
    entries,
    DateRange.day(DateTime.now()),
  ).expense;

  final entryNames = <int, String>{};
  void name(Iterable<LedgerEntry> items, String value) {
    for (final entry in items) {
      if (entry.id != null) entryNames[entry.id!] = value;
    }
  }

  var receivableOutstanding = 0;
  for (final loan in await loanRepository.list(LoanKind.receivable)) {
    final repayments = await loanRepository.repayments(
      LoanKind.receivable,
      loan.id,
    );
    name([loan.originalEntry, ...repayments], loan.personName);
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
    name([loan.originalEntry, ...repayments], loan.personName);
    payableOutstanding += LoanBalance.from(
      loan.original,
      repayments,
    ).outstanding;
  }

  var savingsSaved = 0;
  var savingsTarget = 0;
  for (final goal in await savingsRepository.list()) {
    final history = await savingsRepository.history(goal.id);
    name(history, goal.name);
    final progress = SavingsProgress.from(goal.targetAmount, history);
    savingsTarget = Money.add(savingsTarget, goal.targetAmount);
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
    savingsTarget: savingsTarget,
    categoryNames: {for (final c in categories) c.id: c.name},
    entryNames: entryNames,
  );
});
