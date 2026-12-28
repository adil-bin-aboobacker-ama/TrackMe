import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'theme_controller.dart';
import 'deletion_screens.dart';
import 'backup_screen.dart';
import '../../core/notifications/notification_service.dart';
import '../../shared/widgets/ui.dart';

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
    return Scaffold(
      appBar: AppBar(
        leading: const AppMenuButton(),
        title: const Text('Settings'),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          const SectionHeader('Theme'),
          Card(
            child: Column(
              children: [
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
              ],
            ),
          ),
          const SectionHeader('Notifications'),
          const Card(child: NotificationSettings()),
          const SectionHeader('Data'),
          Card(
            child: Column(
              children: [
        ListTile(
          leading: const Icon(Icons.backup_outlined),
          title: const Text('Backup and Restore'),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const BackupRestoreScreen()),
          ),
        ),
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
            ),
          ),
        ],
      ),
    );
  }
}

class NotificationSettings extends ConsumerStatefulWidget {
  const NotificationSettings({super.key});

  @override
  ConsumerState<NotificationSettings> createState() =>
      _NotificationSettingsState();
}

class _NotificationSettingsState extends ConsumerState<NotificationSettings> {
  bool? _expenseEnabled;
  bool? _monthlyEnabled;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final settings = ref.read(settingsRepositoryProvider);
    final expense = await settings.read(expenseReminderKey);
    final monthly = await settings.read(monthlySummaryKey);
    if (!mounted) return;
    setState(() {
      _expenseEnabled = expense == 'true';
      _monthlyEnabled = monthly == 'true';
    });
  }

  Future<bool> _requestPermission() async {
    final granted = await ref
        .read(notificationServiceProvider)
        .requestPermission();
    if (!granted && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Notification permission denied')),
      );
    }
    return granted;
  }

  @override
  Widget build(BuildContext context) {
    if (_expenseEnabled == null || _monthlyEnabled == null) {
      return const SizedBox(
        height: 96,
        child: Center(child: CircularProgressIndicator()),
      );
    }
    final service = ref.read(notificationServiceProvider);
    return Column(
      children: [
        SwitchListTile(
          title: const Text('Expense reminder'),
          subtitle: const Text('Daily at 9:00 PM'),
          value: _expenseEnabled!,
          onChanged: (value) async {
            if (value && !await _requestPermission()) return;
            await service.setExpenseReminder(value);
            if (!mounted) return;
            setState(() => _expenseEnabled = value);
          },
        ),
        SwitchListTile(
          title: const Text('Monthly summary'),
          subtitle: const Text('Last day at 8:00 PM'),
          value: _monthlyEnabled!,
          onChanged: (value) async {
            if (value && !await _requestPermission()) return;
            await service.setMonthlySummary(value);
            if (!mounted) return;
            setState(() => _monthlyEnabled = value);
          },
        ),
      ],
    );
  }
}
