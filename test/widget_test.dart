import 'package:fintrack/app.dart';
import 'package:fintrack/shared/widgets/ui.dart';
import 'package:fintrack/data/models/category.dart';
import 'package:fintrack/data/models/calculations.dart';
import 'package:fintrack/data/models/ledger_entry.dart';
import 'package:fintrack/data/models/loan.dart';
import 'package:fintrack/data/models/person_loans.dart';
import 'package:fintrack/data/models/savings_goal.dart';
import 'package:fintrack/data/repositories/category_repository.dart';
import 'package:fintrack/data/repositories/dashboard_layout_repository.dart';
import 'package:fintrack/data/repositories/ledger_repository.dart';
import 'package:fintrack/data/repositories/loan_repository.dart';
import 'package:fintrack/data/models/recurring_rule.dart';
import 'package:fintrack/data/repositories/recurring_repository.dart';
import 'package:fintrack/data/repositories/savings_repository.dart';
import 'package:fintrack/data/repositories/history_repository.dart';
import 'package:fintrack/data/repositories/deletion_repository.dart';
import 'package:fintrack/data/repositories/backup_repository.dart';
import 'package:fintrack/data/models/deleted_item.dart';
import 'package:fintrack/data/repositories/settings_repository.dart';
import 'package:fintrack/features/settings/theme_controller.dart';
import 'package:fintrack/core/notifications/notification_service.dart';
import 'package:fintrack/features/dashboard/dashboard_provider.dart';
import 'package:fintrack/features/dashboard/dashboard_screen.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// The drawer only builds what fits on screen, so scroll down to [label].
Future<void> scrollDrawerTo(WidgetTester tester, String label) async {
  await tester.scrollUntilVisible(
    find.text(label),
    100,
    scrollable: find.descendant(
      of: find.byType(NavigationDrawer),
      matching: find.byType(Scrollable),
    ),
  );
  await tester.pumpAndSettle();
}

class MemorySettings implements SettingsRepository {
  final Map<String, String> values = {};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;
}

class MemoryDashboardLayout implements DashboardLayoutRepository {
  List<DashboardSectionPreference> preferences = DashboardSection.defaults;

  @override
  Future<List<DashboardSectionPreference>> load() async => [...preferences];

  @override
  Future<void> save(List<DashboardSectionPreference> value) async {
    preferences = [...value];
  }
}

class MemoryLedger implements LedgerRepository {
  final List<LedgerEntry> entries = [];

  @override
  Future<int> add(LedgerEntry entry) async {
    entries.add(entry.copyWith(id: entries.length + 1));
    return entries.length;
  }

  @override
  Future<void> update(LedgerEntry entry) async {
    final index = entries.indexWhere((item) => item.id == entry.id);
    if (index >= 0) entries[index] = entry;
  }

  @override
  Future<List<LedgerEntry>> list({
    EntryType? type,
    bool includeDeleted = false,
  }) async => entries
      .where(
        (entry) =>
            (type == null || entry.type == type) &&
            (includeDeleted || !entry.isDeleted),
      )
      .toList();

  @override
  Future<void> softDelete(int id) async {
    final index = entries.indexWhere((item) => item.id == id);
    if (index >= 0) {
      entries[index] = entries[index].copyWith(
        deletedAt: DateTime(2026, 12, 27),
      );
    }
  }
}

class MemoryCategories implements CategoryRepository {
  final List<Category> categories = [
    const Category(
      id: 1,
      name: 'Food & Dining',
      type: 'expense',
      isDefault: true,
      isArchived: false,
    ),
  ];
  int nextId = 2;

  @override
  Future<void> archive(int id) async {
    final index = categories.indexWhere((category) => category.id == id);
    if (index >= 0) {
      final old = categories[index];
      categories[index] = Category(
        id: old.id,
        name: old.name,
        type: old.type,
        isDefault: old.isDefault,
        isArchived: true,
      );
    }
  }

  @override
  Future<int> create({required String name, required String type}) async {
    final id = nextId++;
    categories.add(
      Category(
        id: id,
        name: name,
        type: type,
        isDefault: false,
        isArchived: false,
      ),
    );
    return id;
  }

  @override
  Future<void> delete(int id, {int? reassignToId}) async {
    categories.removeWhere((category) => category.id == id);
  }

  @override
  Future<List<Category>> list({
    String? type,
    bool includeArchived = false,
  }) async => categories
      .where(
        (category) =>
            (type == null || category.type == type) &&
            (includeArchived || !category.isArchived),
      )
      .toList();

  @override
  Future<void> rename(int id, String name) async {
    final index = categories.indexWhere((category) => category.id == id);
    if (index >= 0) {
      final old = categories[index];
      categories[index] = Category(
        id: old.id,
        name: name,
        type: old.type,
        isDefault: old.isDefault,
        isArchived: old.isArchived,
      );
    }
  }
}

class MemoryRecurring implements RecurringRepository {
  MemoryRecurring(this.rules);

  final List<RecurringRule> rules;
  int posted = 0;

  @override
  Future<List<RecurringRule>> list() async => [...rules];

  @override
  Future<bool> post(RecurringRule rule, {int? amount, DateTime? now}) async {
    posted += amount ?? rule.amount;
    rules.clear();
    return true;
  }

  @override
  Future<bool> skip(RecurringRule rule) async => true;

  @override
  Future<void> save(RecurringRule rule) async => rules.add(rule);

  @override
  Future<void> delete(int id) async => rules.clear();
}

class MemoryLoans implements LoanRepository {
  final List<Loan> receivables = [];
  final List<Loan> payables = [];
  final Map<int, List<LedgerEntry>> histories = {};
  int nextId = 1;

  @override
  Future<int> add(
    LoanKind kind, {
    required String personName,
    required LedgerEntry original,
  }) async {
    final id = nextId++;
    final loan = Loan(id: id, personName: personName, originalEntry: original);
    (kind == LoanKind.receivable ? receivables : payables).add(loan);
    histories[id] = [];
    return id;
  }

  @override
  Future<int> addRepayment(
    LoanKind kind, {
    required int loanId,
    required LedgerEntry repayment,
  }) async {
    final id = nextId++;
    histories[loanId]!.add(repayment.copyWith(id: id));
    return id;
  }

  @override
  Future<void> deleteRepayment(LoanKind kind, int repaymentId) async {}

  @override
  Future<void> settle(
    LoanKind kind, {
    required List<int> loanIds,
    required int amount,
    required DateTime date,
    bool writeOff = false,
    bool keepExtra = false,
  }) async {
    final all = await list(kind);
    final person = PersonLoans.group(
      all.where((loan) => loanIds.contains(loan.id)).toList(),
      histories,
    ).single;
    // Like the database, stamp every part of one payment the same.
    final createdAt = DateTime.now();
    for (final (loanId, part) in person.allocate(amount)) {
      await addRepayment(
        kind,
        loanId: loanId,
        repayment: LedgerEntry(
          type: kind == LoanKind.receivable
              ? EntryType.receivableRepayment
              : EntryType.payableRepayment,
          amount: part,
          date: date,
          receivableId: kind == LoanKind.receivable ? loanId : null,
          payableId: kind == LoanKind.payable ? loanId : null,
          createdAt: createdAt,
          writtenOff: writeOff,
        ),
      );
    }
  }

  @override
  Future<void> rename(
    LoanKind kind,
    List<int> loanIds,
    String personName,
  ) async {}

  @override
  Future<List<Loan>> list(LoanKind kind) async =>
      kind == LoanKind.receivable ? receivables : payables;

  @override
  Future<List<LedgerEntry>> repayments(LoanKind kind, int loanId) async =>
      histories[loanId] ?? [];

  @override
  Future<void> softDelete(LoanKind kind, int loanId) async {
    (kind == LoanKind.receivable ? receivables : payables).removeWhere(
      (loan) => loan.id == loanId,
    );
  }

  @override
  Future<void> update(LoanKind kind, Loan loan) async {}

  @override
  Future<void> updateRepayment(LoanKind kind, LedgerEntry repayment) async {}
}

class MemorySavings implements SavingsRepository {
  final List<SavingsGoal> goals = [];
  final Map<int, List<LedgerEntry>> histories = {};
  int nextId = 1;

  @override
  Future<int> add({
    required String name,
    required int targetAmount,
    required int openingSaved,
    DateTime? targetDate,
  }) async {
    final id = nextId++;
    goals.add(
      SavingsGoal(
        id: id,
        name: name,
        targetAmount: targetAmount,
        targetDate: targetDate,
      ),
    );
    histories[id] = openingSaved > 0
        ? [
            LedgerEntry(
              id: nextId++,
              type: EntryType.savingsDeposit,
              amount: openingSaved,
              date: DateTime.now(),
              savingsGoalId: id,
              notes: 'Opening deposit',
            ),
          ]
        : [];
    return id;
  }

  @override
  Future<int> addMovement({
    required int goalId,
    required EntryType type,
    required int amount,
    required DateTime date,
  }) async {
    final id = nextId++;
    histories[goalId]!.add(
      LedgerEntry(
        id: id,
        type: type,
        amount: amount,
        date: date,
        savingsGoalId: goalId,
      ),
    );
    return id;
  }

  @override
  Future<void> deleteMovement(int entryId) async {
    for (final history in histories.values) {
      history.removeWhere((entry) => entry.id == entryId);
    }
  }

  @override
  Future<List<LedgerEntry>> history(int goalId) async =>
      List.of(histories[goalId] ?? []);

  @override
  Future<List<SavingsGoal>> list() async => goals;

  @override
  Future<void> softDelete(int goalId) async {
    goals.removeWhere((goal) => goal.id == goalId);
  }

  @override
  Future<void> update({required SavingsGoal goal}) async {
    final index = goals.indexWhere((item) => item.id == goal.id);
    if (index >= 0) goals[index] = goal;
  }

  @override
  Future<void> updateMovement(LedgerEntry entry) async {
    final history = histories[entry.savingsGoalId];
    if (history == null) return;
    final index = history.indexWhere((item) => item.id == entry.id);
    if (index >= 0) history[index] = entry;
  }
}

class MemoryHistory implements HistoryRepository {
  final List<LedgerEntry> entries;

  MemoryHistory(this.entries);

  @override
  Future<List<LedgerEntry>> list(HistoryFilter filter) async {
    var result = entries.where((entry) => !entry.isDeleted).toList();
    if (filter.search?.trim().isNotEmpty == true) {
      final query = filter.search!.trim().toLowerCase();
      result = result
          .where(
            (entry) =>
                (entry.notes ?? '').toLowerCase().contains(query) ||
                entry.amount.toString().contains(query),
          )
          .toList();
    }
    if (filter.type != null) {
      result = result.where((entry) => entry.type == filter.type).toList();
    }
    result.sort((a, b) => b.date.compareTo(a.date));
    return result;
  }

  @override
  Future<List<String>> persons() async => [];
}

class MemoryDeletion implements DeletionRepository {
  final List<DeletedItem> items = [];
  bool cleared = false;

  @override
  Future<void> clearAllData() async {
    cleared = true;
    items.clear();
  }

  @override
  Future<List<DeletedItem>> list() async => items;

  @override
  Future<void> permanentlyDelete(DeletedItem item) async {
    items.remove(item);
  }

  @override
  Future<void> purgeExpired() async {}

  @override
  Future<void> restore(DeletedItem item) async {
    items.remove(item);
  }
}

/// Restores entries into a [MemoryLedger], for Undo.
class LedgerUndo extends MemoryDeletion {
  LedgerUndo(this.ledger);

  final MemoryLedger ledger;

  @override
  Future<void> restore(DeletedItem item) async {
    final index = ledger.entries.indexWhere((entry) => entry.id == item.id);
    final old = ledger.entries[index];
    ledger.entries[index] = LedgerEntry(
      id: old.id,
      type: old.type,
      amount: old.amount,
      date: old.date,
      categoryId: old.categoryId,
    );
  }
}

class MemoryBackup implements BackupRepository {
  @override
  Future<Map<String, Object?>> exportData() async => {
    'format_version': 1,
    'app_identifier': 'fintrack',
  };

  @override
  Future<void> restoreData(Map<String, Object?> backup) async {}

  @override
  void validateData(Map<String, Object?> backup) {}
}

void main() {
  testWidgets('starts on Home and switches theme from the drawer', (
    tester,
  ) async {
    final settings = MemorySettings();
    final ledger = MemoryLedger();
    final categories = MemoryCategories();
    final dashboardLayout = MemoryDashboardLayout();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsRepositoryProvider.overrideWithValue(settings),
          notificationServiceProvider.overrideWithValue(
            NotificationService(settings),
          ),
          ledgerRepositoryProvider.overrideWithValue(ledger),
          categoryRepositoryProvider.overrideWithValue(categories),
          dashboardLayoutRepositoryProvider.overrideWithValue(dashboardLayout),
          dashboardProvider.overrideWith(
            (ref) async => const DashboardData(
              entries: [],
              flow: CashFlow(income: 0, expense: 0),
              todayExpense: 0,
              receivableOutstanding: 0,
              payableOutstanding: 0,
              savingsSaved: 0,
              recent: [],
              categoryNames: {},
            ),
          ),
        ],
        child: const FinTrackApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Today'), findsOneWidget);

    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    await scrollDrawerTo(tester, 'Settings');
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();

    expect(settings.values[themeModeKey], 'dark');
    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.themeMode, ThemeMode.dark);
  });

  testWidgets('selects chart details and saves dashboard visibility', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final layout = MemoryDashboardLayout();
    final now = DateTime.now();
    final dashboard = DashboardData(
      entries: [
        LedgerEntry(
          type: EntryType.expense,
          amount: 500,
          date: now,
          categoryId: 1,
        ),
        LedgerEntry(
          type: EntryType.expense,
          amount: 250,
          date: now,
          categoryId: 2,
        ),
      ],
      flow: const CashFlow(income: 0, expense: 750),
      todayExpense: 750,
      receivableOutstanding: 0,
      payableOutstanding: 0,
      savingsSaved: 0,
      recent: const [],
      categoryNames: const {1: 'Food & Dining', 2: 'Transport'},
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dashboardProvider.overrideWith((ref) async => dashboard),
          dashboardLayoutRepositoryProvider.overrideWithValue(layout),
        ],
        child: const MaterialApp(home: DashboardScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(PieChart), findsOneWidget);
    expect(find.byKey(const Key('dashboard-chart-detail')), findsNothing);
    final chart = tester.getRect(find.byType(PieChart));
    expect(
      chart.bottom,
      lessThanOrEqualTo(
        tester.view.physicalSize.height / tester.view.devicePixelRatio,
      ),
      reason: 'Chart bounds are $chart',
    );
    await tester.tapAt(Offset(chart.center.dx - 35, chart.center.dy + 65));
    await tester.pumpAndSettle();
    expect(find.text('Selected: Food & Dining'), findsOneWidget);

    final periodBefore = tester
        .widget<Text>(find.byKey(const Key('period-label')))
        .data;
    await tester.tap(find.byKey(const Key('period-label')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('This week'));
    await tester.pumpAndSettle();
    final periodAfter = tester
        .widget<Text>(find.byKey(const Key('period-label')))
        .data;
    expect(periodAfter, isNot(periodBefore));

    await tester.tap(find.byTooltip('Customize dashboard'));
    await tester.pumpAndSettle();
    final todaySwitch = find.descendant(
      of: find.widgetWithText(ListTile, 'Today'),
      matching: find.byType(Switch),
    );
    await tester.tap(todaySwitch);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final todayPreference = layout.preferences.singleWhere(
      (item) => item.section == DashboardSection.todayExpenses,
    );
    expect(todayPreference.isVisible, isFalse);
    expect(find.text('Expenses today'), findsNothing);
  });

  testWidgets('adds an expense from the drawer', (tester) async {
    final ledger = MemoryLedger();
    final categories = MemoryCategories();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ledgerRepositoryProvider.overrideWithValue(ledger),
          categoryRepositoryProvider.overrideWithValue(categories),
        ],
        child: const FinTrackApp(),
      ),
    );

    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Expenses'));
    await tester.tap(find.text('Expenses'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Add Expenses'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, '500');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(ledger.entries, hasLength(1));
    expect(ledger.entries.single.amount, 500);
    expect(find.text('₹500'), findsWidgets);
  });

  testWidgets('opens Receivables and creates a loan', (tester) async {
    final loans = MemoryLoans();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [loanRepositoryProvider.overrideWithValue(loans)],
        child: const FinTrackApp(),
      ),
    );

    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Receivables'));
    await tester.tap(find.text('Receivables'));
    await tester.pumpAndSettle();
    expect(find.text('No Receivables yet.'), findsOneWidget);

    await tester.tap(find.byTooltip('Add Receivables'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Person name'),
      'Asha',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Amount'),
      '1000',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(loans.receivables, hasLength(1));
    expect(loans.receivables.single.personName, 'Asha');
  });

  testWidgets('groups a person, adds on and settles in parts', (tester) async {
    final loans = MemoryLoans();
    await loans.add(
      LoanKind.receivable,
      personName: 'Asha',
      original: LedgerEntry(
        type: EntryType.moneyLent,
        amount: 1000,
        date: DateTime(2026, 12, 1),
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [loanRepositoryProvider.overrideWithValue(loans)],
        child: const FinTrackApp(),
      ),
    );
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Receivables'));
    await tester.tap(find.text('Receivables'));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add on'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'Amount'), '500');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(loans.receivables, hasLength(2));
    // One card for both amounts.
    expect(find.text('Asha'), findsOneWidget);
    expect(find.text('₹1,500'), findsWidgets);

    await tester.tap(find.text('Settle up'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Amount received'),
      '1200',
    );
    await tester.tap(find.text('Save payment'));
    await tester.pumpAndSettle();
    expect(find.text('₹300'), findsWidgets);

    await tester.tap(find.text('Asha'));
    await tester.pumpAndSettle();
    expect(find.text('Owes you'), findsOneWidget);
    expect(find.text('Received back'), findsOneWidget);
    expect(find.text('₹1,200'), findsOneWidget);
  });

  testWidgets('creates a savings goal', (tester) async {
    final savings = MemorySavings();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [savingsRepositoryProvider.overrideWithValue(savings)],
        child: const FinTrackApp(),
      ),
    );

    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Savings'));
    await tester.tap(find.text('Savings'));
    await tester.pumpAndSettle();
    expect(find.text('No savings goals yet.'), findsOneWidget);

    await tester.tap(find.byTooltip('Add savings goal'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Goal name'),
      'Emergency Fund',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Target amount'),
      '10000',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Opening saved amount'),
      '500',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(savings.goals, hasLength(1));
    expect(savings.goals.single.name, 'Emergency Fund');
  });

  testWidgets('searches history and clears the search', (tester) async {
    final history = MemoryHistory([
      LedgerEntry(
        type: EntryType.expense,
        amount: 500,
        date: DateTime(2026, 12, 27),
        categoryId: 1,
        notes: 'Office lunch',
      ),
    ]);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          historyRepositoryProvider.overrideWithValue(history),
          categoryRepositoryProvider.overrideWithValue(MemoryCategories()),
        ],
        child: const FinTrackApp(),
      ),
    );

    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('History'));
    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Expense'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'lunch');
    await tester.pumpAndSettle();
    expect(find.text('₹500'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'no match');
    await tester.pumpAndSettle();
    expect(find.text('No matching entries.'), findsOneWidget);

    await tester.tap(find.text('Clear'));
    await tester.pumpAndSettle();
    expect(find.text('₹500'), findsOneWidget);
  });

  testWidgets('opens Reports and shows report tabs', (tester) async {
    final ledger = MemoryLedger();
    final loans = MemoryLoans();
    final savings = MemorySavings();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ledgerRepositoryProvider.overrideWithValue(ledger),
          loanRepositoryProvider.overrideWithValue(loans),
          savingsRepositoryProvider.overrideWithValue(savings),
        ],
        child: const FinTrackApp(),
      ),
    );

    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Reports'));
    await tester.tap(find.text('Reports'));
    await tester.pumpAndSettle();

    expect(find.text('Expenses'), findsOneWidget);
    expect(find.text('Income vs expense'), findsOneWidget);
  });

  testWidgets('opens Backup and Restore from Settings', (tester) async {
    final settings = MemorySettings();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          backupRepositoryProvider.overrideWithValue(MemoryBackup()),
          settingsRepositoryProvider.overrideWithValue(settings),
          notificationServiceProvider.overrideWithValue(
            NotificationService(settings),
          ),
        ],
        child: const FinTrackApp(),
      ),
    );

    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    await scrollDrawerTo(tester, 'Settings');
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Backup and Restore'));
    await tester.tap(find.text('Backup and Restore'));
    await tester.pumpAndSettle();

    expect(find.text('Create and share backup'), findsOneWidget);
    expect(find.text('Restore from JSON'), findsOneWidget);
  });

  testWidgets('opens Recently Deleted from Settings', (tester) async {
    final deletion = MemoryDeletion();
    final settings = MemorySettings();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          deletionRepositoryProvider.overrideWithValue(deletion),
          settingsRepositoryProvider.overrideWithValue(settings),
          notificationServiceProvider.overrideWithValue(
            NotificationService(settings),
          ),
        ],
        child: const FinTrackApp(),
      ),
    );

    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    await scrollDrawerTo(tester, 'Settings');
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -500));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Recently Deleted'));
    await tester.pumpAndSettle();

    expect(find.text('Recently Deleted'), findsOneWidget);
    expect(find.text('No recently deleted items'), findsOneWidget);
  });

  testWidgets('deposit updates the list and warns about duplicates', (
    tester,
  ) async {
    final savings = MemorySavings();
    final goalId = await savings.add(
      name: 'Trip',
      targetAmount: 1000,
      openingSaved: 0,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [savingsRepositoryProvider.overrideWithValue(savings)],
        child: const FinTrackApp(),
      ),
    );
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Savings'));
    await tester.tap(find.text('Savings'));
    await tester.pumpAndSettle();
    expect(find.text('0% · Ongoing'), findsOneWidget);

    await tester.tap(find.text('Trip'));
    await tester.pumpAndSettle();
    Future<void> deposit() async {
      await tester.tap(find.text('Deposit'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), '500');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
    }

    await deposit();
    await deposit();
    expect(find.text('Possible duplicate'), findsOneWidget);
    await tester.tap(find.text('Save anyway'));
    await tester.pumpAndSettle();
    expect(await savings.history(goalId), hasLength(2));

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('100% · Completed'), findsOneWidget);
  });

  testWidgets('Home refreshes and an archived category can be edited', (
    tester,
  ) async {
    final ledger = MemoryLedger();
    final categories = MemoryCategories();
    final dashboardLayout = MemoryDashboardLayout();
    final oldId = await categories.create(name: 'Old', type: 'expense');
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ledgerRepositoryProvider.overrideWithValue(ledger),
          categoryRepositoryProvider.overrideWithValue(categories),
          dashboardLayoutRepositoryProvider.overrideWithValue(dashboardLayout),
          loanRepositoryProvider.overrideWithValue(MemoryLoans()),
          savingsRepositoryProvider.overrideWithValue(MemorySavings()),
        ],
        child: const FinTrackApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('₹750'), findsNothing);

    await ledger.add(
      LedgerEntry(
        type: EntryType.expense,
        amount: 750,
        date: DateTime.now(),
        categoryId: oldId,
      ),
    );
    await categories.archive(oldId);

    Future<void> open(String section) async {
      await tester.tap(find.byTooltip('Open navigation menu'));
      await tester.pumpAndSettle();
      final target = find.widgetWithText(NavigationDrawerDestination, section);
      await tester.ensureVisible(target);
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    await open('Expenses');
    await tester.tap(find.widgetWithText(EntryTile, 'Old'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Old'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await open('Home');
    expect(find.text('₹750'), findsWidgets);
  });

  testWidgets('confirms a due recurring entry from Home', (tester) async {
    final recurring = MemoryRecurring([
      RecurringRule(
        id: 1,
        type: EntryType.expense,
        amount: 9000,
        categoryId: 1,
        dayOfMonth: 1,
        nextDue: DateTime(2026, 1, 1),
        notes: 'House rent',
      ),
    ]);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ledgerRepositoryProvider.overrideWithValue(MemoryLedger()),
          categoryRepositoryProvider.overrideWithValue(MemoryCategories()),
          dashboardLayoutRepositoryProvider.overrideWithValue(
            MemoryDashboardLayout(),
          ),
          loanRepositoryProvider.overrideWithValue(MemoryLoans()),
          savingsRepositoryProvider.overrideWithValue(MemorySavings()),
          recurringRepositoryProvider.overrideWithValue(recurring),
        ],
        child: const FinTrackApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Due now'), findsOneWidget);
    expect(find.text('House rent'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();
    expect(recurring.posted, 9000);
    expect(find.text('Due now'), findsNothing);
  });

  testWidgets('steps back a month, deletes an entry and undoes it', (
    tester,
  ) async {
    final ledger = MemoryLedger();
    final now = DateTime.now();
    await ledger.add(
      LedgerEntry(
        type: EntryType.expense,
        amount: 321,
        date: DateTime(now.year, now.month - 1, 15),
        categoryId: 1,
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ledgerRepositoryProvider.overrideWithValue(ledger),
          categoryRepositoryProvider.overrideWithValue(MemoryCategories()),
          deletionRepositoryProvider.overrideWithValue(LedgerUndo(ledger)),
        ],
        child: const FinTrackApp(),
      ),
    );
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Expenses'));
    await tester.tap(find.text('Expenses'));
    await tester.pumpAndSettle();
    expect(find.text('No entries in this period.'), findsOneWidget);

    await tester.tap(find.byTooltip('Previous period'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(EntryTile));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Delete entry'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(ledger.entries.single.isDeleted, isTrue);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(ledger.entries.single.isDeleted, isFalse);
    expect(find.byType(EntryTile), findsOneWidget);
  });
}
