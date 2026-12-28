import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/recurring_rule.dart';
import '../../data/repositories/category_repository.dart';
import '../../data/repositories/recurring_repository.dart';
import '../../shared/widgets/empty_state.dart';
import '../../shared/widgets/ui.dart';
import 'recurring_editor.dart';
import 'recurring_provider.dart';
import 'recurring_tile.dart';

class RecurringScreen extends ConsumerWidget {
  const RecurringScreen({super.key});

  Future<void> _openEditor(
    BuildContext context,
    WidgetRef ref, [
    RecurringRule? initial,
  ]) async {
    final categories = await ref.read(categoryRepositoryProvider).list();
    if (!context.mounted) return;
    final repository = ref.read(recurringRepositoryProvider);
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => RecurringEditor(
          categories: categories,
          initial: initial,
          onSave: (rule) async {
            try {
              await repository.save(rule);
              return true;
            } catch (_) {
              return false;
            }
          },
        ),
      ),
    );
    if (context.mounted) ref.invalidate(recurringProvider);
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    RecurringRule rule,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Stop this recurring entry?'),
        content: const Text('Entries already added are kept.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    await ref.read(recurringRepositoryProvider).delete(rule.id!);
    if (context.mounted) ref.invalidate(recurringProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(recurringProvider);
    return Scaffold(
      appBar: AppBar(
        leading: const AppMenuButton(),
        title: const Text('Recurring'),
      ),
      floatingActionButton: AddButton(
        tooltip: 'Add recurring entry',
        onPressed: () => _openEditor(context, ref),
      ),
      body: data.when(
        skipLoadingOnReload: true,
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) =>
            const Center(child: Text('Could not load recurring entries')),
        data: (value) {
          if (value.rules.isEmpty) {
            return const EmptyState(
              icon: Icons.event_repeat_outlined,
              message: 'No recurring entries yet.',
            );
          }
          return ListView(
            padding: const EdgeInsets.only(bottom: AddButton.clearance),
            children: [
              for (final rule in value.rules)
                RecurringTile(
                  rule: rule,
                  category: value.categories[rule.categoryId],
                  onEdit: () => _openEditor(context, ref, rule),
                  onDelete: () => _delete(context, ref, rule),
                ),
            ],
          );
        },
      ),
    );
  }
}
