import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';

import '../models/category.dart';

final categoryRepositoryProvider = Provider<CategoryRepository>(
  (ref) => throw UnimplementedError('Overridden at startup'),
);

abstract class CategoryRepository {
  Future<List<Category>> list({String? type, bool includeArchived = false});
  Future<int> create({required String name, required String type});
  Future<void> rename(int id, String name);
  Future<void> archive(int id);
  Future<void> delete(int id, {int? reassignToId});
}

class SqliteCategoryRepository implements CategoryRepository {
  SqliteCategoryRepository(this._db);

  final Database _db;

  @override
  Future<List<Category>> list({
    String? type,
    bool includeArchived = false,
  }) async {
    final conditions = <String>[];
    final args = <Object?>[];
    if (type != null) {
      conditions.add('category_type = ?');
      args.add(type);
    }
    if (!includeArchived) conditions.add('is_archived = 0');
    final rows = await _db.query(
      'categories',
      where: conditions.isEmpty ? null : conditions.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: 'is_default DESC, name COLLATE NOCASE ASC',
    );
    return rows.map(Category.fromMap).toList();
  }

  @override
  Future<int> create({required String name, required String type}) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    return _db.insert('categories', {
      'name': name.trim(),
      'category_type': type,
      'is_default': 0,
      'is_archived': 0,
      'created_at': now,
      'updated_at': now,
    });
  }

  @override
  Future<void> rename(int id, String name) async {
    await _db.update(
      'categories',
      {
        'name': name.trim(),
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'id = ? AND is_default = 0',
      whereArgs: [id],
    );
  }

  @override
  Future<void> archive(int id) => _db.update(
    'categories',
    {'is_archived': 1, 'updated_at': DateTime.now().millisecondsSinceEpoch},
    where: 'id = ? AND is_default = 0',
    whereArgs: [id],
  );

  @override
  Future<void> delete(int id, {int? reassignToId}) async {
    await _db.transaction((txn) async {
      final rows = await txn.query(
        'categories',
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (rows.isEmpty) throw StateError('Category no longer exists');
      if (rows.single['is_default'] == 1) {
        throw StateError('Default categories cannot be deleted');
      }

      final used = await txn.query(
        'transactions',
        columns: ['id'],
        where: 'category_id = ?',
        whereArgs: [id],
        limit: 1,
      );
      final repeating = await txn.query(
        'recurring',
        columns: ['id'],
        where: 'category_id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (used.isNotEmpty || repeating.isNotEmpty) {
        if (reassignToId == null) {
          throw StateError('Reassign entries or archive this category');
        }
        await txn.update(
          'transactions',
          {
            'category_id': reassignToId,
            'updated_at': DateTime.now().millisecondsSinceEpoch,
          },
          where: 'category_id = ?',
          whereArgs: [id],
        );
        await txn.update(
          'recurring',
          {'category_id': reassignToId},
          where: 'category_id = ?',
          whereArgs: [id],
        );
      }
      await txn.delete('categories', where: 'id = ?', whereArgs: [id]);
    });
  }
}
