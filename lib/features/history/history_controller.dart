import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/ledger_entry.dart';
import '../../data/repositories/history_repository.dart';

final historyFilterProvider =
    NotifierProvider.autoDispose<HistoryFilterController, HistoryFilter>(
      HistoryFilterController.new,
    );

final historyEntriesProvider = FutureProvider.autoDispose<List<LedgerEntry>>((ref) async {
  final filter = ref.watch(historyFilterProvider);
  return ref.read(historyRepositoryProvider).list(filter);
});

class HistoryFilterController extends Notifier<HistoryFilter> {
  @override
  HistoryFilter build() => const HistoryFilter();

  void set(HistoryFilter filter) => state = filter;

  void clear() => state = const HistoryFilter();
}
