import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/period.dart';

/// Shared by Home, Expenses and Income.
final periodProvider = NotifierProvider<PeriodController, Period>(
  PeriodController.new,
);

class PeriodController extends Notifier<Period> {
  @override
  Period build() => Period.month(DateTime.now());

  void set(Period period) => state = period;
}
