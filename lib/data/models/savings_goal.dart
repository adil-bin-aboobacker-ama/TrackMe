class SavingsGoal {
  const SavingsGoal({
    required this.id,
    required this.name,
    required this.targetAmount,
    this.targetDate,
  });

  final int id;
  final String name;
  final int targetAmount;
  final DateTime? targetDate;
}
