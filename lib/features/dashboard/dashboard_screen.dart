import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/date_codec.dart';
import '../../core/utils/date_ranges.dart';
import '../../core/utils/money.dart';
import '../../data/models/calculations.dart';
import '../../data/models/ledger_entry.dart';
import '../../shared/widgets/ui.dart';
import 'dashboard_provider.dart';
import 'section_provider.dart';

enum _Period { day, month, year }

_Period _periodOf(DateRange range) {
  final days = range.end.difference(range.start).inDays;
  if (days <= 1) return _Period.day;
  return days <= 31 ? _Period.month : _Period.year;
}

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(dashboardProvider);
    final range = ref.watch(dashboardPeriodProvider);
    return Scaffold(
      appBar: AppBar(
        leading: const AppMenuButton(),
        centerTitle: true,
        title: const Text('FinTrack'),
      ),
      body: data.when(
        skipLoadingOnReload: true,
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) =>
            const Center(child: Text('Could not load dashboard')),
        data: (dashboard) => RefreshIndicator(
          onRefresh: () => ref.refresh(dashboardProvider.future),
          child: _DashboardBody(data: dashboard, range: range),
        ),
      ),
    );
  }
}

class _DashboardBody extends ConsumerWidget {
  const _DashboardBody({required this.data, required this.range});

  final DashboardData data;
  final DateRange range;

  String get _spentLabel => switch (_periodOf(range)) {
    _Period.day => 'Spent today',
    _Period.month => 'Spent in ${DateFormat('MMMM').format(range.start)}',
    _Period.year => 'Spent in ${range.start.year}',
  };

  String _title(LedgerEntry entry) =>
      data.categoryNames[entry.categoryId] ??
      data.entryNames[entry.id] ??
      entry.type.label;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void open(AppSection section) =>
        ref.read(sectionProvider.notifier).open(section);
    final totals = <String, int>{};
    for (final item in expenseBreakdown(data.entries, range).entries) {
      final label = item.key.categoryId == null
          ? item.key.type.label
          : data.categoryNames[item.key.categoryId] ?? 'Category';
      totals[label] = Money.add(totals[label] ?? 0, item.value);
    }
    final saved = data.savingsTarget <= 0
        ? 0.0
        : data.savingsSaved / data.savingsTarget;

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        HeroCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _PeriodSelector(selected: _periodOf(range)),
              const SizedBox(height: 16),
              HeroAmount(
                label: _spentLabel,
                value: data.flow.expense,
                size: 40,
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: _HeroStat(
                      label: 'Received',
                      value: data.flow.income,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _HeroStat(label: 'Today', value: data.todayExpense),
                  ),
                ],
              ),
            ],
          ),
        ),
        FadeIn(
          order: 1,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              children: [
                Expanded(
                  child: _StatTile(
                    label: 'To receive',
                    value: data.receivableOutstanding,
                    color: positiveColor(context),
                    onTap: () => open(AppSection.receivables),
                  ),
                ),
                Expanded(
                  child: _StatTile(
                    label: 'To pay',
                    value: data.payableOutstanding,
                    color: owedColor(context),
                    onTap: () => open(AppSection.payables),
                  ),
                ),
              ],
            ),
          ),
        ),
        FadeIn(order: 2, child: _Breakdown(totals: totals)),
        FadeIn(
          order: 3,
          child: Card(
            child: InkWell(
              onTap: () => open(AppSection.savings),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Savings goals',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                        Text(
                          '${(saved * 100).floor()}%',
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    ProgressBar(value: saved),
                    const SizedBox(height: 8),
                    Text(
                      data.savingsTarget <= 0
                          ? 'Tap to create a goal'
                          : '${Money.format(data.savingsSaved)} of '
                                '${Money.format(data.savingsTarget)}',
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        SectionHeader(
          'Recent transactions',
          action: 'See all',
          onAction: () => open(AppSection.history),
        ),
        if (data.recent.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text('No transactions yet'),
            ),
          )
        else
          for (final entry in data.recent)
            EntryTile(
              icon: data.categoryNames[entry.categoryId] == null
                  ? entryTypeIcon(entry.type)
                  : categoryIcon(data.categoryNames[entry.categoryId]!),
              color: data.categoryNames[entry.categoryId] == null
                  ? null
                  : categoryColor(data.categoryNames[entry.categoryId]!),
              title: _title(entry),
              subtitle:
                  '${entry.type.label} · ${DateCodec.display(entry.date)}',
              amount: switch (entry.type.reportingClass) {
                ReportingClass.income => '+${Money.format(entry.amount)}',
                ReportingClass.expense => '−${Money.format(entry.amount)}',
                ReportingClass.transfer => Money.format(entry.amount),
              },
              amountColor: entry.type.reportingClass == ReportingClass.income
                  ? positiveColor(context)
                  : null,
              onTap: () => open(AppSection.history),
            ),
      ],
    );
  }
}

class _PeriodSelector extends ConsumerWidget {
  const _PeriodSelector({required this.selected});

  final _Period selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const labels = {
      _Period.day: 'Day',
      _Period.month: 'Month',
      _Period.year: 'Year',
    };
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(26),
      ),
      child: Row(
        children: [
          for (final item in labels.entries)
            Expanded(
              child: Semantics(
                button: true,
                selected: item.key == selected,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    final notifier = ref.read(dashboardPeriodProvider.notifier);
                    final now = DateTime.now();
                    switch (item.key) {
                      case _Period.day:
                        notifier.today();
                      case _Period.month:
                        notifier.month(now);
                      case _Period.year:
                        notifier.year(now);
                    }
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: item.key == selected
                          ? Colors.white
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      item.value,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: item.key == selected
                            ? AppTheme.indigo
                            : Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _HeroStat extends StatelessWidget {
  const _HeroStat({required this.label, required this.value});

  final String label;
  final int value;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.14),
      borderRadius: BorderRadius.circular(16),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 12)),
        AnimatedAmount(
          value,
          style: const TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
      ],
    ),
  );
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.label,
    required this.value,
    required this.color,
    required this.onTap,
  });

  final String label;
  final int value;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.all(6),
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            AnimatedAmount(
              value,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Donut of spending by category. Tapping a slice or a row shows its details.
class _Breakdown extends StatefulWidget {
  const _Breakdown({required this.totals});

  final Map<String, int> totals;

  @override
  State<_Breakdown> createState() => _BreakdownState();
}

class _BreakdownState extends State<_Breakdown> {
  String? _selected;

  /// Largest five categories, with the rest combined.
  List<MapEntry<String, int>> get _slices {
    final sorted = widget.totals.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    if (sorted.length <= 6) return sorted;
    return [
      ...sorted.take(5),
      MapEntry(
        'Everything else',
        Money.sum(sorted.skip(5).map((e) => e.value)),
      ),
    ];
  }

  void _toggle(String label) =>
      setState(() => _selected = _selected == label ? null : label);

  @override
  Widget build(BuildContext context) {
    final slices = _slices;
    if (slices.isEmpty) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Text('No expense data for this period'),
        ),
      );
    }
    final total = Money.sum(slices.map((e) => e.value));
    final index = slices.indexWhere((e) => e.key == _selected);
    final active = index < 0 ? null : slices[index];
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            SizedBox(
              height: 180,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  PieChart(
                    PieChartData(
                      centerSpaceRadius: 58,
                      sectionsSpace: 2,
                      startDegreeOffset: -90,
                      pieTouchData: PieTouchData(
                        touchCallback: (event, response) {
                          if (event is! FlTapUpEvent) return;
                          final touched =
                              response?.touchedSection?.touchedSectionIndex;
                          if (touched != null &&
                              touched >= 0 &&
                              touched < slices.length) {
                            _toggle(slices[touched].key);
                          }
                        },
                      ),
                      sections: [
                        for (var i = 0; i < slices.length; i++)
                          PieChartSectionData(
                            value: slices[i].value.toDouble(),
                            color: categoryColor(slices[i].key),
                            radius: i == index ? 30 : 22,
                            showTitle: false,
                          ),
                      ],
                    ),
                  ),
                  SizedBox(
                    width: 100,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          active?.key ?? 'Total spent',
                          maxLines: 2,
                          textAlign: TextAlign.center,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11, color: muted),
                        ),
                        FittedBox(
                          child: Text(
                            Money.format(active?.value ?? total),
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        if (active != null)
                          Text(
                            '${(active.value * 100 / total).round()}%',
                            style: TextStyle(fontSize: 11, color: muted),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            for (var i = 0; i < slices.length; i++)
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => _toggle(slices[i].key),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: categoryColor(slices[i].key),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          slices[i].key,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: i == index
                                ? FontWeight.w800
                                : FontWeight.w500,
                          ),
                        ),
                      ),
                      Text(
                        Money.format(slices[i].value),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
