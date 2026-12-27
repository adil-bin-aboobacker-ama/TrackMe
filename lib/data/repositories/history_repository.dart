import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';

import '../../core/utils/date_codec.dart';
import '../models/ledger_entry.dart';

final historyRepositoryProvider = Provider<HistoryRepository>(
  (ref) => throw UnimplementedError('Overridden at startup'),
);

class HistoryFilter {
  const HistoryFilter({
    this.start,
    this.end,
    this.month,
    this.year,
    this.categoryId,
    this.person,
    this.type,
    this.search,
  });

  final DateTime? start;
  final DateTime? end;
  final DateTime? month;
  final int? year;
  final int? categoryId;
  final String? person;
  final EntryType? type;
  final String? search;

  bool get isActive =>
      start != null ||
      end != null ||
      month != null ||
      year != null ||
      categoryId != null ||
      person != null ||
      type != null ||
      (search?.trim().isNotEmpty ?? false);
}

abstract class HistoryRepository {
  Future<List<LedgerEntry>> list(HistoryFilter filter);
  Future<List<String>> persons();
}

class SqliteHistoryRepository implements HistoryRepository {
  SqliteHistoryRepository(this._db);

  final Database _db;

  @override
  Future<List<LedgerEntry>> list(HistoryFilter filter) async {
    final conditions = <String>['deleted_at IS NULL'];
    final args = <Object?>[];

    if (filter.start != null) {
      conditions.add('entry_date >= ?');
      args.add(DateCodec.encode(filter.start!));
    }
    if (filter.end != null) {
      conditions.add('entry_date < ?');
      final end = filter.end!;
      args.add(DateCodec.encode(DateTime(end.year, end.month, end.day + 1)));
    }
    if (filter.month != null) {
      final month = filter.month!;
      conditions.add('entry_date >= ?');
      args.add(DateCodec.encode(DateTime(month.year, month.month)));
      conditions.add('entry_date < ?');
      args.add(DateCodec.encode(DateTime(month.year, month.month + 1)));
    }
    if (filter.year != null) {
      conditions.add('entry_date >= ?');
      args.add(DateCodec.encode(DateTime(filter.year!)));
      conditions.add('entry_date < ?');
      args.add(DateCodec.encode(DateTime(filter.year! + 1)));
    }
    if (filter.categoryId != null) {
      conditions.add('category_id = ?');
      args.add(filter.categoryId);
    }
    if (filter.type != null) {
      conditions.add('type = ?');
      args.add(filter.type!.code);
    }

    final rows = await _db.query(
      'transactions',
      where: conditions.join(' AND '),
      whereArgs: args,
      orderBy: 'entry_date DESC, created_at DESC',
    );
    var entries = rows.map(LedgerEntry.fromMap).toList();

    if (filter.person != null) {
      entries = await _filterPerson(entries, filter.person!);
    }
    if (filter.search?.trim().isNotEmpty == true) {
      final query = filter.search!.trim().toLowerCase();
      final categoryNames = await _categoryNames();
      final personNames = await _personNames();
      entries = entries.where((entry) {
        final category = entry.categoryId == null
            ? ''
            : categoryNames[entry.categoryId] ?? '';
        final person =
            personNames[entry.receivableId] ??
            personNames[entry.payableId] ??
            '';
        final searchable = [
          entry.notes ?? '',
          category,
          person,
          entry.amount.toString(),
        ].join(' ').toLowerCase();
        return searchable.contains(query);
      }).toList();
    }
    return entries;
  }

  Map<int, String> _categoryNamesCache = {};

  Future<Map<int, String>> _categoryNames() async {
    if (_categoryNamesCache.isNotEmpty) return _categoryNamesCache;
    final rows = await _db.query('categories', columns: ['id', 'name']);
    _categoryNamesCache = {
      for (final row in rows) row['id'] as int: row['name'] as String,
    };
    return _categoryNamesCache;
  }

  Future<List<LedgerEntry>> _filterPerson(
    List<LedgerEntry> entries,
    String person,
  ) async {
    final personMap = await _personNames();
    final query = person.trim().toLowerCase();
    return entries.where((entry) {
      final name =
          personMap[entry.receivableId] ?? personMap[entry.payableId] ?? '';
      return name.toLowerCase() == query;
    }).toList();
  }

  Map<int, String> _personCache = {};

  Future<Map<int, String>> _personNames() async {
    if (_personCache.isNotEmpty) return _personCache;
    final map = <int, String>{};
    for (final table in ['receivables', 'payables']) {
      final rows = await _db.query(table, columns: ['id', 'person_name']);
      for (final row in rows) {
        map[row['id'] as int] = row['person_name'] as String;
      }
    }
    _personCache = map;
    return map;
  }

  @override
  Future<List<String>> persons() async {
    final names = <String>{};
    for (final table in ['receivables', 'payables']) {
      final rows = await _db.query(
        table,
        columns: ['person_name'],
        where: 'deleted_at IS NULL',
      );
      for (final row in rows) {
        names.add(row['person_name'] as String);
      }
    }
    final result = names.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return result;
  }
}
