import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/date_codec.dart';
import '../../core/utils/money.dart';
import '../../data/models/loan.dart';
import '../../data/models/person_loans.dart';
import '../../shared/widgets/empty_state.dart';
import '../../shared/widgets/ui.dart';
import 'loan_controller.dart';
import 'person_actions.dart';
import 'person_screen.dart';

class LoanScreen extends ConsumerWidget {
  const LoanScreen({super.key, required this.kind});

  final LoanKind kind;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final title = loanSectionTitle(kind);
    final people = ref.watch(personLoansProvider(kind));
    return Scaffold(
      appBar: AppBar(leading: const AppMenuButton(), title: Text(title)),
      floatingActionButton: AddButton(
        tooltip: 'Add $title',
        onPressed: () => openLoanEditor(context, ref, kind),
      ),
      body: people.when(
        skipLoadingOnReload: true,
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
          return ListView(
            padding: const EdgeInsets.only(bottom: AddButton.clearance),
            children: [
              HeroCard(
                child: HeroAmount(
                  label: kind == LoanKind.receivable
                      ? 'Still to receive'
                      : 'Still to pay',
                  value: Money.sum(items.map((p) => p.outstanding)),
                ),
              ),
              for (final person in items)
                _PersonCard(kind: kind, person: person),
            ],
          );
        },
      ),
    );
  }
}

class _PersonCard extends ConsumerWidget {
  const _PersonCard({required this.kind, required this.person});

  final LoanKind kind;
  final PersonLoans person;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final settled = person.outstanding == 0;
    final count = person.loans.length;
    return Card(
      child: InkWell(
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) =>
                PersonScreen(kind: kind, personKey: person.key),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 4, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      person.name,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  Text(
                    settled ? 'Settled' : Money.format(person.outstanding),
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: settled
                          ? muted
                          : kind == LoanKind.receivable
                          ? positiveColor(context)
                          : owedColor(context),
                    ),
                  ),
                  PopupMenuButton<String>(
                    onSelected: (value) {
                      switch (value) {
                        case 'add':
                          openLoanEditor(
                            context,
                            ref,
                            kind,
                            personName: person.name,
                          );
                        case 'rename':
                          renamePerson(context, ref, kind, person);
                        case 'delete':
                          deletePerson(context, ref, kind, person);
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'add', child: Text('Add on')),
                      PopupMenuItem(value: 'rename', child: Text('Rename')),
                      PopupMenuItem(value: 'delete', child: Text('Delete')),
                    ],
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ProgressBar(
                      value: person.original <= 0
                          ? 0
                          : person.repaid / person.original,
                      height: 8,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Repaid ${Money.format(person.repaid - person.writtenOff)} '
                      'of ${Money.format(person.original)} · '
                      '${person.writtenOff > 0 ? '${Money.format(person.writtenOff)} written off · ' : ''}'
                      '$count ${count == 1 ? 'entry' : 'entries'} · '
                      '${DateCodec.display(person.latest)}',
                      style: TextStyle(fontSize: 12, color: muted),
                    ),
                    if (!settled)
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton.icon(
                          onPressed: () =>
                              openSettle(context, ref, kind, person),
                          icon: const Icon(Icons.done_all, size: 18),
                          label: const Text('Settle up'),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
