import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../lib/data/shop_repository.dart';
import '../lib/db/app_database.dart';
import '../lib/domain/cart.dart';
import '../lib/models/models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('service fee cart math', () {
    test('fee on taxable, profit includes fee, tax excluded', () {
      final product = Product(
          id: 1, name: 'A', costPrice: 800, retailPrice: 1000,
          stockBaseQty: 10);
      final totals = calculateCart(
        [CartLine(product: product, qty: 10, unitPrice: 1000)],
        discountAmount: 1000,
        taxPercent: 5,
        serviceFeePercent: 10,
      );
      expect(totals.subtotal, 10000);
      expect(totals.taxable, 9000);
      expect(totals.taxAmount, 450);
      expect(totals.serviceFeeAmount, 900);
      expect(totals.total, 10350);
      expect(totals.profitEstimate, 9000 - 8000 + 900);
    });
  });

  group('v1.3 repository queries', () {
    late ShopRepository repo;

    setUp(() async {
      sqfliteFfiInit();
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: AppDatabase.schemaVersion,
          onCreate: (db, _) => AppDatabase.createSchemaForTest(db),
        ),
      );
      repo = ShopRepository(db, dbPath: inMemoryDatabasePath);
      await repo.seedIfEmpty();
    });

    tearDown(() async => repo.db.close());

    test('settings toggles/print/table/theme round-trip', () async {
      const next = ShopSettings(
        featureDiscount: false,
        featureServiceFee: true,
        serviceFeePercent: 7,
        tableMode: true,
        tableCount: 12,
        themeColor: 0xFF1565C0,
        printPaperMm: 58,
        printCutPaper: false,
        printLogoText: 'LOGO',
        labelText: 'LBL',
      );
      await repo.saveSettings(next);
      final got = await repo.getSettings();
      expect(got.featureDiscount, isFalse);
      expect(got.featureServiceFee, isTrue);
      expect(got.serviceFeePercent, 7);
      expect(got.tableMode, isTrue);
      expect(got.tableCount, 12);
      expect(got.themeColor, 0xFF1565C0);
      expect(got.printPaperMm, 58);
      expect(got.printCutPaper, isFalse);
      expect(got.printLogoText, 'LOGO');
      expect(got.labelText, 'LBL');
    });

    test('catalog/ledger/daily queries on sample data', () async {
      final cats = await repo.categorySummaries();
      expect(cats, isNotEmpty);
      expect(cats.fold(0, (s, c) => s + c.productCount), 12);

      final units = await repo.unitSummaries();
      expect(units, isNotEmpty);
      expect(units.any((u) => u.conversionNote.contains('=')), isTrue);

      final expiry = await repo.expiryList();
      expect(expiry.length, 12);
      // Products without expiry sort last.
      expect(expiry.last.expiryDate, isNull);

      final recv = await repo.receivables();
      expect(recv.fold(0, (s, e) => s + e.amount), 37000);
      expect(recv.every((e) => e.itemCount >= 1), isTrue);

      final pay = await repo.payables();
      expect(pay.fold(0, (s, e) => s + e.amount), 85000);

      final now = DateTime.now();
      final daily = await repo.dailySalesTotals(now.year, now.month);
      expect(daily.length, DateTime(now.year, now.month + 1, 0).day);
    });

    test('checkout with service fee + profit report formulas', () async {
      final products = await repo.listProducts();
      final egg = products.firstWhere((p) => p.nameEn == 'Egg');
      final sale = await repo.checkout(
        lines: [CartLine(product: egg, qty: 10, unitPrice: 350)],
        discountAmount: 500,
        serviceFeePercent: 10,
        paymentMethod: PaymentMethod.cash,
        paidAmount: 10000,
        actor: 'ဆိုင်ရှင်',
      );
      // subtotal 3500, discount 500, taxable 3000, fee 300, total 3300.
      expect(sale.serviceFeeAmount, 300);
      expect(sale.total, 3300);

      await repo.addStaffExpense(
          staffName: 'အရောင်းဝန်ထမ်း', amount: 2000, actor: 'ဆိုင်ရှင်');
      final staff = await repo.staffExpenses(staffName: 'အရောင်းဝန်ထမ်း');
      expect(staff.length, 1);
      expect(staff.first.amount, 2000);

      final now = DateTime.now();
      final report = await repo.profitReport(
          from: DateTime(now.year, now.month, 1), to: now);
      expect(report.totalSales, 3300);
      expect(report.discount, 500);
      expect(report.serviceFee, 300);
      // gross1 = 3500 - 2800 cost = 700; gross2 = 200;
      // expenses sample 17000 + staff 2000 => gross3 = 200 - 19000.
      expect(report.grossProfit1, 700);
      expect(report.grossProfit2, 200);
      expect(report.staffExpenses, 2000);
      expect(report.grossProfit3, 200 - 17000 - 2000);
      expect(report.netProfit, report.grossProfit3 + 300);
      expect(report.receivables, 37000);
      expect(report.payables, 85000);

      final breakdown = await repo.salesBreakdown();
      expect(breakdown.byProductValue.first.value, 3500);
      expect(breakdown.last7.length, 7);

      final purchases = await repo.purchaseBreakdown();
      expect(purchases.last7.length, 7);
    });

    test('expense category filter + wipe keeps staff', () async {
      final cats = await repo.expenseCategories();
      expect(cats, isNotEmpty);
      final filtered = await repo.listExpenses(category: cats.first);
      expect(filtered.every((e) => e.category == cats.first), isTrue);

      await repo.wipeAllData(actor: 'ဆိုင်ရှင်');
      expect(await repo.listProducts(), isEmpty);
      expect(await repo.listStaff(), isNotEmpty);
    });
  });
}
