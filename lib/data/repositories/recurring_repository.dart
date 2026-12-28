import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';

import '../../core/utils/date_codec.dart';
import '../models/ledger_entry.dart';
import '../models/recurring_rule.dart';

final recurringRepositoryProvider = Provider<RecurringRepository>(
  (ref) => throw UnimplementedError('Overridden at startup'),
);

abstract class RecurringRepository {
  /// Soonest due first.
  Future<List<RecurringRule>> list();
  Future<void> save(RecurringRule rule);
  Future<void> delete(int id);

  /// Records the due entry and moves the rule to next month. Returns false if
  /// that month was already dealt with.
  Future<bool> post(RecurringRule rule, {int? amount, DateTime? now});

  /// Moves to next month without recording anything.
  Future<bool> skip(RecurringRule rule);
}

class SqliteRecurringRepository implements RecurringRepository {
  SqliteRecurringRepository(this._db);

  final Database _db;

  @override
  Future<List<RecurringRule>> list() async {
    final rows = await _db.query('recurring', orderBy: 'next_due, id');
    return [
      for (final row in rows) RecurringRule.fromMap(row, DateCodec.decode),
    ];
  }

  @override
  Future<void> save(RecurringRule rule) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final values = {
      'type': rule.type.code,
      'amount': rule.amount,
      'category_id': rule.categoryId,
      'notes': rule.notes,
      'day_of_month': rule.dayOfMonth,
      'next_due': DateCodec.encode(rule.nextDue),
      'updated_at': now,
    };
    if (rule.id == null) {
      await _db.insert('recurring', {...values, 'created_at': now});
    } else {
      await _db.update(
        'recurring',
        values,
        where: 'id = ?',
        whereArgs: [rule.id],
      );
    }
  }

  @override
  Future<void> delete(int id) =>
      _db.delete('recurring', where: 'id = ?', whereArgs: [id]);

  /// Only succeeds while the rule is still on [rule]'s month, so a double tap
  /// records it once.
  Future<bool> _advance(DatabaseExecutor db, RecurringRule rule) async =>
      await db.update(
        'recurring',
        {
          'next_due': DateCodec.encode(rule.following),
          'updated_at': DateTime.now().millisecondsSinceEpoch,
        },
        where: 'id = ? AND next_due = ?',
        whereArgs: [rule.id, DateCodec.encode(rule.nextDue)],
      ) ==
      1;

  @override
  Future<bool> post(RecurringRule rule, {int? amount, DateTime? now}) async {
    final moment = now ?? DateTime.now();
    if (!rule.isDue(moment)) return false;
    final due = rule.nextDue;
    final today =
        due.year == moment.year &&
        due.month == moment.month &&
        due.day == moment.day;
    return _db.transaction((txn) async {
      if (!await _advance(txn, rule)) return false;
      await txn.insert(
        'transactions',
        LedgerEntry(
          type: rule.type,
          amount: amount ?? rule.amount,
          // Noon could still be ahead of us on the day itself.
          date: today ? moment : DateTime(due.year, due.month, due.day, 12),
          categoryId: rule.categoryId,
          notes: rule.notes,
        ).toMap(),
      );
      return true;
    });
  }

  @override
  Future<bool> skip(RecurringRule rule) => _advance(_db, rule);
}
