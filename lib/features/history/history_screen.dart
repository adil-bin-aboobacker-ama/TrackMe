import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/utils/date_codec.dart';
import '../../core/utils/money.dart';
import '../../data/models/category.dart';
import '../../data/models/ledger_entry.dart';
import '../../data/repositories/category_repository.dart';
import '../../data/repositories/history_repository.dart';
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
  DateTime? _start;
  DateTime? _end;
  DateTime? _month;
  int? _year;
  int? _categoryId;
  String? _person;
  EntryType? _type;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _apply() {
    ref
        .read(historyFilterProvider.notifier)
        .set(
          HistoryFilter(
            start: _start,
            end: _end,
            month: _month,
            year: _year,
            categoryId: _categoryId,
            person: _person,
            type: _type,
            search: _search.text,
          ),
        );
  }

  void _clear() {
    setState(() {
      _start = null;
      _end = null;
      _month = null;
      _year = null;
      _categoryId = null;
      _person = null;
      _type = null;
      _search.clear();
    });
    ref.read(historyFilterProvider.notifier).clear();
  }

  Future<void> _chooseStart() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _start ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
    );
    if (picked != null) {
      setState(() => _start = picked);
      _apply();
    }
  }

  Future<void> _chooseEnd() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _end ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
    );
    if (picked != null) {
      setState(() => _end = picked);
      _apply();
    }
  }

  Future<void> _chooseMonth() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _month ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
    );
    if (picked != null) {
      setState(() => _month = picked);
      _apply();
    }
  }

  @override
  Widget build(BuildContext context) {
    final entries = ref.watch(historyEntriesProvider);
    final categoryState = ref
        .watch(categoryRepositoryProvider)
        .list(includeArchived: true);
    final filter = ref.watch(historyFilterProvider);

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
            child: TextField(
              controller: _search,
              decoration: const InputDecoration(
                labelText: 'Search',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (_) => _apply(),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                ActionChip(
                  label: Text(
                    _start == null ? 'Start date' : DateCodec.display(_start!),
                  ),
                  onPressed: _chooseStart,
                ),
                const SizedBox(width: 8),
                ActionChip(
                  label: Text(
                    _end == null ? 'End date' : DateCodec.display(_end!),
                  ),
                  onPressed: _chooseEnd,
                ),
                const SizedBox(width: 8),
                ActionChip(
                  label: Text(
                    _month == null
                        ? 'Month'
                        : DateFormat('MMMM yyyy').format(_month!),
                  ),
                  onPressed: _chooseMonth,
                ),
                const SizedBox(width: 8),
                DropdownButton<int?>(
                  hint: const Text('Year'),
                  value: _year,
                  items: [
                    for (var year = DateTime.now().year; year >= 2000; year--)
                      DropdownMenuItem(value: year, child: Text('$year')),
                  ],
                  onChanged: (value) {
                    setState(() => _year = value);
                    _apply();
                  },
                ),
                const SizedBox(width: 8),
                FutureBuilder<List<Category>>(
                  future: categoryState,
                  builder: (context, snapshot) {
                    final categories = snapshot.data ?? const <Category>[];
                    return DropdownButton<int?>(
                      hint: const Text('Category'),
                      value: _categoryId,
                      items: [
                        for (final category in categories)
                          DropdownMenuItem(
                            value: category.id,
                            child: Text(category.name),
                          ),
                      ],
                      onChanged: (value) {
                        setState(() => _categoryId = value);
                        _apply();
                      },
                    );
                  },
                ),
                const SizedBox(width: 8),
                DropdownButton<EntryType?>(
                  hint: const Text('Type'),
                  value: _type,
                  items: [
                    for (final type in EntryType.values)
                      DropdownMenuItem(
                        value: type,
                        child: Text(type.label),
                      ),
                  ],
                  onChanged: (value) {
                    setState(() => _type = value);
                    _apply();
                  },
                ),
                const SizedBox(width: 8),
                FutureBuilder<List<String>>(
                  future: ref.read(historyRepositoryProvider).persons(),
                  builder: (context, snapshot) {
                    final people = snapshot.data ?? const <String>[];
                    return DropdownButton<String?>(
                      hint: const Text('Person'),
                      value: _person,
                      items: [
                        for (final person in people)
                          DropdownMenuItem(value: person, child: Text(person)),
                      ],
                      onChanged: (value) {
                        setState(() => _person = value);
                        _apply();
                      },
                    );
                  },
                ),
              ],
            ),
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
