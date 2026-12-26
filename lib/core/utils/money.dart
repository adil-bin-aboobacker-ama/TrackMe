/// Whole-rupee amounts, stored and calculated as integers.
class Money {
  /// Largest single amount that survives a JSON backup without losing precision.
  static const int maxAmount = 9007199254740991;

  static const int _maxInt = 9223372036854775807;
  static const int _minInt = -9223372036854775808;

  /// Formats with Indian digit grouping, e.g. 100000 -> ₹1,00,000.
  static String format(int amount) {
    final negative = amount < 0;
    var digits = amount.toString();
    if (negative) digits = digits.substring(1);
    var grouped = digits;
    if (digits.length > 3) {
      var head = digits.substring(0, digits.length - 3);
      final groups = <String>[digits.substring(digits.length - 3)];
      while (head.length > 2) {
        groups.insert(0, head.substring(head.length - 2));
        head = head.substring(0, head.length - 2);
      }
      groups.insert(0, head);
      grouped = groups.join(',');
    }
    return '${negative ? '-' : ''}₹$grouped';
  }

  /// Addition that throws instead of silently wrapping around.
  static int add(int a, int b) {
    if ((b > 0 && a > _maxInt - b) || (b < 0 && a < _minInt - b)) {
      throw StateError('Amount total is too large');
    }
    return a + b;
  }

  static int sum(Iterable<int> values) => values.fold(0, add);
}
