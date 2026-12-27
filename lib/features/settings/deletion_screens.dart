import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/deleted_item.dart';
import '../../data/repositories/deletion_repository.dart';

final deletedItemsProvider = FutureProvider.autoDispose<List<DeletedItem>>(
  (ref) => ref.read(deletionRepositoryProvider).list(),
);

class RecentlyDeletedScreen extends ConsumerWidget {
  const RecentlyDeletedScreen({super.key});

  Future<void> _restore(
    BuildContext context,
    WidgetRef ref,
    DeletedItem item,
  ) async {
    var message = 'Item restored';
    try {
      await ref.read(deletionRepositoryProvider).restore(item);
      ref.invalidate(deletedItemsProvider);
    } on StateError catch (error) {
      message = error.message;
    } catch (_) {
      message = 'Could not restore the item';
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _permanentlyDelete(
    BuildContext context,
    WidgetRef ref,
    DeletedItem item,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Permanently delete?'),
        content: const Text('This cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete permanently'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await ref.read(deletionRepositoryProvider).permanentlyDelete(item);
    ref.invalidate(deletedItemsProvider);
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Item permanently deleted')));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(deletedItemsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Recently Deleted')),
      body: items.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) =>
            const Center(child: Text('Could not load deleted items')),
        data: (values) {
          if (values.isEmpty) {
            return const Center(child: Text('No recently deleted items'));
          }
          return ListView.builder(
            itemCount: values.length,
            itemBuilder: (context, index) {
              final item = values[index];
              return Card(
                child: ListTile(
                  title: Text(item.title),
                  subtitle: Text(
                    '${item.kindLabel}  -  ${item.daysLeft} days left',
                  ),
                  trailing: PopupMenuButton<String>(
                    onSelected: (value) {
                      if (value == 'restore') {
                        _restore(context, ref, item);
                      } else if (value == 'delete') {
                        _permanentlyDelete(context, ref, item);
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'restore', child: Text('Restore')),
                      PopupMenuItem(
                        value: 'delete',
                        child: Text('Delete permanently'),
                      ),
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

class ClearAllDataScreen extends ConsumerWidget {
  const ClearAllDataScreen({super.key});

  Future<void> _clear(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Clear all data?'),
        content: const Text(
          'This permanently removes all entries, loans, savings goals, deleted items and custom categories. Theme and other preferences are kept.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Clear all data'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    if (!context.mounted) return;
    final finalConfirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Final confirmation'),
        content: const Text('Type the confirmation below to continue.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete everything'),
          ),
        ],
      ),
    );
    if (finalConfirmed != true) return;
    await ref.read(deletionRepositoryProvider).clearAllData();
    ref.invalidate(deletedItemsProvider);
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('All data cleared')));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('Clear All Data')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'This action is permanent. It does not reset theme or layout preferences.',
              ),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () => _clear(context, ref),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            child: const Text('Clear all data'),
          ),
        ],
      ),
    );
  }
}
