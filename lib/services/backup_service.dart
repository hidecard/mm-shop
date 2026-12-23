import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// File-based backup/restore and text (CSV) export/import.
///
/// Everything is a local file the owner controls — there is no cloud
/// backup in V1. Export prefers the platform save dialog; where that is
/// unavailable it copies into `documents/mm-shop-backups/` and opens the
/// share sheet so the owner can send the file anywhere.
class BackupService {
  BackupService._();

  static String _stamp() {
    final now = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${now.year}${two(now.month)}${two(now.day)}'
        '-${two(now.hour)}${two(now.minute)}';
  }

  /// Exports a copy of the database at [dbPath].
  /// Returns the saved file path, or null if the owner cancelled.
  static Future<String?> exportDatabase(String dbPath) async {
    final suggested = 'mm-shop-backup-${_stamp()}.db';
    try {
      final location = await getSaveLocation(
        suggestedName: suggested,
        acceptedTypeGroups: const [
          XTypeGroup(label: 'Mm Shop backup', extensions: ['db']),
        ],
      );
      if (location == null) return null; // owner cancelled
      await File(dbPath).copy(location.path);
      return location.path;
    } catch (_) {
      // Save dialog unavailable on this platform: copy + share instead.
      final dir = await getApplicationDocumentsDirectory();
      final backupDir = Directory(p.join(dir.path, 'mm-shop-backups'));
      await backupDir.create(recursive: true);
      final target = p.join(backupDir.path, suggested);
      await File(dbPath).copy(target);
      await Share.shareXFiles(
        [XFile(target)],
        text: 'Mm Shop backup',
      );
      return target;
    }
  }

  /// Lets the owner pick a backup file and validates that it really is a
  /// SQLite database (header check) before anything is replaced.
  /// Returns the picked path, or null if cancelled or not a valid backup.
  static Future<String?> pickBackupFile() async {
    final file = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(
          label: 'Mm Shop backup',
          extensions: ['db', 'sqlite', 'sqlite3'],
        ),
      ],
    );
    if (file == null) return null;
    final valid = await _isSqliteFile(file.path);
    return valid ? file.path : null;
  }

  static Future<bool> _isSqliteFile(String path) async {
    try {
      final raf = await File(path).open();
      try {
        final header = await raf.read(16);
        // Every SQLite 3 file starts with this exact 16-byte header.
        const expected = 'SQLite format 3\u0000';
        return header.length == 16 &&
            String.fromCharCodes(header) == expected;
      } finally {
        await raf.close();
      }
    } catch (_) {
      return false;
    }
  }

  /// Replaces the database file at [dbPath] with [sourcePath].
  ///
  /// The caller MUST close the open database first and reopen it after.
  /// The previous database is kept next to it as `<dbPath>.bak`, and any
  /// stale journal/WAL sidecars are removed so they cannot corrupt the
  /// restored file.
  static Future<void> replaceDatabase({
    required String dbPath,
    required String sourcePath,
  }) async {
    final current = File(dbPath);
    if (await current.exists()) {
      await current.copy('$dbPath.bak');
    }
    await File(sourcePath).copy(dbPath);
    for (final suffix in const ['-wal', '-shm', '-journal']) {
      final sidecar = File('$dbPath$suffix');
      if (await sidecar.exists()) await sidecar.delete();
    }
  }

  /// Exports text (e.g. CSV) to a file the owner chooses.
  /// Returns the saved path, or null if cancelled.
  static Future<String?> exportTextFile({
    required String suggestedName,
    required String content,
  }) async {
    try {
      final location = await getSaveLocation(
        suggestedName: suggestedName,
        acceptedTypeGroups: const [
          XTypeGroup(label: 'CSV', extensions: ['csv', 'txt']),
        ],
      );
      if (location == null) return null;
      await File(location.path).writeAsString(content, encoding: utf8);
      return location.path;
    } catch (_) {
      final dir = await getApplicationDocumentsDirectory();
      final backupDir = Directory(p.join(dir.path, 'mm-shop-backups'));
      await backupDir.create(recursive: true);
      final target = p.join(backupDir.path, suggestedName);
      await File(target).writeAsString(content, encoding: utf8);
      await Share.shareXFiles([XFile(target)], text: suggestedName);
      return target;
    }
  }

  /// Lets the owner pick a text/CSV file and returns its content,
  /// or null if cancelled.
  static Future<String?> pickTextFileContent() async {
    final file = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(label: 'CSV', extensions: ['csv', 'txt']),
      ],
    );
    if (file == null) return null;
    return file.readAsString();
  }
}
