import 'dart:convert';
import 'dart:io' show File, Directory, Platform;

import 'package:crypto/crypto.dart';
import 'package:file_selector/file_selector.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// File-based backup/restore and text (CSV) export/import.
///
/// Everything is a local file the owner controls — there is no cloud
/// backup in V1. Export prefers the platform save dialog; where that is
/// unavailable it copies into `documents/mm-shop-backups/` and opens the
/// share sheet so the owner can send the file anywhere.
/// What a picked backup file actually contains, shown to the owner
/// before anything is replaced (restore preview).
class BackupPreview {
  const BackupPreview({
    required this.shopName,
    required this.saleCount,
    required this.productCount,
    required this.latestSaleAt,
    required this.sha256Hex,
    required this.manifestVerified,
  });

  final String shopName;
  final int saleCount;
  final int productCount;

  /// ISO-8601 created_at of the newest sale, or '' when none.
  final String latestSaleAt;
  final String sha256Hex;

  /// True when a sidecar `.manifest.json` existed and its sha256
  /// matched the file. False = no manifest (older backup) — the
  /// table checks in [BackupService.inspectBackup] still passed.
  final bool manifestVerified;

  String describe(bool en) => en
      ? 'Shop: $shopName\nSales: $saleCount · Products: $productCount\n'
            'Latest sale: ${latestSaleAt.isEmpty ? '-' : latestSaleAt}\n'
            'Integrity: ${manifestVerified ? 'manifest sha256 OK' : 'no manifest (older backup)'}'
      : 'ဆိုင်: $shopName\nအရောင်း: $saleCount · ကုန်ပစ္စည်း: $productCount\n'
            'နောက်ဆုံးအရောင်း: ${latestSaleAt.isEmpty ? '-' : latestSaleAt}\n'
            'စစ်ဆေးမှု: ${manifestVerified ? 'manifest sha256 ကိုက်' : 'manifest မပါ (backup အဟောင်း)'}';
}

class BackupService {
  BackupService._();

  static Future<String> sha256OfFile(String path) async {
    final digest = await sha256.bind(File(path).openRead()).first;
    return digest.toString();
  }

  /// Sidecar manifest written next to every exported backup so a
  /// restore can prove the file was not truncated/corrupted and is
  /// really an Mm Shop backup. Encryption is deliberately NOT used
  /// (owner decision: a forgotten password would lose the shop data;
  /// the manifest is integrity-only, the .db itself is unchanged).
  static Future<void> _writeManifest(
    String backupPath, {
    required int schemaVersion,
  }) async {
    try {
      final file = File(backupPath);
      final manifest = <String, Object?>{
        'app': 'mm-shop',
        'kind': 'database-backup',
        'schema_version': schemaVersion,
        'created_at': DateTime.now().toIso8601String(),
        'size_bytes': await file.length(),
        'sha256': await sha256OfFile(backupPath),
      };
      await File(
        '$backupPath.manifest.json',
      ).writeAsString(jsonEncode(manifest), encoding: utf8);
    } catch (_) {
      // Manifest is best-effort: the backup file itself still counts.
    }
  }

  /// Opens a picked backup read-only and verifies it is an Mm Shop
  /// database (required tables present), returning a preview.
  /// Returns null when the file is not a valid Mm Shop backup or a
  /// present manifest's sha256 does not match.
  static Future<BackupPreview?> inspectBackup(String path) async {
    if (!await _isSqliteFile(path)) return null;
    final hash = await sha256OfFile(path);
    var manifestVerified = false;
    final manifestFile = File('$path.manifest.json');
    if (await manifestFile.exists()) {
      try {
        final decoded = jsonDecode(await manifestFile.readAsString());
        if (decoded is Map && decoded['app'] == 'mm-shop') {
          if (decoded['sha256'] != hash) return null; // corrupted
          manifestVerified = true;
        }
      } catch (_) {
        return null; // unreadable manifest next to the backup
      }
    }
    Database? db;
    try {
      if (Platform.isWindows || Platform.isLinux) {
        sqfliteFfiInit();
        databaseFactory = databaseFactoryFfi;
      }
      db = await openDatabase(path, readOnly: true);
      final tables = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='table'",
      );
      final names = {for (final r in tables) r['name'].toString()};
      const required = {'sales', 'products', 'settings', 'customers'};
      if (!names.containsAll(required)) return null;
      Future<int> count(String table) async {
        final rows = await db!.rawQuery('SELECT COUNT(*) AS c FROM $table');
        return (rows.first['c'] as num?)?.toInt() ?? 0;
      }

      final shopRows = await db.query(
        'settings',
        columns: ['value'],
        where: 'key = ?',
        whereArgs: ['shop_name'],
        limit: 1,
      );
      final latest = await db.rawQuery(
        'SELECT MAX(created_at) AS m FROM sales',
      );
      return BackupPreview(
        shopName: shopRows.isEmpty
            ? 'Mm Shop'
            : shopRows.first['value'].toString(),
        saleCount: await count('sales'),
        productCount: await count('products'),
        latestSaleAt: (latest.first['m'] ?? '').toString(),
        sha256Hex: hash,
        manifestVerified: manifestVerified,
      );
    } catch (_) {
      return null;
    } finally {
      await db?.close();
    }
  }

  static String _stamp() {
    final now = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${now.year}${two(now.month)}${two(now.day)}'
        '-${two(now.hour)}${two(now.minute)}';
  }

  /// Exports a copy of the database at [dbPath].
  /// Returns the saved file path, or null if the owner cancelled.
  static Future<String?> exportDatabase(
    String dbPath, {
    int schemaVersion = 0,
  }) async {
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
      await _writeManifest(location.path, schemaVersion: schemaVersion);
      return location.path;
    } catch (_) {
      // Save dialog unavailable on this platform: copy + share instead.
      final dir = await getApplicationDocumentsDirectory();
      final backupDir = Directory(p.join(dir.path, 'mm-shop-backups'));
      await backupDir.create(recursive: true);
      final target = p.join(backupDir.path, suggested);
      await File(dbPath).copy(target);
      await _writeManifest(target, schemaVersion: schemaVersion);
      await Share.shareXFiles(
        [XFile(target), XFile('$target.manifest.json')],
        text: 'Mm Shop backup',
      );
      return target;
    }
  }

  /// Lets the owner pick a backup file. Validation/preview is
  /// [inspectBackup]'s job; this only checks the SQLite header.
  /// Returns the picked path, or null if cancelled or not SQLite.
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
    // Rollback case: source IS the .bak file. Stage it aside first so
    // saving the current database to .bak cannot overwrite the very
    // file being restored (swap semantics: rollback is reversible).
    var effectiveSource = sourcePath;
    if (sourcePath == '$dbPath.bak') {
      effectiveSource = '$dbPath.rollback-tmp';
      await File(sourcePath).copy(effectiveSource);
    }
    final current = File(dbPath);
    if (await current.exists()) {
      await current.copy('$dbPath.bak');
    }
    await File(effectiveSource).copy(dbPath);
    if (effectiveSource != sourcePath) {
      final tmp = File(effectiveSource);
      if (await tmp.exists()) await tmp.delete();
    }
    for (final suffix in const ['-wal', '-shm', '-journal']) {
      final sidecar = File('$dbPath$suffix');
      if (await sidecar.exists()) await sidecar.delete();
    }
  }

  /// Whether a pre-restore rollback database (`<dbPath>.bak`) exists.
  static Future<bool> rollbackExists(String dbPath) =>
      File('$dbPath.bak').exists();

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
