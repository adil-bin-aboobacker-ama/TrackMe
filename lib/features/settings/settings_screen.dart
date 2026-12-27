import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'theme_controller.dart';
import 'deletion_screens.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  static const Map<ThemeMode, String> _labels = {
    ThemeMode.light: 'Light',
    ThemeMode.dark: 'Dark',
    ThemeMode.system: 'System default',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(themeModeProvider);
    return ListView(
      children: [
        const ListTile(title: Text('Theme')),
        for (final entry in _labels.entries)
          ListTile(
            title: Text(entry.value),
            selected: entry.key == selected,
            trailing: entry.key == selected ? const Icon(Icons.check) : null,
            onTap: () async {
              final messenger = ScaffoldMessenger.of(context);
              final saved = await ref
                  .read(themeModeProvider.notifier)
                  .set(entry.key);
              if (!saved) {
                messenger.showSnackBar(
                  const SnackBar(content: Text('Could not save the theme')),
                );
              }
            },
          ),
        const Divider(),
        const ListTile(title: Text('Data')),
        ListTile(
          leading: const Icon(Icons.delete_outline),
          title: const Text('Recently Deleted'),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const RecentlyDeletedScreen()),
          ),
        ),
        ListTile(
          leading: const Icon(Icons.warning_amber_outlined),
          title: const Text('Clear All Data'),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const ClearAllDataScreen()),
          ),
        ),
      ],
    );
  }
}
