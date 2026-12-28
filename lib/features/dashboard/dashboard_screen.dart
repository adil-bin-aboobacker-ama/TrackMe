import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/date_codec.dart';
import '../../core/utils/money.dart';
import '../../core/utils/period.dart';
import '../../data/models/calculations.dart';
import '../../data/models/ledger_entry.dart';
import '../../data/repositories/dashboard_layout_repository.dart';
import '../../shared/period/period_bar.dart';
import '../../shared/period/period_provider.dart';
import '../../shared/widgets/app_title.dart';
import '../../shared/widgets/ui.dart';
import 'dashboard_provider.dart';
import 'section_provider.dart';
import '../recurring/recurring_tile.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  @override
  Widget build(BuildContext context) {
    final data = ref.watch(dashboardProvider);
    final layout = ref.watch(dashboardLayoutProvider);
    final period = ref.watch(periodProvider);
    return Scaffold(
      appBar: AppBar(
        leading: const AppMenuButton(),
        centerTitle: true,
        title: const AppTitle(),
        actions: [
          IconButton(
            tooltip: 'Customize dashboard',
            icon: const Icon(Icons.tune),
            onPressed: layout.hasValue
                ? () => _customizeDashboard(layout)
                : null,
          ),
        ],
      ),
      body: data.when(
        skipLoadingOnReload: true,
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) =>
            const Center(child: Text('Could not load dashboard')),
        data: (dashboard) => layout.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, stackTrace) =>
              const Center(child: Text('Could not load dashboard layout')),
          data: (preferences) => RefreshIndicator(
            onRefresh: () => ref.refresh(dashboardProvider.future),
            child: _DashboardBody(
              data: dashboard,
              period: period,
              preferences: preferences,
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _customizeDashboard(
    AsyncValue<List<DashboardSectionPreference>> layout,
  ) async {
    if (!layout.hasValue) return;
    final updated =
        await showModalBottomSheet<List<DashboardSectionPreference>>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          builder: (_) => FractionallySizedBox(
            heightFactor: 0.85,
            child: _DashboardLayoutEditor(preferences: layout.requireValue),
          ),
        );
    if (updated == null) return;
    try {
      await ref.read(dashboardLayoutRepositoryProvider).save(updated);
      ref.invalidate(dashboardLayoutProvider);
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(exception: error, stack: stackTrace),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save dashboard layout')),
        );
      }
    }
  }
}

class _DashboardBody extends ConsumerWidget {
  const _DashboardBody({
    required this.data,
    required this.period,
    required this.preferences,
  });

  final DashboardData data;
  final Period period;
  final List<DashboardSectionPreference> preferences;

  String _title(LedgerEntry entry) =>
      data.categoryNames[entry.categoryId] ??
      data.entryNames[entry.id] ??
      entry.label;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final range = period.range;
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
    final visible = preferences.where((item) => item.isVisible);

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        // Outside the sections, so hiding the summary card keeps it.
        PeriodBar(
          value: period,
          onChanged: (value) => ref.read(periodProvider.notifier).set(value),
        ),
        const DueRecurring(),
        for (final item in visible)
          FadeIn(
            key: ValueKey(item.section),
            order: item.position + 1,
            child: switch (item.section) {
              DashboardSection.cashFlow => HeroCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    HeroAmount(
                      label: period.spentLabel(DateTime.now()),
                      value: data.flow.expense,
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: _HeroStat(
                        label: 'Received',
                        value: data.flow.income,
                      ),
                    ),
                  ],
                ),
              ),
              DashboardSection.todayExpenses => Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: _StatTile(
                  label: 'Today',
                  value: data.todayExpense,
                  color: Theme.of(context).colorScheme.primary,
                  onTap: () => open(AppSection.history),
                ),
              ),
              DashboardSection.outstandingLoans => Padding(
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
              DashboardSection.expenseChart => Column(
                children: [
                  const SectionHeader('Expense breakdown'),
                  _Breakdown(totals: totals),
                ],
              ),
              DashboardSection.savings => Card(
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
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                              ),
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
                            color: Theme.of(
                              context,
                            ).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              DashboardSection.recentTransactions => Column(
                children: [
                  SectionHeader(
                    'Recent transactions',
                    action: 'See all',
                    onAction: () => open(AppSection.history),
                  ),
                  if (data.recent.isEmpty)
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(16),
                        child: Text('No transactions in this period'),
                      ),
                    )
                  else
                    for (final entry in data.recent)
                      EntryTile(
                        icon: data.categoryNames[entry.categoryId] == null
                            ? entryTypeIcon(entry.type)
                            : categoryIcon(
                                data.categoryNames[entry.categoryId]!,
                              ),
                        color: data.categoryNames[entry.categoryId] == null
                            ? null
                            : categoryColor(
                                data.categoryNames[entry.categoryId]!,
                              ),
                        title: _title(entry),
                        subtitle:
                            '${entry.label} · ${DateCodec.display(entry.date)}',
                        amount: switch (entry.reportingClass) {
                          ReportingClass.income =>
                            '+${Money.format(entry.amount)}',
                          ReportingClass.expense =>
                            '−${Money.format(entry.amount)}',
                          ReportingClass.transfer => Money.format(entry.amount),
                        },
                        amountColor:
                            entry.reportingClass == ReportingClass.income
                            ? positiveColor(context)
                            : null,
                        onTap: () => open(AppSection.history),
                      ),
                ],
              ),
            },
          ),
      ],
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
                    width: 120,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          active == null
                              ? 'Total spent'
                              : 'Selected: ${active.key}',
                          key: active == null
                              ? null
                              : const Key('dashboard-chart-detail'),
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

class _DashboardLayoutEditor extends StatefulWidget {
  const _DashboardLayoutEditor({required this.preferences});

  final List<DashboardSectionPreference> preferences;

  @override
  State<_DashboardLayoutEditor> createState() => _DashboardLayoutEditorState();
}

class _DashboardLayoutEditorState extends State<_DashboardLayoutEditor> {
  late List<DashboardSectionPreference> _preferences;

  @override
  void initState() {
    super.initState();
    _preferences = [...widget.preferences];
  }

  void _reorder(int oldIndex, int newIndex) {
    setState(() {
      final item = _preferences.removeAt(oldIndex);
      _preferences.insert(newIndex, item);
    });
  }

  List<DashboardSectionPreference> _orderedPreferences() => [
    for (var i = 0; i < _preferences.length; i++)
      _preferences[i].copyWith(position: i),
  ];

  @override
  Widget build(BuildContext context) {
    return Material(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 12, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Customize Home',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                TextButton(
                  onPressed: () =>
                      setState(() => _preferences = DashboardSection.defaults),
                  child: const Text('Reset'),
                ),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 20),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Drag to reorder or switch off sections you do not need.',
              ),
            ),
          ),
          Expanded(
            child: ReorderableListView.builder(
              itemCount: _preferences.length,
              onReorderItem: _reorder,
              itemBuilder: (context, index) {
                final preference = _preferences[index];
                return ReorderableDelayedDragStartListener(
                  key: ValueKey(preference.section),
                  index: index,
                  child: ListTile(
                    leading: const Icon(Icons.drag_handle),
                    title: Text(preference.section.title),
                    subtitle: Text(preference.section.description),
                    trailing: Switch(
                      value: preference.isVisible,
                      onChanged: (visible) => setState(() {
                        _preferences[index] = preference.copyWith(
                          isVisible: visible,
                        );
                      }),
                    ),
                  ),
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: () =>
                        Navigator.pop(context, _orderedPreferences()),
                    child: const Text('Save'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
