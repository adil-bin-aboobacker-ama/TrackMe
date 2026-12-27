import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';

import '../models/ledger_entry.dart';

final ledgerRepositoryProvider = Provider<LedgerRepository>(
  (ref) => throw UnimplementedError('Overridden at startup'),
);

abstract class LedgerRepository {
  Future<List<LedgerEntry>> list({
    EntryType? type,
    bool includeDeleted = false,
  });
  Future<int> add(LedgerEntry entry);
  Future<void> update(LedgerEntry entry);
  Future<void> softDelete(int id);
}

class SqliteLedgerRepository implements LedgerRepository {
  SqliteLedgerRepository(this._db);

  final Database _db;

  @override
  Future<List<LedgerEntry>> list({
    EntryType? type,
    bool includeDeleted = false,
  }) async {
    final conditions = <String>[];
    final args = <Object?>[];
    if (type != null) {
      conditions.add('type = ?');
      args.add(type.code);
    }
    if (!includeDeleted) conditions.add('deleted_at IS NULL');
    final rows = await _db.query(
      'transactions',
      where: conditions.isEmpty ? null : conditions.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: 'entry_date DESC, created_at DESC',
    );
    return rows.map(LedgerEntry.fromMap).toList();
  }

  @override
  Future<int> add(LedgerEntry entry) =>
      _db.insert('transactions', entry.toMap());

  @override
  Future<void> update(LedgerEntry entry) async {
    if (entry.id == null) throw ArgumentError('Cannot update an unsaved entry');
    final rows = await _db.query(
      'transactions',
      columns: ['created_at'],
      where: 'id = ?',
      whereArgs: [entry.id],
      limit: 1,
    );
    if (rows.isEmpty) throw StateError('Entry no longer exists');
    final createdAt = DateTime.fromMillisecondsSinceEpoch(
      rows.single['created_at'] as int,
    );
    await _db.update(
      'transactions',
      entry.copyWith(createdAt: createdAt).toMap(),
      where: 'id = ?',
      whereArgs: [entry.id],
    );
  }

  @override
  Future<void> softDelete(int id) => _db.update(
    'transactions',
    {
      'deleted_at': DateTime.now().millisecondsSinceEpoch,
      'updated_at': DateTime.now().millisecondsSinceEpoch,
    },
    where: 'id = ?',
    whereArgs: [id],
  );
}
