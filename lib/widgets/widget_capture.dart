import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../domain/money.dart';
import '../models/models.dart';

/// Renders [child] off-screen (overlay, far left) and captures it as
/// PNG bytes. Flutter's text engine shapes Myanmar correctly; the
/// `pdf` package does not (glyphs reorder/break), so receipts and
/// labels are captured as images and embedded into the PDF / sent
/// to thermal printers as raster.
///
/// Returns null on any failure so callers can fall back to the old
/// text-PDF path instead of failing the sale.
Future<Uint8List?> captureWidgetPng(
  BuildContext context,
  Widget child, {
  required double width,
  double pixelRatio = 2,
}) async {
  final key = GlobalKey();
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return null;
  final entry = OverlayEntry(
    builder: (_) => Positioned(
      left: -width - 100,
      top: 0,
      child: MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.noScaling),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Material(
            color: Colors.white,
            child: RepaintBoundary(
              key: key,
              child: SizedBox(width: width, child: child),
            ),
          ),
        ),
      ),
    ),
  );
  overlay.insert(entry);
  try {
    // Two frames: layout/paint of the off-screen subtree.
    await WidgetsBinding.instance.endOfFrame;
    await WidgetsBinding.instance.endOfFrame;
    final boundary =
        key.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null || boundary.debugNeedsPaint) return null;
    final image = await boundary.toImage(pixelRatio: pixelRatio);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return data?.buffer.asUint8List();
  } catch (_) {
    return null;
  } finally {
    entry.remove();
  }
}

/// 80mm receipt as a Flutter widget, 576 logical px wide = the dot
/// width of a typical 80mm thermal head at 203dpi, so the capture
/// prints 1:1 and embeds into an 80mm-wide PDF page.
class ReceiptPaper extends StatelessWidget {
  final SaleDetail detail;
  final ShopSettings settings;
  const ReceiptPaper({super.key, required this.detail, required this.settings});

  static const double widthPx = 576;
  double get paperWidthPx => settings.printPaperMm == 58 ? 384 : 576;

  @override
  Widget build(BuildContext context) {
    final sale = detail.sale;
    final en = settings.isEnglish;
    String money(int amount) => formatMmk(amount, settings.currencyLabel);

    // Typography is designed at 576 dots (80mm) and scaled to the
    // paper: at 384 dots (58mm, MP211 class) unscaled 25px text
    // overflowed rows and made a 2-item receipt ~2,000 rows /
    // ~96KB of raster. Scaling keeps chars-per-line and cuts the
    // payload to ~44% of the 80mm size.
    final paperScale = paperWidthPx / widthPx;
    final scale = settings.printFontScale / 100 * paperScale;
    // Bundled Noto Sans Myanmar metrics are ~2.18em tall; the
    // default line box reserves full ascender+descender on every
    // line, doubling blank space between lines (2-item receipt:
    // 1,588 rows at 576 dots). height 1.8 keeps stacked glyphs
    // clear (1.3 clipped them on labels) with less blank paper.
    // printLineSpacing adds padding between rows instead.
    final rowPad = 2.0 * settings.printLineSpacing / 100 * paperScale;
    const font = 'NotoSansMyanmar';
    final base = TextStyle(
      color: Colors.black,
      fontSize: 25 * scale,
      fontFamily: font,
      height: 1.8,
    );
    final bold = TextStyle(
      color: Colors.black,
      fontSize: 25 * scale,
      fontFamily: font,
      fontWeight: FontWeight.bold,
      height: 1.8,
    );

    Widget row(String left, String right, {bool strong = false}) => Padding(
      padding: EdgeInsets.symmetric(vertical: rowPad),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(left, style: strong ? bold : base)),
          SizedBox(width: 16 * paperScale),
          Text(right, style: strong ? bold : base),
        ],
      ),
    );

    Widget centered(String text, double size, {bool strong = false}) => Padding(
      padding: EdgeInsets.symmetric(vertical: 2 * paperScale),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(
          color: Colors.black,
          fontSize: size * scale,
          fontFamily: font,
          fontWeight: strong ? FontWeight.bold : FontWeight.normal,
          height: 1.8,
        ),
      ),
    );

    final creditLeft = detail.payments.isNotEmpty
        ? detail.payments
              .where((p) => p.method == PaymentMethod.credit)
              .fold(0, (sum, p) => sum + p.amount)
        : (sale.paymentMethod == PaymentMethod.credit &&
                  sale.paidAmount < sale.total
              ? sale.total - sale.paidAmount
              : 0);

    String two(int v) => v.toString().padLeft(2, '0');
    final d = sale.createdAt;
    final dateTime =
        '${d.year}-${two(d.month)}-${two(d.day)} ${two(d.hour)}:${two(d.minute)}';

    final divider = Divider(
      color: Colors.black,
      thickness: 2 * paperScale,
      height: 28 * paperScale,
    );
    return Container(
      color: Colors.white,
      padding: EdgeInsets.fromLTRB(
        24 * paperScale,
        28 * paperScale,
        24 * paperScale,
        (36 + settings.printPaperSpacing * 24.0) * paperScale,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (settings.printLogoText.isNotEmpty)
            centered(settings.printLogoText, 34, strong: true),
          centered(settings.shopName, 40, strong: true),
          if (settings.address.isNotEmpty) centered(settings.address, 24),
          if (settings.phone.isNotEmpty) centered(settings.phone, 24),
          if (settings.receiptHeader.isNotEmpty)
            centered(settings.receiptHeader, 24),
          divider,
          row(en ? 'Receipt' : 'ဘောက်ချာ', sale.receiptNo),
          row(en ? 'Date' : 'ရက်စွဲ', dateTime),
          if (sale.customerName.isNotEmpty)
            row(en ? 'Customer' : 'ဝယ်သူ', sale.customerName),
          if (detail.payments.length > 1)
            for (final payment in detail.payments)
              row(
                payment.reference.isEmpty
                    ? payment.method.label(en)
                    : '${payment.method.label(en)} (${payment.reference})',
                money(payment.amount),
              )
          else
            row(en ? 'Payment' : 'ငွေပေးချေမှု', sale.paymentMethod.label(en)),
          if (sale.actor.isNotEmpty)
            row(en ? 'Cashier' : 'အရောင်းဝန်ထမ်း', sale.actor),
          divider,
          for (final item in detail.items) ...[
            Text('${item.productName} (${item.unitName})', style: base),
            row(
              '  ${formatQty(item.qty)} x ${money(item.unitPrice)}',
              money(item.lineTotal),
            ),
          ],
          divider,
          row(en ? 'Subtotal' : 'စုစုပေါင်း', money(sale.subtotal)),
          if (sale.discountAmount > 0)
            row(
              en ? 'Discount' : 'လျှော့ဈေး',
              '-${money(sale.discountAmount)}',
            ),
          if (sale.taxAmount > 0)
            row(en ? 'Tax' : 'အခွန်', money(sale.taxAmount)),
          if (sale.serviceFeeAmount > 0)
            row(en ? 'Service fee' : 'ဝန်ဆောင်ခ', money(sale.serviceFeeAmount)),
          row(en ? 'TOTAL' : 'ကျသင့်ငွေ', money(sale.total), strong: true),
          row(en ? 'Paid' : 'ပေးငွေ', money(sale.paidAmount)),
          if (sale.changeAmount > 0)
            row(en ? 'Change' : 'ပြန်အမ်းငွေ', money(sale.changeAmount)),
          if (creditLeft > 0)
            row(
              en ? 'Credit left' : 'အကြွေး ကျန်',
              money(creditLeft),
              strong: true,
            ),
          if (sale.pointsEarned > 0)
            row(
              en ? 'Points earned' : 'ရရှိအမှတ်',
              '+${formatQty(sale.pointsEarned)}',
            ),
          if (sale.pointsRedeemed > 0)
            row(
              en ? 'Points used' : 'သုံးအမှတ်',
              '-${formatQty(sale.pointsRedeemed)}',
            ),
          if (sale.note.isNotEmpty) ...[
            SizedBox(height: 10 * paperScale),
            Text(sale.note, style: base),
          ],
          divider,
          if (settings.receiptFooter.isNotEmpty)
            centered(settings.receiptFooter, 27, strong: true),
        ],
      ),
    );
  }
}

/// Captures the receipt PNG, or null when capture is unavailable.
Future<Uint8List?> captureReceiptPng(
  BuildContext context, {
  required SaleDetail detail,
  required ShopSettings settings,
  double pixelRatio = 2,
}) => captureWidgetPng(
  context,
  ReceiptPaper(detail: detail, settings: settings),
  width: settings.printPaperMm == 58 ? 384 : ReceiptPaper.widthPx,
  pixelRatio: pixelRatio,
);
