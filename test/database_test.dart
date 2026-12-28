import 'dart:io';

import 'package:fintrack/data/models/deleted_item.dart';
import 'package:fintrack/core/backup/auto_backup.dart';
import 'package:fintrack/core/database/app_database.dart';
import 'package:fintrack/data/models/recurring_rule.dart';
import 'package:fintrack/data/repositories/recurring_repository.dart';
import 'package:fintrack/data/models/calculations.dart';
import 'package:fintrack/data/models/ledger_entry.dart';
import 'package:fintrack/data/models/loan.dart';
import 'package:fintrack/data/repositories/category_repository.dart';
import 'package:fintrack/data/repositories/ledger_repository.dart';
import 'package:fintrack/data/repositories/loan_repository.dart';
import 'package:fintrack/data/repositories/savings_repository.dart';
import 'package:fintrack/data/repositories/history_repository.dart';
import 'package:fintrack/data/repositories/deletion_repository.dart';
import 'package:fintrack/data/repositories/backup_repository.dart';
import 'package:fintrack/data/repositories/dashboard_layout_repository.dart';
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

  test('persists dashboard order and visibility', () async {
    final repository = SqliteDashboardLayoutRepository(db);
    final defaults = await repository.load();
    expect(defaults, hasLength(DashboardSection.values.length));
    expect(defaults.first.section, DashboardSection.cashFlow);
    expect(defaults.every((item) => item.isVisible), isTrue);

    final reordered = [
      for (final preference in defaults.reversed)
        preference.copyWith(
          position: DashboardSection.values.length - 1 - preference.position,
          isVisible: preference.section != DashboardSection.savings,
        ),
    ];
    await repository.save(reordered);

    final saved = await repository.load();
    expect(saved.first.section, DashboardSection.recentTransactions);
    expect(
      saved
          .singleWhere((item) => item.section == DashboardSection.savings)
          .isVisible,
      isFalse,
    );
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

  test('savings opening deposit and withdrawals may go negative', () async {
    final savings = SqliteSavingsRepository(db);
    final goalId = await savings.add(
      name: 'Emergency Fund',
      targetAmount: 1000,
      openingSaved: 200,
    );

    await savings.addMovement(
      goalId: goalId,
      type: EntryType.savingsWithdrawal,
      amount: 500,
      date: DateTime(2026, 12, 27),
    );

    final progress = SavingsProgress.from(1000, await savings.history(goalId));
    expect(progress.saved, -300);
    expect(progress.remaining, 1300);
  });

  test('editing and deleting savings movements updates history', () async {
    final savings = SqliteSavingsRepository(db);
    final goalId = await savings.add(
      name: 'Travel',
      targetAmount: 2000,
      openingSaved: 0,
    );
    final movementId = await savings.addMovement(
      goalId: goalId,
      type: EntryType.savingsDeposit,
      amount: 400,
      date: DateTime(2026, 12, 27),
    );
    final movement = (await savings.history(goalId)).single;
    await savings.updateMovement(
      LedgerEntry(
        id: movementId,
        type: EntryType.savingsDeposit,
        amount: 600,
        date: movement.date,
        savingsGoalId: goalId,
        createdAt: movement.createdAt,
      ),
    );
    expect((await savings.history(goalId)).single.amount, 600);

    await savings.deleteMovement(movementId);
    expect(await savings.history(goalId), isEmpty);
  });

  test('soft deleting a goal deletes its transaction history', () async {
    final savings = SqliteSavingsRepository(db);
    final goalId = await savings.add(
      name: 'Laptop',
      targetAmount: 5000,
      openingSaved: 1000,
    );
    await savings.softDelete(goalId);

    expect(await savings.list(), isEmpty);
    final rows = await db.query(
      'transactions',
      where: 'savings_goal_id = ?',
      whereArgs: [goalId],
    );
    expect(rows, hasLength(1));
    expect(rows.single['deleted_at'], isNotNull);
  });

  test(
    'history is newest first and filters by type, month and search',
    () async {
      await db.insert(
        'transactions',
        LedgerEntry(
          type: EntryType.expense,
          amount: 500,
          date: DateTime(2026, 12, 20),
          categoryId: 1,
          notes: 'Office lunch',
        ).toMap(),
      );
      await db.insert(
        'transactions',
        LedgerEntry(
          type: EntryType.income,
          amount: 5000,
          date: DateTime(2026, 11, 20),
          categoryId: 12,
          notes: 'November salary',
        ).toMap(),
      );
      final history = SqliteHistoryRepository(db);

      final all = await history.list(const HistoryFilter());
      expect(all, hasLength(2));
      expect(all.first.amount, 500);

      final december = await history.list(
        HistoryFilter(month: DateTime(2026, 12)),
      );
      expect(december, hasLength(1));

      final expense = await history.list(
        HistoryFilter(type: EntryType.expense),
      );
      expect(expense, hasLength(1));

      final lunch = await history.list(const HistoryFilter(search: 'lunch'));
      expect(lunch.single.notes, 'Office lunch');

      final amount = await history.list(const HistoryFilter(search: '5000'));
      expect(amount, hasLength(1));
    },
  );

  test('deleting a goal keeps earlier deletion times', () async {
    final savings = SqliteSavingsRepository(db);
    final goalId = await savings.add(
      name: 'Bike',
      targetAmount: 5000,
      openingSaved: 100,
    );
    final entryId = (await savings.history(goalId)).single.id!;
    await db.update(
      'transactions',
      {'deleted_at': 1},
      where: 'id = ?',
      whereArgs: [entryId],
    );

    await savings.softDelete(goalId);

    final row = (await db.query(
      'transactions',
      where: 'id = ?',
      whereArgs: [entryId],
    )).single;
    expect(row['deleted_at'], 1);
  });

  test('deleting a loan keeps earlier deletion times', () async {
    final loans = SqliteLoanRepository(db);
    final loanId = await loans.add(
      LoanKind.receivable,
      personName: 'Anu',
      original: LedgerEntry(
        type: EntryType.moneyLent,
        amount: 500,
        date: DateTime(2026, 12, 27),
        receivableId: 1,
      ),
    );
    final repaymentId = await loans.addRepayment(
      LoanKind.receivable,
      loanId: loanId,
      repayment: LedgerEntry(
        type: EntryType.receivableRepayment,
        amount: 200,
        date: DateTime(2026, 12, 27),
        receivableId: loanId,
      ),
    );
    await db.update(
      'transactions',
      {'deleted_at': 1},
      where: 'id = ?',
      whereArgs: [repaymentId],
    );

    await loans.softDelete(LoanKind.receivable, loanId);

    final row = (await db.query(
      'transactions',
      where: 'id = ?',
      whereArgs: [repaymentId],
    )).single;
    expect(row['deleted_at'], 1);
  });

  test('restores and permanently deletes a deleted entry', () async {
    final ledgerId = await db.insert(
      'transactions',
      LedgerEntry(
        type: EntryType.expense,
        amount: 500,
        date: DateTime(2026, 12, 27),
        categoryId: 1,
      ).toMap(),
    );
    await db.update(
      'transactions',
      {'deleted_at': DateTime.now().millisecondsSinceEpoch},
      where: 'id = ?',
      whereArgs: [ledgerId],
    );
    final deletion = SqliteDeletionRepository(db);
    final items = await deletion.list();
    expect(items, hasLength(1));

    await deletion.restore(items.single);
    expect(
      (await db.query(
        'transactions',
        where: 'id = ?',
        whereArgs: [ledgerId],
      )).single['deleted_at'],
      isNull,
    );

    await db.update(
      'transactions',
      {'deleted_at': DateTime.now().millisecondsSinceEpoch},
      where: 'id = ?',
      whereArgs: [ledgerId],
    );
    await deletion.permanentlyDelete((await deletion.list()).single);
    expect(await db.query('transactions'), isEmpty);
  });

  test('purges items older than thirty days', () async {
    final old = DateTime.now()
        .subtract(const Duration(days: 31))
        .millisecondsSinceEpoch;
    await db.insert(
      'transactions',
      LedgerEntry(
        type: EntryType.income,
        amount: 100,
        date: DateTime(2026, 12, 27),
        categoryId: 12,
        deletedAt: DateTime.fromMillisecondsSinceEpoch(old),
      ).toMap(),
    );
    final deletion = SqliteDeletionRepository(db);
    await deletion.purgeExpired();

    expect(await db.query('transactions'), isEmpty);
  });

  test('clear all data keeps defaults and settings', () async {
    await db.insert('app_settings', {'key': 'theme_mode', 'value': 'dark'});
    await db.insert('categories', {
      'name': 'Custom',
      'category_type': 'expense',
      'is_default': 0,
      'is_archived': 0,
      'created_at': DateTime.now().millisecondsSinceEpoch,
      'updated_at': DateTime.now().millisecondsSinceEpoch,
    });
    await db.insert(
      'transactions',
      LedgerEntry(
        type: EntryType.expense,
        amount: 250,
        date: DateTime(2026, 12, 27),
        categoryId: 1,
      ).toMap(),
    );

    final deletion = SqliteDeletionRepository(db);
    await deletion.clearAllData();

    expect(await db.query('transactions'), isEmpty);
    expect(await db.query('receivables'), isEmpty);
    expect(await db.query('payables'), isEmpty);
    expect(await db.query('savings_goals'), isEmpty);
    expect(await db.query('categories', where: 'is_default = 0'), isEmpty);
    expect(await db.query('categories'), hasLength(18));
    expect((await db.query('app_settings')).single['value'], 'dark');
  });

  test('exports and restores a complete backup', () async {
    await db.insert(
      'transactions',
      LedgerEntry(
        type: EntryType.expense,
        amount: 750,
        date: DateTime(2026, 12, 27),
        categoryId: 1,
        notes: 'Backup test',
      ).toMap(),
    );
    await db.insert('app_settings', {'key': 'theme_mode', 'value': 'dark'});

    final backup = SqliteBackupRepository(db);
    final data = await backup.exportData();
    backup.validateData(data);

    await db.delete('transactions');
    await db.delete('app_settings');
    await backup.restoreData(data);

    final transaction = (await db.query('transactions')).single;
    expect(transaction['amount'], 750);
    expect(transaction['notes'], 'Backup test');
    expect((await db.query('app_settings')).single['value'], 'dark');
  });

  test('rejects invalid backup identifiers and versions', () async {
    final backup = SqliteBackupRepository(db);
    final data = await backup.exportData();

    backup.validateData(data);
    expect(
      () => backup.validateData({...data, 'app_identifier': 'other_app'}),
      throwsFormatException,
    );
    expect(
      () => backup.validateData({...data, 'format_version': 999}),
      throwsFormatException,
    );
  });

  test('restoring a goal keeps earlier deletions deleted', () async {
    final savings = SqliteSavingsRepository(db);
    final deletion = SqliteDeletionRepository(db);
    final goalId = await savings.add(
      name: 'Camera',
      targetAmount: 5000,
      openingSaved: 100,
    );
    final earlierId = (await savings.history(goalId)).single.id!;
    final earlier = DateTime.now().millisecondsSinceEpoch - 60000;
    await db.update(
      'transactions',
      {'deleted_at': earlier},
      where: 'id = ?',
      whereArgs: [earlierId],
    );
    await savings.addMovement(
      goalId: goalId,
      type: EntryType.savingsDeposit,
      amount: 200,
      date: DateTime(2026, 12, 27),
    );
    await savings.softDelete(goalId);

    DeletedItem item(int id, DeletedKind kind) =>
        DeletedItem(id: id, kind: kind, title: 'x', deletedAt: DateTime.now());
    await expectLater(
      deletion.restore(item(earlierId, DeletedKind.transaction)),
      throwsStateError,
    );

    await deletion.restore(item(goalId, DeletedKind.savingsGoal));

    expect((await savings.history(goalId)).single.amount, 200);
  });

  test('deletes a category used only by a deleted entry', () async {
    final ledger = SqliteLedgerRepository(db);
    final categories = SqliteCategoryRepository(db);
    final id = await categories.create(name: 'Pets', type: 'expense');
    final entryId = await ledger.add(
      LedgerEntry(
        type: EntryType.expense,
        amount: 90,
        date: DateTime(2026, 12, 27),
        categoryId: id,
      ),
    );
    await ledger.softDelete(entryId);

    await categories.delete(id, reassignToId: 1);

    final row = (await db.query('transactions')).single;
    expect(row['category_id'], 1);
  });

  test('search finds names added after an earlier search', () async {
    final history = SqliteHistoryRepository(db);
    final loans = SqliteLoanRepository(db);
    expect(await history.list(const HistoryFilter(search: 'kiran')), isEmpty);
    await loans.add(
      LoanKind.receivable,
      personName: 'Kiran',
      original: LedgerEntry(
        type: EntryType.moneyLent,
        amount: 50,
        date: DateTime(2026, 12, 27),
        receivableId: 1,
      ),
    );
    expect(
      await history.list(const HistoryFilter(search: 'kiran')),
      hasLength(1),
    );
  });

  test('a payment clears the oldest amounts first, all or nothing', () async {
    final loans = SqliteLoanRepository(db);
    final ids = <int>[];
    for (final (amount, day) in [(1000, 1), (500, 2)]) {
      ids.add(
        await loans.add(
          LoanKind.payable,
          personName: 'Ravi',
          original: LedgerEntry(
            type: EntryType.moneyBorrowed,
            amount: amount,
            date: DateTime(2026, 12, day),
          ),
        ),
      );
    }
    Future<void> pay(int amount) => loans.settle(
      LoanKind.payable,
      loanIds: ids,
      amount: amount,
      date: DateTime(2026, 12, 10),
    );

    await pay(1200);
    Future<int> paid(int id) async => (await loans.repayments(
      LoanKind.payable,
      id,
    )).fold<int>(0, (total, entry) => total + entry.amount);
    expect(await paid(ids[0]), 1000);
    expect(await paid(ids[1]), 200);

    await expectLater(pay(301), throwsStateError);
    expect(await paid(ids[1]), 200);
    await pay(300);
    expect(await paid(ids[1]), 500);
  });

  Future<int> lend(SqliteLoanRepository loans, int amount) => loans.add(
    LoanKind.receivable,
    personName: 'Asha',
    original: LedgerEntry(
      type: EntryType.moneyLent,
      amount: amount,
      date: DateTime(2026, 12, 1),
    ),
  );

  test('a write-off closes a debt without counting as income', () async {
    final loans = SqliteLoanRepository(db);
    final id = await lend(loans, 500);
    await loans.settle(
      LoanKind.receivable,
      loanIds: [id],
      amount: 500,
      date: DateTime(2026, 12, 10),
      writeOff: true,
    );
    final repayment = (await loans.repayments(LoanKind.receivable, id)).single;
    expect(repayment.writtenOff, isTrue);
    expect(repayment.reportingClass, ReportingClass.transfer);

    // It survives a backup, and older backups without the flag still restore.
    final backup = SqliteBackupRepository(db);
    final data = await backup.exportData();
    await backup.restoreData(data);
    expect(
      (await loans.repayments(LoanKind.receivable, id)).single.writtenOff,
      isTrue,
    );
    await backup.restoreData({
      ...data,
      'schema_version': 1,
      'transactions': [
        for (final row in data['transactions']! as List)
          Map<String, Object?>.from(row as Map)..remove('written_off'),
      ],
    });
    expect(
      (await loans.repayments(LoanKind.receivable, id)).single.writtenOff,
      isFalse,
    );
  });

  test('money paid above the balance is owed back', () async {
    final loans = SqliteLoanRepository(db);
    final ids = [await lend(loans, 300), await lend(loans, 200)];
    await loans.settle(
      LoanKind.receivable,
      loanIds: ids,
      amount: 600,
      date: DateTime(2026, 12, 10),
      keepExtra: true,
    );
    final extra = (await loans.list(LoanKind.payable)).single;
    expect(extra.personName, 'Asha');
    expect(extra.original, 100);

    // History shows the split payment once, with the whole amount.
    final history = await SqliteHistoryRepository(
      db,
    ).list(const HistoryFilter(type: EntryType.receivableRepayment));
    expect(history.single.amount, 500);
  });

  test('upgrades a version 1 database', () async {
    final directory = await Directory.systemTemp.createTemp('fintrack');
    final path = '${directory.path}/old.db';
    final old = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) => db.execute(
          'CREATE TABLE transactions (id INTEGER PRIMARY KEY, amount INTEGER)',
        ),
      ),
    );
    await old.insert('transactions', {'amount': 5});
    await old.close();

    final upgraded = await AppDatabase.open(
      factory: databaseFactoryFfi,
      path: path,
    );
    expect((await upgraded.query('transactions')).single['written_off'], 0);
    await upgraded.close();
    await directory.delete(recursive: true);
  });

  test('a recurring entry is recorded once a month', () async {
    final recurring = SqliteRecurringRepository(db);
    await recurring.save(
      RecurringRule(
        type: EntryType.expense,
        amount: 9000,
        categoryId: 1,
        dayOfMonth: 31,
        nextDue: DateTime(2026, 1, 31),
        notes: 'Rent',
      ),
    );
    final january = (await recurring.list()).single;
    final now = DateTime(2026, 2, 1);
    expect(await recurring.post(january, now: now), isTrue);
    // A second tap on the same month does nothing.
    expect(await recurring.post(january, now: now), isFalse);
    expect(await db.query('transactions'), hasLength(1));

    // Short months use their last day, then go back to the 31st.
    final february = (await recurring.list()).single;
    expect(february.nextDue, DateTime(2026, 2, 28));
    expect(await recurring.post(february, now: now), isFalse);
    expect(await recurring.skip(february), isTrue);
    expect((await recurring.list()).single.nextDue, DateTime(2026, 3, 31));
    expect(await db.query('transactions'), hasLength(1));
  });

  test('weekly backup keeps its folder out of the backup file', () async {
    final settings = SqliteSettingsRepository(db);
    final repository = SqliteBackupRepository(db);
    final folder = _FakeFolder();
    final auto = AutoBackup(settings, repository, folder);
    final start = DateTime(2026, 1, 1, 9);

    // Nothing is written while there is nothing to protect.
    expect(await auto.chooseFolder(now: start), isTrue);
    expect(folder.files, isEmpty);

    await db.insert(
      'transactions',
      LedgerEntry(
        type: EntryType.expense,
        amount: 10,
        date: start,
        categoryId: 1,
      ).toMap(),
    );
    expect(await auto.runIfDue(now: start), isTrue);
    expect(await auto.runIfDue(now: DateTime(2026, 1, 7, 9)), isFalse);
    expect(await auto.runIfDue(now: DateTime(2026, 1, 8, 9)), isTrue);
    expect(folder.files.keys.first, 'fintrack-auto-20260101-090000.json');
    expect(folder.files, hasLength(2));

    final data = await repository.exportData();
    expect(data['app_settings'], isEmpty);
    await repository.restoreData(data);
    expect((await auto.status()).folderName, 'Backups');

    folder.broken = true;
    expect(await auto.backupNow(), isFalse);
    expect((await auto.status()).failed, isTrue);
  });
}

class _FakeFolder implements FolderAccess {
  final Map<String, String> files = {};
  bool broken = false;

  @override
  Future<BackupFolder?> pick() async => (uri: 'content://x', name: 'Backups');

  @override
  Future<void> write(
    String folderUri,
    String fileName,
    String content, {
    required String prefix,
    required int keep,
  }) async {
    if (broken) throw StateError('no access');
    files[fileName] = content;
  }
}
