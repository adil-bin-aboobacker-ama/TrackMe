import 'package:flutter/material.dart';

/// "FIN₹TRACK", with the rupee sign in the theme colour.
class AppTitle extends StatelessWidget {
  const AppTitle({super.key, this.style});

  final TextStyle? style;

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      children: [
        const TextSpan(text: 'FIN'),
        TextSpan(
          text: '₹',
          style: TextStyle(color: Theme.of(context).colorScheme.primary),
        ),
        const TextSpan(text: 'TRACK'),
      ],
    ),
    style: style,
    semanticsLabel: 'FinTrack',
  );
}
