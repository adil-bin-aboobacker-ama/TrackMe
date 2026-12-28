import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';

final dashboardLayoutRepositoryProvider = Provider<DashboardLayoutRepository>(
  (ref) => throw UnimplementedError('Overridden at startup'),
);

enum DashboardSection {
  todayExpenses('today_expenses', 'Today', 'Expenses today'),
  cashFlow('cash_flow', 'Income and expenses', 'Selected period'),
  outstandingLoans(
    'outstanding_loans',
    'Outstanding',
    'Receivables and payables',
  ),
  savings('savings', 'Savings', 'Saved across goals'),
  expenseChart('expense_chart', 'Expense breakdown', 'Category chart'),
  recentTransactions(
    'recent_transactions',
    'Recent transactions',
    'Latest ledger entries',
  );

  const DashboardSection(this.code, this.title, this.description);

  final String code;
  final String title;
  final String description;

  static const defaultOrder = [
    cashFlow,
    todayExpenses,
    outstandingLoans,
    expenseChart,
    savings,
    recentTransactions,
  ];

  static List<DashboardSectionPreference> get defaults => [
    for (var i = 0; i < defaultOrder.length; i++)
      DashboardSectionPreference(
        section: defaultOrder[i],
        position: i,
        isVisible: true,
      ),
  ];
}

class DashboardSectionPreference {
  const DashboardSectionPreference({
    required this.section,
    required this.position,
    required this.isVisible,
  });

  final DashboardSection section;
  final int position;
  final bool isVisible;

  DashboardSectionPreference copyWith({int? position, bool? isVisible}) =>
      DashboardSectionPreference(
        section: section,
        position: position ?? this.position,
        isVisible: isVisible ?? this.isVisible,
      );
}

abstract class DashboardLayoutRepository {
  Future<List<DashboardSectionPreference>> load();
  Future<void> save(List<DashboardSectionPreference> preferences);
}

class SqliteDashboardLayoutRepository implements DashboardLayoutRepository {
  SqliteDashboardLayoutRepository(this._db);

  final Database _db;

  @override
  Future<List<DashboardSectionPreference>> load() async {
    final rows = await _db.query('dashboard_settings', orderBy: 'position ASC');
    final saved = <DashboardSection, DashboardSectionPreference>{};
    for (final row in rows) {
      final code = row['section'] as String;
      for (final section in DashboardSection.values) {
        if (section.code == code) {
          saved[section] = DashboardSectionPreference(
            section: section,
            position: row['position'] as int,
            isVisible: row['is_visible'] == 1,
          );
          break;
        }
      }
    }
    var nextPosition = saved.values.fold<int>(
      0,
      (max, item) => item.position >= max ? item.position + 1 : max,
    );
    final preferences =
        [
          for (final section in DashboardSection.defaultOrder)
            if (saved.containsKey(section))
              saved[section]!
            else
              DashboardSectionPreference(
                section: section,
                position: nextPosition++,
                isVisible: true,
              ),
        ]..sort((a, b) {
          final byPosition = a.position.compareTo(b.position);
          return byPosition != 0
              ? byPosition
              : DashboardSection.defaultOrder
                    .indexOf(a.section)
                    .compareTo(
                      DashboardSection.defaultOrder.indexOf(b.section),
                    );
        });
    return [
      for (var i = 0; i < preferences.length; i++)
        preferences[i].copyWith(position: i),
    ];
  }

  @override
  Future<void> save(List<DashboardSectionPreference> preferences) async {
    if (preferences.length != DashboardSection.values.length ||
        preferences.map((item) => item.section).toSet().length !=
            DashboardSection.values.length) {
      throw ArgumentError('Dashboard layout must include every section once');
    }
    await _db.transaction((txn) async {
      await txn.delete('dashboard_settings');
      for (var i = 0; i < preferences.length; i++) {
        final preference = preferences[i];
        await txn.insert('dashboard_settings', {
          'section': preference.section.code,
          'position': i,
          'is_visible': preference.isVisible ? 1 : 0,
        });
      }
    });
  }
}
