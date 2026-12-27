/// Next reminder times in the device's local time.
DateTime nextExpenseReminder(DateTime now) {
  final today = DateTime(now.year, now.month, now.day, 21);
  return today.isAfter(now)
      ? today
      : DateTime(now.year, now.month, now.day + 1, 21);
}

/// 8:00 PM on the last day of this month, or of the next one if that passed.
DateTime nextMonthlySummary(DateTime now) {
  // Day 0 of the following month is the last day of this one.
  final thisMonth = DateTime(now.year, now.month + 1, 0, 20);
  return thisMonth.isAfter(now)
      ? thisMonth
      : DateTime(now.year, now.month + 2, 0, 20);
}
