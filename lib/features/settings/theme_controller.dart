import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/settings_repository.dart';

const String themeModeKey = 'theme_mode';

final settingsRepositoryProvider = Provider<SettingsRepository>(
  (ref) => throw UnimplementedError('Overridden at startup'),
);

/// Theme read from storage before the first frame, so there is no flash.
final initialThemeModeProvider = Provider<ThemeMode>((ref) => ThemeMode.system);

final themeModeProvider =
    NotifierProvider<ThemeModeController, ThemeMode>(ThemeModeController.new);

ThemeMode themeModeFromName(String? name) => ThemeMode.values.firstWhere(
      (m) => m.name == name,
      orElse: () => ThemeMode.system,
    );

class ThemeModeController extends Notifier<ThemeMode> {
  @override
  ThemeMode build() => ref.watch(initialThemeModeProvider);

  /// Returns false if the choice could not be saved.
  Future<bool> set(ThemeMode mode) async {
    state = mode;
    try {
      await ref.read(settingsRepositoryProvider).write(themeModeKey, mode.name);
      return true;
    } catch (_) {
      return false;
    }
  }
}
