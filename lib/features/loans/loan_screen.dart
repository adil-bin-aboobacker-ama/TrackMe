import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/date_codec.dart';
import '../../core/utils/money.dart';
import '../../data/models/calculations.dart';
import '../../data/models/ledger_entry.dart';
import '../../data/models/loan.dart';
import '../../data/repositories/loan_repository.dart';
import '../../shared/widgets/empty_state.dart';
import 'loan_entry_editor.dart';
import 'loan_controller.dart';
import 'repayment_editor.dart';

class LoanScreen extends ConsumerWidget {
  const LoanScreen({super.key, required this.kind});

  final LoanKind kind;

  String get title => kind == LoanKind.receivable ? 'Receivables' : 'Payables';

  AsyncValue<List<Loan>> _loans(WidgetRef ref) => kind == LoanKind.receivable
      ? ref.watch(receivableLoansProvider)
      : ref.watch(payableLoansProvider);

  Future<void> _openEditor(
    BuildContext context,
    WidgetRef ref,
    List<Loan> loans, {
    Loan? initial,
  }) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => LoanEntryEditor(
          title: initial == null ? 'Add $title' : 'Edit $title',
          kind: kind,
          existingLoans: loans,
          initial: initial,
          onSave: (personName, entry) async {
            if (initial == null) {
              return kind == LoanKind.receivable
                  ? ref
                        .read(receivableLoansProvider.notifier)
                        .add(personName, entry)
                  : ref
                        .read(payableLoansProvider.notifier)
                        .add(personName, entry);
            }
            final updated = Loan(
              id: initial.id,
              personName: personName,
              originalEntry: entry,
            );
            return kind == LoanKind.receivable
                ? ref.read(receivableLoansProvider.notifier).updateLoan(updated)
                : ref.read(payableLoansProvider.notifier).updateLoan(updated);
          },
        ),
      ),
    );
  }

  Future<void> _deleteLoan(
    BuildContext context,
    WidgetRef ref,
    Loan loan,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete loan?'),
        content: const Text(
          'The loan and its repayment history will be moved to Recently Deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final saved = kind == LoanKind.receivable
        ? await ref.read(receivableLoansProvider.notifier).delete(loan.id)
        : await ref.read(payableLoansProvider.notifier).delete(loan.id);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(saved ? 'Loan deleted' : 'Could not delete the loan'),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final loans = _loans(ref);
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          IconButton(
            tooltip: 'Add $title',
            icon: const Icon(Icons.add),
            onPressed: loans.value == null
                ? null
                : () => _openEditor(context, ref, loans.value!),
          ),
        ],
      ),
      body: loans.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) =>
            const Center(child: Text('Could not load loans')),
        data: (items) {
          if (items.isEmpty) {
            return EmptyState(
              icon: kind == LoanKind.receivable
                  ? Icons.call_received
                  : Icons.call_made,
              message: 'No $title yet.',
            );
          }
          return ListView.builder(
            itemCount: items.length,
            itemBuilder: (context, index) {
              final loan = items[index];
              return Card(
                child: ListTile(
                  title: Text(loan.personName),
                  subtitle: FutureBuilder<List<LedgerEntry>>(
                    future: ref
                        .read(loanRepositoryProvider)
                        .repayments(kind, loan.id),
                    builder: (context, snapshot) {
                      final repaid = LoanBalance.from(
                        loan.original,
                        snapshot.data ?? const <LedgerEntry>[],
                      ).repaid;
                      final balance = LoanBalance.from(
                        loan.original,
                        snapshot.data ?? const <LedgerEntry>[],
                      );
                      return Text(
                        'Original ${Money.format(loan.original)}'
                        '  -  Repaid ${Money.format(repaid)}'
                        '  -  Outstanding ${Money.format(balance.outstanding)}',
                      );
                    },
                  ),
                  trailing: PopupMenuButton<String>(
                    onSelected: (value) {
                      if (value == 'edit') {
                        _openEditor(context, ref, items, initial: loan);
                      } else if (value == 'delete') {
                        _deleteLoan(context, ref, loan);
                      } else if (value == 'view') {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) =>
                                LoanDetailScreen(kind: kind, loan: loan),
                          ),
                        );
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'view', child: Text('View')),
                      PopupMenuItem(value: 'edit', child: Text('Edit')),
                      PopupMenuItem(value: 'delete', child: Text('Delete')),
                    ],
                  ),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => LoanDetailScreen(kind: kind, loan: loan),
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class LoanDetailScreen extends ConsumerStatefulWidget {
  const LoanDetailScreen({super.key, required this.kind, required this.loan});

  final LoanKind kind;
  final Loan loan;

  @override
  ConsumerState<LoanDetailScreen> createState() => _LoanDetailScreenState();
}

class _LoanDetailScreenState extends ConsumerState<LoanDetailScreen> {
  late Future<List<LedgerEntry>> _repayments;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    _repayments = ref
        .read(loanRepositoryProvider)
        .repayments(widget.kind, widget.loan.id);
  }

  Future<void> _openRepayment({
    LedgerEntry? initial,
    required int outstanding,
  }) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => RepaymentEditor(
          loanId: widget.loan.id,
          kind: widget.kind,
          outstanding: initial == null
              ? outstanding
              : outstanding + initial.amount,
          initial: initial,
          onSave: (repayment) async {
            if (initial == null) {
              try {
                await ref
                    .read(loanRepositoryProvider)
                    .addRepayment(
                      widget.kind,
                      loanId: widget.loan.id,
                      repayment: repayment,
                    );
                return true;
              } catch (_) {
                return false;
              }
            }
            try {
              await ref
                  .read(loanRepositoryProvider)
                  .updateRepayment(widget.kind, repayment);
              return true;
            } catch (_) {
              return false;
            }
          },
        ),
      ),
    );
    setState(_reload);
  }

  Future<void> _deleteRepayment(LedgerEntry repayment) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete repayment?'),
        content: const Text('This repayment will be removed from the balance.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await ref
        .read(loanRepositoryProvider)
        .deleteRepayment(widget.kind, repayment.id!);
    setState(_reload);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.loan.personName)),
      body: FutureBuilder<List<LedgerEntry>>(
        future: _repayments,
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final repayments = snapshot.data!;
          final balance = LoanBalance.from(widget.loan.original, repayments);
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Original: ${Money.format(balance.original)}',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      Text('Repaid: ${Money.format(balance.repaid)}'),
                      Text('Outstanding: ${Money.format(balance.outstanding)}'),
                      Text(
                        'Status: ${switch (balance.status) {
                          RepaymentStatus.pending => 'Pending',
                          RepaymentStatus.partiallyPaid => 'Partially Paid',
                          RepaymentStatus.fullySettled => 'Fully Settled',
                        }}',
                      ),
                      if (widget.loan.notes?.isNotEmpty == true) ...[
                        const SizedBox(height: 8),
                        Text(widget.loan.notes!),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: balance.outstanding <= 0
                    ? null
                    : () => _openRepayment(outstanding: balance.outstanding),
                icon: const Icon(Icons.add),
                label: const Text('Repayment'),
              ),
              const SizedBox(height: 8),
              for (final repayment in repayments)
                Card(
                  child: ListTile(
                    title: Text(Money.format(repayment.amount)),
                    subtitle: Text(DateCodec.display(repayment.date)),
                    trailing: PopupMenuButton<String>(
                      onSelected: (value) {
                        if (value == 'edit') {
                          _openRepayment(
                            initial: repayment,
                            outstanding: balance.outstanding,
                          );
                        } else if (value == 'delete') {
                          _deleteRepayment(repayment);
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'edit', child: Text('Edit')),
                        PopupMenuItem(value: 'delete', child: Text('Delete')),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
