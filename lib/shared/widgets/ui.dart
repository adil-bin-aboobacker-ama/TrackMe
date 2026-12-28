import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/money.dart';
import '../../data/models/ledger_entry.dart';

/// Colour for money coming in.
Color positiveColor(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? const Color(0xFF7FE0C3)
    : const Color(0xFF00695C);

/// Colour for money still owed to someone else.
Color owedColor(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? const Color(0xFFFFB38A)
    : const Color(0xFFA8400C);

const chartColors = [
  Color(0xFF5C6BC0),
  Color(0xFF7C4DFF),
  Color(0xFF26A69A),
  Color(0xFFFFA726),
  Color(0xFFEC6A8E),
  Color(0xFF90A4AE),
];

IconData categoryIcon(String name) {
  final n = name.toLowerCase();
  if (n.startsWith('food')) return Icons.restaurant;
  if (n.startsWith('grocer')) return Icons.local_grocery_store_outlined;
  if (n.startsWith('transport')) return Icons.directions_car_outlined;
  if (n.startsWith('shop')) return Icons.shopping_bag_outlined;
  if (n.startsWith('bill')) return Icons.bolt_outlined;
  if (n.startsWith('rent')) return Icons.home_outlined;
  if (n.startsWith('health')) return Icons.favorite_outline;
  if (n.startsWith('educat')) return Icons.school_outlined;
  if (n.startsWith('personal')) return Icons.spa_outlined;
  if (n.startsWith('family')) return Icons.people_outline;
  if (n.startsWith('salary')) return Icons.work_outline;
  if (n.startsWith('freelance')) return Icons.laptop_outlined;
  if (n.startsWith('business')) return Icons.storefront_outlined;
  if (n.startsWith('bonus')) return Icons.star_outline;
  if (n.startsWith('interest')) return Icons.percent;
  if (n.startsWith('gift')) return Icons.card_giftcard;
  return Icons.label_outline;
}

IconData entryTypeIcon(EntryType type) => switch (type) {
  EntryType.expense => Icons.shopping_bag_outlined,
  EntryType.income => Icons.payments_outlined,
  EntryType.moneyLent => Icons.call_made,
  EntryType.moneyBorrowed => Icons.call_received,
  EntryType.receivableRepayment => Icons.call_received,
  EntryType.payableRepayment => Icons.call_made,
  EntryType.savingsDeposit => Icons.savings_outlined,
  EntryType.savingsWithdrawal => Icons.account_balance_wallet_outlined,
};

/// Opens the navigation drawer of the outermost Scaffold.
class AppMenuButton extends StatelessWidget {
  const AppMenuButton({super.key});

  @override
  Widget build(BuildContext context) => DrawerButton(
    onPressed: () =>
        context.findRootAncestorStateOfType<ScaffoldState>()?.openDrawer(),
  );
}

/// The "+ Add" pill shown in list screen app bars.
class AddButton extends StatelessWidget {
  const AddButton({super.key, required this.tooltip, required this.onPressed});

  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(right: 12),
    child: Tooltip(
      message: tooltip,
      child: FilledButton.icon(
        onPressed: onPressed,
        style: FilledButton.styleFrom(minimumSize: const Size(64, 44)),
        icon: const Icon(Icons.add, size: 18),
        label: const Text('Add'),
      ),
    ),
  );
}

/// Counts up or down to [value] whenever it changes.
class AnimatedAmount extends StatelessWidget {
  const AnimatedAmount(this.value, {super.key, this.style});

  final int value;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween<double>(begin: 0, end: value.toDouble()),
    duration: const Duration(milliseconds: 600),
    curve: Curves.easeOutCubic,
    builder: (_, current, _) => FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text(
        Money.format(current == value.toDouble() ? value : current.round()),
        style: style,
      ),
    ),
  );
}

/// Fades and slides its child in once, later for higher [order].
class FadeIn extends StatelessWidget {
  const FadeIn({super.key, this.order = 0, required this.child});

  final int order;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final total = 300 + order * 70;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: Duration(milliseconds: total),
      curve: Interval(order * 70 / total, 1, curve: Curves.easeOutCubic),
      builder: (_, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, 16 * (1 - value)),
          child: child,
        ),
      ),
      child: child,
    );
  }
}

class ProgressBar extends StatelessWidget {
  const ProgressBar({
    super.key,
    required this.value,
    this.color,
    this.height = 10,
  });

  final double value;
  final Color? color;
  final double height;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween<double>(begin: 0, end: value.clamp(0.0, 1.0)),
    duration: const Duration(milliseconds: 700),
    curve: Curves.easeOutCubic,
    builder: (_, current, _) => LinearProgressIndicator(
      value: current,
      minHeight: height,
      color: color ?? AppTheme.violet,
      borderRadius: BorderRadius.circular(height),
    ),
  );
}

/// Solid indigo summary card. White text in both themes.
class HeroCard extends StatelessWidget {
  const HeroCard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    margin: const EdgeInsets.fromLTRB(16, 4, 16, 10),
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [AppTheme.indigo, Color(0xFF5141C4)],
      ),
      borderRadius: BorderRadius.circular(26),
    ),
    child: DefaultTextStyle.merge(
      style: const TextStyle(color: Colors.white),
      child: child,
    ),
  );
}

/// Label above a large amount, used inside a [HeroCard].
class HeroAmount extends StatelessWidget {
  const HeroAmount({
    super.key,
    required this.label,
    required this.value,
    this.size = 34,
  });

  final String label;
  final int value;
  final double size;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        label,
        style: const TextStyle(fontSize: 13, color: Color(0xFFDCE0FF)),
      ),
      AnimatedAmount(
        value,
        style: TextStyle(
          fontSize: size,
          fontWeight: FontWeight.w800,
          color: Colors.white,
        ),
      ),
    ],
  );
}

/// A rounded row card: icon, title, subtitle and an amount.
class EntryTile extends StatelessWidget {
  const EntryTile({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.amount,
    this.amountColor,
    this.onTap,
    this.menu,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String? amount;
  final Color? amountColor;
  final VoidCallback? onTap;
  final Widget? menu;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.fromLTRB(14, 12, menu == null ? 16 : 4, 12),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: colors.secondaryContainer,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  icon,
                  size: 22,
                  color: colors.onSecondaryContainer,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (amount != null)
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Text(
                    amount!,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: amountColor,
                    ),
                  ),
                ),
              ?menu,
            ],
          ),
        ),
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.action, this.onAction});

  final String title;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 12, 12, 2),
    child: Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
          ),
        ),
        if (action != null)
          TextButton(onPressed: onAction, child: Text(action!)),
      ],
    ),
  );
}
