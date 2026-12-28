import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/date_codec.dart';
import '../../core/utils/money.dart';
import '../../core/utils/period.dart';
import '../../data/models/category.dart';
import '../../data/models/deleted_item.dart';
import '../../data/models/ledger_entry.dart';
import '../../data/repositories/deletion_repository.dart';
import '../../features/categories/category_screen.dart';
import '../../features/categories/category_controller.dart';
import '../../features/dashboard/dashboard_provider.dart';
import '../../features/expenses/expense_controller.dart';
import '../../features/income/income_controller.dart';
import '../period/period_bar.dart';
import '../period/period_provider.dart';
import 'empty_state.dart';
import 'ledger_entry_editor.dart';
import 'ui.dart';

class LedgerEntriesScreen extends ConsumerWidget {
  const LedgerEntriesScreen({
    super.key,
    required this.title,
    required this.type,
  });

  final String title;
  final EntryType type;

  String get _categoryType => type == EntryType.expense ? 'expense' : 'income';

  Future<void> _openEditor(
    BuildContext context,
    WidgetRef ref,
    List<Category> categories,
    List<LedgerEntry> entries, {
    LedgerEntry? initial,
  }) async {
    final result = await Navigator.push<Object>(
      context,
      MaterialPageRoute(
        builder: (_) => LedgerEntryEditor(
          title: initial == null ? 'Add $title' : 'Edit $title',
          type: type,
          categories: categories.where((c) => c.type == _categoryType).toList(),
          existingEntries: entries,
          initial: initial,
          onSave: (entry) async {
            final saved = type == EntryType.expense
                ? await ref.read(expenseEntriesProvider.notifier).save(entry)
                : await ref.read(incomeEntriesProvider.notifier).save(entry);
            // Show the month of an entry saved outside the current period.
            if (saved &&
                !ref.read(periodProvider).range.contains(entry.date)) {
              ref.read(periodProvider.notifier).set(Period.month(entry.date));
            }
            return saved;
          },
        ),
      ),
    );
    if (result == LedgerEntryEditor.deleteRequested && context.mounted) {
      await _confirmDelete(context, ref, initial!);
    }
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    LedgerEntry entry,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete entry?'),
        content: const Text('This entry will be moved to Recently Deleted.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    // Held now, because Undo can be tapped after this screen has closed.
    final container = ProviderScope.containerOf(context);
    final messenger = ScaffoldMessenger.of(context);
    final deletion = ref.read(deletionRepositoryProvider);
    final saved = type == EntryType.expense
        ? await ref.read(expenseEntriesProvider.notifier).delete(entry.id!)
        : await ref.read(incomeEntriesProvider.notifier).delete(entry.id!);
    messenger.showSnackBar(
      SnackBar(
        content: Text(saved ? 'Entry deleted' : 'Could not delete the entry'),
        // A snack bar with an action otherwise stays until dismissed.
        persist: false,
        duration: const Duration(seconds: 6),
        action: saved
            ? SnackBarAction(
                label: 'Undo',
                onPressed: () async {
                  try {
                    await deletion.restore(
                      DeletedItem(
                        id: entry.id!,
                        kind: DeletedKind.transaction,
                        title: '',
                        deletedAt: DateTime.now(),
                      ),
                    );
                    container.invalidate(expenseEntriesProvider);
                    container.invalidate(incomeEntriesProvider);
                    container.invalidate(dashboardProvider);
                  } catch (_) {
                    messenger.showSnackBar(
                      const SnackBar(
                        content: Text('Could not restore the entry'),
                      ),
                    );
                  }
                },
              )
            : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entries = type == EntryType.expense
        ? ref.watch(expenseEntriesProvider)
        : ref.watch(incomeEntriesProvider);
    final categoryState = ref.watch(categoriesProvider);
    final categories =
        categoryState.value?.where((c) => c.type == _categoryType).toList() ??
        <Category>[];

    return Scaffold(
      appBar: AppBar(
        leading: const AppMenuButton(),
        title: Text(title),
        actions: [
          IconButton(
            tooltip: 'Manage categories',
            icon: const Icon(Icons.category_outlined),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => CategoryScreen(initialType: _categoryType),
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: AddButton(
        tooltip: 'Add $title',
        onPressed: entries.value == null
            ? null
            : () => _openEditor(context, ref, categories, entries.value!),
      ),
      body: entries.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) =>
            const Center(child: Text('Could not load entries')),
        data: (items) {
          if (items.isEmpty) {
            return EmptyState(
              icon: type == EntryType.expense
                  ? Icons.shopping_bag_outlined
                  : Icons.payments_outlined,
              message: 'No $title entries yet.',
            );
          }
          return _EntryList(
            type: type,
            entries: items,
            names: {
              for (final category in categories) category.id: category.name,
            },
            onEdit: (entry) =>
                _openEditor(context, ref, categories, items, initial: entry),
            onDelete: (entry) => _confirmDelete(context, ref, entry),
          );
        },
      ),
    );
  }
}

/// The period's total, a category filter and the entries grouped by day.
class _EntryList extends ConsumerStatefulWidget {
  const _EntryList({
    required this.type,
    required this.entries,
    required this.names,
    required this.onEdit,
    required this.onDelete,
  });

  final EntryType type;
  final List<LedgerEntry> entries;
  final Map<int, String> names;
  final void Function(LedgerEntry) onEdit;
  final Future<void> Function(LedgerEntry) onDelete;

  @override
  ConsumerState<_EntryList> createState() => _EntryListState();
}

class _EntryListState extends ConsumerState<_EntryList> {
  int? _categoryId;

  @override
  Widget build(BuildContext context) {
    final period = ref.watch(periodProvider);
    final inPeriod = widget.entries
        .where((e) => period.range.contains(e.date))
        .toList();
    final used = {for (final e in inPeriod) ?e.categoryId};
    final selected = used.contains(_categoryId) ? _categoryId : null;
    final visible =
        inPeriod
            .where((e) => selected == null || e.categoryId == selected)
            .toList()
          ..sort((a, b) => b.date.compareTo(a.date));
    final now = DateTime.now();
    final days = <DateTime, List<LedgerEntry>>{};
    for (final entry in visible) {
      final day = DateTime(entry.date.year, entry.date.month, entry.date.day);
      days.putIfAbsent(day, () => []).add(entry);
    }

    return ListView(
      padding: const EdgeInsets.only(bottom: AddButton.clearance),
      children: [
        PeriodBar(
          value: period,
          onChanged: (value) => ref.read(periodProvider.notifier).set(value),
        ),
        HeroCard(
          child: HeroAmount(
            label: period.label(now),
            value: Money.sum(visible.map((e) => e.amount)),
          ),
        ),
        if (inPeriod.isEmpty)
          const Padding(
            padding: EdgeInsets.all(32),
            child: Text(
              'No entries in this period.',
              textAlign: TextAlign.center,
            ),
          ),
        if (used.length > 1)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                for (final id in <int?>[null, ...used])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(
                        id == null ? 'All' : widget.names[id] ?? 'Category',
                      ),
                      selected: id == selected,
                      onSelected: (_) => setState(() => _categoryId = id),
                    ),
                  ),
              ],
            ),
          ),
        for (final day in days.entries) ...[
          SectionHeader(
            '${DateCodec.heading(day.key, now)} · '
            '${Money.format(Money.sum(day.value.map((e) => e.amount)))}',
          ),
          for (final entry in day.value) _tile(context, entry),
        ],
      ],
    );
  }

  Widget _tile(BuildContext context, LedgerEntry entry) {
    final name = widget.names[entry.categoryId] ?? 'Category';
    final time = TimeOfDay.fromDateTime(entry.date).format(context);
    return Dismissible(
      key: ValueKey(entry.id),
      direction: DismissDirection.endToStart,
      // The list reloads after a delete, so the row is never dismissed here.
      confirmDismiss: (_) async {
        await widget.onDelete(entry);
        return false;
      },
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 40),
        child: Icon(
          Icons.delete_outline,
          color: Theme.of(context).colorScheme.error,
        ),
      ),
      child: EntryTile(
        icon: categoryIcon(name),
        color: categoryColor(name),
        title: name,
        subtitle: entry.notes?.isNotEmpty == true
            ? '${entry.notes} · $time'
            : time,
        amount: Money.format(entry.amount),
        amountColor: widget.type == EntryType.income
            ? positiveColor(context)
            : null,
        onTap: () => widget.onEdit(entry),
      ),
    );
  }
}
