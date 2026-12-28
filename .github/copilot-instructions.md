# FinTrack: project instructions

FinTrack (repository `TrackMe`) is an offline personal finance app for Android.
Read this before changing code. If the code and this file disagree, say so
instead of guessing, and update this file when behaviour changes.

## Stack and limits

- Flutter and Dart (SDK ^3.8), Android only, `minSdk = 29` (Android 10)
- SQLite with `sqflite`, state with Riverpod 3 (`Notifier`, `Provider`)
- `intl` for dates; tests use `flutter_test` and `sqflite_common_ffi`
- Planned packages: `fl_chart`, `flutter_local_notifications`, `file_picker`,
  `share_plus`, `shared_preferences` (only if the database will not do)
- Fully offline: no backend, cloud, login, app lock or database encryption
- English only. No onboarding screen, bottom navigation or floating action
  buttons

## Current status

Built:
- Themes (saved) and navigation drawer
- Database schema v1, calculations and validation
- Expenses and income, with category management
- Receivables and payables, with repayments
- Savings goals, with deposits, withdrawals and history
- Home dashboard with selectable periods, interactive category chart and
  saved section order and visibility
- History, Reports, Recently Deleted, Clear All Data, notifications, backup
  and restore, and Android app icon
- Unit, database and widget tests; GitHub Actions build

No major feature modules are known to be unbuilt. Individual requirements
below still need review against the implementation.

Built features have not yet been reviewed against every requirement below.

## Code layout

```
lib/main.dart, app.dart   startup and MaterialApp
lib/core/                 constants, database, theme, utils, validation
lib/data/models/          LedgerEntry and pure calculations
lib/data/repositories/    database access
lib/features/<name>/      screens and state per feature
lib/shared/widgets/       reusable widgets
```

Keep database calls and financial calculations out of widgets. Widgets use
Riverpod providers, providers use repositories, repositories use the database.
Register a repository as a provider and override it in `main.dart` and tests.

## Money and dates

- Amounts are positive whole rupees stored as `int`. Never use `double` for
  money, and never accept paise.
- Format with `Money.format` (Indian grouping, ₹1,00,000). Total with
  `Money.add` / `Money.sum`. Parse input with `Validators.parseAmount`.
- Entry dates are local wall-clock text (`DateCodec.encode`); display as
  DD-MM-YYYY. `created_at`, `updated_at`, `deleted_at` are epoch milliseconds.
- Default to the current date and time, allow editing, reject future values
  (`Validators.notFuture`) for every kind of entry.
- Weeks run Monday to Sunday. Use `DateRange` (end is exclusive).

## Accounting rules (do not change)

| Activity | Entry type | Counts as |
|---|---|---|
| Income received | `income` | income |
| Money borrowed | `money_borrowed` | income |
| Repayment received | `receivable_repayment` | income |
| Expense paid | `expense` | expense |
| Money lent | `money_lent` | expense |
| Repayment made | `payable_repayment` | expense |
| Savings deposit | `savings_deposit` | transfer, neither |
| Savings withdrawal | `savings_withdrawal` | transfer, neither |

- Each cash movement is one row in `transactions`, counted exactly once.
- Never calculate or show a bank balance, net worth or net position.
- Dashboard and reports must use the same calculation functions.

## Database

- `transactions` is the only ledger. `receivables` and `payables` hold the
  person's name; their amount, date and notes are on the linked `money_lent` /
  `money_borrowed` row (exactly one per loan).
- Outstanding balances and savings totals are calculated, never stored.
- Only `income` and `expense` rows have a category.
- Other tables: `categories`, `savings_goals`, `app_settings`,
  `dashboard_settings`.
- Schema changes: add a step in `AppDatabase._migrate` and raise
  `schemaVersion`. Never edit an already released step.
- Use a database transaction for any change that touches several rows.
- `LedgerEntry.toMap()` sets `created_at` to now, so an update must keep the
  original `created_at`.

## Feature requirements

### Expenses and income
- Fields: amount, category, date and time (all required), notes (optional)
- Add, view, edit, delete
- Users create, rename and delete custom categories. Default categories cannot
  be deleted. Deleting a category that has entries must offer to reassign them
  or archive the category; never lose entries.

### Receivables and payables
- Fields: person's name, amount, date (required), notes; no due date
- Partial and multiple repayments (amount and date, no notes)
- Show original, repaid, outstanding, history and status: Pending, Partially
  Paid, Fully Settled
- Block repayments above the outstanding amount (`LoanBalance.canRepay`);
  mistakes are fixed by editing the loan or an earlier repayment. Validate
  edits so repaid never exceeds the original.

### Savings goals
- Fields: name, target amount, current saved amount, optional target date
- Deposit, withdraw, edit, delete; show progress, remaining, completed/ongoing
- Withdrawals may exceed the balance; show negative balances clearly
- An opening saved amount is recorded as an opening deposit
- Deposits and withdrawals have a history that can be edited and deleted

### History and search
- One newest-first list of all eight entry types
- Filters: date range, month, year, category, person, type
- Search notes, categories, person and amount; offer a clear reset

### Reports
- Daily, weekly and monthly expenses; monthly income vs expense; category
  breakdown; monthly savings progress; outstanding receivables and payables;
  yearly summary
- No PDF or Excel export

### Home dashboard (start screen)
- Today's expenses, month income, month expenses, receivables, payables,
  savings progress, recent transactions, category chart
- Current month by default, period can be changed
- Sections can be reordered, hidden and restored; the layout is saved
- Tapping a chart segment or point shows its details

### Deleting
- Confirm every individual delete
- Soft delete with `deleted_at`; Recently Deleted (under Settings) keeps items
  30 days, shows days left, restores or permanently deletes
- Purge expired items at startup and when opening Recently Deleted
- Deleting a loan or goal also soft deletes its history; restoring brings back
  what was deleted with it
- Calculations ignore deleted rows

### Clear All Data (Settings)
- Strong warning and confirmation
- Permanently removes all records, histories, deleted items and custom
  categories; keeps defaults and preferences (theme, layout, notifications)

### Duplicate warning
- Same amount, date and category (person for loans). Warn, let the user
  continue (`isPotentialDuplicate`)

### Notifications
- Local only, each can be turned on or off, handle Android 13+ permission and
  reschedule after restart
- Expense reminder daily at 9:00 PM
- Monthly summary at 8:00 PM on the last day of the month; opens the report

### Backup and restore
- Manual JSON with format version, app identifier, creation time, schema
  version, all records (including deleted), categories and settings, keeping IDs
- Before restoring, validate JSON, identifier, version, fields, types, amounts,
  dates, IDs and relationships; warn and confirm
- Restore replaces everything inside one database transaction

## Design

Premium fintech look: indigo primary, violet accent (`AppTheme`), rounded
cards, subtle shadows and animations, clear empty (`EmptyState`), loading,
success and error states. Theme colours only, so dark mode keeps working.

## Working rules

- Before finishing a change run `flutter analyze` and `flutter test`
- Add unit tests for calculations and widget tests for new user flows; tests
  never touch real user data
- No dummy values, hardcoded report figures or TODOs in core features
- Handle database errors without crashing
- Make one small feature at a time and do not rewrite unrelated files

## Suggested order

1. Expenses, income and categories
2. Receivables and payables
3. Savings goals
4. History, search and filters
5. Dashboard and reports
6. Recently Deleted and Clear All Data
7. Backup and restore, notifications, app icon

## Changes agreed after the original spec
These override anything above.
- A round "+" button at the bottom right adds entries on list screens.
- List headings show Today, Yesterday, then "26 Dec"; other dates stay DD-MM-YYYY.
- Home, Expenses and Income share one period control (lib/shared/period).
- Receivables and payables are grouped by person name. Each amount is still its
  own loan row; "Settle up" splits one payment over them, oldest first.
- The in-app title is written FIN₹TRACK.
- A repayment with written_off = 1 forgives a debt: it lowers the balance but is
  not income or expense (schema version 2; version 1 backups still restore).
- Settle up may exceed the balance; the extra becomes a loan the other way.
- The same person in Receivables and Payables is linked on screen, never netted.
- A payment split over several loans shows as one entry (mergePaymentParts).
- Recurring entries (monthly expense or income) are templates in the recurring
  table; nothing is recorded until the user confirms (schema version 3).
- Weekly automatic backup writes to a user-picked folder through the
  fintrack/folder channel in MainActivity.kt, only while the app is in use.
  Settings keys starting "backup." are never included in backups.
