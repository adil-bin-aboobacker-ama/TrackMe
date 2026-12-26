import 'package:sqflite/sqflite.dart';

abstract class SettingsRepository {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
}

class SqliteSettingsRepository implements SettingsRepository {
  SqliteSettingsRepository(this._db);

  final Database _db;

  @override
  Future<String?> read(String key) async {
    final rows =
        await _db.query('app_settings', where: 'key = ?', whereArgs: [key]);
    return rows.isEmpty ? null : rows.first['value'] as String;
  }

  @override
  Future<void> write(String key, String value) => _db.insert(
        'app_settings',
        {'key': key, 'value': value},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
}
