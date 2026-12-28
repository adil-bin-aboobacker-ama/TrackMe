import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/date_codec.dart';
import '../../core/utils/money.dart';
import '../../core/utils/period.dart';
import '../../data/models/category.dart';
import '../../data/models/ledger_entry.dart';
import '../../data/repositories/category_repository.dart';
import '../../data/repositories/history_repository.dart';
import '../../shared/period/period_bar.dart';
import '../../shared/widgets/empty_state.dart';
import '../../shared/widgets/ui.dart';
import 'history_controller.dart';

class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  final _search = TextEditingController();
  _Choices _choices = const _Choices();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _apply() {
    final period = _choices.period;
    ref
        .read(historyFilterProvider.notifier)
        .set(
          HistoryFilter(
            start: period?.firstDay,
            end: period?.lastDay,
            categoryId: _choices.categoryId,
            person: _choices.person,
            type: _choices.type,
            search: _search.text,
          ),
        );
  }

  void _change(_Choices choices) {
    setState(() => _choices = choices);
    _apply();
  }

  void _clear() {
    setState(() {
      _choices = const _Choices();
      _search.clear();
    });
    ref.read(historyFilterProvider.notifier).clear();
  }

  Future<void> _openFilters() async {
    final categories = await ref
        .read(categoryRepositoryProvider)
        .list(includeArchived: true);
    final people = await ref.read(historyRepositoryProvider).persons();
    if (!mounted) return;
    final result = await showModalBottomSheet<_Choices>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _FilterSheet(
        initial: _choices,
        categories: categories,
        people: people,
      ),
    );
    if (result != null && mounted) _change(result);
  }

  @override
  Widget build(BuildContext context) {
    final entries = ref.watch(historyEntriesProvider);
    final categoryState = ref
        .watch(categoryRepositoryProvider)
        .list(includeArchived: true);
    final filter = ref.watch(historyFilterProvider);
    final period = _choices.period;

    return Scaffold(
      appBar: AppBar(
        leading: const AppMenuButton(),
        title: const Text('History'),
        actions: [
          if (filter.isActive)
            TextButton(onPressed: _clear, child: const Text('Clear')),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _search,
                    decoration: const InputDecoration(
                      labelText: 'Search',
                      prefixIcon: Icon(Icons.search),
                    ),
                    onChanged: (_) => _apply(),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: _openFilters,
                  icon: const Icon(Icons.tune),
                  label: const Text('Filter'),
                ),
              ],
            ),
          ),
          FutureBuilder<List<Category>>(
            future: categoryState,
            builder: (context, snapshot) {
              final names = {
                for (final category in snapshot.data ?? <Category>[])
                  category.id: category.name,
              };
              final chips = <(String, _Choices)>[
                if (period != null)
                  (period.label(DateTime.now()), _choices.withPeriod(null)),
                if (_choices.categoryId != null)
                  (
                    names[_choices.categoryId] ?? 'Category',
                    _choices.withCategory(null),
                  ),
                if (_choices.type != null)
                  (_choices.type!.label, _choices.withType(null)),
                if (_choices.person != null)
                  (_choices.person!, _choices.withPerson(null)),
              ];
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Wrap(
                    spacing: 8,
                    children: [
                      for (final (label, without) in chips)
                        InputChip(
                          label: Text(label),
                          onDeleted: () => _change(without),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
          Expanded(
            child: entries.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, stackTrace) =>
                  const Center(child: Text('Could not load history')),
              data: (items) {
                if (items.isEmpty) {
                  return const EmptyState(
                    icon: Icons.receipt_long_outlined,
                    message: 'No matching entries.',
                  );
                }
                return FutureBuilder<List<Category>>(
                  future: categoryState,
                  builder: (context, snapshot) {
                    final names = {
                      for (final category in snapshot.data ?? <Category>[])
                        category.id: category.name,
                    };
                    return ListView.builder(
                      padding: const EdgeInsets.only(bottom: 24),
                      itemCount: items.length,
                      itemBuilder: (context, index) {
                        final entry = items[index];
                        final category = names[entry.categoryId];
                        final income =
                            entry.type.reportingClass == ReportingClass.income;
                        final notes = entry.notes?.isNotEmpty == true
                            ? ' · ${entry.notes}'
                            : '';
                        return EntryTile(
                          icon: category == null
                              ? entryTypeIcon(entry.type)
                              : categoryIcon(category),
                          color: category == null
                              ? null
                              : categoryColor(category),
                          title: category ?? entry.type.label,
                          subtitle:
                              '${category == null ? '' : '${entry.type.label} · '}'
                              '${DateCodec.display(entry.date)}$notes',
                          amount: Money.format(entry.amount),
                          amountColor: income ? positiveColor(context) : null,
                        );
                      },
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// What the filter sheet selects. A null field means "any".
class _Choices {
  const _Choices({this.period, this.categoryId, this.type, this.person});

  final Period? period;
  final int? categoryId;
  final EntryType? type;
  final String? person;

  _Choices withPeriod(Period? value) => _Choices(
    period: value,
    categoryId: categoryId,
    type: type,
    person: person,
  );

  _Choices withCategory(int? value) => _Choices(
    period: period,
    categoryId: value,
    type: type,
    person: person,
  );

  _Choices withType(EntryType? value) => _Choices(
    period: period,
    categoryId: categoryId,
    type: value,
    person: person,
  );

  _Choices withPerson(String? value) => _Choices(
    period: period,
    categoryId: categoryId,
    type: type,
    person: value,
  );
}

class _FilterSheet extends StatefulWidget {
  const _FilterSheet({
    required this.initial,
    required this.categories,
    required this.people,
  });

  final _Choices initial;
  final List<Category> categories;
  final List<String> people;

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late _Choices _draft = widget.initial;

  Widget _dropdown<T>({
    required String label,
    required T? value,
    required Map<T, String> options,
    required ValueChanged<T?> onChanged,
  }) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: DropdownButtonFormField<T?>(
      // Rebuilt when cleared, so the field shows the new value.
      key: ValueKey((label, value)),
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: [
        DropdownMenuItem<T?>(value: null, child: const Text('Any')),
        for (final option in options.entries)
          DropdownMenuItem<T?>(value: option.key, child: Text(option.value)),
      ],
      onChanged: onChanged,
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Filter', style: Theme.of(context).textTheme.titleLarge),
              PeriodBar(
                value: _draft.period,
                onChanged: (value) =>
                    setState(() => _draft = _draft.withPeriod(value)),
              ),
              if (_draft.period != null)
                Align(
                  child: ActionChip(
                    label: const Text('All time'),
                    onPressed: () =>
                        setState(() => _draft = _draft.withPeriod(null)),
                  ),
                ),
              _dropdown<int>(
                label: 'Category',
                value: _draft.categoryId,
                options: {for (final c in widget.categories) c.id: c.name},
                onChanged: (value) =>
                    setState(() => _draft = _draft.withCategory(value)),
              ),
              _dropdown<EntryType>(
                label: 'Type',
                value: _draft.type,
                options: {for (final t in EntryType.values) t: t.label},
                onChanged: (value) =>
                    setState(() => _draft = _draft.withType(value)),
              ),
              _dropdown<String>(
                label: 'Person',
                value: _draft.person,
                options: {for (final p in widget.people) p: p},
                onChanged: (value) =>
                    setState(() => _draft = _draft.withPerson(value)),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context, const _Choices()),
                      child: const Text('Clear all'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: () => Navigator.pop(context, _draft),
                      child: const Text('Apply'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
