import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';

import '../../core/utils/money.dart';
import '../models/deleted_item.dart';
import '../models/ledger_entry.dart';

final deletionRepositoryProvider = Provider<DeletionRepository>(
  (ref) => throw UnimplementedError('Overridden at startup'),
);

abstract class DeletionRepository {
  Future<List<DeletedItem>> list();
  Future<void> purgeExpired();
  Future<void> restore(DeletedItem item);
  Future<void> permanentlyDelete(DeletedItem item);
  Future<void> clearAllData();
}

class SqliteDeletionRepository implements DeletionRepository {
  SqliteDeletionRepository(this._db);

  final Database _db;

  @override
  Future<List<DeletedItem>> list() async {
    await purgeExpired();
    final items = <DeletedItem>[];

    final transactionRows = await _db.query(
      'transactions',
      where: 'deleted_at IS NOT NULL',
      orderBy: 'deleted_at DESC',
    );
    for (final row in transactionRows) {
      final entry = LedgerEntry.fromMap(row);
      items.add(
        DeletedItem(
          id: entry.id!,
          kind: DeletedKind.transaction,
          title: '${entry.label}  ${Money.format(entry.amount)}',
          deletedAt: entry.deletedAt!,
        ),
      );
    }

    for (final record in [
      ('receivables', DeletedKind.receivable),
      ('payables', DeletedKind.payable),
      ('savings_goals', DeletedKind.savingsGoal),
    ]) {
      final table = record.$1;
      final kind = record.$2;
      final nameColumn = table == 'savings_goals' ? 'goal_name' : 'person_name';
      final rows = await _db.query(
        table,
        where: 'deleted_at IS NOT NULL',
        orderBy: 'deleted_at DESC',
      );
      for (final row in rows) {
        items.add(
          DeletedItem(
            id: row['id'] as int,
            kind: kind,
            title: row[nameColumn] as String,
            deletedAt: DateTime.fromMillisecondsSinceEpoch(
              row['deleted_at'] as int,
            ),
          ),
        );
      }
    }

    items.sort((a, b) => b.deletedAt.compareTo(a.deletedAt));
    return items;
  }

  @override
  Future<void> purgeExpired() async {
    final cutoff = DateTime.now()
        .subtract(const Duration(days: 30))
        .millisecondsSinceEpoch;
    await _db.transaction((txn) async {
      await txn.delete(
        'transactions',
        where: 'deleted_at IS NOT NULL AND deleted_at < ?',
        whereArgs: [cutoff],
      );
      await txn.delete(
        'receivables',
        where: 'deleted_at IS NOT NULL AND deleted_at < ?',
        whereArgs: [cutoff],
      );
      await txn.delete(
        'payables',
        where: 'deleted_at IS NOT NULL AND deleted_at < ?',
        whereArgs: [cutoff],
      );
      await txn.delete(
        'savings_goals',
        where: 'deleted_at IS NOT NULL AND deleted_at < ?',
        whereArgs: [cutoff],
      );
    });
  }

  /// Restoring a loan or goal brings back only what was deleted with it.
  /// Throws [StateError] with a message for the user if it cannot restore.
  @override
  Future<void> restore(DeletedItem item) async {
    await _db.transaction((txn) async {
      if (item.kind == DeletedKind.transaction) {
        await _restoreEntry(txn, item.id);
        return;
      }
      final (table, column) = switch (item.kind) {
        DeletedKind.receivable => ('receivables', 'receivable_id'),
        DeletedKind.payable => ('payables', 'payable_id'),
        _ => ('savings_goals', 'savings_goal_id'),
      };
      final rows = await txn.query(
        table,
        columns: ['deleted_at'],
        where: 'id = ?',
        whereArgs: [item.id],
      );
      if (rows.isEmpty || rows.single['deleted_at'] == null) return;
      final deletedAt = rows.single['deleted_at'] as int;
      await txn.update(
        table,
        {'deleted_at': null},
        where: 'id = ?',
        whereArgs: [item.id],
      );
      await txn.update(
        'transactions',
        {'deleted_at': null},
        where: '$column = ? AND deleted_at = ?',
        whereArgs: [item.id, deletedAt],
      );
    });
  }

  Future<void> _restoreEntry(Transaction txn, int id) async {
    final rows = await txn.query(
      'transactions',
      where: 'id = ?',
      whereArgs: [id],
    );
    if (rows.isEmpty) return;
    final entry = LedgerEntry.fromMap(rows.single);

    for (final (table, parentId) in [
      ('receivables', entry.receivableId),
      ('payables', entry.payableId),
      ('savings_goals', entry.savingsGoalId),
    ]) {
      if (parentId == null) continue;
      final parent = await txn.query(
        table,
        columns: ['deleted_at'],
        where: 'id = ?',
        whereArgs: [parentId],
      );
      if (parent.isEmpty || parent.single['deleted_at'] != null) {
        throw StateError('Restore its loan or savings goal first');
      }
    }

    if (entry.type == EntryType.receivableRepayment ||
        entry.type == EntryType.payableRepayment) {
      final column = entry.receivableId != null
          ? 'receivable_id'
          : 'payable_id';
      final others = await txn.query(
        'transactions',
        where: '$column = ? AND deleted_at IS NULL',
        whereArgs: [entry.receivableId ?? entry.payableId],
      );
      var outstanding = 0;
      for (final row in others.map(LedgerEntry.fromMap)) {
        final isLoan =
            row.type == EntryType.moneyLent ||
            row.type == EntryType.moneyBorrowed;
        outstanding += isLoan ? row.amount : -row.amount;
      }
      if (entry.amount > outstanding) {
        throw StateError('This repayment is more than the outstanding amount');
      }
    }

    await txn.update(
      'transactions',
      {'deleted_at': null},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  @override
  Future<void> permanentlyDelete(DeletedItem item) async {
    await _db.transaction((txn) async {
      switch (item.kind) {
        case DeletedKind.transaction:
          await txn.delete(
            'transactions',
            where: 'id = ?',
            whereArgs: [item.id],
          );
        case DeletedKind.receivable:
          await txn.delete(
            'receivables',
            where: 'id = ?',
            whereArgs: [item.id],
          );
        case DeletedKind.payable:
          await txn.delete('payables', where: 'id = ?', whereArgs: [item.id]);
        case DeletedKind.savingsGoal:
          await txn.delete(
            'savings_goals',
            where: 'id = ?',
            whereArgs: [item.id],
          );
      }
    });
  }

  @override
  Future<void> clearAllData() async {
    await _db.transaction((txn) async {
      await txn.delete('transactions');
      await txn.delete('receivables');
      await txn.delete('payables');
      await txn.delete('savings_goals');
      await txn.delete('recurring');
      await txn.delete('categories', where: 'is_default = 0');
    });
  }
}
