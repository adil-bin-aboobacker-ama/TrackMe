import 'package:fintrack/core/database/app_database.dart';
import 'package:fintrack/data/models/ledger_entry.dart';
import 'package:fintrack/data/repositories/category_repository.dart';
import 'package:fintrack/data/repositories/ledger_repository.dart';
import 'package:fintrack/data/repositories/settings_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Database db;

  setUpAll(sqfliteFfiInit);
  setUp(() async {
    db = await AppDatabase.open(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
  });
  tearDown(() => db.close());

  test('seeds the default categories', () async {
    expect(await db.query('categories'), hasLength(18));
  });

  test('round-trips an entry', () async {
    final date = DateTime(2026, 12, 27, 0, 35);
    await db.insert(
      'transactions',
      LedgerEntry(
        type: EntryType.expense,
        amount: 500,
        date: date,
        categoryId: 1,
      ).toMap(),
    );
    final saved = LedgerEntry.fromMap((await db.query('transactions')).single);
    expect(saved.amount, 500);
    expect(saved.date, date);
  });

  test('rejects invalid rows', () async {
    Future<int> insert(EntryType type, int amount, {int? categoryId}) =>
        db.insert(
          'transactions',
          LedgerEntry(
            type: type,
            amount: amount,
            date: DateTime(2026),
            categoryId: categoryId,
          ).toMap(),
        );
    final rejected = throwsA(isA<DatabaseException>());
    await expectLater(insert(EntryType.expense, -1, categoryId: 1), rejected);
    await expectLater(insert(EntryType.expense, 5), rejected);
    await expectLater(insert(EntryType.expense, 5, categoryId: 999), rejected);
    await expectLater(insert(EntryType.moneyLent, 5), rejected);
  });

  test('saves and replaces a setting', () async {
    final settings = SqliteSettingsRepository(db);
    await settings.write('theme_mode', 'light');
    await settings.write('theme_mode', 'dark');
    expect(await settings.read('theme_mode'), 'dark');
  });

  test('ledger repository adds, updates and soft deletes entries', () async {
    final repository = SqliteLedgerRepository(db);
    final date = DateTime(2026, 12, 27, 18, 30);
    final id = await repository.add(
      LedgerEntry(
        type: EntryType.expense,
        amount: 500,
        date: date,
        categoryId: 1,
        notes: 'Groceries',
      ),
    );

    var saved = (await repository.list(type: EntryType.expense)).single;
    expect(saved.id, id);
    expect(saved.notes, 'Groceries');

    await repository.update(saved.copyWith(amount: 750, notes: 'Updated'));
    saved = (await repository.list(type: EntryType.expense)).single;
    expect(saved.amount, 750);
    expect(saved.notes, 'Updated');

    await repository.softDelete(id);
    expect(await repository.list(type: EntryType.expense), isEmpty);
    expect(
      (await repository.list(
        type: EntryType.expense,
        includeDeleted: true,
      )).single.isDeleted,
      isTrue,
    );
  });

  test('category repository protects defaults and reassigns entries', () async {
    final ledger = SqliteLedgerRepository(db);
    final categories = SqliteCategoryRepository(db);
    final customId = await categories.create(name: 'Frequent', type: 'expense');
    await ledger.add(
      LedgerEntry(
        type: EntryType.expense,
        amount: 300,
        date: DateTime(2026, 12, 27),
        categoryId: customId,
      ),
    );

    await expectLater(categories.delete(1), throwsStateError);

    await expectLater(categories.delete(customId), throwsStateError);

    await categories.delete(customId, reassignToId: 1);
    expect((await ledger.list(type: EntryType.expense)).single.categoryId, 1);

    final replacementId = await categories.create(
      name: 'Transport',
      type: 'expense',
    );
    await categories.rename(replacementId, 'Travel');
    final replacement = (await categories.list(
      type: 'expense',
    )).singleWhere((category) => category.id == replacementId);
    expect(replacement.name, 'Travel');
  });
}
