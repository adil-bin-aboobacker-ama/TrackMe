import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';

import '../../core/database/app_database.dart';
import '../../core/utils/date_codec.dart';
import '../../core/utils/money.dart';

final backupRepositoryProvider = Provider<BackupRepository>(
  (ref) => throw UnimplementedError('Overridden at startup'),
);

abstract class BackupRepository {
  Future<Map<String, Object?>> exportData();
  Future<void> restoreData(Map<String, Object?> backup);
  void validateData(Map<String, Object?> backup);
}

class SqliteBackupRepository implements BackupRepository {
  SqliteBackupRepository(this._db);

  final Database _db;

  static const String appIdentifier = 'fintrack';
  static const int formatVersion = 1;

  @override
  Future<Map<String, Object?>> exportData() async {
    return {
      'format_version': formatVersion,
      'app_identifier': appIdentifier,
      'created_at': DateTime.now().millisecondsSinceEpoch,
      'schema_version': AppDatabase.schemaVersion,
      'categories': await _db.query('categories', orderBy: 'id ASC'),
      'receivables': await _db.query('receivables', orderBy: 'id ASC'),
      'payables': await _db.query('payables', orderBy: 'id ASC'),
      'savings_goals': await _db.query('savings_goals', orderBy: 'id ASC'),
      'transactions': await _db.query('transactions', orderBy: 'id ASC'),
      'recurring': await _db.query('recurring', orderBy: 'id ASC'),
      // "backup." settings point at a folder on this phone only.
      'app_settings': await _db.query(
        'app_settings',
        where: "key NOT LIKE 'backup.%'",
        orderBy: 'key ASC',
      ),
      'dashboard_settings': await _db.query(
        'dashboard_settings',
        orderBy: 'section ASC',
      ),
    };
  }

  @override
  void validateData(Map<String, Object?> backup) {
    if (backup['app_identifier'] != appIdentifier) {
      throw FormatException('This backup is not for FinTrack');
    }
    if (backup['format_version'] != formatVersion) {
      throw FormatException('Unsupported backup format version');
    }
    // Version 1 backups only lack the written_off flag, which defaults to 0.
    final schema = backup['schema_version'];
    if (schema is! int || schema < 1 || schema > AppDatabase.schemaVersion) {
      throw FormatException('Unsupported database schema version');
    }
    if (backup['created_at'] is! int) {
      throw const FormatException('Invalid backup creation time');
    }

    for (final key in [
      'categories',
      'receivables',
      'payables',
      'savings_goals',
      'transactions',
      'app_settings',
      'dashboard_settings',
    ]) {
      if (backup[key] is! List) {
        throw FormatException('Missing or invalid $key');
      }
    }

    final categories = (backup['categories'] as List)
        .cast<Map<String, Object?>>();
    final receivables = (backup['receivables'] as List)
        .cast<Map<String, Object?>>();
    final payables = (backup['payables'] as List).cast<Map<String, Object?>>();
    final goals = (backup['savings_goals'] as List)
        .cast<Map<String, Object?>>();
    final transactions = (backup['transactions'] as List)
        .cast<Map<String, Object?>>();

    final categoryIds = <int>{};
    for (final row in categories) {
      final id = _intField(row, 'id');
      if (!categoryIds.add(id)) {
        throw const FormatException('Duplicate category ID');
      }
      if (row['name'] is! String ||
          (row['name'] as String).trim().isEmpty ||
          row['category_type'] is! String ||
          !['expense', 'income'].contains(row['category_type'])) {
        throw const FormatException('Invalid category');
      }
      _validateEpoch(row, 'created_at');
      _validateEpoch(row, 'updated_at');
    }

    // Older backups were made before recurring entries existed.
    if (schema >= 3) {
      _validateRecurring(backup['recurring'], {
        for (final row in categories) row['id'] as int: row['category_type'],
      });
    }

    final receivableIds = <int>{};
    for (final row in receivables) {
      final id = _intField(row, 'id');
      if (!receivableIds.add(id)) {
        throw const FormatException('Duplicate receivable ID');
      }
      _validatePersonRow(row);
    }
    final payableIds = <int>{};
    for (final row in payables) {
      final id = _intField(row, 'id');
      if (!payableIds.add(id)) {
        throw const FormatException('Duplicate payable ID');
      }
      _validatePersonRow(row);
    }
    final goalIds = <int>{};
    for (final row in goals) {
      final id = _intField(row, 'id');
      if (!goalIds.add(id)) {
        throw const FormatException('Duplicate savings goal ID');
      }
      if (row['goal_name'] is! String ||
          (row['goal_name'] as String).trim().isEmpty) {
        throw const FormatException('Invalid savings goal');
      }
      final target = row['target_amount'];
      if (target is! int || target <= 0 || target > Money.maxAmount) {
        throw const FormatException('Invalid savings target');
      }
      if (row['target_date'] != null) {
        _validateDate(row['target_date'], 'target_date');
      }
      _validateEpoch(row, 'created_at');
      _validateEpoch(row, 'updated_at');
      _validateNullableEpoch(row, 'deleted_at');
    }

    final transactionIds = <int>{};
    const types = [
      'expense',
      'income',
      'money_lent',
      'money_borrowed',
      'receivable_repayment',
      'payable_repayment',
      'savings_deposit',
      'savings_withdrawal',
    ];
    for (final row in transactions) {
      final id = _intField(row, 'id');
      if (!transactionIds.add(id)) {
        throw const FormatException('Duplicate transaction ID');
      }
      final type = row['type'];
      if (type is! String || !types.contains(type)) {
        throw const FormatException('Invalid transaction type');
      }
      final amount = row['amount'];
      if (amount is! int || amount <= 0 || amount > Money.maxAmount) {
        throw const FormatException('Invalid transaction amount');
      }
      _validateDate(row['entry_date'], 'entry_date');
      _validateEpoch(row, 'created_at');
      _validateEpoch(row, 'updated_at');
      _validateNullableEpoch(row, 'deleted_at');
      final writtenOff = row['written_off'] ?? 0;
      if (writtenOff != 0 &&
          (writtenOff != 1 ||
              !['receivable_repayment', 'payable_repayment'].contains(type))) {
        throw const FormatException('Invalid write-off');
      }

      if (['expense', 'income'].contains(type)) {
        if (row['category_id'] is! int ||
            !categoryIds.contains(row['category_id'])) {
          throw const FormatException('Invalid transaction category');
        }
      } else if (row['category_id'] != null) {
        throw const FormatException(
          'Category is not valid for transaction type',
        );
      }

      if (['money_lent', 'receivable_repayment'].contains(type)) {
        if (row['receivable_id'] is! int ||
            !receivableIds.contains(row['receivable_id'])) {
          throw const FormatException('Invalid receivable relationship');
        }
      } else if (row['receivable_id'] != null) {
        throw const FormatException(
          'Receivable is not valid for transaction type',
        );
      }

      if (['money_borrowed', 'payable_repayment'].contains(type)) {
        if (row['payable_id'] is! int ||
            !payableIds.contains(row['payable_id'])) {
          throw const FormatException('Invalid payable relationship');
        }
      } else if (row['payable_id'] != null) {
        throw const FormatException(
          'Payable is not valid for transaction type',
        );
      }

      if (['savings_deposit', 'savings_withdrawal'].contains(type)) {
        if (row['savings_goal_id'] is! int ||
            !goalIds.contains(row['savings_goal_id'])) {
          throw const FormatException('Invalid savings relationship');
        }
      } else if (row['savings_goal_id'] != null) {
        throw const FormatException(
          'Savings goal is not valid for transaction type',
        );
      }
    }
  }

  void _validateRecurring(
    Object? rows,
    Map<int, Object?> categoryTypes,
  ) {
    if (rows is! List) {
      throw const FormatException('Missing or invalid recurring');
    }
    for (final row in rows.cast<Map<String, Object?>>()) {
      _intField(row, 'id');
      final amount = row['amount'];
      final day = row['day_of_month'];
      if (amount is! int ||
          amount <= 0 ||
          amount > Money.maxAmount ||
          day is! int ||
          day < 1 ||
          day > 31 ||
          !['expense', 'income'].contains(row['type']) ||
          categoryTypes[row['category_id']] != row['type'] ||
          row['next_due'] is! String) {
        throw const FormatException('Invalid recurring entry');
      }
      try {
        DateCodec.decode(row['next_due'] as String);
      } catch (_) {
        throw const FormatException('Invalid next_due');
      }
      _validateEpoch(row, 'created_at');
      _validateEpoch(row, 'updated_at');
    }
  }

  int _intField(Map<String, Object?> row, String key) {
    final value = row[key];
    if (value is! int) throw FormatException('Invalid $key');
    return value;
  }

  void _validatePersonRow(Map<String, Object?> row) {
    if (row['person_name'] is! String ||
        (row['person_name'] as String).trim().isEmpty) {
      throw const FormatException('Invalid person name');
    }
    _validateEpoch(row, 'created_at');
    _validateEpoch(row, 'updated_at');
    _validateNullableEpoch(row, 'deleted_at');
  }

  void _validateEpoch(Map<String, Object?> row, String key) {
    final value = row[key];
    if (value is! int || value < 0) {
      throw FormatException('Invalid $key');
    }
  }

  void _validateNullableEpoch(Map<String, Object?> row, String key) {
    final value = row[key];
    if (value != null && (value is! int || value < 0)) {
      throw FormatException('Invalid $key');
    }
  }

  void _validateDate(Object? value, String key) {
    if (value is! String) throw FormatException('Invalid $key');
    try {
      final date = DateCodec.decode(value);
      if (DateTime.now().isBefore(date)) {
        throw const FormatException('Backup contains a future date');
      }
    } on FormatException {
      rethrow;
    } catch (_) {
      throw FormatException('Invalid $key');
    }
  }

  @override
  Future<void> restoreData(Map<String, Object?> backup) async {
    validateData(backup);
    await _db.transaction((txn) async {
      await txn.delete('transactions');
      await txn.delete('receivables');
      await txn.delete('payables');
      await txn.delete('savings_goals');
      await txn.delete('recurring');
      await txn.delete('categories');
      await txn.delete('app_settings', where: "key NOT LIKE 'backup.%'");
      await txn.delete('dashboard_settings');

      for (final table in [
        'categories',
        'receivables',
        'payables',
        'savings_goals',
        'transactions',
        'recurring',
        'app_settings',
        'dashboard_settings',
      ]) {
        final rows = (backup[table] as List? ?? const []).cast<Map>();
        for (final row in rows) {
          if (table == 'app_settings' &&
              '${row['key']}'.startsWith('backup.')) {
            continue;
          }
          await txn.insert(
            table,
            Map<String, Object?>.from(row),
            conflictAlgorithm: ConflictAlgorithm.fail,
          );
        }
      }
    });
  }

  String encodeJson(Map<String, Object?> backup) =>
      const JsonEncoder.withIndent('  ').convert(backup);
}
