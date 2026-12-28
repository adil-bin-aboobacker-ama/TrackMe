import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/backup/auto_backup.dart';
import '../../core/utils/date_codec.dart';

class AutoBackupCard extends ConsumerStatefulWidget {
  const AutoBackupCard({super.key});

  @override
  ConsumerState<AutoBackupCard> createState() => _AutoBackupCardState();
}

class _AutoBackupCardState extends ConsumerState<AutoBackupCard> {
  AutoBackupStatus _status = const AutoBackupStatus();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final status = await ref.read(autoBackupProvider).status();
      if (mounted) setState(() => _status = status);
    } catch (_) {
      // Settings are unavailable; the card stays off.
    }
  }

  Future<void> _run(Future<void> Function(AutoBackup) action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action(ref.read(autoBackupProvider));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Could not use folder')));
      }
    }
    await _load();
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final folder = _status.folderName;
    final last = _status.last;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Automatic weekly backup',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            if (folder == null)
              const Text(
                'Off. Choose a folder and a backup is saved there once a week '
                'when you use the app.',
              )
            else ...[
              Text('Folder: $folder'),
              Text(
                last == null
                    ? 'No backup saved yet'
                    : 'Last backup: ${DateCodec.display(last)}',
              ),
              if (_status.failed)
                Text(
                  'The last attempt failed. Choose the folder again.',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (folder != null)
                  FilledButton.tonal(
                    onPressed: _busy
                        ? null
                        : () => _run((backup) async {
                            await backup.backupNow();
                          }),
                    child: const Text('Back up now'),
                  ),
                OutlinedButton(
                  onPressed: _busy
                      ? null
                      : () => _run((backup) async {
                          await backup.chooseFolder();
                        }),
                  child: Text(
                    folder == null ? 'Choose folder' : 'Change folder',
                  ),
                ),
                if (folder != null)
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => _run((backup) => backup.turnOff()),
                    child: const Text('Turn off'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
