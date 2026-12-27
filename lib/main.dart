import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/database/app_database.dart';
import 'data/repositories/loan_repository.dart';
import 'data/repositories/category_repository.dart';
import 'data/repositories/ledger_repository.dart';
import 'data/repositories/settings_repository.dart';
import 'data/repositories/savings_repository.dart';
import 'data/repositories/history_repository.dart';
import 'data/repositories/deletion_repository.dart';
import 'features/settings/theme_controller.dart';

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
    await deletion.purgeExpired();
    final theme = themeModeFromName(await settings.read(themeModeKey));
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
