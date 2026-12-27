import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/date_codec.dart';
import '../../core/utils/money.dart';
import '../../data/models/calculations.dart';
import '../../data/models/ledger_entry.dart';
import '../../data/models/savings_goal.dart';
import '../../data/repositories/savings_repository.dart';
import '../../shared/widgets/empty_state.dart';
import 'movement_editor.dart';
import 'savings_controller.dart';
import 'savings_goal_editor.dart';

class SavingsScreen extends ConsumerWidget {
  const SavingsScreen({super.key});

  Future<void> _openGoalEditor(
    BuildContext context,
    WidgetRef ref, {
    SavingsGoal? initial,
  }) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SavingsGoalEditor(
          initial: initial,
          onSave:
              ({
                required name,
                required targetAmount,
                required openingSaved,
                targetDate,
              }) async {
                if (initial == null) {
                  return ref
                      .read(savingsGoalsProvider.notifier)
                      .add(
                        name: name,
                        targetAmount: targetAmount,
                        openingSaved: openingSaved,
                        targetDate: targetDate,
                      );
                }
                return ref
                    .read(savingsGoalsProvider.notifier)
                    .updateGoal(
                      SavingsGoal(
                        id: initial.id,
                        name: name,
                        targetAmount: targetAmount,
                        targetDate: targetDate,
                      ),
                    );
              },
        ),
      ),
    );
  }

  Future<void> _deleteGoal(
    BuildContext context,
    WidgetRef ref,
    SavingsGoal goal,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete savings goal?'),
        content: const Text(
          'The goal and all its deposit and withdrawal history will be moved to Recently Deleted.',
        ),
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
    final saved = await ref.read(savingsGoalsProvider.notifier).delete(goal.id);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(saved ? 'Savings goal deleted' : 'Could not delete goal'),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goals = ref.watch(savingsGoalsProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Savings'),
        actions: [
          IconButton(
            tooltip: 'Add savings goal',
            icon: const Icon(Icons.add),
            onPressed: goals.value == null
                ? null
                : () => _openGoalEditor(context, ref),
          ),
        ],
      ),
      body: goals.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) =>
            const Center(child: Text('Could not load savings goals')),
        data: (items) {
          if (items.isEmpty) {
            return const EmptyState(
              icon: Icons.savings_outlined,
              message: 'No savings goals yet.',
            );
          }
          return ListView.builder(
            itemCount: items.length,
            itemBuilder: (context, index) {
              final goal = items[index];
              return FutureBuilder<List<LedgerEntry>>(
                future: ref.read(savingsRepositoryProvider).history(goal.id),
                builder: (context, snapshot) {
                  final progress = SavingsProgress.from(
                    goal.targetAmount,
                    snapshot.data ?? const <LedgerEntry>[],
                  );
                  return Card(
                    child: ListTile(
                      title: Text(goal.name),
                      subtitle: Text(
                        'Saved ${Money.format(progress.saved)}'
                        '  -  Target ${Money.format(goal.targetAmount)}',
                      ),
                      trailing: PopupMenuButton<String>(
                        onSelected: (value) {
                          if (value == 'edit') {
                            _openGoalEditor(context, ref, initial: goal);
                          } else if (value == 'delete') {
                            _deleteGoal(context, ref, goal);
                          } else if (value == 'view') {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) =>
                                    SavingsGoalDetailScreen(goal: goal),
                              ),
                            );
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'view', child: Text('View')),
                          PopupMenuItem(value: 'edit', child: Text('Edit')),
                          PopupMenuItem(value: 'delete', child: Text('Delete')),
                        ],
                      ),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => SavingsGoalDetailScreen(goal: goal),
                        ),
                      ),
                    ),
                  );
                },
              );
            },
          );
        },
      ),
    );
  }
}

class SavingsGoalDetailScreen extends ConsumerStatefulWidget {
  const SavingsGoalDetailScreen({super.key, required this.goal});

  final SavingsGoal goal;

  @override
  ConsumerState<SavingsGoalDetailScreen> createState() =>
      _SavingsGoalDetailScreenState();
}

class _SavingsGoalDetailScreenState
    extends ConsumerState<SavingsGoalDetailScreen> {
  late Future<List<LedgerEntry>> _history;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    _history = ref.read(savingsRepositoryProvider).history(widget.goal.id);
  }

  Future<void> _openMovement(EntryType type, {LedgerEntry? initial}) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SavingsMovementEditor(
          type: type,
          initial: initial,
          onSave: (amount, date) async {
            try {
              if (initial == null) {
                await ref
                    .read(savingsRepositoryProvider)
                    .addMovement(
                      goalId: widget.goal.id,
                      type: type,
                      amount: amount,
                      date: date,
                    );
              } else {
                await ref
                    .read(savingsRepositoryProvider)
                    .updateMovement(
                      LedgerEntry(
                        id: initial.id,
                        type: type,
                        amount: amount,
                        date: date,
                        savingsGoalId: widget.goal.id,
                        createdAt: initial.createdAt,
                      ),
                    );
              }
              return true;
            } catch (_) {
              return false;
            }
          },
        ),
      ),
    );
    setState(_reload);
  }

  Future<void> _deleteMovement(LedgerEntry entry) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete movement?'),
        content: const Text(
          'This deposit or withdrawal will be removed from the savings balance.',
        ),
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
    await ref.read(savingsRepositoryProvider).deleteMovement(entry.id!);
    setState(_reload);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.goal.name)),
      body: FutureBuilder<List<LedgerEntry>>(
        future: _history,
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final history = snapshot.data!;
          final progress = SavingsProgress.from(
            widget.goal.targetAmount,
            history,
          );
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Saved: ${Money.format(progress.saved)}',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      Text('Target: ${Money.format(progress.target)}'),
                      Text('Remaining: ${Money.format(progress.remaining)}'),
                      Text(
                        progress.isCompleted
                            ? 'Status: Completed'
                            : 'Status: Ongoing',
                      ),
                      if (widget.goal.targetDate != null)
                        Text(
                          'Target date: ${DateCodec.display(widget.goal.targetDate!)}',
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => _openMovement(EntryType.savingsDeposit),
                      icon: const Icon(Icons.add),
                      label: const Text('Deposit'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () =>
                          _openMovement(EntryType.savingsWithdrawal),
                      icon: const Icon(Icons.remove),
                      label: const Text('Withdraw'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              for (final entry in history)
                Card(
                  child: ListTile(
                    title: Text(Money.format(entry.amount)),
                    subtitle: Text(
                      '${entry.type == EntryType.savingsDeposit ? 'Deposit' : 'Withdrawal'}'
                      '  -  ${DateCodec.display(entry.date)}',
                    ),
                    trailing: PopupMenuButton<String>(
                      onSelected: (value) {
                        if (value == 'edit') {
                          _openMovement(entry.type, initial: entry);
                        } else if (value == 'delete') {
                          _deleteMovement(entry);
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'edit', child: Text('Edit')),
                        PopupMenuItem(value: 'delete', child: Text('Delete')),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
