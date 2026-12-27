import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';

import '../../core/utils/date_codec.dart';
import '../models/ledger_entry.dart';
import '../models/savings_goal.dart';

final savingsRepositoryProvider = Provider<SavingsRepository>(
  (ref) => throw UnimplementedError('Overridden at startup'),
);

abstract class SavingsRepository {
  Future<List<SavingsGoal>> list();
  Future<int> add({
    required String name,
    required int targetAmount,
    required int openingSaved,
    DateTime? targetDate,
  });
  Future<void> update({required SavingsGoal goal});
  Future<void> softDelete(int goalId);
  Future<List<LedgerEntry>> history(int goalId);
  Future<int> addMovement({
    required int goalId,
    required EntryType type,
    required int amount,
    required DateTime date,
  });
  Future<void> updateMovement(LedgerEntry entry);
  Future<void> deleteMovement(int entryId);
}

class SqliteSavingsRepository implements SavingsRepository {
  SqliteSavingsRepository(this._db);

  final Database _db;

  @override
  Future<List<SavingsGoal>> list() async {
    final rows = await _db.query(
      'savings_goals',
      where: 'deleted_at IS NULL',
      orderBy: 'goal_name COLLATE NOCASE ASC',
    );
    return rows
        .map(
          (row) => SavingsGoal(
            id: row['id'] as int,
            name: row['goal_name'] as String,
            targetAmount: row['target_amount'] as int,
            targetDate: row['target_date'] == null
                ? null
                : DateCodec.decode(row['target_date'] as String),
          ),
        )
        .toList();
  }

  @override
  Future<int> add({
    required String name,
    required int targetAmount,
    required int openingSaved,
    DateTime? targetDate,
  }) async {
    return _db.transaction((txn) async {
      final now = DateTime.now().millisecondsSinceEpoch;
      final goalId = await txn.insert('savings_goals', {
        'goal_name': name.trim(),
        'target_amount': targetAmount,
        'target_date': targetDate == null ? null : DateCodec.encode(targetDate),
        'created_at': now,
        'updated_at': now,
      });
      if (openingSaved > 0) {
        await txn.insert(
          'transactions',
          LedgerEntry(
            type: EntryType.savingsDeposit,
            amount: openingSaved,
            date: DateTime.now(),
            savingsGoalId: goalId,
            notes: 'Opening deposit',
          ).toMap(),
        );
      }
      return goalId;
    });
  }

  @override
  Future<void> update({required SavingsGoal goal}) async {
    await _db.update(
      'savings_goals',
      {
        'goal_name': goal.name.trim(),
        'target_amount': goal.targetAmount,
        'target_date': goal.targetDate == null
            ? null
            : DateCodec.encode(goal.targetDate!),
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: [goal.id],
    );
  }

  @override
  Future<void> softDelete(int goalId) async {
    await _db.transaction((txn) async {
      final now = DateTime.now().millisecondsSinceEpoch;
      await txn.update(
        'savings_goals',
        {'deleted_at': now, 'updated_at': now},
        where: 'id = ?',
        whereArgs: [goalId],
      );
      await txn.update(
        'transactions',
        {'deleted_at': now, 'updated_at': now},
        where: 'savings_goal_id = ? AND deleted_at IS NULL',
        whereArgs: [goalId],
      );
    });
  }

  @override
  Future<List<LedgerEntry>> history(int goalId) async {
    final rows = await _db.query(
      'transactions',
      where: 'savings_goal_id = ? AND type IN (?, ?) AND deleted_at IS NULL',
      whereArgs: [
        goalId,
        EntryType.savingsDeposit.code,
        EntryType.savingsWithdrawal.code,
      ],
      orderBy: 'entry_date DESC, created_at DESC',
    );
    return rows.map(LedgerEntry.fromMap).toList();
  }

  @override
  Future<int> addMovement({
    required int goalId,
    required EntryType type,
    required int amount,
    required DateTime date,
  }) => _db.insert(
    'transactions',
    LedgerEntry(
      type: type,
      amount: amount,
      date: date,
      savingsGoalId: goalId,
    ).toMap(),
  );

  @override
  Future<void> updateMovement(LedgerEntry entry) async {
    if (entry.id == null) {
      throw ArgumentError('Cannot update an unsaved savings movement');
    }
    final rows = await _db.query(
      'transactions',
      columns: ['created_at'],
      where: 'id = ?',
      whereArgs: [entry.id],
      limit: 1,
    );
    if (rows.isEmpty) throw StateError('Movement no longer exists');
    await _db.update(
      'transactions',
      entry
          .copyWith(
            createdAt: DateTime.fromMillisecondsSinceEpoch(
              rows.single['created_at'] as int,
            ),
          )
          .toMap(),
      where: 'id = ?',
      whereArgs: [entry.id],
    );
  }

  @override
  Future<void> deleteMovement(int entryId) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await _db.update(
      'transactions',
      {'deleted_at': now, 'updated_at': now},
      where: 'id = ?',
      whereArgs: [entryId],
    );
  }
}
