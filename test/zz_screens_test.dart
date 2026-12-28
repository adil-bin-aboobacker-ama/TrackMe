import 'dart:io';

import 'package:fintrack/app.dart';
import 'package:fintrack/core/notifications/notification_service.dart';
import 'package:fintrack/data/models/ledger_entry.dart';
import 'package:fintrack/data/models/loan.dart';
import 'package:fintrack/data/repositories/category_repository.dart';
import 'package:fintrack/data/repositories/dashboard_layout_repository.dart';
import 'package:fintrack/data/repositories/ledger_repository.dart';
import 'package:fintrack/data/repositories/loan_repository.dart';
import 'package:fintrack/data/repositories/savings_repository.dart';
import 'package:fintrack/features/settings/theme_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'widget_test.dart' as w;

Future<void> font(String family, List<String> paths) async {
  final loader = FontLoader(family);
  for (final p in paths) {
    loader.addFont(
      Future.value(ByteData.sublistView(File(p).readAsBytesSync())),
    );
  }
  await loader.load();
}

void main() {
  testWidgets('screenshots', (tester) async {
    await tester.runAsync(() async {
      await font('PlusJakartaSans', [
        for (final s in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold'])
          'assets/fonts/PlusJakartaSans-$s.ttf',
      ]);
      await font('MaterialIcons', [
        '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
      ]);
    });
    tester.view.physicalSize = const Size(585, 1350);
    tester.view.devicePixelRatio = 1.5;
    addTearDown(tester.view.reset);

    final ledger = w.MemoryLedger();
    final categories = w.MemoryCategories();
    final ids = [1];
    for (final n in ['Rent', 'Transportation / Fuel', 'Bills & Utilities']) {
      ids.add(await categories.create(name: n, type: 'expense'));
    }
    final salary = await categories.create(name: 'Salary', type: 'income');
    final now = DateTime.now();
    for (final (type, amount, category) in [
      (EntryType.expense, 240, ids[0]),
      (EntryType.expense, 6200, ids[0]),
      (EntryType.expense, 12000, ids[1]),
      (EntryType.expense, 4000, ids[2]),
      (EntryType.expense, 3500, ids[3]),
      (EntryType.income, 52000, salary),
    ]) {
      await ledger.add(
        LedgerEntry(type: type, amount: amount, date: now, categoryId: category),
      );
    }
    final loans = w.MemoryLoans();
    await loans.add(
      LoanKind.receivable,
      personName: 'Sample name',
      original: LedgerEntry(type: EntryType.moneyLent, amount: 6000, date: now),
    );
    final savings = w.MemorySavings();
    await savings.add(
      name: 'Emergency fund',
      targetAmount: 50000,
      openingSaved: 30000,
    );
    await savings.add(name: 'New phone', targetAmount: 30000, openingSaved: 15000);
    final settings = w.MemorySettings();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsRepositoryProvider.overrideWithValue(settings),
          notificationServiceProvider.overrideWithValue(
            NotificationService(settings),
          ),
          ledgerRepositoryProvider.overrideWithValue(ledger),
          categoryRepositoryProvider.overrideWithValue(categories),
          dashboardLayoutRepositoryProvider.overrideWithValue(
            w.MemoryDashboardLayout(),
          ),
          loanRepositoryProvider.overrideWithValue(loans),
          savingsRepositoryProvider.overrideWithValue(savings),
        ],
        child: const FinTrackApp(),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> shot(String name) => expectLater(
      find.byType(FinTrackApp),
      matchesGoldenFile('shots/$name.png'),
    );
    await shot('1home');
    Future<void> open(String section) async {
      await tester.tap(find.byTooltip('Open navigation menu'));
      await tester.pumpAndSettle();
      final target = find.widgetWithText(NavigationDrawerDestination, section);
      await tester.ensureVisible(target);
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    await open('Expenses');
    await shot('2expenses');
    await open('Savings');
    await shot('3savings');
    await open('Receivables');
    await shot('4receivables');
  });
}
