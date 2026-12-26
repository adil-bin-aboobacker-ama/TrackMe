import '../utils/money.dart';

class Validators {
  static final RegExp _wholeNumber = RegExp(r'^\d+$');

  /// Returns the rupee value, or null if the text is not a positive whole amount.
  static int? parseAmount(String input) {
    final text = input.trim().replaceAll('₹', '').replaceAll(',', '').trim();
    if (!_wholeNumber.hasMatch(text)) return null;
    final value = int.tryParse(text);
    if (value == null || value <= 0 || value > Money.maxAmount) return null;
    return value;
  }

  static String? amount(String? input) => parseAmount(input ?? '') == null
      ? 'Enter a whole rupee amount above zero'
      : null;

  static String? requiredText(String? input) =>
      (input == null || input.trim().isEmpty) ? 'This field is required' : null;

  /// Returns an error if [date] is later than [now].
  static String? notFuture(DateTime date, {DateTime? now}) =>
      date.isAfter(now ?? DateTime.now())
          ? 'Future dates are not allowed'
          : null;
}
