import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/money.dart';
import '../../data/models/calculations.dart';
import '../../data/repositories/category_repository.dart';
import 'dashboard_provider.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(dashboardProvider);
    final range = ref.watch(dashboardPeriodProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Home'),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Change period',
            icon: const Icon(Icons.calendar_month_outlined),
            onSelected: (value) {
              final now = DateTime.now();
              if (value == 'today') {
                ref.read(dashboardPeriodProvider.notifier).today();
              } else if (value == 'month') {
                ref.read(dashboardPeriodProvider.notifier).month(now);
              } else if (value == 'year') {
                ref.read(dashboardPeriodProvider.notifier).year(now);
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'today', child: Text('Today')),
              PopupMenuItem(value: 'month', child: Text('This month')),
              PopupMenuItem(value: 'year', child: Text('This year')),
            ],
          ),
        ],
      ),
      body: data.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) =>
            const Center(child: Text('Could not load dashboard')),
        data: (dashboard) {
          final breakdown = expenseBreakdown(dashboard.entries, range);
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              _SummaryCard(
                title: 'Today',
                value: Money.format(dashboard.todayExpense),
                subtitle: 'Expenses today',
              ),
              Row(
                children: [
                  Expanded(
                    child: _SummaryCard(
                      title: 'Income',
                      value: Money.format(dashboard.flow.income),
                      subtitle: 'Selected period',
                    ),
                  ),
                  Expanded(
                    child: _SummaryCard(
                      title: 'Expenses',
                      value: Money.format(dashboard.flow.expense),
                      subtitle: 'Selected period',
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  Expanded(
                    child: _SummaryCard(
                      title: 'Receivables',
                      value: Money.format(dashboard.receivableOutstanding),
                      subtitle: 'Outstanding',
                    ),
                  ),
                  Expanded(
                    child: _SummaryCard(
                      title: 'Payables',
                      value: Money.format(dashboard.payableOutstanding),
                      subtitle: 'Outstanding',
                    ),
                  ),
                ],
              ),
              _SummaryCard(
                title: 'Savings',
                value: Money.format(dashboard.savingsSaved),
                subtitle: 'Saved across goals',
              ),
              const SizedBox(height: 8),
              Text(
                'Expense breakdown',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              if (breakdown.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('No expense data for this period'),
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
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          children: [
                            for (final entry in breakdown.entries)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 4,
                                ),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        entry.key.categoryId == null
                                            ? entry.key.type.code
                                            : names[entry.key.categoryId] ??
                                                  'Category',
                                      ),
                                    ),
                                    Text(Money.format(entry.value)),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              const SizedBox(height: 8),
              Text(
                'Recent transactions',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              if (dashboard.recent.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('No transactions yet'),
                  ),
                )
              else
                for (final entry in dashboard.recent)
                  Card(
                    child: ListTile(
                      title: Text(Money.format(entry.amount)),
                      subtitle: Text(entry.type.code),
                    ),
                  ),
            ],
          );
        },
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.title,
    required this.value,
    required this.subtitle,
  });

  final String title;
  final String value;
  final String subtitle;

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
            Text(value, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}
