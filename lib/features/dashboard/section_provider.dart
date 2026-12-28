import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum AppSection {
  home('Home', Icons.home_outlined),
  expenses('Expenses', Icons.shopping_bag_outlined),
  income('Income', Icons.payments_outlined),
  recurring('Recurring', Icons.event_repeat_outlined),
  receivables('Receivables', Icons.call_received),
  payables('Payables', Icons.call_made),
  savings('Savings', Icons.savings_outlined),
  history('History', Icons.receipt_long_outlined),
  reports('Reports', Icons.bar_chart),
  settings('Settings', Icons.settings_outlined);

  const AppSection(this.title, this.icon);

  final String title;
  final IconData icon;
}

final sectionProvider = NotifierProvider<SectionController, AppSection>(
  SectionController.new,
);

class SectionController extends Notifier<AppSection> {
  @override
  AppSection build() => AppSection.home;

  void open(AppSection section) => state = section;
}
