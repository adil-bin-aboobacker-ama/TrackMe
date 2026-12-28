import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/ledger_entry.dart';
import '../../data/models/loan.dart';
import '../../data/models/person_loans.dart';
import '../../data/repositories/loan_repository.dart';
import '../dashboard/dashboard_provider.dart';
import 'loan_controller.dart';
import 'loan_entry_editor.dart';
import 'settle_editor.dart';

String loanSectionTitle(LoanKind kind) =>
    kind == LoanKind.receivable ? 'Receivables' : 'Payables';

/// Reloads every view of the loans after a change.
void refreshLoans(WidgetRef ref, LoanKind kind) {
  ref.invalidate(
    kind == LoanKind.receivable
        ? receivableLoansProvider
        : payableLoansProvider,
  );
  ref.invalidate(personLoansProvider(kind));
  ref.invalidate(dashboardProvider);
}

/// For changes that can touch both lists.
void refreshAllLoans(WidgetRef ref) {
  refreshLoans(ref, LoanKind.receivable);
  refreshLoans(ref, LoanKind.payable);
}

/// Adds a new amount, or edits [initial]. A [personName] cannot be changed.
Future<void> openLoanEditor(
  BuildContext context,
  WidgetRef ref,
  LoanKind kind, {
  String? personName,
  Loan? initial,
}) async {
  final repository = ref.read(loanRepositoryProvider);
  final existing = await repository.list(kind);
  final other = await repository.list(
    kind == LoanKind.receivable ? LoanKind.payable : LoanKind.receivable,
  );
  // One spelling per person, newest first.
  final names = <String, String>{
    for (final loan in [...existing, ...other])
      PersonLoans.keyFor(loan.personName): loan.personName.trim(),
  }.values.toList().reversed.toList();
  if (!context.mounted) return;
  await Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => LoanEntryEditor(
        title: initial != null
            ? 'Edit amount'
            : personName != null
            ? 'Add on'
            : 'Add ${loanSectionTitle(kind)}',
        kind: kind,
        existingLoans: existing,
        knownNames: names,
        initial: initial,
        personName: personName,
        onSave: (name, LedgerEntry entry) async {
          try {
            if (initial == null) {
              await repository.add(kind, personName: name, original: entry);
            } else {
              await repository.update(
                kind,
                Loan(id: initial.id, personName: name, originalEntry: entry),
              );
            }
            return true;
          } catch (_) {
            return false;
          }
        },
      ),
    ),
  );
  if (context.mounted) refreshLoans(ref, kind);
}

Future<void> openSettle(
  BuildContext context,
  WidgetRef ref,
  LoanKind kind,
  PersonLoans person,
) async {
  final repository = ref.read(loanRepositoryProvider);
  await Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => SettleEditor(
        kind: kind,
        personName: person.name,
        outstanding: person.outstanding,
        onSave: (amount, date, writeOff) async {
          try {
            await repository.settle(
              kind,
              loanIds: person.loanIds,
              amount: amount,
              date: date,
              writeOff: writeOff,
              keepExtra: !writeOff,
            );
            return true;
          } catch (_) {
            return false;
          }
        },
      ),
    ),
  );
  if (context.mounted) refreshAllLoans(ref);
}

/// Returns the new name, or null if nothing was changed.
Future<String?> renamePerson(
  BuildContext context,
  WidgetRef ref,
  LoanKind kind,
  PersonLoans person,
) async {
  var name = person.name;
  final result = await showDialog<String>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: const Text('Rename person'),
      content: TextFormField(
        initialValue: name,
        autofocus: true,
        textCapitalization: TextCapitalization.words,
        onChanged: (value) => name = value,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialog),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialog, name.trim()),
          child: const Text('Rename'),
        ),
      ],
    ),
  );
  if (result == null || result.isEmpty || !context.mounted) return null;
  await ref
      .read(loanRepositoryProvider)
      .rename(kind, person.loanIds, result);
  if (context.mounted) refreshLoans(ref, kind);
  return result;
}

Future<bool> confirmDelete(
  BuildContext context,
  String title,
  String message,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    ) ??
    false;

Future<bool> deletePerson(
  BuildContext context,
  WidgetRef ref,
  LoanKind kind,
  PersonLoans person,
) async {
  final confirmed = await confirmDelete(
    context,
    'Delete ${person.name}?',
    'All amounts and payments for this person will be moved to Recently '
        'Deleted.',
  );
  if (!confirmed || !context.mounted) return false;
  final repository = ref.read(loanRepositoryProvider);
  for (final id in person.loanIds) {
    await repository.softDelete(kind, id);
  }
  if (context.mounted) refreshLoans(ref, kind);
  return true;
}
