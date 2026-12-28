import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../data/repositories/backup_repository.dart';
import 'auto_backup_card.dart';

class BackupRestoreScreen extends ConsumerWidget {
  const BackupRestoreScreen({super.key});

  Future<void> _backup(BuildContext context, WidgetRef ref) async {
    try {
      final repository = ref.read(backupRepositoryProvider);
      final backup = await repository.exportData();
      final json = (repository as SqliteBackupRepository).encodeJson(backup);
      final directory = await getTemporaryDirectory();
      final file = File(
        '${directory.path}/fintrack-backup-${DateTime.now().millisecondsSinceEpoch}.json',
      );
      await file.writeAsString(json);
      await SharePlus.instance.share(
        ShareParams(
          text: 'FinTrack backup',
          subject: 'FinTrack backup',
          files: [XFile(file.path, mimeType: 'application/json')],
        ),
      );
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not create the backup')),
      );
    }
  }

  Future<void> _restore(BuildContext context, WidgetRef ref) async {
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
    );
    if (picked.isEmpty) return;
    final bytes = await picked.single.readAsBytes();

    Map<String, Object?> backup;
    try {
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is! Map) {
        throw const FormatException('Invalid backup JSON');
      }
      backup = Map<String, Object?>.from(decoded);
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Invalid backup JSON')));
      return;
    }

    if (!context.mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Restore backup?'),
        content: const Text(
          'Restoring replaces all current records, settings and deleted items.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Restore'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await ref.read(backupRepositoryProvider).restoreData(backup);
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Backup restored')));
    } on FormatException catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.message)));
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not restore the backup')),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('Backup and Restore')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'FinTrack backups are local JSON files containing all records, including deleted items.',
              ),
            ),
          ),
          const SizedBox(height: 16),
          const AutoBackupCard(),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () => _backup(context, ref),
            icon: const Icon(Icons.share_outlined),
            label: const Text('Create and share backup'),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => _restore(context, ref),
            icon: const Icon(Icons.restore_outlined),
            label: const Text('Restore from JSON'),
          ),
        ],
      ),
    );
  }
}
