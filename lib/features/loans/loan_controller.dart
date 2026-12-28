import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/ledger_entry.dart';
import '../../data/models/loan.dart';
import '../../data/models/person_loans.dart';
import '../../data/repositories/loan_repository.dart';

/// Loans grouped by person, with their repayments.
final personLoansProvider = FutureProvider.autoDispose
    .family<List<PersonLoans>, LoanKind>((ref, kind) async {
      final loans = await ref.watch(
        (kind == LoanKind.receivable
                ? receivableLoansProvider
                : payableLoansProvider)
            .future,
      );
      final repository = ref.read(loanRepositoryProvider);
      return PersonLoans.group(loans, {
        for (final loan in loans)
          loan.id: await repository.repayments(kind, loan.id),
      });
    });

final receivableLoansProvider =
    AsyncNotifierProvider.autoDispose<ReceivableLoansController, List<Loan>>(
      ReceivableLoansController.new,
    );

final payableLoansProvider =
    AsyncNotifierProvider.autoDispose<PayableLoansController, List<Loan>>(
      PayableLoansController.new,
    );

class ReceivableLoansController extends AsyncNotifier<List<Loan>> {
  @override
  Future<List<Loan>> build() =>
      ref.read(loanRepositoryProvider).list(LoanKind.receivable);

  Future<bool> add(String personName, LedgerEntry original) async {
    try {
      await ref
          .read(loanRepositoryProvider)
          .add(LoanKind.receivable, personName: personName, original: original);
      await refresh();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> updateLoan(Loan loan) async {
    try {
      await ref.read(loanRepositoryProvider).update(LoanKind.receivable, loan);
      await refresh();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> delete(int loanId) async {
    try {
      await ref
          .read(loanRepositoryProvider)
          .softDelete(LoanKind.receivable, loanId);
      await refresh();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> refresh() async {
    state = AsyncData(
      await ref.read(loanRepositoryProvider).list(LoanKind.receivable),
    );
  }
}

class PayableLoansController extends AsyncNotifier<List<Loan>> {
  @override
  Future<List<Loan>> build() =>
      ref.read(loanRepositoryProvider).list(LoanKind.payable);

  Future<bool> add(String personName, LedgerEntry original) async {
    try {
      await ref
          .read(loanRepositoryProvider)
          .add(LoanKind.payable, personName: personName, original: original);
      await refresh();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> updateLoan(Loan loan) async {
    try {
      await ref.read(loanRepositoryProvider).update(LoanKind.payable, loan);
      await refresh();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> delete(int loanId) async {
    try {
      await ref
          .read(loanRepositoryProvider)
          .softDelete(LoanKind.payable, loanId);
      await refresh();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> refresh() async {
    state = AsyncData(
      await ref.read(loanRepositoryProvider).list(LoanKind.payable),
    );
  }
}
