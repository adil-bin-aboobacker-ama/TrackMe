import 'package:flutter/material.dart';

class AppTheme {
  static const Color indigo = Color(0xFF3949AB);
  static const Color violet = Color(0xFF7C4DFF);
  static const String font = 'PlusJakartaSans';

  static ThemeData light() => _build(Brightness.light);

  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final background = dark ? const Color(0xFF121120) : const Color(0xFFF4F4FB);
    final card = dark ? const Color(0xFF1C1A2E) : Colors.white;
    final ink = dark ? const Color(0xFFF1EFFF) : const Color(0xFF1C1B33);
    final muted = dark ? const Color(0xFFB7B2D6) : const Color(0xFF5E5D78);
    final outline = dark ? const Color(0xFF3A3658) : const Color(0xFFDEDDEC);
    final scheme = ColorScheme.fromSeed(seedColor: indigo, brightness: brightness)
        .copyWith(
          primary: dark ? const Color(0xFFBAC0FF) : indigo,
          onPrimary: dark ? const Color(0xFF17122E) : Colors.white,
          secondary: violet,
          secondaryContainer: dark
              ? const Color(0xFF37306B)
              : const Color(0xFFE4E0FF),
          onSecondaryContainer: dark
              ? const Color(0xFFF1EFFF)
              : const Color(0xFF2C2180),
          surface: background,
          onSurface: ink,
          onSurfaceVariant: muted,
          surfaceContainerLow: card,
          surfaceContainer: card,
          surfaceContainerHigh: card,
          surfaceContainerHighest: dark
              ? const Color(0xFF2E2A48)
              : const Color(0xFFE9E8F6),
          outlineVariant: outline,
        );
    final rounded = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(24),
    );
    OutlineInputBorder field(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: color, width: width),
        );
    const buttonText = TextStyle(
      fontFamily: font,
      fontSize: 14,
      fontWeight: FontWeight.w700,
    );
    return ThemeData(
      colorScheme: scheme,
      fontFamily: font,
      scaffoldBackgroundColor: background,
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        foregroundColor: ink,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: font,
          fontSize: 22,
          fontWeight: FontWeight.w800,
          color: ink,
        ),
      ),
      cardTheme: CardThemeData(
        color: card,
        elevation: 0,
        clipBehavior: Clip.antiAlias,
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 48),
          shape: rounded,
          textStyle: buttonText,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 48),
          shape: rounded,
          side: BorderSide(color: outline),
          textStyle: buttonText,
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: card,
        selectedColor: scheme.secondaryContainer,
        side: BorderSide(color: outline),
        shape: const StadiumBorder(),
        showCheckmark: false,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: card,
        border: field(outline),
        enabledBorder: field(outline),
        focusedBorder: field(scheme.primary, 2),
      ),
      dividerTheme: DividerThemeData(color: outline),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}
