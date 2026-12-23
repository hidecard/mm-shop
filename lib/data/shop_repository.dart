import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:sqflite/sqflite.dart';

import '../domain/cart.dart';
import '../models/models.dart';

/// All database access for Mm Shop POS.
///
/// Rules that hold across the whole class:
/// - Money is integer MMK. Stock is counted in base units.
/// - Customer/supplier balances are always computed from their ledgers,
///   never stored.
/// - Checkout, purchases, refunds, voids and sample-clearing run in a
///   single transaction, and every meaningful mutation writes audit_log.
/// - Staff PINs are stored only as SHA-256 hashes (see [_pinHash]).
class ShopRepository {
  ShopRepository(this.db, {required this.dbPath});

  final Database db;

  /// Database file path, kept for backup/restore.
  final String dbPath;

  // -------------------------------------------------------------------------
  // Helpers
  // -------------------------------------------------------------------------

  String _nowIso() => DateTime.now().toIso8601String();

  String _dateOnly(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  /// PINs are never stored in plain text. The fixed prefix is a simple
  /// domain separator, not a per-user salt — PINs are a shop-floor lock,
  /// not a password system, and the database never leaves the device
  /// except in owner-made backups.
  String _pinHash(String pin) =>
      sha256.convert(utf8.encode('mm-shop:$pin')).toString();

  Future<void> _log(
    DatabaseExecutor ex,
    String action,
    String detail,
    String actor,
  ) =>
      ex.insert('audit_log', {
        'action': action,
        'detail': detail,
        'actor': actor,
        'created_at': _nowIso(),
      });

  /// Escapes LIKE wildcards in user search text.
  String _like(String query) =>
      '%${query.replaceAll(r'\', r'\\').replaceAll('%', r'\%').replaceAll('_', r'\_')}%';

  int _sumInt(List<Map<String, Object?>> rows, String key) {
    if (rows.isEmpty) return 0;
    final value = rows.first[key];
    if (value is int) return value;
    if (value is num) return value.toInt();
    return 0;
  }

  /// Inclusive upper bound for range queries. A [to] at exactly midnight
  /// is treated as "that whole day" (the usual date-picker result), so the
  /// exclusive bound becomes the next midnight.
  DateTime _rangeEndExclusive(DateTime to) {
    final isMidnight =
        to.hour == 0 && to.minute == 0 && to.second == 0 && to.millisecond == 0;
    return isMidnight ? to.add(const Duration(days: 1)) : to;
  }

  // -------------------------------------------------------------------------
  // First-run seed
  // -------------------------------------------------------------------------

  /// Seeds first-run data, once only: default settings, the default
  /// categories, staff, sample products/customers/supplier.
  ///
  /// Default staff PINs (documented for the owner; change them in the app):
  /// owner `1234`, cashier `1111`. They are stored SHA-256 hashed.
  ///
  /// Runs only when there are no products yet AND sample data was never
  /// seeded, so clearing the sample data never brings it back. Sample rows
  /// are marked `is_sample = 1` and can be removed with [clearSampleData].
  Future<void> seedIfEmpty() async {
    final settings = await getSettings();
    if (settings.sampleSeeded) return;
    final countRows =
        await db.rawQuery('SELECT COUNT(*) AS c FROM products');
    if (_sumInt(countRows, 'c') > 0) return;

    await db.transaction((txn) async {
      // Settings defaults (only fills keys that are not set yet).
      final defaults = <String, String>{
        'shop_name': 'Mm Shop',
        'tax_percent': '0',
        'currency_label': 'MMK',
        'language': 'my',
        'sample_seeded': '1',
      };
      for (final entry in defaults.entries) {
        await txn.insert(
          'settings',
          {'key': entry.key, 'value': entry.value},
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }
      // Mark seeded even if a shop_name etc. already existed.
      await txn.insert(
        'settings',
        {'key': 'sample_seeded', 'value': '1'},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

      // Default categories.
      const categoryNames = ['ကုန်စုံ', 'အဖျော်ယမကာ', 'ဆေးဝါး', 'အထည်', 'အခြား'];
      final categoryIds = <String, int>{};
      for (var i = 0; i < categoryNames.length; i++) {
        categoryIds[categoryNames[i]] = await txn.insert('categories', {
          'name': categoryNames[i],
          'sort_order': i,
        });
      }

      // Staff: owner PIN 1234, cashier PIN 1111 (hashed, see _pinHash).
      final staffCount =
          await txn.rawQuery('SELECT COUNT(*) AS c FROM staff');
      if (_sumInt(staffCount, 'c') == 0) {
        await txn.insert('staff', {
          'name': 'ဆိုင်ရှင်',
          'role': StaffRole.owner.dbValue,
          'pin_hash': _pinHash('1234'),
          'is_active': 1,
        });
        await txn.insert('staff', {
          'name': 'အရောင်းဝန်ထမ်း',
          'role': StaffRole.cashier.dbValue,
          'pin_hash': _pinHash('1111'),
          'is_active': 1,
        });
      }

      // Sample products: realistic Myanmar shop items with barcodes,
      // pack units, low-stock examples and near expiry dates.
      final now = DateTime.now();
      String expiryIn(int days) => _dateOnly(now.add(Duration(days: days)));

      final samples = <(Product, List<(String, int, int)>)>[
        (
          Product(
            name: 'ဆန် (ဧရာဝတီ)',
            nameEn: 'Rice',
            barcode: '8850001000011',
            categoryId: categoryIds['ကုန်စုံ'],
            costPrice: 2500,
            retailPrice: 3000,
            wholesalePrice: 2800,
            baseUnit: 'ပြည်',
            stockBaseQty: 240,
            lowStockThreshold: 24,
            isSample: true,
          ),
          [('အိတ်', 24, 70000)],
        ),
        (
          Product(
            name: 'ပဲဆီ',
            nameEn: 'Cooking Oil',
            barcode: '8850001000028',
            categoryId: categoryIds['ကုန်စုံ'],
            costPrice: 4500,
            retailPrice: 5500,
            wholesalePrice: 5200,
            baseUnit: 'ပုလင်း',
            stockBaseQty: 48,
            lowStockThreshold: 10,
            isSample: true,
          ),
          [('ဖာ', 12, 62000)],
        ),
        (
          Product(
            name: 'ကြက်ဥ',
            nameEn: 'Egg',
            barcode: '8850001000035',
            categoryId: categoryIds['ကုန်စုံ'],
            costPrice: 280,
            retailPrice: 350,
            wholesalePrice: 320,
            baseUnit: 'လုံး',
            stockBaseQty: 300,
            lowStockThreshold: 60,
            expiryDate: expiryIn(10),
            isSample: true,
          ),
          [('ကတ်', 30, 10000)],
        ),
        (
          Product(
            name: 'သကြား',
            nameEn: 'Sugar',
            barcode: '8850001000042',
            categoryId: categoryIds['ကုန်စုံ'],
            costPrice: 1800,
            retailPrice: 2200,
            wholesalePrice: 2000,
            baseUnit: 'ကီလို',
            stockBaseQty: 50,
            lowStockThreshold: 10,
            isSample: true,
          ),
          [('အိတ်', 25, 52000)],
        ),
        (
          Product(
            name: 'လက်ဖက်ရည်မစ်',
            nameEn: 'Tea Mix',
            barcode: '8850001000059',
            categoryId: categoryIds['အဖျော်ယမကာ'],
            costPrice: 500,
            retailPrice: 700,
            wholesalePrice: 650,
            baseUnit: 'ထုပ်',
            stockBaseQty: 200,
            lowStockThreshold: 40,
            isSample: true,
          ),
          [('ပါကင်', 10, 6500)],
        ),
        (
          Product(
            name: 'ကော်ဖီမစ်',
            nameEn: 'Coffee Mix',
            barcode: '8850001000066',
            categoryId: categoryIds['အဖျော်ယမကာ'],
            costPrice: 600,
            retailPrice: 800,
            wholesalePrice: 750,
            baseUnit: 'ထုပ်',
            stockBaseQty: 150,
            lowStockThreshold: 30,
            isSample: true,
          ),
          [('ပါကင်', 20, 15000)],
        ),
        (
          Product(
            name: 'အချိုရည်',
            nameEn: 'Soft Drink',
            barcode: '8850001000073',
            categoryId: categoryIds['အဖျော်ယမကာ'],
            costPrice: 800,
            retailPrice: 1000,
            wholesalePrice: 950,
            baseUnit: 'ဗူး',
            stockBaseQty: 96,
            lowStockThreshold: 24,
            expiryDate: expiryIn(60),
            variantLabel: '350ml',
            isSample: true,
          ),
          [('ကတ်', 24, 23000)],
        ),
        (
          Product(
            name: 'ပါရာစီတမော',
            nameEn: 'Paracetamol',
            barcode: '8850001000080',
            categoryId: categoryIds['ဆေးဝါး'],
            costPrice: 800,
            retailPrice: 1200,
            wholesalePrice: 1000,
            baseUnit: 'ကတ်',
            stockBaseQty: 80,
            lowStockThreshold: 15,
            expiryDate: expiryIn(180),
            isSample: true,
          ),
          [('ဘူး', 10, 11000)],
        ),
        (
          Product(
            name: 'ဆပ်ပြာ',
            nameEn: 'Soap',
            barcode: '8850001000097',
            categoryId: categoryIds['အခြား'],
            costPrice: 700,
            retailPrice: 1000,
            wholesalePrice: 900,
            baseUnit: 'တုံး',
            stockBaseQty: 120,
            lowStockThreshold: 20,
            isSample: true,
          ),
          [('ပါကင်', 12, 11000)],
        ),
        (
          Product(
            name: 'အင်္ကျီ (တီရှပ်)',
            nameEn: 'T-Shirt',
            barcode: '8850001000103',
            categoryId: categoryIds['အထည်'],
            costPrice: 6000,
            retailPrice: 9000,
            wholesalePrice: 7500,
            baseUnit: 'ထည်',
            stockBaseQty: 40,
            lowStockThreshold: 8,
            variantLabel: 'M',
            isSample: true,
          ),
          [],
        ),
        (
          Product(
            name: 'နို့',
            nameEn: 'Milk',
            barcode: '8850001000110',
            categoryId: categoryIds['အဖျော်ယမကာ'],
            costPrice: 1500,
            retailPrice: 2000,
            wholesalePrice: 1800,
            baseUnit: 'ဗူး',
            stockBaseQty: 8,
            lowStockThreshold: 12,
            expiryDate: expiryIn(5),
            isSample: true,
          ),
          [('ကတ်', 12, 22000)],
        ),
        (
          Product(
            name: 'ခေါက်ဆွဲခြောက်',
            nameEn: 'Instant Noodles',
            barcode: '8850001000127',
            categoryId: categoryIds['ကုန်စုံ'],
            costPrice: 600,
            retailPrice: 850,
            wholesalePrice: 780,
            baseUnit: 'ထုပ်',
            stockBaseQty: 5,
            lowStockThreshold: 30,
            expiryDate: expiryIn(90),
            isSample: true,
          ),
          [('ဖာ', 30, 24000)],
        ),
      ];

      for (final (product, units) in samples) {
        final productId = await txn.insert('products', product.toMap());
        for (final (unitName, factor, price) in units) {
          await txn.insert('product_units', {
            'product_id': productId,
            'name': unitName,
            'factor': factor,
            'price': price,
          });
        }
        await txn.insert('stock_movements', {
          'product_id': productId,
          'product_name': product.name,
          'delta_base_qty': product.stockBaseQty,
          'reason': 'နမူနာ လက်ကျန်',
          'actor': 'system',
          'created_at': _nowIso(),
        });
      }

      // Sample customers with opening credit, and one supplier we owe.
      final customer1 = await txn.insert('customers', {
        'name': 'ဒေါ်မေမေ',
        'phone': '09123456789',
        'address': 'လမ်း ၅၊ ရပ်ကွက် ၂',
        'credit_limit': 100000,
        'is_sample': 1,
      });
      await txn.insert('credit_ledger', {
        'customer_id': customer1,
        'amount': 25000,
        'note': 'နမူနာ အကြွေး',
        'actor': 'system',
        'created_at': _nowIso(),
      });
      final customer2 = await txn.insert('customers', {
        'name': 'ကိုအောင်အောင်',
        'phone': '09987654321',
        'address': '',
        'credit_limit': 50000,
        'is_sample': 1,
      });
      await txn.insert('credit_ledger', {
        'customer_id': customer2,
        'amount': 12000,
        'note': 'နမူနာ အကြွေး',
        'actor': 'system',
        'created_at': _nowIso(),
      });

      final supplierId = await txn.insert('suppliers', {
        'name': 'ရွှေမြန်မာ ကုန်စည်ဖြန့်ဖြူးရေး',
        'phone': '09450123456',
        'address': 'ဈေးကြီးလမ်း',
        'is_sample': 1,
      });
      await txn.insert('supplier_ledger', {
        'supplier_id': supplierId,
        'amount': 85000,
        'note': 'နမူနာ ပေးရန်ရှိ',
        'actor': 'system',
        'created_at': _nowIso(),
      });

      await _log(txn, 'seed', 'နမူနာ အချက်အလက် ထည့်ပြီး', 'system');
    });
  }

  // -------------------------------------------------------------------------
  // Settings
  // -------------------------------------------------------------------------

  Future<ShopSettings> getSettings() async {
    final rows = await db.query('settings');
    final map = <String, String>{
      for (final row in rows)
        row['key'].toString(): (row['value'] ?? '').toString(),
    };
    const defaults = ShopSettings();
    final lastBackup = map['last_backup_at'];
    return ShopSettings(
      shopName: map['shop_name'] ?? defaults.shopName,
      address: map['address'] ?? '',
      phone: map['phone'] ?? '',
      receiptHeader: map['receipt_header'] ?? '',
      receiptFooter: map['receipt_footer'] ?? defaults.receiptFooter,
      taxPercent: int.tryParse(map['tax_percent'] ?? '') ?? 0,
      currencyLabel: map['currency_label'] ?? defaults.currencyLabel,
      language: map['language'] ?? defaults.language,
      licenceKey: map['licence_key'] ?? '',
      lastBackupAt:
          (lastBackup == null || lastBackup.isEmpty) ? null : lastBackup,
      sampleSeeded: map['sample_seeded'] == '1',
    );
  }

  Future<void> saveSettings(ShopSettings s) async {
    final values = <String, String>{
      'shop_name': s.shopName,
      'address': s.address,
      'phone': s.phone,
      'receipt_header': s.receiptHeader,
      'receipt_footer': s.receiptFooter,
      'tax_percent': s.taxPercent.toString(),
      'currency_label': s.currencyLabel,
      'language': s.language,
      'licence_key': s.licenceKey,
      'last_backup_at': s.lastBackupAt ?? '',
      'sample_seeded': s.sampleSeeded ? '1' : '0',
    };
    await db.transaction((txn) async {
      final batch = txn.batch();
      for (final entry in values.entries) {
        batch.insert(
          'settings',
          {'key': entry.key, 'value': entry.value},
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    });
  }

  // -------------------------------------------------------------------------
  // Categories
  // -------------------------------------------------------------------------

  Future<List<Category>> listCategories() async {
    final rows = await db.query(
      'categories',
      orderBy: 'sort_order ASC, name ASC',
    );
    return rows.map(Category.fromMap).toList();
  }

  Future<int> saveCategory(Category category) async {
    if (category.id == null) {
      final id = await db.insert('categories', category.toMap());
      await _log(db, 'category_save', category.name, 'system');
      return id;
    }
    await db.update(
      'categories',
      category.toMap(),
      where: 'id = ?',
      whereArgs: [category.id],
    );
    await _log(db, 'category_save', category.name, 'system');
    return category.id!;
  }

  Future<void> deleteCategory(int id) async {
    await db.transaction((txn) async {
      // Products keep existing, just uncategorised.
      await txn.update(
        'products',
        {'category_id': null},
        where: 'category_id = ?',
        whereArgs: [id],
      );
      await txn.delete('categories', where: 'id = ?', whereArgs: [id]);
      await _log(txn, 'category_delete', 'id=$id', 'system');
    });
  }

  // -------------------------------------------------------------------------
  // Products
  // -------------------------------------------------------------------------

  Future<List<Product>> listProducts({
    String query = '',
    int? categoryId,
    bool includeInactive = false,
  }) async {
    final where = <String>[];
    final args = <Object?>[];
    if (!includeInactive) where.add('is_active = 1');
    if (categoryId != null) {
      where.add('category_id = ?');
      args.add(categoryId);
    }
    final q = query.trim();
    if (q.isNotEmpty) {
      where.add(
        "(name LIKE ? ESCAPE '\\' OR name_en LIKE ? ESCAPE '\\' "
        "OR barcode LIKE ? ESCAPE '\\' OR variant_label LIKE ? ESCAPE '\\')",
      );
      args.addAll([_like(q), _like(q), _like(q), _like(q)]);
    }
    final rows = await db.query(
      'products',
      where: where.isEmpty ? null : where.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: 'name ASC',
    );
    return rows.map(Product.fromMap).toList();
  }

  Future<Product?> productById(int id) async {
    final rows =
        await db.query('products', where: 'id = ?', whereArgs: [id], limit: 1);
    return rows.isEmpty ? null : Product.fromMap(rows.first);
  }

  /// Exact barcode lookup for scanning. Inactive products are not returned,
  /// so a deleted product cannot be sold by scanning it.
  Future<Product?> productByBarcode(String code) async {
    final trimmed = code.trim();
    if (trimmed.isEmpty) return null;
    final rows = await db.query(
      'products',
      where: 'barcode = ? AND is_active = 1',
      whereArgs: [trimmed],
      limit: 1,
    );
    return rows.isEmpty ? null : Product.fromMap(rows.first);
  }

  /// Inserts or updates a product together with its pack units.
  /// A stock change made through the edit form is recorded as a movement,
  /// as is the opening stock of a new product.
  Future<int> saveProduct(
    Product product,
    List<ProductUnit> units, {
    required String actor,
  }) async {
    return db.transaction((txn) async {
      final int productId;
      if (product.id == null) {
        productId = await txn.insert('products', product.toMap());
        if (product.stockBaseQty != 0) {
          await txn.insert('stock_movements', {
            'product_id': productId,
            'product_name': product.name,
            'delta_base_qty': product.stockBaseQty,
            'reason': 'စတင် လက်ကျန်',
            'actor': actor,
            'created_at': _nowIso(),
          });
        }
      } else {
        productId = product.id!;
        final oldRows = await txn.query(
          'products',
          columns: ['stock_base_qty'],
          where: 'id = ?',
          whereArgs: [productId],
          limit: 1,
        );
        await txn.update(
          'products',
          product.toMap(),
          where: 'id = ?',
          whereArgs: [productId],
        );
        if (oldRows.isNotEmpty) {
          final oldStock = (oldRows.first['stock_base_qty'] as num).toInt();
          final delta = product.stockBaseQty - oldStock;
          if (delta != 0) {
            await txn.insert('stock_movements', {
              'product_id': productId,
              'product_name': product.name,
              'delta_base_qty': delta,
              'reason': 'ပစ္စည်း ပြင်ဆင်ရာမှ လက်ကျန်ပြောင်း',
              'actor': actor,
              'created_at': _nowIso(),
            });
          }
        }
      }
      await txn.delete(
        'product_units',
        where: 'product_id = ?',
        whereArgs: [productId],
      );
      for (final unit in units) {
        await txn.insert('product_units', {
          'product_id': productId,
          'name': unit.name,
          'factor': unit.factor < 1 ? 1 : unit.factor,
          'price': unit.price,
        });
      }
      await _log(txn, 'product_save', product.name, actor);
      return productId;
    });
  }

  /// Deletes a product. If it has ever been sold it is only deactivated,
  /// so sales history and reports stay intact.
  Future<void> deleteProduct(int id, {required String actor}) async {
    await db.transaction((txn) async {
      final sold = await txn.rawQuery(
        'SELECT COUNT(*) AS c FROM sale_items WHERE product_id = ?',
        [id],
      );
      if (_sumInt(sold, 'c') > 0) {
        await txn.update(
          'products',
          {'is_active': 0},
          where: 'id = ?',
          whereArgs: [id],
        );
        await _log(txn, 'product_deactivate', 'id=$id', actor);
      } else {
        await txn.delete(
          'product_units',
          where: 'product_id = ?',
          whereArgs: [id],
        );
        await txn.delete('products', where: 'id = ?', whereArgs: [id]);
        await _log(txn, 'product_delete', 'id=$id', actor);
      }
    });
  }

  Future<List<ProductUnit>> unitsFor(int productId) async {
    final rows = await db.query(
      'product_units',
      where: 'product_id = ?',
      whereArgs: [productId],
      orderBy: 'factor ASC',
    );
    return rows.map(ProductUnit.fromMap).toList();
  }

  Future<Map<int, List<ProductUnit>>> allUnits() async {
    final rows =
        await db.query('product_units', orderBy: 'product_id ASC, factor ASC');
    final result = <int, List<ProductUnit>>{};
    for (final row in rows) {
      final unit = ProductUnit.fromMap(row);
      result.putIfAbsent(unit.productId, () => []).add(unit);
    }
    return result;
  }

  // -------------------------------------------------------------------------
  // Stock
  // -------------------------------------------------------------------------

  /// Adjusts stock by [deltaBaseQty] base units (signed) and records why.
  /// Stock may go negative on purpose (selling ahead of a delivery);
  /// the movement log always shows how it got there.
  Future<void> adjustStock({
    required int productId,
    required int deltaBaseQty,
    required String reason,
    required String actor,
  }) async {
    await db.transaction((txn) async {
      final rows = await txn.query(
        'products',
        columns: ['name'],
        where: 'id = ?',
        whereArgs: [productId],
        limit: 1,
      );
      if (rows.isEmpty) {
        throw StateError('Product $productId not found');
      }
      await txn.rawUpdate(
        'UPDATE products SET stock_base_qty = stock_base_qty + ? WHERE id = ?',
        [deltaBaseQty, productId],
      );
      await txn.insert('stock_movements', {
        'product_id': productId,
        'product_name': rows.first['name'],
        'delta_base_qty': deltaBaseQty,
        'reason': reason,
        'actor': actor,
        'created_at': _nowIso(),
      });
      await _log(
        txn,
        'stock_adjust',
        '${rows.first['name']} $deltaBaseQty ($reason)',
        actor,
      );
    });
  }

  Future<List<StockMovement>> movements({
    int? productId,
    int limit = 200,
  }) async {
    final rows = await db.query(
      'stock_movements',
      where: productId == null ? null : 'product_id = ?',
      whereArgs: productId == null ? null : [productId],
      orderBy: 'created_at DESC, id DESC',
      limit: limit,
    );
    return rows.map(StockMovement.fromMap).toList();
  }

  Future<List<Product>> lowStock() async {
    final rows = await db.query(
      'products',
      where: 'is_active = 1 AND stock_base_qty <= low_stock_threshold',
      orderBy: 'stock_base_qty ASC, name ASC',
    );
    return rows.map(Product.fromMap).toList();
  }

  /// Active products with stock left whose expiry date is within [days]
  /// days from today — already-expired products are included.
  Future<List<Product>> expiringSoon(int days) async {
    final cutoff = _dateOnly(DateTime.now().add(Duration(days: days)));
    final rows = await db.query(
      'products',
      where:
          'is_active = 1 AND expiry_date IS NOT NULL AND expiry_date <= ? '
          'AND stock_base_qty > 0',
      whereArgs: [cutoff],
      orderBy: 'expiry_date ASC, name ASC',
    );
    return rows.map(Product.fromMap).toList();
  }

  /// Value of stock on hand at cost, integer MMK. Negative stock
  /// (sold ahead of delivery) does not drag the value below zero.
  Future<int> stockValue() async {
    final rows = await db.rawQuery(
      'SELECT COALESCE(SUM(CASE WHEN stock_base_qty > 0 '
      'THEN stock_base_qty * cost_price ELSE 0 END), 0) AS v '
      'FROM products WHERE is_active = 1',
    );
    return _sumInt(rows, 'v');
  }

  // -------------------------------------------------------------------------
  // Purchases (stock in)
  // -------------------------------------------------------------------------

  /// Records a purchase: stock goes up, each product's cost price moves to
  /// the latest purchase cost, and any unpaid remainder is added to the
  /// supplier ledger. Returns the purchase id.
  Future<int> recordPurchase({
    int? supplierId,
    required List<PurchaseLine> items,
    required int paidAmount,
    required String actor,
    String note = '',
  }) async {
    if (items.isEmpty) {
      throw ArgumentError('Purchase needs at least one item');
    }
    final total = items.fold(0, (sum, line) => sum + line.lineTotal);
    return db.transaction((txn) async {
      var supplierName = '';
      if (supplierId != null) {
        final rows = await txn.query(
          'suppliers',
          columns: ['name'],
          where: 'id = ?',
          whereArgs: [supplierId],
          limit: 1,
        );
        if (rows.isNotEmpty) supplierName = rows.first['name'].toString();
      }
      final purchaseId = await txn.insert('purchases', {
        'created_at': _nowIso(),
        'supplier_id': supplierId,
        'supplier_name': supplierName,
        'total': total,
        'paid_amount': paidAmount,
        'actor': actor,
        'note': note,
      });
      for (final line in items) {
        final productId = line.product.id;
        if (productId == null) {
          throw ArgumentError('Purchase item product has no id');
        }
        await txn.insert('purchase_items', {
          'purchase_id': purchaseId,
          'product_id': productId,
          'product_name': line.product.name,
          'qty_base': line.qtyBase,
          'unit_cost': line.unitCost,
          'line_total': line.lineTotal,
        });
        await txn.rawUpdate(
          'UPDATE products SET stock_base_qty = stock_base_qty + ?, '
          'cost_price = ? WHERE id = ?',
          [line.qtyBase, line.unitCost, productId],
        );
        await txn.insert('stock_movements', {
          'product_id': productId,
          'product_name': line.product.name,
          'delta_base_qty': line.qtyBase,
          'reason': 'အဝယ် #$purchaseId',
          'actor': actor,
          'created_at': _nowIso(),
        });
      }
      final unpaid = total - paidAmount;
      if (supplierId != null && unpaid != 0) {
        await txn.insert('supplier_ledger', {
          'supplier_id': supplierId,
          'amount': unpaid,
          'note': 'အဝယ် #$purchaseId',
          'purchase_id': purchaseId,
          'actor': actor,
          'created_at': _nowIso(),
        });
      }
      await _log(txn, 'purchase', '#$purchaseId total=$total', actor);
      return purchaseId;
    });
  }

  Future<List<Purchase>> listPurchases({int limit = 100}) async {
    final rows = await db.query(
      'purchases',
      orderBy: 'created_at DESC, id DESC',
      limit: limit,
    );
    return rows.map(Purchase.fromMap).toList();
  }

  // -------------------------------------------------------------------------
  // Customers & credit ledger
  // -------------------------------------------------------------------------

  Future<List<Customer>> listCustomers({String query = ''}) async {
    final q = query.trim();
    final rows = await db.rawQuery(
      'SELECT c.*, COALESCE(SUM(l.amount), 0) AS balance '
      'FROM customers c '
      'LEFT JOIN credit_ledger l ON l.customer_id = c.id '
      '${q.isEmpty ? '' : "WHERE (c.name LIKE ? ESCAPE '\\' OR c.phone LIKE ? ESCAPE '\\') "}'
      'GROUP BY c.id ORDER BY c.name ASC',
      q.isEmpty ? null : [_like(q), _like(q)],
    );
    return rows.map(Customer.fromMap).toList();
  }

  Future<int> saveCustomer(Customer customer) async {
    if (customer.id == null) {
      final id = await db.insert('customers', customer.toMap());
      await _log(db, 'customer_save', customer.name, 'system');
      return id;
    }
    await db.update(
      'customers',
      customer.toMap(),
      where: 'id = ?',
      whereArgs: [customer.id],
    );
    await _log(db, 'customer_save', customer.name, 'system');
    return customer.id!;
  }

  /// Refuses to delete a customer who still owes money (or is owed a
  /// refund): the ledger must be settled to zero first, so a debt can
  /// never silently disappear.
  Future<void> deleteCustomer(int id, {required String actor}) async {
    await db.transaction((txn) async {
      final rows = await txn.rawQuery(
        'SELECT COALESCE(SUM(amount), 0) AS balance FROM credit_ledger '
        'WHERE customer_id = ?',
        [id],
      );
      final balance = _sumInt(rows, 'balance');
      if (balance != 0) {
        throw StateError(
          'Customer still has a credit balance of $balance MMK',
        );
      }
      await txn.delete('credit_ledger',
          where: 'customer_id = ?', whereArgs: [id]);
      await txn.delete('customers', where: 'id = ?', whereArgs: [id]);
      await _log(txn, 'customer_delete', 'id=$id', actor);
    });
  }

  /// [amount] positive = customer took more credit, negative = repayment.
  Future<void> addCreditEntry({
    required int customerId,
    required int amount,
    String note = '',
    int? saleId,
    required String actor,
  }) async {
    await db.transaction((txn) async {
      await txn.insert('credit_ledger', {
        'customer_id': customerId,
        'amount': amount,
        'note': note,
        'sale_id': saleId,
        'actor': actor,
        'created_at': _nowIso(),
      });
      await _log(txn, 'credit_entry', 'customer=$customerId amount=$amount',
          actor);
    });
  }

  Future<List<CreditEntry>> creditEntries(int customerId) async {
    final rows = await db.query(
      'credit_ledger',
      where: 'customer_id = ?',
      whereArgs: [customerId],
      orderBy: 'created_at DESC, id DESC',
    );
    return rows.map(CreditEntry.fromMap).toList();
  }

  // -------------------------------------------------------------------------
  // Suppliers & supplier ledger
  // -------------------------------------------------------------------------

  Future<List<Supplier>> listSuppliers({String query = ''}) async {
    final q = query.trim();
    final rows = await db.rawQuery(
      'SELECT s.*, COALESCE(SUM(l.amount), 0) AS balance '
      'FROM suppliers s '
      'LEFT JOIN supplier_ledger l ON l.supplier_id = s.id '
      '${q.isEmpty ? '' : "WHERE (s.name LIKE ? ESCAPE '\\' OR s.phone LIKE ? ESCAPE '\\') "}'
      'GROUP BY s.id ORDER BY s.name ASC',
      q.isEmpty ? null : [_like(q), _like(q)],
    );
    return rows.map(Supplier.fromMap).toList();
  }

  Future<int> saveSupplier(Supplier supplier) async {
    if (supplier.id == null) {
      final id = await db.insert('suppliers', supplier.toMap());
      await _log(db, 'supplier_save', supplier.name, 'system');
      return id;
    }
    await db.update(
      'suppliers',
      supplier.toMap(),
      where: 'id = ?',
      whereArgs: [supplier.id],
    );
    await _log(db, 'supplier_save', supplier.name, 'system');
    return supplier.id!;
  }

  /// Refuses to delete a supplier with a non-zero balance, for the same
  /// reason as [deleteCustomer].
  Future<void> deleteSupplier(int id, {required String actor}) async {
    await db.transaction((txn) async {
      final rows = await txn.rawQuery(
        'SELECT COALESCE(SUM(amount), 0) AS balance FROM supplier_ledger '
        'WHERE supplier_id = ?',
        [id],
      );
      final balance = _sumInt(rows, 'balance');
      if (balance != 0) {
        throw StateError(
          'Supplier still has a balance of $balance MMK',
        );
      }
      await txn.delete('supplier_ledger',
          where: 'supplier_id = ?', whereArgs: [id]);
      await txn.delete('suppliers', where: 'id = ?', whereArgs: [id]);
      await _log(txn, 'supplier_delete', 'id=$id', actor);
    });
  }

  /// [amount] positive = shop owes more, negative = shop paid.
  Future<void> addSupplierEntry({
    required int supplierId,
    required int amount,
    String note = '',
    int? purchaseId,
    required String actor,
  }) async {
    await db.transaction((txn) async {
      await txn.insert('supplier_ledger', {
        'supplier_id': supplierId,
        'amount': amount,
        'note': note,
        'purchase_id': purchaseId,
        'actor': actor,
        'created_at': _nowIso(),
      });
      await _log(txn, 'supplier_entry',
          'supplier=$supplierId amount=$amount', actor);
    });
  }

  Future<List<SupplierEntry>> supplierEntries(int supplierId) async {
    final rows = await db.query(
      'supplier_ledger',
      where: 'supplier_id = ?',
      whereArgs: [supplierId],
      orderBy: 'created_at DESC, id DESC',
    );
    return rows.map(SupplierEntry.fromMap).toList();
  }

  // -------------------------------------------------------------------------
  // Checkout & sales
  // -------------------------------------------------------------------------

  /// Completes a sale in one transaction: sale + items are inserted,
  /// stock is deducted with movements, and a credit sale's unpaid
  /// remainder goes onto the customer's credit ledger.
  ///
  /// Receipt numbers look like `R20261223-0007` (date + sale sequence).
  /// Non-credit methods must be paid in full; credit may be paid
  /// partially but then needs a [customerId]. Stock is allowed to go
  /// negative (selling ahead of a delivery) — the movement log shows it.
  Future<Sale> checkout({
    required List<CartLine> lines,
    int discountAmount = 0,
    int taxPercent = 0,
    required PaymentMethod paymentMethod,
    required int paidAmount,
    int? customerId,
    required String actor,
    String note = '',
  }) async {
    if (lines.isEmpty) {
      throw ArgumentError('Cannot checkout an empty cart');
    }
    if (lines.any((line) => line.qty <= 0)) {
      throw ArgumentError('Cart line quantity must be positive');
    }
    if (lines.any((line) => line.product.id == null)) {
      throw ArgumentError('Cart line product has no id');
    }
    final totals = calculateCart(
      lines,
      discountAmount: discountAmount,
      taxPercent: taxPercent,
    );
    final paid = paidAmount < 0 ? 0 : paidAmount;
    if (paymentMethod != PaymentMethod.credit && paid < totals.total) {
      throw ArgumentError(
        'Paid $paid is less than total ${totals.total} for a non-credit sale',
      );
    }
    final owed = totals.total - paid;
    if (paymentMethod == PaymentMethod.credit &&
        owed > 0 &&
        customerId == null) {
      throw ArgumentError('A credit sale needs a customer');
    }
    final change = changeFor(total: totals.total, paid: paid);
    final now = DateTime.now();

    final saleId = await db.transaction((txn) async {
      var customerName = '';
      if (customerId != null) {
        final rows = await txn.query(
          'customers',
          columns: ['name'],
          where: 'id = ?',
          whereArgs: [customerId],
          limit: 1,
        );
        if (rows.isNotEmpty) customerName = rows.first['name'].toString();
      }

      final id = await txn.insert('sales', {
        'receipt_no': '',
        'created_at': now.toIso8601String(),
        'customer_id': customerId,
        'customer_name': customerName,
        'payment_method': paymentMethod.dbValue,
        'subtotal': totals.subtotal,
        'discount_amount': totals.discountAmount,
        'tax_amount': totals.taxAmount,
        'total': totals.total,
        'paid_amount': paid,
        'change_amount': change,
        'profit_estimate': totals.profitEstimate,
        'status': SaleStatus.completed.dbValue,
        'actor': actor,
        'note': note,
      });
      final receiptNo =
          'R${now.year.toString().padLeft(4, '0')}'
          '${now.month.toString().padLeft(2, '0')}'
          '${now.day.toString().padLeft(2, '0')}'
          '-${id.toString().padLeft(4, '0')}';
      await txn.update(
        'sales',
        {'receipt_no': receiptNo},
        where: 'id = ?',
        whereArgs: [id],
      );

      for (final line in lines) {
        await txn.insert('sale_items', {
          'sale_id': id,
          'product_id': line.product.id,
          'product_name': line.product.name,
          'unit_name': line.unitName,
          'unit_factor': line.unitFactor,
          'qty': line.qty,
          'unit_price': line.unitPrice,
          'cost_price': line.product.costPrice,
          'line_total': line.lineTotal,
        });
        await txn.rawUpdate(
          'UPDATE products SET stock_base_qty = stock_base_qty - ? '
          'WHERE id = ?',
          [line.baseQty, line.product.id],
        );
        await txn.insert('stock_movements', {
          'product_id': line.product.id,
          'product_name': line.product.name,
          'delta_base_qty': -line.baseQty,
          'reason': 'အရောင်း $receiptNo',
          'actor': actor,
          'created_at': _nowIso(),
        });
      }

      if (paymentMethod == PaymentMethod.credit &&
          owed > 0 &&
          customerId != null) {
        await txn.insert('credit_ledger', {
          'customer_id': customerId,
          'amount': owed,
          'note': 'အကြွေး $receiptNo',
          'sale_id': id,
          'actor': actor,
          'created_at': _nowIso(),
        });
      }

      await _log(txn, 'sale', '$receiptNo total=${totals.total}', actor);
      return id;
    });

    final detail = await saleDetail(saleId);
    if (detail == null) {
      throw StateError('Sale $saleId disappeared after checkout');
    }
    return detail.sale;
  }

  /// Sales newest first. [from]/[to] bound `created_at`; a [to] at
  /// exactly midnight includes that whole day. [query] matches receipt
  /// number or customer name.
  Future<List<Sale>> listSales({
    DateTime? from,
    DateTime? to,
    String query = '',
    int limit = 200,
  }) async {
    final where = <String>[];
    final args = <Object?>[];
    if (from != null) {
      where.add('created_at >= ?');
      args.add(from.toIso8601String());
    }
    if (to != null) {
      final end = _rangeEndExclusive(to);
      if (end == to) {
        where.add('created_at <= ?');
        args.add(to.toIso8601String());
      } else {
        where.add('created_at < ?');
        args.add(end.toIso8601String());
      }
    }
    final q = query.trim();
    if (q.isNotEmpty) {
      where.add(
        "(receipt_no LIKE ? ESCAPE '\\' OR customer_name LIKE ? ESCAPE '\\')",
      );
      args.addAll([_like(q), _like(q)]);
    }
    final rows = await db.query(
      'sales',
      where: where.isEmpty ? null : where.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: 'created_at DESC, id DESC',
      limit: limit,
    );
    return rows.map(Sale.fromMap).toList();
  }

  Future<SaleDetail?> saleDetail(int id) async {
    final saleRows =
        await db.query('sales', where: 'id = ?', whereArgs: [id], limit: 1);
    if (saleRows.isEmpty) return null;
    final itemRows = await db.query(
      'sale_items',
      where: 'sale_id = ?',
      whereArgs: [id],
      orderBy: 'id ASC',
    );
    return SaleDetail(
      sale: Sale.fromMap(saleRows.first),
      items: itemRows.map(SaleItem.fromMap).toList(),
    );
  }

  /// Refunds a completed sale: stock goes back, any credit taken for it
  /// is reversed on the ledger, status becomes `refunded`.
  Future<void> refundSale(int id, {required String actor}) =>
      _reverseSale(id, actor: actor, status: SaleStatus.refunded);

  /// Voids a completed sale (mistake at the till). Same stock/credit
  /// reversal as a refund; only the status and audit action differ.
  Future<void> voidSale(int id, {required String actor}) =>
      _reverseSale(id, actor: actor, status: SaleStatus.voided);

  Future<void> _reverseSale(
    int id, {
    required String actor,
    required SaleStatus status,
  }) async {
    await db.transaction((txn) async {
      final saleRows = await txn.query(
        'sales',
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (saleRows.isEmpty) throw StateError('Sale $id not found');
      final sale = Sale.fromMap(saleRows.first);
      if (sale.status != SaleStatus.completed) {
        throw StateError(
          'Sale ${sale.receiptNo} is already ${sale.status.dbValue}',
        );
      }
      final itemRows = await txn.query(
        'sale_items',
        where: 'sale_id = ?',
        whereArgs: [id],
      );
      final reason = status == SaleStatus.refunded
          ? 'ငွေပြန်အမ်း ${sale.receiptNo}'
          : 'ဖျက်သိမ်း ${sale.receiptNo}';
      for (final row in itemRows) {
        final item = SaleItem.fromMap(row);
        await txn.rawUpdate(
          'UPDATE products SET stock_base_qty = stock_base_qty + ? '
          'WHERE id = ?',
          [item.baseQty, item.productId],
        );
        await txn.insert('stock_movements', {
          'product_id': item.productId,
          'product_name': item.productName,
          'delta_base_qty': item.baseQty,
          'reason': reason,
          'actor': actor,
          'created_at': _nowIso(),
        });
      }
      // Reverse whatever net credit this sale put on the ledger.
      if (sale.customerId != null) {
        final creditRows = await txn.rawQuery(
          'SELECT COALESCE(SUM(amount), 0) AS v FROM credit_ledger '
          'WHERE sale_id = ?',
          [id],
        );
        final netCredit = _sumInt(creditRows, 'v');
        if (netCredit != 0) {
          await txn.insert('credit_ledger', {
            'customer_id': sale.customerId,
            'amount': -netCredit,
            'note': reason,
            'sale_id': id,
            'actor': actor,
            'created_at': _nowIso(),
          });
        }
      }
      await txn.update(
        'sales',
        {'status': status.dbValue},
        where: 'id = ?',
        whereArgs: [id],
      );
      await _log(
        txn,
        status == SaleStatus.refunded ? 'sale_refund' : 'sale_void',
        '${sale.receiptNo} total=${sale.total}',
        actor,
      );
    });
  }

  // -------------------------------------------------------------------------
  // Held carts
  // -------------------------------------------------------------------------

  Future<int> saveHeldCart(String name, String linesJson) async {
    final id = await db.insert('held_carts', {
      'name': name,
      'lines_json': linesJson,
      'created_at': _nowIso(),
    });
    await _log(db, 'held_cart_save', name, 'system');
    return id;
  }

  Future<List<HeldCart>> listHeldCarts() async {
    final rows = await db.query(
      'held_carts',
      orderBy: 'created_at DESC, id DESC',
    );
    return rows.map(HeldCart.fromMap).toList();
  }

  Future<void> deleteHeldCart(int id) async {
    await db.delete('held_carts', where: 'id = ?', whereArgs: [id]);
    await _log(db, 'held_cart_delete', 'id=$id', 'system');
  }

  // -------------------------------------------------------------------------
  // Staff & PINs
  // -------------------------------------------------------------------------

  Future<List<Staff>> listStaff() async {
    final rows = await db.query('staff', orderBy: 'role ASC, name ASC');
    return rows.map(Staff.fromMap).toList();
  }

  /// Creates or updates a staff member. A PIN is required for a new
  /// member; on update, a null/empty [pin] keeps the existing one.
  /// PINs must be unique among active staff so [staffByPin] is unambiguous.
  Future<int> saveStaff({
    int? id,
    required String name,
    required StaffRole role,
    String? pin,
  }) async {
    final trimmedPin = pin?.trim() ?? '';
    if (id == null && trimmedPin.isEmpty) {
      throw ArgumentError('A PIN is required for new staff');
    }
    return db.transaction((txn) async {
      if (trimmedPin.isNotEmpty) {
        final clash = await txn.query(
          'staff',
          columns: ['id'],
          where: 'pin_hash = ? AND is_active = 1 AND id != ?',
          whereArgs: [_pinHash(trimmedPin), id ?? -1],
          limit: 1,
        );
        if (clash.isNotEmpty) {
          throw ArgumentError('That PIN is already used by another staff member');
        }
      }
      final int staffId;
      if (id == null) {
        staffId = await txn.insert('staff', {
          'name': name,
          'role': role.dbValue,
          'pin_hash': _pinHash(trimmedPin),
          'is_active': 1,
        });
      } else {
        staffId = id;
        await txn.update(
          'staff',
          {
            'name': name,
            'role': role.dbValue,
            if (trimmedPin.isNotEmpty) 'pin_hash': _pinHash(trimmedPin),
          },
          where: 'id = ?',
          whereArgs: [id],
        );
      }
      await _log(txn, 'staff_save', '$name (${role.dbValue})', 'system');
      return staffId;
    });
  }

  /// Deactivates a staff member (history keeps their name). The last
  /// active owner cannot be removed, so the shop can never lock itself out.
  Future<void> deleteStaff(int id, {required String actor}) async {
    await db.transaction((txn) async {
      final rows = await txn.query(
        'staff',
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (rows.isEmpty) return;
      final staff = Staff.fromMap(rows.first);
      if (staff.role == StaffRole.owner && staff.isActive) {
        final owners = await txn.rawQuery(
          "SELECT COUNT(*) AS c FROM staff "
          "WHERE role = 'owner' AND is_active = 1",
        );
        if (_sumInt(owners, 'c') <= 1) {
          throw StateError('Cannot remove the last active owner');
        }
      }
      await txn.update(
        'staff',
        {'is_active': 0},
        where: 'id = ?',
        whereArgs: [id],
      );
      await _log(txn, 'staff_delete', staff.name, actor);
    });
  }

  /// Returns the active staff member with this PIN, or null.
  Future<Staff?> staffByPin(String pin) async {
    final rows = await db.query(
      'staff',
      where: 'pin_hash = ? AND is_active = 1',
      whereArgs: [_pinHash(pin.trim())],
      limit: 1,
    );
    return rows.isEmpty ? null : Staff.fromMap(rows.first);
  }

  // -------------------------------------------------------------------------
  // Audit log
  // -------------------------------------------------------------------------

  Future<List<AuditEntry>> listAudit({int limit = 200}) async {
    final rows = await db.query(
      'audit_log',
      orderBy: 'created_at DESC, id DESC',
      limit: limit,
    );
    return rows.map(AuditEntry.fromMap).toList();
  }

  Future<void> addAudit(String action, String detail, String actor) =>
      _log(db, action, detail, actor);

  // -------------------------------------------------------------------------
  // Reports
  // -------------------------------------------------------------------------

  Future<Map<PaymentMethod, int>> _byMethod(
    String startIso,
    String endIso,
  ) async {
    final result = <PaymentMethod, int>{
      for (final method in PaymentMethod.values) method: 0,
    };
    final rows = await db.rawQuery(
      'SELECT payment_method, COALESCE(SUM(total), 0) AS v FROM sales '
      "WHERE status = 'completed' AND created_at >= ? AND created_at < ? "
      'GROUP BY payment_method',
      [startIso, endIso],
    );
    for (final row in rows) {
      final method =
          PaymentMethodX.fromDb((row['payment_method'] ?? 'cash').toString());
      result[method] = (result[method] ?? 0) + _sumInt([row], 'v');
    }
    return result;
  }

  Future<DashboardData> dashboard() async {
    final now = DateTime.now();
    final dayStart = DateTime(now.year, now.month, now.day);
    final dayEnd = dayStart.add(const Duration(days: 1));

    final today = await db.rawQuery(
      'SELECT COALESCE(SUM(total), 0) AS sales, '
      'COALESCE(SUM(profit_estimate), 0) AS profit, COUNT(*) AS c '
      "FROM sales WHERE status = 'completed' "
      'AND created_at >= ? AND created_at < ?',
      [dayStart.toIso8601String(), dayEnd.toIso8601String()],
    );
    final low = await db.rawQuery(
      'SELECT COUNT(*) AS c FROM products '
      'WHERE is_active = 1 AND stock_base_qty <= low_stock_threshold',
    );
    final expiringCutoff = _dateOnly(now.add(const Duration(days: 30)));
    final expiring = await db.rawQuery(
      'SELECT COUNT(*) AS c FROM products WHERE is_active = 1 '
      'AND expiry_date IS NOT NULL AND expiry_date <= ? '
      'AND stock_base_qty > 0',
      [expiringCutoff],
    );
    // Only positive per-person balances count: one customer's overpayment
    // must not hide another customer's debt.
    final credit = await db.rawQuery(
      'SELECT COALESCE(SUM(balance), 0) AS v FROM ('
      'SELECT SUM(amount) AS balance FROM credit_ledger '
      'GROUP BY customer_id HAVING balance > 0)',
    );
    final supplier = await db.rawQuery(
      'SELECT COALESCE(SUM(balance), 0) AS v FROM ('
      'SELECT SUM(amount) AS balance FROM supplier_ledger '
      'GROUP BY supplier_id HAVING balance > 0)',
    );

    return DashboardData(
      todaySales: _sumInt(today, 'sales'),
      todayProfit: _sumInt(today, 'profit'),
      todayCount: _sumInt(today, 'c'),
      lowStockCount: _sumInt(low, 'c'),
      expiringCount: _sumInt(expiring, 'c'),
      creditOutstanding: _sumInt(credit, 'v'),
      supplierOwed: _sumInt(supplier, 'v'),
      stockValue: await stockValue(),
    );
  }

  /// Daily close for [day] (time of day is ignored).
  Future<DaySummary> daySummary(DateTime day) async {
    final start = DateTime(day.year, day.month, day.day);
    final end = start.add(const Duration(days: 1));
    final startIso = start.toIso8601String();
    final endIso = end.toIso8601String();

    final completed = await db.rawQuery(
      'SELECT COALESCE(SUM(total), 0) AS sales, '
      'COALESCE(SUM(profit_estimate), 0) AS profit, COUNT(*) AS c '
      "FROM sales WHERE status = 'completed' "
      'AND created_at >= ? AND created_at < ?',
      [startIso, endIso],
    );
    // Cash into the drawer: cash sales (paid - change = total) plus cash
    // paid towards credit sales, minus cash handed back on refunds.
    final cashIn = await db.rawQuery(
      'SELECT COALESCE(SUM(paid_amount - change_amount), 0) AS v '
      "FROM sales WHERE status = 'completed' "
      "AND payment_method IN ('cash', 'credit') "
      'AND created_at >= ? AND created_at < ?',
      [startIso, endIso],
    );
    final cashRefunds = await db.rawQuery(
      'SELECT COALESCE(SUM(total), 0) AS v FROM sales '
      "WHERE status = 'refunded' AND payment_method = 'cash' "
      'AND created_at >= ? AND created_at < ?',
      [startIso, endIso],
    );
    final refunds = await db.rawQuery(
      'SELECT COALESCE(SUM(total), 0) AS v FROM sales '
      "WHERE status = 'refunded' "
      'AND created_at >= ? AND created_at < ?',
      [startIso, endIso],
    );
    final creditGiven = await db.rawQuery(
      'SELECT COALESCE(SUM(amount), 0) AS v FROM credit_ledger '
      'WHERE amount > 0 AND created_at >= ? AND created_at < ?',
      [startIso, endIso],
    );

    return DaySummary(
      day: start,
      totalSales: _sumInt(completed, 'sales'),
      profit: _sumInt(completed, 'profit'),
      saleCount: _sumInt(completed, 'c'),
      byMethod: await _byMethod(startIso, endIso),
      cashExpected: _sumInt(cashIn, 'v') - _sumInt(cashRefunds, 'v'),
      creditGiven: _sumInt(creditGiven, 'v'),
      refundsTotal: _sumInt(refunds, 'v'),
    );
  }

  /// Completed-sales summary between [from] and [to]. A [to] at exactly
  /// midnight includes that whole day.
  Future<RangeSummary> rangeSummary(DateTime from, DateTime to) async {
    final end = _rangeEndExclusive(to);
    final rows = await db.rawQuery(
      'SELECT COALESCE(SUM(total), 0) AS sales, '
      'COALESCE(SUM(profit_estimate), 0) AS profit, COUNT(*) AS c '
      "FROM sales WHERE status = 'completed' "
      'AND created_at >= ? AND created_at < ?',
      [from.toIso8601String(), end.toIso8601String()],
    );
    return RangeSummary(
      totalSales: _sumInt(rows, 'sales'),
      profit: _sumInt(rows, 'profit'),
      saleCount: _sumInt(rows, 'c'),
      byMethod: await _byMethod(
        from.toIso8601String(),
        end.toIso8601String(),
      ),
    );
  }

  /// Best sellers by revenue in the range (completed sales only).
  /// Quantities are converted to base units.
  Future<List<TopProduct>> topProducts(
    DateTime from,
    DateTime to, {
    int limit = 10,
  }) async {
    final end = _rangeEndExclusive(to);
    final rows = await db.rawQuery(
      'SELECT i.product_name AS name, '
      'COALESCE(SUM(i.qty * i.unit_factor), 0) AS qty_base, '
      'COALESCE(SUM(i.line_total), 0) AS revenue '
      'FROM sale_items i JOIN sales s ON s.id = i.sale_id '
      "WHERE s.status = 'completed' "
      'AND s.created_at >= ? AND s.created_at < ? '
      'GROUP BY i.product_id, i.product_name '
      'ORDER BY revenue DESC LIMIT ?',
      [from.toIso8601String(), end.toIso8601String(), limit],
    );
    return rows
        .map(
          (row) => TopProduct(
            name: (row['name'] ?? '').toString(),
            qtyBase: _sumInt([row], 'qty_base'),
            revenue: _sumInt([row], 'revenue'),
          ),
        )
        .toList();
  }

  /// All 12 months of [year], zero-filled (completed sales only).
  Future<List<MonthSummary>> monthlySummary(int year) async {
    final start = DateTime(year, 1, 1);
    final end = DateTime(year + 1, 1, 1);
    final rows = await db.rawQuery(
      "SELECT CAST(strftime('%m', created_at) AS INTEGER) AS m, "
      'COALESCE(SUM(total), 0) AS sales, '
      'COALESCE(SUM(profit_estimate), 0) AS profit, COUNT(*) AS c '
      "FROM sales WHERE status = 'completed' "
      'AND created_at >= ? AND created_at < ? '
      'GROUP BY m',
      [start.toIso8601String(), end.toIso8601String()],
    );
    final byMonth = <int, Map<String, Object?>>{
      for (final row in rows) _sumInt([row], 'm'): row,
    };
    return [
      for (var month = 1; month <= 12; month++)
        MonthSummary(
          year: year,
          month: month,
          totalSales: _sumInt(
              [if (byMonth[month] != null) byMonth[month]!], 'sales'),
          profit: _sumInt(
              [if (byMonth[month] != null) byMonth[month]!], 'profit'),
          saleCount:
              _sumInt([if (byMonth[month] != null) byMonth[month]!], 'c'),
        ),
    ];
  }

  // -------------------------------------------------------------------------
  // Sample data
  // -------------------------------------------------------------------------

  Future<bool> hasSampleData() async {
    final rows = await db.rawQuery(
      'SELECT '
      '(SELECT COUNT(*) FROM products WHERE is_sample = 1) + '
      '(SELECT COUNT(*) FROM customers WHERE is_sample = 1) + '
      '(SELECT COUNT(*) FROM suppliers WHERE is_sample = 1) AS c',
    );
    return _sumInt(rows, 'c') > 0;
  }

  /// Removes sample products/customers/supplier with their ledger entries
  /// and stock movements. Settings, staff, categories and any real sales
  /// history are kept. Sample data is never re-seeded afterwards.
  Future<void> clearSampleData({required String actor}) async {
    await db.transaction((txn) async {
      await txn.execute(
        'DELETE FROM stock_movements WHERE product_id IN '
        '(SELECT id FROM products WHERE is_sample = 1)',
      );
      await txn.execute(
        'DELETE FROM product_units WHERE product_id IN '
        '(SELECT id FROM products WHERE is_sample = 1)',
      );
      await txn.delete('products', where: 'is_sample = 1');
      await txn.execute(
        'DELETE FROM credit_ledger WHERE customer_id IN '
        '(SELECT id FROM customers WHERE is_sample = 1)',
      );
      await txn.delete('customers', where: 'is_sample = 1');
      await txn.execute(
        'DELETE FROM supplier_ledger WHERE supplier_id IN '
        '(SELECT id FROM suppliers WHERE is_sample = 1)',
      );
      await txn.delete('suppliers', where: 'is_sample = 1');
      await txn.insert(
        'settings',
        {'key': 'sample_seeded', 'value': '1'},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      await _log(txn, 'sample_clear', 'နမူနာ အချက်အလက် ဖျက်ပြီး', actor);
    });
  }
}
