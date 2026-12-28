import 'ledger_entry.dart';

/// Something paid or received every month, recorded when the user confirms it.
class RecurringRule {
  const RecurringRule({
    this.id,
    required this.type,
    required this.amount,
    required this.categoryId,
    required this.dayOfMonth,
    required this.nextDue,
    this.notes,
  });

  factory RecurringRule.fromMap(
    Map<String, Object?> map,
    DateTime Function(String) decodeDate,
  ) => RecurringRule(
    id: map['id'] as int,
    type: EntryType.fromCode(map['type'] as String),
    amount: map['amount'] as int,
    categoryId: map['category_id'] as int,
    dayOfMonth: map['day_of_month'] as int,
    nextDue: decodeDate(map['next_due'] as String),
    notes: map['notes'] as String?,
  );

  final int? id;

  /// Expense or income.
  final EntryType type;
  final int amount;
  final int categoryId;

  /// The day asked for. Shorter months use their last day.
  final int dayOfMonth;
  final DateTime nextDue;
  final String? notes;

  static DateTime dateIn(int year, int month, int day) {
    final last = DateTime(year, month + 1, 0).day;
    return DateTime(year, month, day < last ? day : last);
  }

  /// The due date one month after [nextDue].
  DateTime get following =>
      dateIn(nextDue.year, nextDue.month + 1, dayOfMonth);

  bool isDue(DateTime now) =>
      !DateTime(nextDue.year, nextDue.month, nextDue.day).isAfter(now);
}
