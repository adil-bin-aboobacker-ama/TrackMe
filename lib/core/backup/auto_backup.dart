import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/backup_repository.dart';
import '../../data/repositories/settings_repository.dart';
import '../../features/settings/theme_controller.dart';

typedef BackupFolder = ({String uri, String name});

/// A folder the user picked, which the app may keep writing to.
abstract class FolderAccess {
  Future<BackupFolder?> pick();

  /// Writes a file, keeping only the newest [keep] that start with [prefix].
  Future<void> write(
    String folderUri,
    String fileName,
    String content, {
    required String prefix,
    required int keep,
  });
}

/// Uses Android's own folder picker (see MainActivity.kt).
class AndroidFolderAccess implements FolderAccess {
  static const _channel = MethodChannel('fintrack/folder');

  @override
  Future<BackupFolder?> pick() async {
    final result = await _channel.invokeMapMethod<String, String>('pick');
    if (result == null) return null;
    return (uri: result['uri']!, name: result['name']!);
  }

  @override
  Future<void> write(
    String folderUri,
    String fileName,
    String content, {
    required String prefix,
    required int keep,
  }) => _channel.invokeMethod('write', {
    'uri': folderUri,
    'name': fileName,
    'content': content,
    'prefix': prefix,
    'keep': keep,
  });
}

class AutoBackupStatus {
  const AutoBackupStatus({this.folderName, this.last, this.failed = false});

  /// Null when automatic backup is off.
  final String? folderName;
  final DateTime? last;
  final bool failed;
}

/// Saves a backup to the chosen folder once a week, while the app is in use.
class AutoBackup {
  AutoBackup(this._settings, this._backup, this._folder);

  final SettingsRepository _settings;
  final BackupRepository _backup;
  final FolderAccess _folder;

  static const int everyDays = 7;
  static const int keep = 8;
  static const String prefix = 'fintrack-auto-';

  // Keys starting "backup." belong to this phone and are never backed up.
  static const _uri = 'backup.folder_uri';
  static const _name = 'backup.folder_name';
  static const _last = 'backup.last';
  static const _failed = 'backup.failed';

  bool _running = false;

  Future<String?> _value(String key) async {
    final value = await _settings.read(key);
    return value == null || value.isEmpty ? null : value;
  }

  Future<AutoBackupStatus> status() async {
    final last = int.tryParse(await _value(_last) ?? '');
    return AutoBackupStatus(
      folderName: await _value(_name),
      last: last == null ? null : DateTime.fromMillisecondsSinceEpoch(last),
      failed: await _value(_failed) != null,
    );
  }

  /// Returns false if the user closed the picker.
  Future<bool> chooseFolder({DateTime? now}) async {
    final folder = await _folder.pick();
    if (folder == null) return false;
    await _settings.write(_uri, folder.uri);
    await _settings.write(_name, folder.name);
    await _settings.write(_last, '');
    await _settings.write(_failed, '');
    await backupNow(now: now);
    return true;
  }

  Future<void> turnOff() async {
    for (final key in [_uri, _name, _last, _failed]) {
      await _settings.write(key, '');
    }
  }

  Future<bool> runIfDue({DateTime? now}) async {
    final moment = now ?? DateTime.now();
    final last = (await status()).last;
    if (last != null && moment.difference(last).inDays < everyDays) {
      return false;
    }
    return backupNow(now: moment);
  }

  /// Returns whether a file was written. Never throws.
  Future<bool> backupNow({DateTime? now}) async {
    if (_running) return false;
    _running = true;
    try {
      final uri = await _value(_uri);
      if (uri == null) return false;
      final data = await _backup.exportData();
      // An empty app, say after reinstalling, must not push out older files.
      if ((data['transactions'] as List).isEmpty) return false;
      final moment = now ?? DateTime.now();
      final stamp = moment
          .toIso8601String()
          .substring(0, 19)
          .replaceAll(RegExp('[-:]'), '')
          .replaceAll('T', '-');
      await _folder.write(
        uri,
        '$prefix$stamp.json',
        jsonEncode(data),
        prefix: prefix,
        keep: keep,
      );
      await _settings.write(_last, '${moment.millisecondsSinceEpoch}');
      await _settings.write(_failed, '');
      return true;
    } catch (_) {
      await _settings.write(_failed, 'yes');
      return false;
    } finally {
      _running = false;
    }
  }
}

final folderAccessProvider = Provider<FolderAccess>(
  (ref) => AndroidFolderAccess(),
);

final autoBackupProvider = Provider<AutoBackup>(
  (ref) => AutoBackup(
    ref.watch(settingsRepositoryProvider),
    ref.watch(backupRepositoryProvider),
    ref.watch(folderAccessProvider),
  ),
);
