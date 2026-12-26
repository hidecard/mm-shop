import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../lib/db/app_database.dart';
import '../lib/models/models.dart';
import '../lib/services/backup_service.dart';
import '../lib/services/csv_service.dart';

void main() {
  group('payment methods (audit batch)', () {
    test('MMQR/AYA/Other db round-trip + labels', () {
      for (final m in [
        PaymentMethod.mmqr,
        PaymentMethod.ayaPay,
        PaymentMethod.other,
      ]) {
        expect(PaymentMethodX.fromDb(m.dbValue), m);
        expect(m.label(true), isNotEmpty);
        expect(m.label(false), isNotEmpty);
      }
      expect(PaymentMethod.mmqr.dbValue, 'mmqr');
      expect(PaymentMethod.ayaPay.dbValue, 'aya_pay');
      // Unknown values still fall back to cash (old backups).
      expect(PaymentMethodX.fromDb('unknown'), PaymentMethod.cash);
    });

    test('SalePayment reference round-trips, defaults empty', () {
      const p = SalePayment(
        saleId: 7,
        method: PaymentMethod.mmqr,
        amount: 5000,
        reference: '1234',
      );
      final back = SalePayment.fromMap(p.toMap());
      expect(back.reference, '1234');
      expect(back.method, PaymentMethod.mmqr);
      final legacy = SalePayment.fromMap({
        'sale_id': 7,
        'method': 'cash',
        'amount': 100,
      });
      expect(legacy.reference, '');
    });
  });

  group('CSV exports (audit batch)', () {
    test('credit ledger + balances + stock CSV', () {
      final entry = CreditEntry(
        id: 1,
        customerId: 2,
        amount: 15000,
        note: 'အကြွေး R1',
        saleId: 9,
        actor: 'owner',
        createdAt: DateTime(2026, 12, 26),
      );
      final credit = creditLedgerToCsv([(entry, 'ဦးမောင်')]);
      expect(credit, contains('customer_name'));
      expect(credit, contains('ဦးမောင်'));
      expect(credit, contains('15000'));

      final balances = customerBalancesToCsv(const [
        PersonBalance(id: 2, name: 'ဦးမောင်', phone: '09', amount: 15000),
      ]);
      expect(balances, contains('balance'));
      expect(balances, contains('15000'));

      final stock = stockToCsv(const [
        Product(
          id: 1,
          name: 'ဆန်',
          costPrice: 2500,
          retailPrice: 3000,
          stockBaseQty: 10,
        ),
      ]);
      expect(stock, contains('stock_value_cost'));
      expect(stock, contains('25000'));
      expect(stock, contains('30000'));
    });

    test('sales CSV includes split breakdown with reference', () {
      final sale = Sale(
        id: 5,
        receiptNo: 'R5',
        createdAt: DateTime(2026, 12, 26),
        paymentMethod: PaymentMethod.mmqr,
        total: 8000,
        paidAmount: 8000,
      );
      final csv = salesToCsv(
        [sale],
        paymentsBySale: const {
          5: [
            SalePayment(
              saleId: 5,
              method: PaymentMethod.cash,
              amount: 3000,
            ),
            SalePayment(
              saleId: 5,
              method: PaymentMethod.mmqr,
              amount: 5000,
              reference: '9876',
            ),
          ],
        },
      );
      expect(csv, contains('payments_breakdown'));
      expect(csv, contains('cash:3000;mmqr:5000(9876)'));
    });
  });

  group('backup inspect (audit batch)', () {
    late Directory tmp;
    setUp(() async {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      tmp = await Directory.systemTemp.createTemp('mmshop_backup_test');
    });
    tearDown(() async {
      if (await tmp.exists()) await tmp.delete(recursive: true);
    });

    Future<String> makeDb(String name, {bool mmShopTables = true}) async {
      final path = '${tmp.path}/$name';
      final db = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: AppDatabase.schemaVersion,
          onCreate: (db, v) async {
            if (mmShopTables) {
              await AppDatabase.createSchemaForTest(db);
              await db.insert('settings', {
                'key': 'shop_name',
                'value': 'Test Shop',
              });
            } else {
              await db.execute('CREATE TABLE other (id INTEGER)');
            }
          },
        ),
      );
      await db.close();
      return path;
    }

    test('valid Mm Shop backup previews; foreign sqlite rejected', () async {
      final good = await makeDb('good.db');
      final preview = await BackupService.inspectBackup(good);
      expect(preview, isNotNull);
      expect(preview!.shopName, 'Test Shop');
      expect(preview.saleCount, 0);
      expect(preview.manifestVerified, isFalse);

      final foreign = await makeDb('foreign.db', mmShopTables: false);
      expect(await BackupService.inspectBackup(foreign), isNull);
    });

    test('manifest sha256 mismatch rejects corrupted backup', () async {
      final path = await makeDb('corrupt.db');
      await File('$path.manifest.json').writeAsString(
        '{"app":"mm-shop","sha256":"deadbeef"}',
      );
      expect(await BackupService.inspectBackup(path), isNull);
    });

    test('rollback swap keeps both databases', () async {
      final dbPath = '${tmp.path}/mm_shop.db';
      await File(dbPath).writeAsString('current');
      await File('$dbPath.bak').writeAsString('previous');
      await BackupService.replaceDatabase(
        dbPath: dbPath,
        sourcePath: '$dbPath.bak',
      );
      expect(await File(dbPath).readAsString(), 'previous');
      expect(await File('$dbPath.bak').readAsString(), 'current');
      expect(await BackupService.rollbackExists(dbPath), isTrue);
    });
  });
}
