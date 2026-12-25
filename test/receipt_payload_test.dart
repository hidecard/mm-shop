import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mm_shop/domain/escpos.dart';
import 'package:mm_shop/models/models.dart';
import 'package:mm_shop/services/bluetooth_printer_service.dart';
import 'package:mm_shop/widgets/widget_capture.dart';

/// Smith MP211 receipt 2026-12-25: 2 items, SPP write refused at
/// byte 0 of 114,405. That payload was 576 dots x 1,588 rows —
/// 80mm width + unscaled typography + full 2.18em Myanmar line
/// boxes, mostly white rows. These tests pin the size down:
/// paper-width typography scaling (58mm = 384 dots) and ESC J
/// white-run skipping in the raster packer.
SaleDetail sampleDetail() => SaleDetail(
  sale: Sale(
    receiptNo: 'R20261225-0001',
    createdAt: DateTime(2026, 12, 25, 11, 41),
    paymentMethod: PaymentMethod.cash,
    subtotal: 11850,
    total: 11850,
    paidAmount: 11850,
    actor: 'ဆိုင်ရှင်',
  ),
  items: const [
    SaleItem(
      saleId: 1,
      productId: 1,
      productName: 'ဆပ်ပြာ',
      unitName: 'ပါကင်',
      qty: 1,
      unitPrice: 11000,
      lineTotal: 11000,
    ),
    SaleItem(
      saleId: 1,
      productId: 2,
      productName: 'ခေါက်ဆွဲခြောက်',
      unitName: 'ထုပ်',
      qty: 1,
      unitPrice: 850,
      lineTotal: 850,
    ),
  ],
);

void main() {
  decoderTests();
  group('packRasterReceipt white-run skipping', () {
    List<int> ink(int w) => List.filled(w, 0);
    List<int> white(int w) => List.filled(w, 255);

    test('long white run becomes ESC J feed, not raster rows', () {
      final rows = [
        ink(384),
        ...List.generate(100, (_) => white(384)),
        ink(384),
      ];
      final packed = packRasterReceipt(rows);
      final naive = packRasterRows(rows).length;
      // 2 ink bands (48+8 each) + ESC J 100 (3 bytes).
      expect(packed.length, 2 * (48 + 8) + 3);
      expect(packed.length, lessThan(naive ~/ 10));
      expect(packed, containsAllInOrder([0x1B, 0x4A, 100]));
    });

    test('short white gaps stay in the raster (spacing intact)', () {
      final rows = [ink(384), ...List.generate(5, (_) => white(384)), ink(384)];
      final packed = packRasterReceipt(rows);
      expect(packed.length, 48 * 7 + 8);
    });

    test('leading/trailing blank rows are dropped', () {
      final rows = [
        ...List.generate(50, (_) => white(384)),
        ink(384),
        ...List.generate(50, (_) => white(384)),
      ];
      expect(packRasterReceipt(rows).length, 48 + 8);
      expect(packRasterReceipt([white(384)]), isEmpty);
    });

    test('feed over 255 dots is chunked', () {
      expect(escPosFeedDots(300), [0x1B, 0x4A, 255, 0x1B, 0x4A, 45]);
    });
  });

  group('receipt paper width scaling', () {
    Future<double> receiptHeight(WidgetTester tester, int paperMm) async {
      final settings = ShopSettings(shopName: 'Mm Shop', printPaperMm: paperMm);
      final width = paperMm == 58 ? 384.0 : 576.0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: SizedBox(
                width: width,
                child: ReceiptPaper(detail: sampleDetail(), settings: settings),
              ),
            ),
          ),
        ),
      );
      // No RenderFlex overflow at either paper width.
      expect(tester.takeException(), isNull);
      return tester.getSize(find.byType(ReceiptPaper)).height;
    }

    testWidgets('58mm receipt is ~44% of 80mm payload, no overflow', (
      tester,
    ) async {
      final h80 = await receiptHeight(tester, 80);
      final h58 = await receiptHeight(tester, 58);
      // Raster payload estimate: widthBytes x rows (1-bit packed),
      // before white-run skipping. Device font metrics make rows
      // taller than the test font, but the ratio holds.
      final payload80 = 72 * h80.round();
      final payload58 = 48 * h58.round();
      // ignore: avoid_print
      print(
        'sample receipt payload estimate: 80mm=${payload80}B '
        '(576x${h80.round()}), 58mm=${payload58}B (384x${h58.round()}), '
        'before white-run skipping; was 114405B on device',
      );
      expect(h58, lessThan(h80 * 0.75));
      expect(payload58, lessThan(payload80 * 0.55));
    });
  });
}

/// Decodes a GS v 0 / ESC J payload back into a bitmap the way a
/// printer would, so tests assert on what actually prints.
({int widthDots, int height, double blackRatio, int bands}) decodeRaster(
  List<int> payload,
) {
  var i = 0;
  var widthDots = 0;
  var height = 0;
  var black = 0;
  var bands = 0;
  while (i < payload.length) {
    if (payload[i] == 0x1D &&
        i + 7 < payload.length &&
        payload[i + 1] == 0x76) {
      expect(payload[i + 2], 0x30, reason: 'GS v 0');
      expect(payload[i + 3], 0, reason: 'mode 0 normal');
      final widthBytes = payload[i + 4] + payload[i + 5] * 256;
      final rows = payload[i + 6] + payload[i + 7] * 256;
      expect(rows, lessThanOrEqualTo(32), reason: 'small bands');
      widthDots = widthBytes * 8;
      height += rows;
      bands++;
      i += 8;
      for (var b = 0; b < widthBytes * rows; b++, i++) {
        var v = payload[i];
        while (v != 0) {
          black += v & 1;
          v >>= 1;
        }
      }
    } else if (payload[i] == 0x1B && payload[i + 1] == 0x4A) {
      height += payload[i + 2]; // ESC J feed between bands
      i += 3;
    } else {
      fail('unexpected byte ${payload[i]} at $i');
    }
  }
  final total = widthDots * height;
  return (
    widthDots: widthDots,
    height: height,
    blackRatio: total == 0 ? 0 : black / total,
    bands: bands,
  );
}

void decoderTests() {
  group('raster decoder (what the printer sees)', () {
    // Synthetic text-like rows: sparse ink strokes on white.
    List<List<int>> textRows(int dots, int rows) => [
      for (var y = 0; y < rows; y++)
        [
          for (var x = 0; x < dots; x++)
            (y % 30 >= 4 &&
                    y % 30 < 18 &&
                    x % 14 < 3 &&
                    x > 20 &&
                    x < dots - 20)
                ? 0
                : 255,
        ],
    ];

    test('58mm: 384 dots, sane black ratio, not noise', () {
      final d = decodeRaster(packRasterReceipt(textRows(384, 600)));
      // ignore: avoid_print
      print(
        '58mm decoded: ${d.widthDots}x${d.height} bands=${d.bands} '
        'black=${(d.blackRatio * 100).toStringAsFixed(1)}%',
      );
      expect(d.widthDots, 384);
      expect(d.blackRatio, inInclusiveRange(0.02, 0.15));
    });

    test('80mm: 576 dots, sane black ratio', () {
      final d = decodeRaster(packRasterReceipt(textRows(576, 600)));
      expect(d.widthDots, 576);
      expect(d.blackRatio, inInclusiveRange(0.02, 0.15));
    });

    test('gray anti-alias pixels below threshold only print black', () {
      // 200/128 = light gray edge -> white; 127/100/0 -> black.
      final packed = packRasterRows([
        [200, 128, 127, 100, 0, 255, 255, 255],
      ]);
      expect(packed[8], 0x38);
    });

    test('Bluetooth clamps saved 80mm to 58mm/384, default is 58', () {
      expect(const ShopSettings().printPaperMm, 58);
      final saved80 = ShopSettings(printPaperMm: 80);
      expect(
        BluetoothPrinterService.bluetoothSettings(saved80).printPaperMm,
        58,
      );
      // Saved setting itself untouched (LAN/PDF keep 80mm).
      expect(saved80.printPaperMm, 80);
      final saved58 = ShopSettings(printPaperMm: 58);
      expect(
        BluetoothPrinterService.bluetoothSettings(saved58).printPaperMm,
        58,
      );
    });

    test('bit order MSB first, 1=black', () {
      final packed = packRasterRows([
        [0, 255, 255, 255, 255, 255, 255, 0],
      ]);
      expect(packed.sublist(0, 8), [0x1D, 0x76, 0x30, 0, 1, 0, 1, 0]);
      expect(packed[8], 0x81);
    });
  });
}
