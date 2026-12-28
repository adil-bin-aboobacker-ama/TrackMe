import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';

import '../models/ledger_entry.dart';
import '../models/loan.dart';
import '../models/person_loans.dart';

final loanRepositoryProvider = Provider<LoanRepository>(
  (ref) => throw UnimplementedError('Overridden at startup'),
);

abstract class LoanRepository {
  Future<List<Loan>> list(LoanKind kind);
  Future<int> add(
    LoanKind kind, {
    required String personName,
    required LedgerEntry original,
  });
  Future<void> update(LoanKind kind, Loan loan);
  Future<void> softDelete(LoanKind kind, int loanId);
  Future<List<LedgerEntry>> repayments(LoanKind kind, int loanId);
  Future<int> addRepayment(
    LoanKind kind, {
    required int loanId,
    required LedgerEntry repayment,
  });
  Future<void> updateRepayment(LoanKind kind, LedgerEntry repayment);
  Future<void> deleteRepayment(LoanKind kind, int repaymentId);

  /// Records one payment from or to a person, split over their loans oldest
  /// first. All of it is saved, or none of it.
  ///
  /// With [writeOff] the debt is forgiven and no money moves. With [keepExtra]
  /// anything paid above the balance becomes a loan the other way round.
  Future<void> settle(
    LoanKind kind, {
    required List<int> loanIds,
    required int amount,
    required DateTime date,
    bool writeOff = false,
    bool keepExtra = false,
  });

  Future<void> rename(LoanKind kind, List<int> loanIds, String personName);
}

class SqliteLoanRepository implements LoanRepository {
  SqliteLoanRepository(this._db);

  final Database _db;

  @override
  Future<List<Loan>> list(LoanKind kind) async {
    final personTable = kind == LoanKind.receivable
        ? 'receivables'
        : 'payables';
    final linkColumn = kind == LoanKind.receivable
        ? 'receivable_id'
        : 'payable_id';
    final originalType = kind == LoanKind.receivable
        ? EntryType.moneyLent.code
        : EntryType.moneyBorrowed.code;
    final personRows = await _db.query(
      personTable,
      where: 'deleted_at IS NULL',
      orderBy: 'person_name COLLATE NOCASE ASC',
    );
    final loans = <Loan>[];
    for (final person in personRows) {
      final loanId = person['id'] as int;
      final transactionRows = await _db.query(
        'transactions',
        where: '$linkColumn = ? AND type = ?',
        whereArgs: [loanId, originalType],
        limit: 1,
      );
      if (transactionRows.isEmpty) continue;
      loans.add(
        Loan(
          id: loanId,
          personName: person['person_name'] as String,
          originalEntry: LedgerEntry.fromMap(transactionRows.single),
        ),
      );
    }
    return loans;
  }

  @override
  Future<int> add(
    LoanKind kind, {
    required String personName,
    required LedgerEntry original,
  }) async => _db.transaction((txn) async {
    final personTable = kind == LoanKind.receivable
        ? 'receivables'
        : 'payables';
    final linkColumn = kind == LoanKind.receivable
        ? 'receivable_id'
        : 'payable_id';
    final now = DateTime.now().millisecondsSinceEpoch;
    final loanId = await txn.insert(personTable, {
      'person_name': personName.trim(),
      'created_at': now,
      'updated_at': now,
    });
    final map = original.toMap()..[linkColumn] = loanId;
    await txn.insert('transactions', map);
    return loanId;
  });

  @override
  Future<void> update(LoanKind kind, Loan loan) async {
    await _db.transaction((txn) async {
      final personTable = kind == LoanKind.receivable
          ? 'receivables'
          : 'payables';
      final linkColumn = kind == LoanKind.receivable
          ? 'receivable_id'
          : 'payable_id';
      final originalType = kind == LoanKind.receivable
          ? EntryType.moneyLent.code
          : EntryType.moneyBorrowed.code;
      final repaymentType = kind == LoanKind.receivable
          ? EntryType.receivableRepayment.code
          : EntryType.payableRepayment.code;

      final repaymentRows = await txn.query(
        'transactions',
        columns: ['id', 'amount'],
        where: '$linkColumn = ? AND type = ? AND deleted_at IS NULL',
        whereArgs: [loan.id, repaymentType],
      );
      var repaid = 0;
      for (final row in repaymentRows) {
        repaid += row['amount'] as int;
      }
      if (loan.originalEntry.amount < repaid) {
        throw StateError(
          'The original amount cannot be less than the amount already repaid',
        );
      }

      await txn.update(
        personTable,
        {
          'person_name': loan.personName.trim(),
          'updated_at': DateTime.now().millisecondsSinceEpoch,
        },
        where: 'id = ?',
        whereArgs: [loan.id],
      );

      final originalRows = await txn.query(
        'transactions',
        columns: ['created_at'],
        where: '$linkColumn = ? AND type = ?',
        whereArgs: [loan.id, originalType],
        limit: 1,
      );
      if (originalRows.isEmpty) throw StateError('Loan no longer exists');
      final createdAt = originalRows.single['created_at'] as int;
      final map = loan.originalEntry.toMap()
        ..['created_at'] = createdAt
        ..[linkColumn] = loan.id;
      await txn.update(
        'transactions',
        map,
        where: '$linkColumn = ? AND type = ?',
        whereArgs: [loan.id, originalType],
      );
    });
  }

  @override
  Future<void> softDelete(LoanKind kind, int loanId) async {
    await _db.transaction((txn) async {
      final personTable = kind == LoanKind.receivable
          ? 'receivables'
          : 'payables';
      final linkColumn = kind == LoanKind.receivable
          ? 'receivable_id'
          : 'payable_id';
      final now = DateTime.now().millisecondsSinceEpoch;
      await txn.update(
        personTable,
        {'deleted_at': now, 'updated_at': now},
        where: 'id = ?',
        whereArgs: [loanId],
      );
      await txn.update(
        'transactions',
        {'deleted_at': now, 'updated_at': now},
        where: '$linkColumn = ? AND deleted_at IS NULL',
        whereArgs: [loanId],
      );
    });
  }

  @override
  Future<List<LedgerEntry>> repayments(LoanKind kind, int loanId) async {
    final linkColumn = kind == LoanKind.receivable
        ? 'receivable_id'
        : 'payable_id';
    final repaymentType = kind == LoanKind.receivable
        ? EntryType.receivableRepayment.code
        : EntryType.payableRepayment.code;
    final rows = await _db.query(
      'transactions',
      where: '$linkColumn = ? AND type = ? AND deleted_at IS NULL',
      whereArgs: [loanId, repaymentType],
      orderBy: 'entry_date DESC, created_at DESC',
    );
    return rows.map(LedgerEntry.fromMap).toList();
  }

  @override
  Future<int> addRepayment(
    LoanKind kind, {
    required int loanId,
    required LedgerEntry repayment,
  }) => _db.transaction((txn) async {
    final linkColumn = kind == LoanKind.receivable
        ? 'receivable_id'
        : 'payable_id';
    final originalType = kind == LoanKind.receivable
        ? EntryType.moneyLent.code
        : EntryType.moneyBorrowed.code;
    final repaymentType = kind == LoanKind.receivable
        ? EntryType.receivableRepayment.code
        : EntryType.payableRepayment.code;

    final originalRows = await txn.query(
      'transactions',
      columns: ['amount'],
      where: '$linkColumn = ? AND type = ?',
      whereArgs: [loanId, originalType],
      limit: 1,
    );
    if (originalRows.isEmpty) throw StateError('Loan no longer exists');
    final original = originalRows.single['amount'] as int;
    final repaymentRows = await txn.query(
      'transactions',
      columns: ['amount'],
      where: '$linkColumn = ? AND type = ? AND deleted_at IS NULL',
      whereArgs: [loanId, repaymentType],
    );
    var repaid = 0;
    for (final row in repaymentRows) {
      repaid += row['amount'] as int;
    }
    if (repaid + repayment.amount > original) {
      throw StateError('Repayment exceeds the outstanding amount');
    }

    final map = repayment.toMap()..[linkColumn] = loanId;
    return txn.insert('transactions', map);
  });

  @override
  Future<void> updateRepayment(LoanKind kind, LedgerEntry repayment) async {
    await _db.transaction((txn) async {
      if (repayment.id == null) {
        throw ArgumentError('Cannot update an unsaved repayment');
      }
      final linkColumn = kind == LoanKind.receivable
          ? 'receivable_id'
          : 'payable_id';
      final originalType = kind == LoanKind.receivable
          ? EntryType.moneyLent.code
          : EntryType.moneyBorrowed.code;
      final repaymentType = kind == LoanKind.receivable
          ? EntryType.receivableRepayment.code
          : EntryType.payableRepayment.code;
      final existing = await txn.query(
        'transactions',
        columns: [linkColumn, 'created_at'],
        where: 'id = ?',
        whereArgs: [repayment.id],
        limit: 1,
      );
      final loanId = existing.single[linkColumn] as int;
      final createdAt = existing.single['created_at'] as int;
      final originalRows = await txn.query(
        'transactions',
        columns: ['amount'],
        where: '$linkColumn = ? AND type = ?',
        whereArgs: [loanId, originalType],
        limit: 1,
      );
      final original = originalRows.single['amount'] as int;
      final repaymentRows = await txn.query(
        'transactions',
        columns: ['id', 'amount'],
        where: '$linkColumn = ? AND type = ? AND deleted_at IS NULL',
        whereArgs: [loanId, repaymentType],
      );
      var repaid = 0;
      for (final row in repaymentRows) {
        if (row['id'] != repayment.id) repaid += row['amount'] as int;
      }
      if (repaid + repayment.amount > original) {
        throw StateError('Repayment exceeds the outstanding amount');
      }
      final map = repayment.toMap()
        ..['created_at'] = createdAt
        ..[linkColumn] = loanId;
      await txn.update(
        'transactions',
        map,
        where: 'id = ?',
        whereArgs: [repayment.id],
      );
    });
  }

  @override
  Future<void> deleteRepayment(LoanKind kind, int repaymentId) async {
    await _db.update(
      'transactions',
      {
        'deleted_at': DateTime.now().millisecondsSinceEpoch,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: [repaymentId],
    );
  }

  @override
  Future<void> settle(
    LoanKind kind, {
    required List<int> loanIds,
    required int amount,
    required DateTime date,
    bool writeOff = false,
    bool keepExtra = false,
  }) async {
    final receivable = kind == LoanKind.receivable;
    final linkColumn = receivable ? 'receivable_id' : 'payable_id';
    final originalType = receivable
        ? EntryType.moneyLent
        : EntryType.moneyBorrowed;
    final repaymentType = receivable
        ? EntryType.receivableRepayment
        : EntryType.payableRepayment;

    await _db.transaction((txn) async {
      final loans = <Loan>[];
      final repayments = <int, List<LedgerEntry>>{};
      for (final id in loanIds) {
        final entries = (await txn.query(
          'transactions',
          where: '$linkColumn = ? AND deleted_at IS NULL',
          whereArgs: [id],
        )).map(LedgerEntry.fromMap).toList();
        for (final entry in entries) {
          if (entry.type == originalType) {
            loans.add(Loan(id: id, personName: '', originalEntry: entry));
          }
        }
        repayments[id] = [
          for (final entry in entries)
            if (entry.type == repaymentType) entry,
        ];
      }
      if (loans.isEmpty) throw StateError('Loan no longer exists');
      loans.sort((a, b) {
        final byDate = a.date.compareTo(b.date);
        return byDate != 0 ? byDate : a.id.compareTo(b.id);
      });

      // One timestamp marks the parts of the same payment.
      final createdAt = DateTime.now();
      final person = PersonLoans(loans, repayments);
      final extra = keepExtra && !writeOff && amount > person.outstanding
          ? amount - person.outstanding
          : 0;
      final paid = amount - extra;
      final parts = paid == 0 && extra > 0
          ? const <(int, int)>[]
          : person.allocate(paid);
      for (final (loanId, part) in parts) {
        await txn.insert(
          'transactions',
          LedgerEntry(
            type: repaymentType,
            amount: part,
            date: date,
            createdAt: createdAt,
            receivableId: receivable ? loanId : null,
            payableId: receivable ? null : loanId,
            writtenOff: writeOff,
          ).toMap(),
        );
      }
      if (extra == 0) return;

      final names = await txn.query(
        receivable ? 'receivables' : 'payables',
        columns: ['person_name'],
        where: 'id = ?',
        whereArgs: [loans.last.id],
      );
      final now = createdAt.millisecondsSinceEpoch;
      final extraId = await txn.insert(receivable ? 'payables' : 'receivables', {
        'person_name': names.single['person_name'],
        'created_at': now,
        'updated_at': now,
      });
      await txn.insert(
        'transactions',
        LedgerEntry(
          type: receivable ? EntryType.moneyBorrowed : EntryType.moneyLent,
          amount: extra,
          date: date,
          createdAt: createdAt,
          notes: 'Extra from a payment',
          receivableId: receivable ? null : extraId,
          payableId: receivable ? extraId : null,
        ).toMap(),
      );
    });
  }

  @override
  Future<void> rename(
    LoanKind kind,
    List<int> loanIds,
    String personName,
  ) async {
    final table = kind == LoanKind.receivable ? 'receivables' : 'payables';
    await _db.transaction((txn) async {
      for (final id in loanIds) {
        await txn.update(
          table,
          {
            'person_name': personName.trim(),
            'updated_at': DateTime.now().millisecondsSinceEpoch,
          },
          where: 'id = ?',
          whereArgs: [id],
        );
      }
    });
  }
}
