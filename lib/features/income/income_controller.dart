import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/ledger_entry.dart';
import '../../data/repositories/ledger_repository.dart';

final incomeEntriesProvider =
    AsyncNotifierProvider.autoDispose<IncomeEntriesController, List<LedgerEntry>>(
      IncomeEntriesController.new,
    );

class IncomeEntriesController extends AsyncNotifier<List<LedgerEntry>> {
  @override
  Future<List<LedgerEntry>> build() =>
      ref.read(ledgerRepositoryProvider).list(type: EntryType.income);

  Future<bool> save(LedgerEntry entry) async {
    try {
      final repository = ref.read(ledgerRepositoryProvider);
      if (entry.id == null) {
        await repository.add(entry);
      } else {
        await repository.update(entry);
      }
      state = AsyncData(await repository.list(type: EntryType.income));
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> delete(int id) async {
    try {
      final repository = ref.read(ledgerRepositoryProvider);
      await repository.softDelete(id);
      state = AsyncData(await repository.list(type: EntryType.income));
      return true;
    } catch (_) {
      return false;
    }
  }
}
