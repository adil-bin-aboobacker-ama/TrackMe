import '../../core/utils/date_codec.dart';

const Object _unset = Object();

enum ReportingClass { income, expense, transfer }

/// Every kind of money movement. Its reporting treatment is derived from the
/// type, so the two can never disagree.
enum EntryType {
  expense('expense', ReportingClass.expense),
  income('income', ReportingClass.income),
  moneyLent('money_lent', ReportingClass.expense),
  moneyBorrowed('money_borrowed', ReportingClass.income),
  receivableRepayment('receivable_repayment', ReportingClass.income),
  payableRepayment('payable_repayment', ReportingClass.expense),
  savingsDeposit('savings_deposit', ReportingClass.transfer),
  savingsWithdrawal('savings_withdrawal', ReportingClass.transfer);

  const EntryType(this.code, this.reportingClass);

  final String code;
  final ReportingClass reportingClass;

  static EntryType fromCode(String code) =>
      values.firstWhere((t) => t.code == code);

  /// Name shown to the user.
  String get label => switch (this) {
    expense => 'Expense',
    income => 'Income',
    moneyLent => 'Money lent',
    moneyBorrowed => 'Money borrowed',
    receivableRepayment => 'Receivable repayment',
    payableRepayment => 'Payable repayment',
    savingsDeposit => 'Savings deposit',
    savingsWithdrawal => 'Savings withdrawal',
  };
}

/// One row of the ledger. Each cash movement is stored here exactly once.
class LedgerEntry {
  const LedgerEntry({
    this.id,
    required this.type,
    required this.amount,
    required this.date,
    this.categoryId,
    this.receivableId,
    this.payableId,
    this.savingsGoalId,
    this.notes,
    this.deletedAt,
    this.createdAt,
    this.updatedAt,
  });

  factory LedgerEntry.fromMap(Map<String, Object?> map) => LedgerEntry(
    id: map['id'] as int?,
    type: EntryType.fromCode(map['type'] as String),
    amount: map['amount'] as int,
    date: DateCodec.decode(map['entry_date'] as String),
    categoryId: map['category_id'] as int?,
    receivableId: map['receivable_id'] as int?,
    payableId: map['payable_id'] as int?,
    savingsGoalId: map['savings_goal_id'] as int?,
    notes: map['notes'] as String?,
    deletedAt: map['deleted_at'] == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(map['deleted_at'] as int),
    createdAt: map['created_at'] == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(map['created_at'] as int),
    updatedAt: map['updated_at'] == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(map['updated_at'] as int),
  );

  final int? id;
  final EntryType type;
  final int amount;
  final DateTime date;
  final int? categoryId;
  final int? receivableId;
  final int? payableId;
  final int? savingsGoalId;
  final String? notes;
  final DateTime? deletedAt;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  bool get isDeleted => deletedAt != null;

  Map<String, Object?> toMap() {
    final now = DateTime.now().millisecondsSinceEpoch;
    return {
      if (id != null) 'id': id,
      'type': type.code,
      'amount': amount,
      'entry_date': DateCodec.encode(date),
      'category_id': categoryId,
      'receivable_id': receivableId,
      'payable_id': payableId,
      'savings_goal_id': savingsGoalId,
      'notes': notes,
      'created_at': createdAt?.millisecondsSinceEpoch ?? now,
      'updated_at': now,
      'deleted_at': deletedAt?.millisecondsSinceEpoch,
    };
  }

  LedgerEntry copyWith({
    int? id,
    EntryType? type,
    int? amount,
    DateTime? date,
    int? categoryId,
    int? receivableId,
    int? payableId,
    int? savingsGoalId,
    Object? notes = _unset,
    DateTime? deletedAt,
    DateTime? createdAt,
  }) => LedgerEntry(
    id: id ?? this.id,
    type: type ?? this.type,
    amount: amount ?? this.amount,
    date: date ?? this.date,
    categoryId: categoryId ?? this.categoryId,
    receivableId: receivableId ?? this.receivableId,
    payableId: payableId ?? this.payableId,
    savingsGoalId: savingsGoalId ?? this.savingsGoalId,
    notes: identical(notes, _unset) ? this.notes : notes as String?,
    deletedAt: deletedAt ?? this.deletedAt,
    createdAt: createdAt ?? this.createdAt,
  );
}
