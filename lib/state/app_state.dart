import 'package:flutter/widgets.dart';

import '../data/shop_repository.dart';
import '../db/app_database.dart';
import '../domain/licence.dart';
import '../domain/roles.dart';
import '../l10n/strings.dart';
import '../models/models.dart';
import '../services/backup_service.dart';

class AppState extends ChangeNotifier {
  AppDatabase database;
  ShopRepository repo;
  ShopSettings settings;
  Staff? currentStaff;

  /// Bumped after any data change so screens reload real DB data.
  int revision = 0;

  AppState({
    required this.database,
    required this.repo,
    required this.settings,
  });

  Strings get s => Strings.of(settings.language);
  bool get isOwner => currentStaff?.role == StaffRole.owner;
  Permissions get permissions => Permissions(currentStaff?.role);
  String get actor => currentStaff?.name ?? '';
  String get dbPath => database.path;

  static Future<AppState> create() async {
    final database = await AppDatabase.open();
    final repo = ShopRepository(database.db, dbPath: database.path);
    await repo.seedIfEmpty();
    var settings = await repo.getSettings();
    if (settings.deviceCode.isEmpty) {
      settings = settings.copyWith(deviceCode: newDeviceCode());
      await repo.saveSettings(settings);
    }
    return AppState(database: database, repo: repo, settings: settings);
  }

  Future<void> reloadSettings() async {
    settings = await repo.getSettings();
    notifyListeners();
  }

  Future<void> updateSettings(ShopSettings next) async {
    await repo.saveSettings(next);
    settings = next;
    bump();
  }

  void signIn(Staff staff) {
    currentStaff = staff;
    notifyListeners();
  }

  void signOut() {
    currentStaff = null;
    notifyListeners();
  }

  void bump() {
    revision++;
    notifyListeners();
  }

  /// Pick a backup file, swap the database file, reopen everything.
  /// Returns false when the user cancels the picker.
  Future<bool> restoreBackup() async {
    final source = await BackupService.pickBackupFile();
    if (source == null) return false;
    return restoreFrom(source);
  }

  /// True when a pre-restore `.bak` database exists to roll back to.
  Future<bool> hasRollbackBackup() =>
      BackupService.rollbackExists(database.path);

  /// Swap in the database at [source] (a picked backup, or the
  /// `.bak` file for rollback), reopen everything. The replaced
  /// database is kept as `.bak`, so restore and rollback swap.
  Future<bool> restoreFrom(String source) async {
    final path = database.path;
    await database.close();
    try {
      await BackupService.replaceDatabase(dbPath: path, sourcePath: source);
    } finally {
      // Reopen whatever database file is in place so the app stays usable
      // even when the restore fails.
      database = await AppDatabase.open();
    }
    repo = ShopRepository(database.db, dbPath: database.path);
    settings = await repo.getSettings();
    if (settings.deviceCode.isEmpty) {
      settings = settings.copyWith(deviceCode: newDeviceCode());
      await repo.saveSettings(settings);
    }
    currentStaff = null;
    bump();
    return true;
  }
}

/// Inherited access: `AppScope.of(context)` (rebuilds listeners on change).
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child})
    : super(notifier: state);

  static AppState of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope not found in widget tree');
    return scope!.notifier!;
  }
}
