import 'package:flutter_test/flutter_test.dart';

import '../lib/models/models.dart';
import '../lib/services/csv_service.dart';

void main() {
  group('products CSV', () {
    test('round-trip with Burmese, commas and quotes in names', () {
      const products = [
        Product(
          id: 1,
          name: 'ဆန်, ဧရာဝတီ "အထူး"',
          nameEn: 'Rice, Special',
          barcode: '8850001000011',
          categoryId: 1,
          costPrice: 2500,
          retailPrice: 3000,
          wholesalePrice: 2800,
          baseUnit: 'ပြည်',
          stockBaseQty: 240,
          lowStockThreshold: 24,
          variantLabel: 'အသစ်',
        ),
        Product(
          id: 2,
          name: 'ကြက်ဥ',
          nameEn: 'Egg',
          barcode: '8850001000035',
          categoryId: 1,
          costPrice: 280,
          retailPrice: 350,
          wholesalePrice: 320,
          baseUnit: 'လုံး',
          stockBaseQty: 300,
          lowStockThreshold: 60,
          expiryDate: '2027-01-02',
        ),
      ];
      final units = <int, List<ProductUnit>>{
        1: const [
          ProductUnit(id: 1, productId: 1, name: 'အိတ်', factor: 24, price: 70000),
        ],
        2: const [
          ProductUnit(id: 2, productId: 2, name: 'ကတ်', factor: 30, price: 10000),
        ],
      };

      final csv = productsToCsv(products, units);
      expect(csv, contains('name,name_en,barcode'));
      expect(csv, contains('အိတ်:24:70000'));

      final parsed = parseProductsCsv(csv);
      expect(parsed, hasLength(2));
      expect(parsed[0].name, 'ဆန်, ဧရာဝတီ "အထူး"');
      expect(parsed[0].nameEn, 'Rice, Special');
      expect(parsed[0].barcode, '8850001000011');
      expect(parsed[0].categoryId, 1);
      expect(parsed[0].costPrice, 2500);
      expect(parsed[0].retailPrice, 3000);
      expect(parsed[0].baseUnit, 'ပြည်');
      expect(parsed[0].stockBaseQty, 240);
      expect(parsed[0].expiryDate, isNull);
      expect(parsed[0].variantLabel, 'အသစ်');
      expect(parsed[0].isActive, isTrue);
      expect(parsed[0].isSample, isFalse);
      expect(parsed[1].name, 'ကြက်ဥ');
      expect(parsed[1].expiryDate, '2027-01-02');
    });

    test('parse tolerates BOM, blank lines and reordered columns', () {
      const csv = '\uFEFFretail_price,name,base_unit\n'
          '1000,ဆပ်ပြာ,တုံး\n'
          '\n'
          '350,ကြက်ဥ,လုံး\n';
      final parsed = parseProductsCsv(csv);
      expect(parsed, hasLength(2));
      expect(parsed[0].name, 'ဆပ်ပြာ');
      expect(parsed[0].retailPrice, 1000);
      expect(parsed[0].baseUnit, 'တုံး');
      expect(parsed[0].lowStockThreshold, 5); // default
      expect(parsed[1].name, 'ကြက်ဥ');
    });

    test('empty input parses to no products', () {
      expect(parseProductsCsv(''), isEmpty);
      expect(parseProductsCsv('name,retail_price\n'), isEmpty);
    });
  });

  group('sales CSV', () {
    test('header and quoted customer name', () {
      final sales = [
        Sale(
          id: 7,
          receiptNo: 'R20261223-0007',
          createdAt: DateTime(2026, 12, 23, 10, 15),
          customerId: 2,
          customerName: 'ဒေါ်မေမေ, လမ်း ၅',
          paymentMethod: PaymentMethod.credit,
          subtotal: 11000,
          total: 11000,
          paidAmount: 5000,
          profitEstimate: 2000,
          actor: 'ဆိုင်ရှင်',
        ),
      ];
      final csv = salesToCsv(sales);
      final lines = csv.split('\r\n');
      expect(lines.first, startsWith('receipt_no,created_at'));
      expect(lines[1], contains('R20261223-0007'));
      expect(lines[1], contains('"ဒေါ်မေမေ, လမ်း ၅"'));
      expect(lines[1], contains('credit'));
      expect(lines[1], contains('11000'));
    });
  });
}
