import 'dart:io' show Platform;

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Opens the single on-device SQLite database (`mm_shop.db` in the app
/// documents directory). Fully offline: no network, no cloud, no account.
///
/// Android/macOS/iOS use sqflite's native plugin; Windows/Linux switch to
/// the FFI implementation. All `created_at` values are local ISO-8601 text,
/// all money columns are integer MMK.
class AppDatabase {
  AppDatabase(this.db, this.path);

  final Database db;

  /// Absolute path of the database file (used by backup/restore).
  final String path;

  static const int schemaVersion = 1;
  static const String fileName = 'mm_shop.db';

  static Future<AppDatabase> open() async {
    if (Platform.isWindows || Platform.isLinux) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }
    final dir = await getApplicationDocumentsDirectory();
    final path = p.join(dir.path, fileName);
    final db = await openDatabase(
      path,
      version: schemaVersion,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: _createSchema,
      onUpgrade: _upgradeSchema,
    );
    return AppDatabase(db, path);
  }

  Future<void> close() => db.close();

  /// Migration hook. Schema is at version 1; when a future version adds
  /// tables/columns, add a step per version here, e.g.
  /// `if (oldVersion < 2) { await db.execute('ALTER TABLE ...'); }`
  /// Never drop user tables: shop data must survive every upgrade.
  static Future<void> _upgradeSchema(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    // No migrations yet (version 1 is the first shipped schema).
  }

  static Future<void> _createSchema(Database db, int version) async {
    final batch = db.batch();

    batch.execute('''
      CREATE TABLE categories (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        sort_order INTEGER NOT NULL DEFAULT 0
      )''');

    batch.execute('''
      CREATE TABLE products (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        name_en TEXT NOT NULL DEFAULT '',
        barcode TEXT NOT NULL DEFAULT '',
        category_id INTEGER REFERENCES categories(id) ON DELETE SET NULL,
        cost_price INTEGER NOT NULL DEFAULT 0,
        retail_price INTEGER NOT NULL DEFAULT 0,
        wholesale_price INTEGER NOT NULL DEFAULT 0,
        base_unit TEXT NOT NULL DEFAULT 'ခု',
        stock_base_qty INTEGER NOT NULL DEFAULT 0,
        low_stock_threshold INTEGER NOT NULL DEFAULT 5,
        expiry_date TEXT,
        variant_label TEXT NOT NULL DEFAULT '',
        is_active INTEGER NOT NULL DEFAULT 1,
        is_sample INTEGER NOT NULL DEFAULT 0
      )''');

    batch.execute('''
      CREATE TABLE product_units (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        product_id INTEGER NOT NULL REFERENCES products(id) ON DELETE CASCADE,
        name TEXT NOT NULL,
        factor INTEGER NOT NULL DEFAULT 1,
        price INTEGER NOT NULL DEFAULT 0
      )''');

    batch.execute('''
      CREATE TABLE customers (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        phone TEXT NOT NULL DEFAULT '',
        address TEXT NOT NULL DEFAULT '',
        credit_limit INTEGER NOT NULL DEFAULT 0,
        is_sample INTEGER NOT NULL DEFAULT 0
      )''');

    batch.execute('''
      CREATE TABLE suppliers (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        phone TEXT NOT NULL DEFAULT '',
        address TEXT NOT NULL DEFAULT '',
        is_sample INTEGER NOT NULL DEFAULT 0
      )''');

    batch.execute('''
      CREATE TABLE sales (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        receipt_no TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL,
        customer_id INTEGER REFERENCES customers(id) ON DELETE SET NULL,
        customer_name TEXT NOT NULL DEFAULT '',
        payment_method TEXT NOT NULL DEFAULT 'cash',
        subtotal INTEGER NOT NULL DEFAULT 0,
        discount_amount INTEGER NOT NULL DEFAULT 0,
        tax_amount INTEGER NOT NULL DEFAULT 0,
        total INTEGER NOT NULL DEFAULT 0,
        paid_amount INTEGER NOT NULL DEFAULT 0,
        change_amount INTEGER NOT NULL DEFAULT 0,
        profit_estimate INTEGER NOT NULL DEFAULT 0,
        status TEXT NOT NULL DEFAULT 'completed',
        actor TEXT NOT NULL DEFAULT '',
        note TEXT NOT NULL DEFAULT ''
      )''');

    // product_id has no foreign key on purpose: sale history (with its
    // name snapshot) must survive product deletion.
    batch.execute('''
      CREATE TABLE sale_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        sale_id INTEGER NOT NULL REFERENCES sales(id) ON DELETE CASCADE,
        product_id INTEGER NOT NULL,
        product_name TEXT NOT NULL DEFAULT '',
        unit_name TEXT NOT NULL DEFAULT '',
        unit_factor INTEGER NOT NULL DEFAULT 1,
        qty INTEGER NOT NULL DEFAULT 0,
        unit_price INTEGER NOT NULL DEFAULT 0,
        cost_price INTEGER NOT NULL DEFAULT 0,
        line_total INTEGER NOT NULL DEFAULT 0
      )''');

    batch.execute('''
      CREATE TABLE credit_ledger (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        customer_id INTEGER NOT NULL REFERENCES customers(id) ON DELETE CASCADE,
        amount INTEGER NOT NULL DEFAULT 0,
        note TEXT NOT NULL DEFAULT '',
        sale_id INTEGER,
        actor TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL
      )''');

    batch.execute('''
      CREATE TABLE supplier_ledger (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        supplier_id INTEGER NOT NULL REFERENCES suppliers(id) ON DELETE CASCADE,
        amount INTEGER NOT NULL DEFAULT 0,
        note TEXT NOT NULL DEFAULT '',
        purchase_id INTEGER,
        actor TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL
      )''');

    batch.execute('''
      CREATE TABLE purchases (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        created_at TEXT NOT NULL,
        supplier_id INTEGER REFERENCES suppliers(id) ON DELETE SET NULL,
        supplier_name TEXT NOT NULL DEFAULT '',
        total INTEGER NOT NULL DEFAULT 0,
        paid_amount INTEGER NOT NULL DEFAULT 0,
        actor TEXT NOT NULL DEFAULT '',
        note TEXT NOT NULL DEFAULT ''
      )''');

    batch.execute('''
      CREATE TABLE purchase_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        purchase_id INTEGER NOT NULL REFERENCES purchases(id) ON DELETE CASCADE,
        product_id INTEGER NOT NULL,
        product_name TEXT NOT NULL DEFAULT '',
        qty_base INTEGER NOT NULL DEFAULT 0,
        unit_cost INTEGER NOT NULL DEFAULT 0,
        line_total INTEGER NOT NULL DEFAULT 0
      )''');

    // product_id has no foreign key: movement history survives deletion.
    batch.execute('''
      CREATE TABLE stock_movements (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        product_id INTEGER NOT NULL,
        product_name TEXT NOT NULL DEFAULT '',
        delta_base_qty INTEGER NOT NULL DEFAULT 0,
        reason TEXT NOT NULL DEFAULT '',
        actor TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL
      )''');

    batch.execute('''
      CREATE TABLE staff (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        role TEXT NOT NULL DEFAULT 'cashier',
        pin_hash TEXT NOT NULL,
        is_active INTEGER NOT NULL DEFAULT 1
      )''');

    batch.execute('''
      CREATE TABLE audit_log (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        action TEXT NOT NULL,
        detail TEXT NOT NULL DEFAULT '',
        actor TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL
      )''');

    batch.execute('''
      CREATE TABLE settings (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL DEFAULT ''
      )''');

    batch.execute('''
      CREATE TABLE held_carts (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL DEFAULT '',
        lines_json TEXT NOT NULL DEFAULT '[]',
        created_at TEXT NOT NULL
      )''');

    batch.execute(
        'CREATE INDEX idx_products_barcode ON products(barcode)');
    batch.execute(
        'CREATE INDEX idx_product_units_product ON product_units(product_id)');
    batch.execute('CREATE INDEX idx_sales_created ON sales(created_at)');
    batch.execute(
        'CREATE INDEX idx_sale_items_sale ON sale_items(sale_id)');
    batch.execute(
        'CREATE INDEX idx_credit_customer ON credit_ledger(customer_id)');
    batch.execute(
        'CREATE INDEX idx_supplier_ledger_supplier ON supplier_ledger(supplier_id)');
    batch.execute(
        'CREATE INDEX idx_movements_product ON stock_movements(product_id)');
    batch.execute(
        'CREATE INDEX idx_purchases_created ON purchases(created_at)');
    batch.execute(
        'CREATE INDEX idx_audit_created ON audit_log(created_at)');

    await batch.commit(noResult: true);
  }
}
