import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/category.dart';
import '../../data/models/recurring_rule.dart';
import '../../data/repositories/category_repository.dart';
import '../../data/repositories/recurring_repository.dart';

typedef RecurringData = ({
  List<RecurringRule> rules,
  Map<int, Category> categories,
});

final recurringProvider = FutureProvider.autoDispose<RecurringData>((
  ref,
) async {
  final rules = await ref.read(recurringRepositoryProvider).list();
  final categories = await ref
      .read(categoryRepositoryProvider)
      .list(includeArchived: true);
  return (rules: rules, categories: {for (final c in categories) c.id: c});
}, retry: (_, _) => null);
