import 'package:flutter/material.dart';

import '../../shared/widgets/empty_state.dart';
import '../../data/models/loan.dart';
import '../expenses/expense_screen.dart';
import '../income/income_screen.dart';
import '../loans/loan_screen.dart';
import '../savings/savings_screen.dart';
import '../settings/settings_screen.dart';
import '../history/history_screen.dart';

enum AppSection {
  home('Home', Icons.home_outlined),
  expenses('Expenses', Icons.shopping_bag_outlined),
  income('Income', Icons.payments_outlined),
  receivables('Receivables', Icons.call_received),
  payables('Payables', Icons.call_made),
  savings('Savings', Icons.savings_outlined),
  history('History', Icons.receipt_long_outlined),
  reports('Reports', Icons.bar_chart),
  settings('Settings', Icons.settings_outlined);

  const AppSection(this.title, this.icon);

  final String title;
  final IconData icon;
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  AppSection _section = AppSection.home;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_section.title)),
      drawer: NavigationDrawer(
        selectedIndex: _section.index,
        onDestinationSelected: (index) {
          setState(() => _section = AppSection.values[index]);
          Navigator.pop(context);
        },
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(28, 24, 16, 16),
            child: Text(
              'FinTrack',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
          ),
          for (final section in AppSection.values)
            NavigationDrawerDestination(
              icon: Icon(section.icon),
              label: Text(section.title),
            ),
        ],
      ),
      body: switch (_section) {
        AppSection.expenses => const ExpenseScreen(),
        AppSection.income => const IncomeScreen(),
        AppSection.receivables => const LoanScreen(kind: LoanKind.receivable),
        AppSection.payables => const LoanScreen(kind: LoanKind.payable),
        AppSection.settings => const SettingsScreen(),
        AppSection.savings => const SavingsScreen(),
        AppSection.history => const HistoryScreen(),
        AppSection.home || AppSection.reports => EmptyState(
          icon: _section.icon,
          message: '${_section.title} is not built yet.',
        ),
      },
    );
  }
}
