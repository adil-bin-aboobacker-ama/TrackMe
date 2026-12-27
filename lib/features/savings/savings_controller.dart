import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/ledger_entry.dart';
import '../../data/models/savings_goal.dart';
import '../../data/repositories/savings_repository.dart';

/// History of one goal. Invalidate it after changing a deposit or withdrawal.
final savingsHistoryProvider = FutureProvider.autoDispose
    .family<List<LedgerEntry>, int>(
      (ref, goalId) => ref.watch(savingsRepositoryProvider).history(goalId),
    );

final savingsGoalsProvider =
    AsyncNotifierProvider.autoDispose<SavingsGoalsController, List<SavingsGoal>>(
      SavingsGoalsController.new,
    );

class SavingsGoalsController extends AsyncNotifier<List<SavingsGoal>> {
  @override
  Future<List<SavingsGoal>> build() =>
      ref.read(savingsRepositoryProvider).list();

  Future<bool> add({
    required String name,
    required int targetAmount,
    required int openingSaved,
    DateTime? targetDate,
  }) async {
    try {
      await ref
          .read(savingsRepositoryProvider)
          .add(
            name: name,
            targetAmount: targetAmount,
            openingSaved: openingSaved,
            targetDate: targetDate,
          );
      await refresh();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> updateGoal(SavingsGoal goal) async {
    try {
      await ref.read(savingsRepositoryProvider).update(goal: goal);
      await refresh();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> delete(int goalId) async {
    try {
      await ref.read(savingsRepositoryProvider).softDelete(goalId);
      await refresh();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> refresh() async {
    state = AsyncData(await ref.read(savingsRepositoryProvider).list());
  }
}
