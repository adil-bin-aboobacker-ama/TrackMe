import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/date_codec.dart';
import '../../core/utils/money.dart';
import '../../core/validation/validators.dart';
import '../../data/models/category.dart';
import '../../data/models/ledger_entry.dart';
import '../../data/models/recurring_rule.dart';
import '../../data/repositories/recurring_repository.dart';
import '../../shared/widgets/ui.dart';
import '../dashboard/dashboard_provider.dart';
import 'recurring_provider.dart';

/// One recurring entry, with "Add" when it is due.
class RecurringTile extends ConsumerWidget {
  const RecurringTile({
    super.key,
    required this.rule,
    required this.category,
    this.onEdit,
    this.onDelete,
  });

  final RecurringRule rule;
  final Category? category;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  Future<void> _run(
    BuildContext context,
    WidgetRef ref,
    Future<bool> Function(RecurringRepository) action,
    String done,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final container = ProviderScope.containerOf(context, listen: false);
    String message;
    try {
      message = await action(ref.read(recurringRepositoryProvider))
          ? done
          : 'Already done for this month';
    } catch (_) {
      message = 'Could not save';
    }
    // The container outlives this tile, which leaves the list once added.
    container.invalidate(recurringProvider);
    container.invalidate(dashboardProvider);
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _addOtherAmount(BuildContext context, WidgetRef ref) async {
    var text = '${rule.amount}';
    final amount = await showDialog<int>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Amount this month'),
        content: TextFormField(
          initialValue: text,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(prefixText: '₹ '),
          onChanged: (value) => text = value,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final value = Validators.parseAmount(text);
              if (value != null) Navigator.pop(dialog, value);
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
    if (amount == null || !context.mounted) return;
    await _run(
      context,
      ref,
      (repository) => repository.post(rule, amount: amount),
      'Added',
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final due = rule.isDue(DateTime.now());
    final name = category?.name ?? 'Category';
    final notes = rule.notes ?? '';
    return EntryTile(
      icon: categoryIcon(name),
      color: categoryColor(name),
      title: notes.isEmpty ? name : notes,
      subtitle: '${due ? 'Due' : 'Next'} ${DateCodec.display(rule.nextDue)}',
      amount: Money.format(rule.amount),
      amountColor: rule.type == EntryType.income
          ? positiveColor(context)
          : null,
      menu: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (due)
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: FilledButton.tonal(
                onPressed: () => _run(
                  context,
                  ref,
                  (repository) => repository.post(rule),
                  'Added',
                ),
                child: const Text('Add'),
              ),
            ),
          PopupMenuButton<String>(
            onSelected: (value) {
              switch (value) {
                case 'amount':
                  _addOtherAmount(context, ref);
                case 'skip':
                  _run(
                    context,
                    ref,
                    (repository) => repository.skip(rule),
                    'Skipped',
                  );
                case 'edit':
                  onEdit!();
                case 'delete':
                  onDelete!();
              }
            },
            itemBuilder: (_) => [
              if (due) ...const [
                PopupMenuItem(value: 'amount', child: Text('Change amount')),
                PopupMenuItem(value: 'skip', child: Text('Skip this month')),
              ],
              if (onEdit != null)
                const PopupMenuItem(value: 'edit', child: Text('Edit')),
              if (onDelete != null)
                const PopupMenuItem(value: 'delete', child: Text('Delete')),
            ],
          ),
        ],
      ),
    );
  }
}

/// Entries waiting to be confirmed, shown on Home. Empty when none are due.
class DueRecurring extends ConsumerWidget {
  const DueRecurring({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(recurringProvider).value;
    final now = DateTime.now();
    final due = [...?data?.rules.where((rule) => rule.isDue(now))];
    if (due.isEmpty) return const SizedBox.shrink();
    return Column(
      children: [
        const SectionHeader('Due now'),
        for (final rule in due)
          RecurringTile(
            rule: rule,
            category: data!.categories[rule.categoryId],
          ),
      ],
    );
  }
}
