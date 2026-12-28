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

/// Icon and colour for each default category, matched by the start of its name.
const _categoryStyles = <String, (IconData, Color)>{
  'food': (Icons.restaurant_rounded, Color(0xFFE8590C)),
  'grocer': (Icons.local_grocery_store_rounded, Color(0xFF2B8A3E)),
  'transport': (Icons.directions_car_rounded, Color(0xFF1971C2)),
  'shop': (Icons.shopping_bag_rounded, Color(0xFFC2255C)),
  'bill': (Icons.bolt_rounded, Color(0xFFB7791F)),
  'rent': (Icons.home_rounded, Color(0xFF5F3DC4)),
  'health': (Icons.favorite_rounded, Color(0xFFE03131)),
  'educat': (Icons.school_rounded, Color(0xFF3B5BDB)),
  'personal': (Icons.spa_rounded, Color(0xFF9C36B5)),
  'family': (Icons.people_rounded, Color(0xFF0B7285)),
  'salary': (Icons.work_rounded, Color(0xFF087F5B)),
  'freelance': (Icons.laptop_mac_rounded, Color(0xFF1864AB)),
  'business': (Icons.storefront_rounded, Color(0xFF862E9C)),
  'bonus': (Icons.star_rounded, Color(0xFFB7791F)),
  'interest': (Icons.percent_rounded, Color(0xFF2B8A3E)),
  'gift': (Icons.card_giftcard_rounded, Color(0xFFD6336C)),
  'other': (Icons.more_horiz_rounded, Color(0xFF607D8B)),
};

(IconData, Color) _categoryStyle(String name) {
  final n = name.toLowerCase();
  for (final style in _categoryStyles.entries) {
    if (n.startsWith(style.key)) return style.value;
  }
  // Custom categories keep the same colour every time, picked from the name.
  final sum = n.codeUnits.fold(0, (total, unit) => total + unit);
  return (Icons.label_rounded, chartColors[sum % chartColors.length]);
}

IconData categoryIcon(String name) => _categoryStyle(name).$1;

Color categoryColor(String name) => _categoryStyle(name).$2;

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

/// The round "+" button at the bottom right of list screens.
class AddButton extends StatelessWidget {
  const AddButton({super.key, required this.tooltip, required this.onPressed});

  /// Space lists leave at the bottom so the button never covers the last row.
  static const double clearance = 96;

  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return FloatingActionButton(
      // No hero animation: two screens overlap briefly while switching.
      heroTag: null,
      tooltip: tooltip,
      onPressed: onPressed,
      backgroundColor: colors.primary,
      foregroundColor: colors.onPrimary,
      shape: const CircleBorder(),
      child: const Icon(Icons.add, size: 28),
    );
  }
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
    this.color,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String? amount;
  final Color? amountColor;
  final VoidCallback? onTap;
  final Widget? menu;

  /// Accent for the icon; the theme colour when null.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final accent = color == null
        ? colors.onSecondaryContainer
        // Lightened on dark cards so the icon stays readable.
        : dark
        ? Color.lerp(color, Colors.white, 0.45)!
        : color!;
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
                  color: color == null
                      ? colors.secondaryContainer
                      : accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, size: 22, color: accent),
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
