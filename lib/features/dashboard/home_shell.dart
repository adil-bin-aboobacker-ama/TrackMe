import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/loan.dart';
import '../../shared/widgets/app_title.dart';
import '../expenses/expense_screen.dart';
import '../history/history_screen.dart';
import '../income/income_screen.dart';
import '../loans/loan_screen.dart';
import '../recurring/recurring_screen.dart';
import '../reports/reports_screen.dart';
import '../savings/savings_screen.dart';
import '../settings/settings_screen.dart';
import 'dashboard_screen.dart';
import 'section_provider.dart';

class HomeShell extends ConsumerWidget {
  const HomeShell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final section = ref.watch(sectionProvider);
    final colors = Theme.of(context).colorScheme;
    return PopScope(
      // The back button returns to Home before leaving the app.
      canPop: section == AppSection.home,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          ref.read(sectionProvider.notifier).open(AppSection.home);
        }
      },
      child: Scaffold(
        drawer: NavigationDrawer(
          selectedIndex: section.index,
          onDestinationSelected: (index) {
            ref.read(sectionProvider.notifier).open(AppSection.values[index]);
            Navigator.pop(context);
          },
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 24, 16, 20),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: colors.primary,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(Icons.currency_rupee, color: colors.onPrimary),
                  ),
                  const SizedBox(width: 12),
                  const AppTitle(
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
                  ),
                ],
              ),
            ),
            for (final item in AppSection.values)
              NavigationDrawerDestination(
                icon: Icon(item.icon),
                label: Text(item.title),
              ),
          ],
        ),
        body: AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          child: KeyedSubtree(
            key: ValueKey(section),
            child: switch (section) {
              AppSection.home => const DashboardScreen(),
              AppSection.expenses => const ExpenseScreen(),
              AppSection.income => const IncomeScreen(),
              AppSection.recurring => const RecurringScreen(),
              AppSection.receivables => const LoanScreen(
                kind: LoanKind.receivable,
              ),
              AppSection.payables => const LoanScreen(kind: LoanKind.payable),
              AppSection.savings => const SavingsScreen(),
              AppSection.history => const HistoryScreen(),
              AppSection.reports => const ReportsScreen(),
              AppSection.settings => const SettingsScreen(),
            },
          ),
        ),
      ),
    );
  }
}
