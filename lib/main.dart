import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/backup/auto_backup.dart';
import 'core/database/app_database.dart';
import 'data/repositories/loan_repository.dart';
import 'data/repositories/category_repository.dart';
import 'data/repositories/ledger_repository.dart';
import 'data/repositories/settings_repository.dart';
import 'data/repositories/savings_repository.dart';
import 'data/repositories/history_repository.dart';
import 'data/repositories/deletion_repository.dart';
import 'data/repositories/backup_repository.dart';
import 'data/repositories/dashboard_layout_repository.dart';
import 'data/repositories/recurring_repository.dart';
import 'core/notifications/notification_service.dart';
import 'features/settings/theme_controller.dart';

/// Held so the weekly backup is also checked when returning to the app.
AppLifecycleListener? _resumeListener;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    final db = await AppDatabase.open();
    final settings = SqliteSettingsRepository(db);
    final loans = SqliteLoanRepository(db);
    final ledger = SqliteLedgerRepository(db);
    final categories = SqliteCategoryRepository(db);
    final savings = SqliteSavingsRepository(db);
    final history = SqliteHistoryRepository(db);
    final deletion = SqliteDeletionRepository(db);
    final backup = SqliteBackupRepository(db);
    final dashboardLayout = SqliteDashboardLayoutRepository(db);
    final recurring = SqliteRecurringRepository(db);
    final autoBackup = AutoBackup(settings, backup, AndroidFolderAccess());
    final notifications = NotificationService(settings);
    try {
      await notifications.initialize();
      await notifications.reschedule();
    } catch (error, stack) {
      // A reminder problem must not stop the app from opening.
      FlutterError.reportError(
        FlutterErrorDetails(exception: error, stack: stack),
      );
    }
    await deletion.purgeExpired();
    final theme = themeModeFromName(await settings.read(themeModeKey));
    // Not awaited: saving a backup must not delay opening the app.
    unawaited(autoBackup.runIfDue());
    _resumeListener ??= AppLifecycleListener(
      onResume: () => unawaited(autoBackup.runIfDue()),
    );
    runApp(
      ProviderScope(
        overrides: [
          settingsRepositoryProvider.overrideWithValue(settings),
          loanRepositoryProvider.overrideWithValue(loans),
          ledgerRepositoryProvider.overrideWithValue(ledger),
          categoryRepositoryProvider.overrideWithValue(categories),
          savingsRepositoryProvider.overrideWithValue(savings),
          historyRepositoryProvider.overrideWithValue(history),
          deletionRepositoryProvider.overrideWithValue(deletion),
          backupRepositoryProvider.overrideWithValue(backup),
          dashboardLayoutRepositoryProvider.overrideWithValue(dashboardLayout),
          notificationServiceProvider.overrideWithValue(notifications),
          recurringRepositoryProvider.overrideWithValue(recurring),
          autoBackupProvider.overrideWithValue(autoBackup),
          initialThemeModeProvider.overrideWithValue(theme),
        ],
        child: const FinTrackApp(),
      ),
    );
  } catch (error, stack) {
    FlutterError.reportError(
      FlutterErrorDetails(exception: error, stack: stack),
    );
    runApp(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: Text(
                'FinTrack could not open its data. '
                'Close the app and try again.',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
