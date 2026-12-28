import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/date_codec.dart';
import '../../core/utils/money.dart';
import '../../data/models/ledger_entry.dart';
import '../../data/models/loan.dart';
import '../../data/models/person_loans.dart';
import '../../data/repositories/loan_repository.dart';
import '../../shared/widgets/ui.dart';
import 'loan_controller.dart';
import 'person_actions.dart';
import 'repayment_editor.dart';

/// One person's amounts and payments, newest first.
class PersonScreen extends ConsumerStatefulWidget {
  const PersonScreen({super.key, required this.kind, required this.personKey});

  final LoanKind kind;
  final String personKey;

  @override
  ConsumerState<PersonScreen> createState() => _PersonScreenState();
}

/// An amount lent or borrowed ([loan] set), or one payment, which may be split
/// into several [parts].
class _Row {
  _Row.amount(Loan this.loan) : parts = const [];
  _Row.payment(this.parts) : loan = null;

  final Loan? loan;
  final List<LedgerEntry> parts;

  DateTime get date => loan?.date ?? parts.first.date;
  int get amount => loan?.original ?? Money.sum(parts.map((p) => p.amount));
}

class _PersonScreenState extends ConsumerState<PersonScreen> {
  late String _key = widget.personKey;

  LoanKind get kind => widget.kind;

  List<_Row> _rows(PersonLoans person) {
    final payments = <(int, int), List<LedgerEntry>>{};
    for (final list in person.repayments.values) {
      for (final entry in list) {
        final id = (
          // Without a timestamp the payment stands on its own.
          entry.createdAt?.millisecondsSinceEpoch ?? -(entry.id ?? 0),
          entry.date.millisecondsSinceEpoch,
        );
        payments.putIfAbsent(id, () => []).add(entry);
      }
    }
    return [
      for (final loan in person.loans) _Row.amount(loan),
      for (final parts in payments.values) _Row.payment(parts),
    ]..sort((a, b) => b.date.compareTo(a.date));
  }

  Future<void> _editAmount(PersonLoans person, Loan loan) => openLoanEditor(
    context,
    ref,
    kind,
    personName: person.name,
    initial: loan,
  );

  Future<void> _deleteAmount(Loan loan) async {
    final confirmed = await confirmDelete(
      context,
      'Delete amount?',
      'This amount and the payments made against it will be moved to '
          'Recently Deleted.',
    );
    if (!confirmed || !mounted) return;
    await ref.read(loanRepositoryProvider).softDelete(kind, loan.id);
    if (mounted) refreshLoans(ref, kind);
  }

  Future<void> _editPayment(PersonLoans person, LedgerEntry payment) async {
    final repository = ref.read(loanRepositoryProvider);
    final loanId = payment.receivableId ?? payment.payableId!;
    final loan = person.loans.firstWhere((l) => l.id == loanId);
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => RepaymentEditor(
          loanId: loanId,
          kind: kind,
          outstanding:
              person.balanceOf(loan).outstanding + payment.amount,
          initial: payment,
          onSave: (value) async {
            try {
              await repository.updateRepayment(kind, value);
              return true;
            } catch (_) {
              return false;
            }
          },
        ),
      ),
    );
    if (mounted) refreshLoans(ref, kind);
  }

  Future<void> _deletePayment(List<LedgerEntry> parts) async {
    final confirmed = await confirmDelete(
      context,
      'Delete payment?',
      'This payment will be removed from the balance.',
    );
    if (!confirmed || !mounted) return;
    final repository = ref.read(loanRepositoryProvider);
    for (final part in parts) {
      await repository.deleteRepayment(kind, part.id!);
    }
    if (mounted) refreshLoans(ref, kind);
  }

  @override
  Widget build(BuildContext context) {
    final people = ref.watch(personLoansProvider(kind));
    PersonLoans? person;
    for (final item in people.value ?? const <PersonLoans>[]) {
      if (item.key == _key) person = item;
    }
    if (person == null) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(
          child: people.isLoading
              ? const CircularProgressIndicator()
              : const Text('Nothing left for this person'),
        ),
      );
    }
    final current = person;
    final receivable = kind == LoanKind.receivable;
    return Scaffold(
      appBar: AppBar(
        title: Text(current.name),
        actions: [
          IconButton(
            tooltip: 'Rename',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () async {
              final name = await renamePerson(context, ref, kind, current);
              if (name != null && mounted) {
                setState(() => _key = PersonLoans.keyFor(name));
              }
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          HeroCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                HeroAmount(
                  label: receivable ? 'Owes you' : 'You owe',
                  value: current.outstanding,
                ),
                const SizedBox(height: 12),
                ProgressBar(
                  value: current.original <= 0
                      ? 0
                      : current.repaid / current.original,
                  color: const Color(0xFF64FFDA),
                ),
                const SizedBox(height: 10),
                Text(
                  '${receivable ? 'Lent' : 'Borrowed'}: '
                  '${Money.format(current.original)}',
                ),
                Text('Repaid: ${Money.format(current.repaid)}'),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => openLoanEditor(
                      context,
                      ref,
                      kind,
                      personName: current.name,
                    ),
                    icon: const Icon(Icons.add),
                    label: const Text('Add on'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: current.outstanding == 0
                        ? null
                        : () => openSettle(context, ref, kind, current),
                    icon: const Icon(Icons.done_all),
                    label: const Text('Settle up'),
                  ),
                ),
              ],
            ),
          ),
          for (final row in _rows(current)) _tile(context, current, row),
        ],
      ),
    );
  }

  Widget _tile(BuildContext context, PersonLoans person, _Row row) {
    final receivable = kind == LoanKind.receivable;
    final loan = row.loan;
    final date = DateCodec.display(row.date);
    final String subtitle;
    if (loan == null) {
      subtitle = date;
    } else {
      final open = person.balanceOf(loan).outstanding;
      subtitle = [
        date,
        open == 0 ? 'settled' : '${Money.format(open)} left',
        if (loan.notes?.isNotEmpty == true) loan.notes!,
      ].join(' · ');
    }
    // A split payment has no single amount to edit; delete and record again.
    final editable = loan != null || row.parts.length == 1;
    void edit() => loan != null
        ? _editAmount(person, loan)
        : _editPayment(person, row.parts.single);
    return EntryTile(
      icon: loan == null
          ? Icons.done_all
          : receivable
          ? Icons.call_made
          : Icons.call_received,
      title: loan != null
          ? (receivable ? 'Lent' : 'Borrowed')
          : (receivable ? 'Received back' : 'Paid back'),
      subtitle: subtitle,
      amount: Money.format(row.amount),
      amountColor: loan == null ? positiveColor(context) : null,
      menu: PopupMenuButton<String>(
        onSelected: (value) {
          if (value == 'edit') {
            edit();
          } else if (loan != null) {
            _deleteAmount(loan);
          } else {
            _deletePayment(row.parts);
          }
        },
        itemBuilder: (_) => [
          if (editable)
            const PopupMenuItem(value: 'edit', child: Text('Edit')),
          const PopupMenuItem(value: 'delete', child: Text('Delete')),
        ],
      ),
    );
  }
}
