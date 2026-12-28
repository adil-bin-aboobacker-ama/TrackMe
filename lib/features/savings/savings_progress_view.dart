import 'package:flutter/material.dart';

import '../../data/models/calculations.dart';
import '../../shared/widgets/ui.dart';

/// Progress bar with percentage and Completed / Ongoing status.
class SavingsProgressView extends StatelessWidget {
  const SavingsProgressView({super.key, required this.progress});

  final SavingsProgress progress;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final negative = progress.saved < 0;
    // Rounded down, so an unfinished goal never reads 100%.
    final percent = progress.percentage.floor();
    final status = progress.isCompleted ? 'Completed' : 'Ongoing';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ProgressBar(value: progress.percentage / 100),
          const SizedBox(height: 4),
          Text(
            '$percent% · $status',
            style: negative ? TextStyle(color: colors.error) : null,
          ),
        ],
      ),
    );
  }
}
