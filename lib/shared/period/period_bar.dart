import 'package:flutter/material.dart';

import '../../core/utils/period.dart';

/// "‹ December 2026 ›". Tapping the label offers other periods.
class PeriodBar extends StatelessWidget {
  const PeriodBar({super.key, required this.value, required this.onChanged});

  /// Null means all time.
  final Period? value;
  final ValueChanged<Period> onChanged;

  @override
  Widget build(BuildContext context) {
    final period = value;
    final now = DateTime.now();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Previous period',
            icon: const Icon(Icons.chevron_left),
            onPressed: period == null
                ? null
                : () => onChanged(period.shift(-1)),
          ),
          Expanded(
            child: TextButton(
              onPressed: () async {
                final chosen = await choosePeriod(context, period);
                if (chosen != null) onChanged(chosen);
              },
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      period?.label(now) ?? 'All time',
                      key: const Key('period-label'),
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const Icon(Icons.arrow_drop_down),
                ],
              ),
            ),
          ),
          IconButton(
            tooltip: 'Next period',
            icon: const Icon(Icons.chevron_right),
            onPressed: period == null || !period.canGoForward(now)
                ? null
                : () => onChanged(period.shift(1)),
          ),
        ],
      ),
    );
  }
}

/// Quick choices and a custom range. Returns null when dismissed.
Future<Period?> choosePeriod(BuildContext context, Period? current) async {
  final now = DateTime.now();
  final choices = <String, Period>{
    'Today': Period.day(now),
    'This week': Period.week(now),
    'This month': Period.month(now),
    'Last month': Period.month(DateTime(now.year, now.month - 1)),
    'Last 3 months': Period.lastThreeMonths(now),
    'This year': Period.year(now),
  };
  const custom = 'Custom range';
  final choice = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheet) => SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            for (final label in [...choices.keys, custom])
              ListTile(
                title: Text(label),
                onTap: () => Navigator.pop(sheet, label),
              ),
          ],
        ),
      ),
    ),
  );
  if (choice == null) return null;
  if (choice != custom) return choices[choice];
  if (!context.mounted) return null;

  final earliest = DateTime(2000);
  final today = DateTime(now.year, now.month, now.day);
  DateTime clamp(DateTime d) => d.isBefore(earliest)
      ? earliest
      : d.isAfter(today)
      ? today
      : d;
  final picked = await showDateRangePicker(
    context: context,
    firstDate: earliest,
    lastDate: today,
    initialDateRange: current == null
        ? null
        : DateTimeRange(
            start: clamp(current.firstDay),
            end: clamp(current.lastDay),
          ),
  );
  return picked == null ? null : Period.custom(picked.start, picked.end);
}
