import 'package:flutter/material.dart';

import '../../data/models/ledger_entry.dart';
import '../../shared/widgets/ledger_entries_screen.dart';

class ExpenseScreen extends StatelessWidget {
  const ExpenseScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      const LedgerEntriesScreen(title: 'Expenses', type: EntryType.expense);
}
