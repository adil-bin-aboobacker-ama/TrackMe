import 'calculations.dart';
import 'ledger_entry.dart';
import 'loan.dart';

/// Everything lent to, or borrowed from, one person.
class PersonLoans {
  PersonLoans(this.loans, this.repayments);

  /// Oldest first.
  final List<Loan> loans;

  /// Repayments by loan id.
  final Map<int, List<LedgerEntry>> repayments;

  static String keyFor(String name) => name.trim().toLowerCase();

  String get key => keyFor(loans.first.personName);
  String get name => loans.last.personName.trim();
  List<int> get loanIds => [for (final loan in loans) loan.id];

  LoanBalance balanceOf(Loan loan) =>
      LoanBalance.from(loan.original, repayments[loan.id] ?? const []);

  int get original => loans.fold(0, (total, loan) => total + loan.original);
  int get outstanding =>
      loans.fold(0, (total, loan) => total + balanceOf(loan).outstanding);
  int get repaid => original - outstanding;

  /// The part of [repaid] that was forgiven rather than paid.
  int get writtenOff => [
    for (final list in repayments.values)
      for (final entry in list)
        if (entry.writtenOff && !entry.isDeleted) entry.amount,
  ].fold(0, (total, amount) => total + amount);

  DateTime get latest => [
    for (final loan in loans) loan.date,
    for (final list in repayments.values)
      for (final entry in list) entry.date,
  ].reduce((a, b) => a.isAfter(b) ? a : b);

  /// Groups loans by name, ignoring case and outer spaces. People who still
  /// owe come first, then by name.
  static List<PersonLoans> group(
    List<Loan> loans,
    Map<int, List<LedgerEntry>> repayments,
  ) {
    final byName = <String, List<Loan>>{};
    for (final loan in loans) {
      byName.putIfAbsent(keyFor(loan.personName), () => []).add(loan);
    }
    final people = [
      for (final list in byName.values)
        PersonLoans(
          list..sort((a, b) {
            final byDate = a.date.compareTo(b.date);
            return byDate != 0 ? byDate : a.id.compareTo(b.id);
          }),
          {for (final loan in list) loan.id: repayments[loan.id] ?? const []},
        ),
    ];
    return people..sort((a, b) {
      final settledA = a.outstanding == 0 ? 1 : 0;
      final settledB = b.outstanding == 0 ? 1 : 0;
      return settledA != settledB ? settledA - settledB : a.key.compareTo(b.key);
    });
  }

  /// Splits a payment over the open loans, oldest first.
  List<(int loanId, int amount)> allocate(int amount) {
    if (amount <= 0 || amount > outstanding) {
      throw StateError('The payment is more than the outstanding amount');
    }
    final parts = <(int, int)>[];
    var left = amount;
    for (final loan in loans) {
      final open = balanceOf(loan).outstanding;
      if (left == 0 || open == 0) continue;
      final part = left < open ? left : open;
      parts.add((loan.id, part));
      left -= part;
    }
    return parts;
  }
}
