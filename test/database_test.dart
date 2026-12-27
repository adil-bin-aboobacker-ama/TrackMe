import 'package:fintrack/core/database/app_database.dart';
import 'package:fintrack/data/models/ledger_entry.dart';
import 'package:fintrack/data/models/loan.dart';
import 'package:fintrack/data/repositories/category_repository.dart';
import 'package:fintrack/data/repositories/ledger_repository.dart';
import 'package:fintrack/data/repositories/loan_repository.dart';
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

  test('creates a receivable with a linked ledger entry', () async {
    final loans = SqliteLoanRepository(db);
    final loanId = await loans.add(
      LoanKind.receivable,
      personName: 'Asha',
      original: LedgerEntry(
        type: EntryType.moneyLent,
        amount: 1000,
        date: DateTime(2026, 12, 27),
        receivableId: 1,
        notes: 'Medical',
      ),
    );

    final loan = (await loans.list(LoanKind.receivable)).single;
    expect(loan.id, loanId);
    expect(loan.personName, 'Asha');
    expect(loan.original, 1000);
  });

  test('blocks repayments above the outstanding amount', () async {
    final loans = SqliteLoanRepository(db);
    final loanId = await loans.add(
      LoanKind.payable,
      personName: 'Ravi',
      original: LedgerEntry(
        type: EntryType.moneyBorrowed,
        amount: 800,
        date: DateTime(2026, 12, 27),
        payableId: 1,
      ),
    );

    await loans.addRepayment(
      LoanKind.payable,
      loanId: loanId,
      repayment: LedgerEntry(
        type: EntryType.payableRepayment,
        amount: 300,
        date: DateTime(2026, 12, 27),
        payableId: loanId,
      ),
    );

    await expectLater(
      loans.addRepayment(
        LoanKind.payable,
        loanId: loanId,
        repayment: LedgerEntry(
          type: EntryType.payableRepayment,
          amount: 501,
          date: DateTime(2026, 12, 28),
          payableId: loanId,
        ),
      ),
      throwsStateError,
    );

    final repayments = await loans.repayments(LoanKind.payable, loanId);
    expect(repayments, hasLength(1));
    expect(repayments.single.amount, 300);
  });

  test('soft deleting a loan deletes its repayment history', () async {
    final loans = SqliteLoanRepository(db);
    final loanId = await loans.add(
      LoanKind.receivable,
      personName: 'Meera',
      original: LedgerEntry(
        type: EntryType.moneyLent,
        amount: 500,
        date: DateTime(2026, 12, 27),
        receivableId: 1,
      ),
    );
    await loans.addRepayment(
      LoanKind.receivable,
      loanId: loanId,
      repayment: LedgerEntry(
        type: EntryType.receivableRepayment,
        amount: 200,
        date: DateTime(2026, 12, 27),
        receivableId: loanId,
      ),
    );

    await loans.softDelete(LoanKind.receivable, loanId);

    expect(await loans.list(LoanKind.receivable), isEmpty);
    final rows = await db.query(
      'transactions',
      where: 'receivable_id = ?',
      whereArgs: [loanId],
    );
    expect(rows, hasLength(2));
    expect(rows.every((row) => row['deleted_at'] != null), isTrue);
  });
}
