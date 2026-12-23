import 'package:flutter_test/flutter_test.dart';

import '../lib/domain/escpos.dart';
import '../lib/domain/payments.dart';
import '../lib/models/models.dart';

void main() {
  group('split payments (validateSplit)', () {
    test('exact single cash payment', () {
      final result = validateSplit(
        total: 10000,
        splits: [PaymentSplit(PaymentMethod.cash, 10000)],
      );
      expect(result.paidNow, 10000);
      expect(result.creditAmount, 0);
      expect(result.change, 0);
    });

    test('exact split across cash and KBZ Pay', () {
      final result = validateSplit(
        total: 10000,
        splits: [
          PaymentSplit(PaymentMethod.cash, 4000),
          PaymentSplit(PaymentMethod.kbzPay, 6000),
        ],
      );
      expect(result.paidNow, 10000);
      expect(result.creditAmount, 0);
      expect(result.change, 0);
    });

    test('cash overpay becomes change, paidNow stays at the total', () {
      final result = validateSplit(
        total: 10000,
        splits: [PaymentSplit(PaymentMethod.cash, 15000)],
      );
      expect(result.paidNow, 10000);
      expect(result.creditAmount, 0);
      expect(result.change, 5000);
    });

    test('cash overpay on top of a mobile-money split', () {
      final result = validateSplit(
        total: 10000,
        splits: [
          PaymentSplit(PaymentMethod.kbzPay, 6000),
          PaymentSplit(PaymentMethod.cash, 5000),
        ],
      );
      expect(result.paidNow, 10000);
      expect(result.change, 1000);
    });

    test('underpaid without credit throws', () {
      expect(
        () => validateSplit(
          total: 10000,
          splits: [PaymentSplit(PaymentMethod.cash, 5000)],
        ),
        throwsArgumentError,
      );
      expect(
        () => validateSplit(total: 10000, splits: const []),
        throwsArgumentError,
      );
    });

    test('overpay beyond cash throws (mobile money gives no change)', () {
      expect(
        () => validateSplit(
          total: 10000,
          splits: [PaymentSplit(PaymentMethod.kbzPay, 12000)],
        ),
        throwsArgumentError,
      );
      // Even with cash present, the non-cash part alone may not
      // exceed the total.
      expect(
        () => validateSplit(
          total: 10000,
          splits: [
            PaymentSplit(PaymentMethod.wavePay, 11000),
            PaymentSplit(PaymentMethod.cash, 1000),
          ],
        ),
        throwsArgumentError,
      );
    });

    test('credit split: part paid now, part on credit', () {
      final result = validateSplit(
        total: 10000,
        splits: [
          PaymentSplit(PaymentMethod.cash, 4000),
          PaymentSplit(PaymentMethod.credit, 6000),
        ],
      );
      expect(result.paidNow, 4000);
      expect(result.creditAmount, 6000);
      expect(result.change, 0);
      expect(result.paidNow + result.creditAmount, 10000);
    });

    test('full credit sale', () {
      final result = validateSplit(
        total: 7500,
        splits: [PaymentSplit(PaymentMethod.credit, 7500)],
      );
      expect(result.paidNow, 0);
      expect(result.creditAmount, 7500);
      expect(result.change, 0);
    });

    test('zero splits are ignored', () {
      final result = validateSplit(
        total: 10000,
        splits: [
          PaymentSplit(PaymentMethod.cash, 10000),
          PaymentSplit(PaymentMethod.kbzPay, 0),
          PaymentSplit(PaymentMethod.credit, 0),
        ],
      );
      expect(result.paidNow, 10000);
      expect(result.creditAmount, 0);
      expect(result.change, 0);
    });
  });

  group('loyalty points', () {
    test('one point per full 1,000 MMK', () {
      expect(loyaltyPointsEarned(0), 0);
      expect(loyaltyPointsEarned(999), 0);
      expect(loyaltyPointsEarned(1000), 1);
      expect(loyaltyPointsEarned(12500), 12);
      expect(loyaltyPointsEarned(100000), 100);
    });

    test('one point redeems for 10 MMK', () {
      expect(loyaltyPointValueMmk, 10);
      expect(loyaltyRedeemValue(0), 0);
      expect(loyaltyRedeemValue(1), 10);
      expect(loyaltyRedeemValue(25), 250);
    });
  });

  group('bulk price adjustment', () {
    test('plus and minus percent', () {
      expect(bulkAdjustedPrice(1000, 10), 1100);
      expect(bulkAdjustedPrice(1000, -10), 900);
      expect(bulkAdjustedPrice(5500, 10), 6050);
      expect(bulkAdjustedPrice(1000, 0), 1000);
    });

    test('zero price stays zero', () {
      expect(bulkAdjustedPrice(0, 10), 0);
      expect(bulkAdjustedPrice(0, -10), 0);
    });
  });

  group('stocktake and reorder', () {
    test('stocktakeVariance is counted minus system', () {
      expect(stocktakeVariance(systemQty: 100, countedQty: 95), -5);
      expect(stocktakeVariance(systemQty: 100, countedQty: 103), 3);
      expect(stocktakeVariance(systemQty: 100, countedQty: 100), 0);
      expect(stocktakeVariance(systemQty: 0, countedQty: 0), 0);
    });

    test('suggestedReorderQty tops up to twice the threshold', () {
      // Called for low-stock products: order up to 2 x threshold,
      // and never suggest less than the threshold itself.
      expect(suggestedReorderQty(stockQty: 10, threshold: 10), 10);
      expect(suggestedReorderQty(stockQty: 2, threshold: 10), 18);
      expect(suggestedReorderQty(stockQty: 0, threshold: 5), 10);
      expect(suggestedReorderQty(stockQty: 11, threshold: 10), 10);
    });
  });

  group('ESC/POS raster packing', () {
    test('header bytes and bit packing of a known 8x2 pattern', () {
      final bytes = packRasterRows([
        [0, 255, 0, 255, 0, 255, 0, 255], // 10101010
        [255, 255, 0, 0, 255, 255, 0, 0], // 00110011
      ]);
      expect(bytes, [
        0x1D, 0x76, 0x30, 0x00, // GS v 0, normal mode
        0x01, 0x00, // width: 1 byte
        0x02, 0x00, // height: 2 rows
        0xAA, 0x33,
      ]);
    });

    test('width is padded up to a multiple of 8 pixels', () {
      final bytes = packRasterRows([
        [0, 0, 0],
      ]);
      expect(bytes.sublist(4, 8), [0x01, 0x00, 0x01, 0x00]);
      expect(bytes[8], 0xE0); // 11100000, padding stays white
      expect(bytes.length, 9);
    });

    test('ragged rows are padded with white to the widest row', () {
      final bytes = packRasterRows([
        [0, 0, 0, 0, 0, 0, 0, 0, 0], // 9 dark pixels
        [0],
      ]);
      expect(bytes.sublist(4, 8), [0x02, 0x00, 0x02, 0x00]);
      expect(bytes.sublist(8), [0xFF, 0x80, 0x80, 0x00]);
    });

    test('threshold decides dark vs white', () {
      // Default threshold 128: 127 prints, 128 does not.
      final byDefault = packRasterRows([
        [127, 128, 255, 255, 255, 255, 255, 255],
      ]);
      expect(byDefault[8], 0x80);
      // A higher threshold makes mid-gray print too.
      final raised = packRasterRows(
        [
          [150, 255, 255, 255, 255, 255, 255, 255],
        ],
        threshold: 200,
      );
      expect(raised[8], 0x80);
    });

    test('empty input is just a zero-size header', () {
      expect(packRasterRows([]), [0x1D, 0x76, 0x30, 0x00, 0, 0, 0, 0]);
    });

    test('command bytes: init, feed, cut, drawer kick', () {
      expect(escPosInit(), [0x1B, 0x40]);
      expect(escPosFeedLines(3), [0x1B, 0x64, 3]);
      expect(escPosCut(), [0x1D, 0x56, 0x00]);
      expect(escPosDrawerKick(), [0x1B, 0x70, 0x00, 25, 250]);
    });

    test('text line is ASCII-only with LF', () {
      expect(escPosTextLine('Mm Shop'), [...'Mm Shop'.codeUnits, 0x0A]);
      // Burmese cannot render in printer text mode: becomes '?'.
      expect(escPosTextLine('က'), [0x3F, 0x0A]);
    });
  });

  group('gap-feature model defaults', () {
    test('sale detail payments default to empty (legacy sales)', () {
      final detail = SaleDetail(
        sale: Sale(
          receiptNo: 'R-1',
          createdAt: DateTime(2026, 12, 23),
          paymentMethod: PaymentMethod.cash,
          total: 10000,
          paidAmount: 10000,
        ),
        items: const [],
      );
      expect(detail.payments, isEmpty);
      expect(detail.sale.pointsEarned, 0);
      expect(detail.sale.pointsRedeemed, 0);
    });

    test('printer IP defaults to unset', () {
      expect(const ShopSettings().printerIp, '');
    });
  });
}
