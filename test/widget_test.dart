import 'package:fintrack/app.dart';
import 'package:fintrack/data/models/ledger_entry.dart';
import 'package:fintrack/data/models/loan.dart';
import 'package:fintrack/data/repositories/loan_repository.dart';
import 'package:fintrack/data/repositories/settings_repository.dart';
import 'package:fintrack/features/settings/theme_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class MemorySettings implements SettingsRepository {
  final Map<String, String> values = {};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;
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

void main() {
  testWidgets('starts on Home and switches theme from the drawer', (
    tester,
  ) async {
    final settings = MemorySettings();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [settingsRepositoryProvider.overrideWithValue(settings)],
        child: const FinTrackApp(),
      ),
    );
    expect(find.text('Home is not built yet.'), findsOneWidget);

    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Settings'));
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();

    expect(settings.values[themeModeKey], 'dark');
    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.themeMode, ThemeMode.dark);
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
}
