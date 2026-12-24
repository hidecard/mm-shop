import 'package:flutter_test/flutter_test.dart';

import '../lib/domain/cart.dart';
import '../lib/domain/credit.dart';
import '../lib/domain/money.dart';
import '../lib/models/models.dart';

Product _product({
  int id = 1,
  String name = 'ကြက်ဥ',
  int cost = 280,
  int retail = 350,
  String baseUnit = 'လုံး',
}) =>
    Product(
      id: id,
      name: name,
      costPrice: cost,
      retailPrice: retail,
      baseUnit: baseUnit,
      stockBaseQty: 300,
    );

void main() {
  group('money', () {
    test('formatMmk groups thousands and appends label', () {
      expect(formatMmk(0), '0 MMK');
      expect(formatMmk(500), '500 MMK');
      expect(formatMmk(1250000), '1,250,000 MMK');
      expect(formatMmk(-2000), '-2,000 MMK');
      expect(formatMmk(1250000, ''), '1,250,000');
      expect(formatMmk(7500, 'ကျပ်'), '7,500 ကျပ်');
    });

    test('parseMmk strips commas and spaces', () {
      expect(parseMmk('1,250,000'), 1250000);
      expect(parseMmk(' 5000 '), 5000);
      expect(parseMmk('-2,000'), -2000);
      expect(parseMmk(''), isNull);
      expect(parseMmk('abc'), isNull);
    });

    test('formatQty groups thousands', () {
      expect(formatQty(1200), '1,200');
      expect(formatQty(5), '5');
    });
  });

  group('cart totals', () {
    test('simple cart without discount or tax', () {
      final lines = [
        CartLine(product: _product(), qty: 10, unitPrice: 350),
      ];
      final totals = calculateCart(lines);
      expect(totals.subtotal, 3500);
      expect(totals.discountAmount, 0);
      expect(totals.taxable, 3500);
      expect(totals.taxAmount, 0);
      expect(totals.total, 3500);
      expect(totals.profitEstimate, 3500 - 2800);
    });

    test('discount then tax, rounded to integer MMK', () {
      final lines = [
        CartLine(
          product: _product(cost: 600, retail: 850),
          qty: 3,
          unitPrice: 850,
        ),
      ];
      // subtotal 2550, discount 550 -> taxable 2000, 5% tax = 100.
      final totals =
          calculateCart(lines, discountAmount: 550, taxPercent: 5);
      expect(totals.subtotal, 2550);
      expect(totals.taxable, 2000);
      expect(totals.taxAmount, 100);
      expect(totals.total, 2100);
      // Profit excludes tax: 2000 - 1800 cost.
      expect(totals.profitEstimate, 200);
    });

    test('discount is clamped to the subtotal', () {
      final lines = [CartLine(product: _product(), qty: 2, unitPrice: 350)];
      final totals = calculateCart(lines, discountAmount: 99999);
      expect(totals.discountAmount, 700);
      expect(totals.total, 0);
    });

    test('percentDiscount rounds and clamps', () {
      expect(percentDiscount(10000, 10), 1000);
      expect(percentDiscount(2550, 10), 255);
      expect(percentDiscount(999, 10), 100); // 99.9 rounds to 100
      expect(percentDiscount(10000, 150), 10000);
      expect(percentDiscount(10000, 0), 0);
    });

    test('multi-unit line: baseQty, lineTotal, lineCost', () {
      final egg = _product();
      const card = ProductUnit(
        id: 7,
        productId: 1,
        name: 'ကတ်',
        factor: 30,
        price: 10000,
      );
      final line = CartLine(product: egg, unit: card, qty: 2, unitPrice: 10000);
      expect(line.unitName, 'ကတ်');
      expect(line.unitFactor, 30);
      expect(line.baseQty, 60);
      expect(line.lineTotal, 20000);
      expect(line.lineCost, 60 * 280);

      final totals = calculateCart([line]);
      expect(totals.total, 20000);
      expect(totals.profitEstimate, 20000 - 16800);
    });

    test('base-unit line defaults', () {
      final line = CartLine(product: _product(), qty: 4, unitPrice: 350);
      expect(line.unitName, 'လုံး');
      expect(line.unitFactor, 1);
      expect(line.baseQty, 4);
      expect(line.copyWith(qty: 5).qty, 5);
      expect(line.copyWith(unitPrice: 320).unitPrice, 320);
    });

    test('cart line JSON round-trip keeps unit', () {
      final egg = _product();
      const card = ProductUnit(
        id: 7,
        productId: 1,
        name: 'ကတ်',
        factor: 30,
        price: 10000,
      );
      final line = CartLine(product: egg, unit: card, qty: 2, unitPrice: 9800);
      final restored = CartLine.fromJson(
        Map<String, dynamic>.from(line.toJson()),
        egg,
      );
      expect(restored.qty, 2);
      expect(restored.unitPrice, 9800);
      expect(restored.unitName, 'ကတ်');
      expect(restored.unitFactor, 30);
      expect(restored.baseQty, 60);
    });

    test('changeFor never goes negative', () {
      expect(changeFor(total: 3500, paid: 5000), 1500);
      expect(changeFor(total: 3500, paid: 3500), 0);
      expect(changeFor(total: 3500, paid: 3000), 0);
    });

    test('canCheckout rules', () {
      final lines = [CartLine(product: _product(), qty: 1, unitPrice: 350)];
      expect(canCheckout([], total: 0, paidAmount: 0), isFalse);
      expect(canCheckout(lines, total: 350, paidAmount: 350), isTrue);
      expect(canCheckout(lines, total: 350, paidAmount: 300), isFalse);
      // Credit may be partial, but needs a customer.
      expect(
        canCheckout(
          lines,
          total: 350,
          paidAmount: 100,
          paymentMethod: PaymentMethod.credit,
          customerId: 3,
        ),
        isTrue,
      );
      expect(
        canCheckout(
          lines,
          total: 350,
          paidAmount: 100,
          paymentMethod: PaymentMethod.credit,
        ),
        isFalse,
      );
    });
  });

  group('credit + licence', () {
    test('creditBalance sums signed entries', () {
      expect(creditBalance([25000, -10000, 5000]), 20000);
      expect(creditBalance([]), 0);
      expect(creditBalance([-500]), -500);
    });

    test('daysOverdue counts calendar days', () {
      final now = DateTime(2026, 12, 23, 15, 30);
      expect(daysOverdue(DateTime(2026, 12, 23, 9), now), 0);
      expect(daysOverdue(DateTime(2026, 12, 16), now), 7);
      expect(daysOverdue(DateTime(2026, 11, 23), now), 30);
      expect(daysOverdue(DateTime(2026, 12, 24), now), 0);
    });

    test('agingLabel buckets', () {
      expect(agingLabel(0, true), 'Today');
      expect(agingLabel(5, true), '1-7 days');
      expect(agingLabel(45, true), '31-60 days');
      expect(agingLabel(120, true), 'Over 90 days');
      expect(agingLabel(0, false), 'ဒီနေ့');
    });

    test('licence format check', () {
      expect(isValidLicenceFormat('MMSHOP-AB12-CD34-EF56'), isTrue);
      expect(isValidLicenceFormat('MMSHOP-1234-5678-90AB'), isTrue);
      expect(isValidLicenceFormat('mmshop-ab12-cd34-ef56'), isFalse);
      expect(isValidLicenceFormat('MMSHOP-AB1-CD34-EF56'), isFalse);
      expect(isValidLicenceFormat('MMSHOP-AB12-CD34'), isFalse);
      expect(isValidLicenceFormat(''), isFalse);
    });
  });

  group('daily close math (pure)', () {
    test('day totals from cart calculations', () {
      // Three sales in a day: cash, KBZ Pay with discount, credit partial.
      final sale1 = calculateCart([
        CartLine(product: _product(), qty: 10, unitPrice: 350),
      ]);
      final sale2 = calculateCart(
        [CartLine(product: _product(cost: 600, retail: 850), qty: 4, unitPrice: 850)],
        discountAmount: 400,
      );
      final sale3 = calculateCart([
        CartLine(product: _product(cost: 4500, retail: 5500), qty: 2, unitPrice: 5500),
      ]);

      final day = DaySummary(
        day: DateTime(2026, 12, 23),
        totalSales: sale1.total + sale2.total + sale3.total,
        profit:
            sale1.profitEstimate + sale2.profitEstimate + sale3.profitEstimate,
        saleCount: 3,
        byMethod: {
          PaymentMethod.cash: sale1.total,
          PaymentMethod.kbzPay: sale2.total,
          PaymentMethod.credit: sale3.total,
        },
        // Cash drawer: cash sale in full + 5000 paid towards credit.
        cashExpected: sale1.total + 5000,
        creditGiven: sale3.total - 5000,
      );

      expect(day.totalSales, 3500 + 3000 + 11000);
      expect(day.byMethod[PaymentMethod.cash], 3500);
      expect(day.byMethod[PaymentMethod.credit], 11000);
      expect(day.cashExpected, 8500);

      // Drawer breakdown: KBZ/credit sales never touch cash; cash
      // expenses do (Smith's screenshot: cash sales 3,850, sample
      // cash expenses 17,000 -> expected -13,150, now explained by
      // the breakdown rows).
      final drawer = DaySummary(
        day: DateTime(2026, 12, 24),
        cashSales: 3850,
        cashExpenses: 17000,
        cashExpected: 3850 - 17000,
      );
      expect(drawer.cashExpected, -13150);
      expect(
        drawer.openingFloat +
            drawer.cashSales -
            drawer.cashRefunds -
            drawer.cashExpenses +
            drawer.cashIn -
            drawer.cashOut,
        drawer.cashExpected,
      );
      expect(day.creditGiven, 6000);
      expect(day.profit, 700 + 600 + 2000);
    });
  });

  group('model map round-trips', () {
    test('product toMap/fromMap', () {
      const product = Product(
        id: 9,
        name: 'ဆပ်ပြာ',
        nameEn: 'Soap',
        barcode: '8850001000097',
        categoryId: 5,
        costPrice: 700,
        retailPrice: 1000,
        wholesalePrice: 900,
        baseUnit: 'တုံး',
        stockBaseQty: 120,
        lowStockThreshold: 20,
        expiryDate: '2027-06-01',
        variantLabel: 'အနံ့ပြင်း',
        isSample: true,
      );
      final restored = Product.fromMap(product.toMap());
      expect(restored.name, product.name);
      expect(restored.categoryId, 5);
      expect(restored.expiryDate, '2027-06-01');
      expect(restored.isSample, isTrue);
      expect(restored.isActive, isTrue);
    });

    test('payment method db values', () {
      for (final method in PaymentMethod.values) {
        expect(PaymentMethodX.fromDb(method.dbValue), method);
      }
      expect(PaymentMethodX.fromDb('unknown'), PaymentMethod.cash);
      expect(PaymentMethod.credit.label(false), 'အကြွေး');
      expect(PaymentMethod.cash.label(true), 'Cash');
    });

    test('settings defaults', () {
      const settings = ShopSettings();
      expect(settings.shopName, 'Mm Shop');
      expect(settings.taxPercent, 0);
      expect(settings.currencyLabel, 'MMK');
      expect(settings.language, 'my');
      expect(settings.copyWith(language: 'en').isEnglish, isTrue);
    });
  });
}
