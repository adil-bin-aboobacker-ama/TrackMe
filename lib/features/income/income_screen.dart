import 'package:flutter/material.dart';

import '../../data/models/ledger_entry.dart';
import '../../shared/widgets/ledger_entries_screen.dart';

class IncomeScreen extends StatelessWidget {
  const IncomeScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      const LedgerEntriesScreen(title: 'Income', type: EntryType.income);
}
