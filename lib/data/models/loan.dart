import '../../data/models/ledger_entry.dart';

enum LoanKind { receivable, payable }

class Loan {
  const Loan({
    required this.id,
    required this.personName,
    required this.originalEntry,
  });

  final int id;
  final String personName;
  final LedgerEntry originalEntry;

  int get original => originalEntry.amount;
  DateTime get date => originalEntry.date;
  String? get notes => originalEntry.notes;
  bool get isDeleted => originalEntry.isDeleted;
}
