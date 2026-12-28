import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/utils/date_ranges.dart';
import '../../core/utils/money.dart';
import '../../data/models/calculations.dart';
import '../../data/models/ledger_entry.dart';
import '../../data/models/loan.dart';
import '../../data/repositories/category_repository.dart';
import '../../data/repositories/ledger_repository.dart';
import '../../data/repositories/loan_repository.dart';
import '../../data/repositories/savings_repository.dart';
import '../../shared/widgets/ui.dart';

class ReportsScreen extends ConsumerWidget {
  const ReportsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entries = ref.watch(_reportEntriesProvider);
    final loans = ref.watch(_reportLoansProvider);
    final savings = ref.watch(_reportSavingsProvider);
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          leading: const AppMenuButton(),
          title: const Text('Reports'),
          bottom: const TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(text: 'Expenses'),
              Tab(text: 'Income vs expense'),
              Tab(text: 'Savings'),
              Tab(text: 'Outstanding'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _ExpenseReport(entries: entries, ref: ref),
            _CashFlowReport(entries: entries),
            _SavingsReport(savings: savings),
            _OutstandingReport(loans: loans),
          ],
        ),
      ),
    );
  }
}

final _reportEntriesProvider = FutureProvider.autoDispose<List<LedgerEntry>>(
  (ref) => ref.read(ledgerRepositoryProvider).list(),
);

final _reportLoansProvider = FutureProvider.autoDispose<Map<String, int>>((ref) async {
  final repository = ref.read(loanRepositoryProvider);
  var receivable = 0;
  var payable = 0;
  for (final loan in await repository.list(LoanKind.receivable)) {
    final repayments = await repository.repayments(
      LoanKind.receivable,
      loan.id,
    );
    receivable += LoanBalance.from(loan.original, repayments).outstanding;
  }
  for (final loan in await repository.list(LoanKind.payable)) {
    final repayments = await repository.repayments(LoanKind.payable, loan.id);
    payable += LoanBalance.from(loan.original, repayments).outstanding;
  }
  return {'receivable': receivable, 'payable': payable};
});

final _reportSavingsProvider = FutureProvider.autoDispose<Map<String, int>>((ref) async {
  final repository = ref.read(savingsRepositoryProvider);
  var target = 0;
  var saved = 0;
  for (final goal in await repository.list()) {
    target += goal.targetAmount;
    final progress = SavingsProgress.from(
      goal.targetAmount,
      await repository.history(goal.id),
    );
    saved += progress.saved;
  }
  return {'target': target, 'saved': saved};
});

class _ExpenseReport extends StatelessWidget {
  const _ExpenseReport({required this.entries, required this.ref});

  final AsyncValue<List<LedgerEntry>> entries;
  final WidgetRef ref;

  @override
  Widget build(BuildContext context) {
    return entries.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, stackTrace) =>
          const Center(child: Text('Could not load expense report')),
      data: (items) {
        final now = DateTime.now();
        final day = CashFlow.of(items, DateRange.day(now));
        final week = CashFlow.of(items, DateRange.week(now));
        final month = CashFlow.of(items, DateRange.month(now));
        final breakdown = expenseBreakdown(items, DateRange.month(now));
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _ReportCard(title: 'Today', value: day.expense),
            _ReportCard(title: 'This week', value: week.expense),
            _ReportCard(title: 'This month', value: month.expense),
            const SizedBox(height: 8),
            Text(
              'Category breakdown',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            if (breakdown.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('No expense data this month'),
                ),
              )
            else
              FutureBuilder(
                future: ref
                    .read(categoryRepositoryProvider)
                    .list(includeArchived: true),
                builder: (context, snapshot) {
                  final categories = snapshot.data ?? [];
                  final names = {
                    for (final category in categories)
                      category.id: category.name,
                  };
                  final rows = breakdown.entries.toList()
                    ..sort((a, b) => b.value.compareTo(a.value));
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          for (final row in rows)
                            _BarRow(
                              label: row.key.categoryId == null
                                  ? row.key.type.label
                                  : names[row.key.categoryId] ?? 'Category',
                              value: row.value,
                              max: rows.first.value,
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
          ],
        );
      },
    );
  }
}

class _CashFlowReport extends StatelessWidget {
  const _CashFlowReport({required this.entries});

  final AsyncValue<List<LedgerEntry>> entries;

  @override
  Widget build(BuildContext context) {
    return entries.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, stackTrace) =>
          const Center(child: Text('Could not load cash flow')),
      data: (items) {
        final now = DateTime.now();
        final months = <DateTime>[
          for (var offset = 5; offset >= 0; offset--)
            DateTime(now.year, now.month - offset),
        ];
        final flows = {
          for (final month in months)
            month: CashFlow.of(items, DateRange.month(month)),
        };
        var largest = 1;
        for (final flow in flows.values) {
          if (flow.income > largest) largest = flow.income;
          if (flow.expense > largest) largest = flow.expense;
        }
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              'Monthly income vs expense',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            for (final month in flows.entries)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        DateFormat('MMMM yyyy').format(month.key),
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      _BarRow(
                        label: 'Income',
                        value: month.value.income,
                        max: largest,
                        color: const Color(0xFF26A69A),
                      ),
                      _BarRow(
                        label: 'Expense',
                        value: month.value.expense,
                        max: largest,
                      ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 8),
            finalYearSummary(context, items),
          ],
        );
      },
    );
  }
}

Widget finalYearSummary(BuildContext context, List<LedgerEntry> entries) {
  final year = DateTime.now();
  final flow = CashFlow.of(entries, DateRange.year(year));
  return Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Yearly summary',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 6),
          Text('Income: ${Money.format(flow.income)}'),
          Text('Expense: ${Money.format(flow.expense)}'),
        ],
      ),
    ),
  );
}

class _SavingsReport extends StatelessWidget {
  const _SavingsReport({required this.savings});

  final AsyncValue<Map<String, int>> savings;

  @override
  Widget build(BuildContext context) {
    return savings.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, stackTrace) =>
          const Center(child: Text('Could not load savings report')),
      data: (values) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _ReportCard(title: 'Saved', value: values['saved'] ?? 0),
          _ReportCard(title: 'Target', value: values['target'] ?? 0),
          _ReportCard(
            title: 'Remaining',
            value: (values['target'] ?? 0) - (values['saved'] ?? 0),
          ),
        ],
      ),
    );
  }
}

class _OutstandingReport extends StatelessWidget {
  const _OutstandingReport({required this.loans});

  final AsyncValue<Map<String, int>> loans;

  @override
  Widget build(BuildContext context) {
    return loans.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, stackTrace) =>
          const Center(child: Text('Could not load outstanding balances')),
      data: (values) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _ReportCard(
            title: 'Outstanding receivables',
            value: values['receivable'] ?? 0,
          ),
          _ReportCard(
            title: 'Outstanding payables',
            value: values['payable'] ?? 0,
          ),
        ],
      ),
    );
  }
}

class _ReportCard extends StatelessWidget {
  const _ReportCard({required this.title, required this.value});

  final String title;
  final int value;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 6),
            Text(
              Money.format(value),
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ],
        ),
      ),
    );
  }
}

class _BarRow extends StatelessWidget {
  const _BarRow({
    required this.label,
    required this.value,
    required this.max,
    this.color,
  });

  final String label;
  final int value;
  final int max;
  final Color? color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Column(
      children: [
        Row(
          children: [
            Expanded(child: Text(label)),
            Text(
              Money.format(value),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ProgressBar(
          value: max <= 0 ? 0 : value / max,
          color: color,
          height: 6,
        ),
      ],
    ),
  );
}
