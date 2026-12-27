import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/date_codec.dart';
import '../../core/utils/money.dart';
import '../../data/models/category.dart';
import '../../data/models/ledger_entry.dart';
import '../../features/categories/category_screen.dart';
import '../../features/categories/category_controller.dart';
import '../../features/expenses/expense_controller.dart';
import '../../features/income/income_controller.dart';
import 'empty_state.dart';
import 'ledger_entry_editor.dart';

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
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => LedgerEntryEditor(
          title: initial == null ? 'Add $title' : 'Edit $title',
          type: type,
          categories: categories.where((c) => c.type == _categoryType).toList(),
          existingEntries: entries,
          initial: initial,
          onSave: (entry) => type == EntryType.expense
              ? ref.read(expenseEntriesProvider.notifier).save(entry)
              : ref.read(incomeEntriesProvider.notifier).save(entry),
        ),
      ),
    );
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
    if (confirmed != true) return;
    final saved = type == EntryType.expense
        ? await ref.read(expenseEntriesProvider.notifier).delete(entry.id!)
        : await ref.read(incomeEntriesProvider.notifier).delete(entry.id!);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(saved ? 'Entry deleted' : 'Could not delete the entry'),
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
          IconButton(
            tooltip: 'Add $title',
            icon: const Icon(Icons.add),
            onPressed: entries.value == null
                ? null
                : () => _openEditor(context, ref, categories, entries.value!),
          ),
        ],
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
          final categoryById = {
            for (final category in categories) category.id: category.name,
          };
          return ListView.builder(
            itemCount: items.length,
            itemBuilder: (context, index) {
              final entry = items[index];
              return Card(
                child: ListTile(
                  title: Text(Money.format(entry.amount)),
                  subtitle: Text(
                    '${categoryById[entry.categoryId] ?? 'Category'}'
                    '  -  ${DateCodec.display(entry.date)}',
                  ),
                  trailing: PopupMenuButton<String>(
                    onSelected: (value) {
                      if (value == 'edit') {
                        _openEditor(
                          context,
                          ref,
                          categories,
                          items,
                          initial: entry,
                        );
                      } else if (value == 'delete') {
                        _confirmDelete(context, ref, entry);
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'edit', child: Text('Edit')),
                      PopupMenuItem(value: 'delete', child: Text('Delete')),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
