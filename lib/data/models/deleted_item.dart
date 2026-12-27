enum DeletedKind { transaction, receivable, payable, savingsGoal }

class DeletedItem {
  const DeletedItem({
    required this.id,
    required this.kind,
    required this.title,
    required this.deletedAt,
  });

  final int id;
  final DeletedKind kind;
  final String title;
  final DateTime deletedAt;

  int get daysLeft {
    final expiry = deletedAt.add(const Duration(days: 30));
    final remaining = expiry.difference(DateTime.now()).inDays;
    return remaining < 0 ? 0 : remaining;
  }

  bool get isExpired =>
      DateTime.now().isAfter(deletedAt.add(const Duration(days: 30)));

  String get kindLabel => switch (kind) {
    DeletedKind.transaction => 'Entry',
    DeletedKind.receivable => 'Receivable',
    DeletedKind.payable => 'Payable',
    DeletedKind.savingsGoal => 'Savings goal',
  };
}
