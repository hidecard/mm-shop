import 'dart:typed_data';

import 'package:flutter/material.dart' show BuildContext;
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../domain/money.dart';
import '../models/models.dart';
import '../widgets/widget_capture.dart';

/// 80mm thermal-roll receipt PDFs: build, print, share.
///
/// Myanmar shaping: the `pdf` package does no complex-script
/// shaping, so Burmese glyphs came out broken/reordered. When a
/// [BuildContext] is available the receipt is rendered as a Flutter
/// widget (engine shapes correctly), captured to PNG and embedded
/// as an image. The text-PDF path below is only a fallback when
/// capture is unavailable/fails.
class ReceiptService {
  ReceiptService._();

  static const String _fontAsset =
      'assets/fonts/NotoSansMyanmar-Regular.ttf';

  /// 80mm roll width; height estimated from the item count so most
  /// receipts fit one page (MultiPage flows to a second if needed).
  static PdfPageFormat _rollFormat(int itemCount, [int paperMm = 80]) {
    final heightMm = 150 + itemCount * 14;
    return PdfPageFormat(
      paperMm * PdfPageFormat.mm,
      heightMm * PdfPageFormat.mm,
      marginAll: 4 * PdfPageFormat.mm,
    );
  }

  static Future<pw.Font> _loadFont() async {
    try {
      final data = await rootBundle.load(_fontAsset);
      return pw.Font.ttf(data);
    } catch (_) {
      return pw.Font.helvetica();
    }
  }

  /// Credit still owed after this sale. With split payments this is
  /// the credit split amount; legacy sales (no payment rows) fall
  /// back to total minus what was paid on a credit sale.
  static int _creditLeft(SaleDetail detail) {
    if (detail.payments.isNotEmpty) {
      return detail.payments
          .where((payment) => payment.method == PaymentMethod.credit)
          .fold(0, (sum, payment) => sum + payment.amount);
    }
    final sale = detail.sale;
    if (sale.paymentMethod == PaymentMethod.credit &&
        sale.paidAmount < sale.total) {
      return sale.total - sale.paidAmount;
    }
    return 0;
  }

  static String _dateTime(DateTime d) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)} '
        '${two(d.hour)}:${two(d.minute)}';
  }

  static Future<Uint8List> buildReceiptPdf({
    required SaleDetail detail,
    required ShopSettings settings,
    BuildContext? context,
  }) async {
    if (context != null && context.mounted) {
      final png = await captureReceiptPng(context,
          detail: detail, settings: settings);
      if (png != null) {
        final image = pw.MemoryImage(png);
        final widthPt = settings.printPaperMm * PdfPageFormat.mm;
        final heightPt = widthPt * (image.height ?? 1) / (image.width ?? 1);
        final doc = pw.Document();
        doc.addPage(pw.Page(
          pageFormat: PdfPageFormat(widthPt, heightPt, marginAll: 0),
          build: (_) => pw.Image(image, width: widthPt, height: heightPt),
        ));
        return doc.save();
      }
    }
    final sale = detail.sale;
    final en = settings.isEnglish;
    final font = await _loadFont();
    final doc = pw.Document(
      theme: pw.ThemeData.withFont(
        base: font,
        bold: font,
        // Bundled Noto Sans Myanmar is a Myanmar-only subset (no
        // Latin letters or digits); Helvetica fallback renders
        // numbers, MMK, dates and Latin shop names instead of tofu.
        fontFallback: [pw.Font.helvetica(), pw.Font.helveticaBold()],
      ),
    );

    String money(int amount) => formatMmk(amount, settings.currencyLabel);

    pw.Widget row(String left, String right, {bool bold = false}) {
      final style = pw.TextStyle(
        fontSize: bold ? 11 : 10,
        fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
      );
      return pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 1),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Expanded(child: pw.Text(left, style: style)),
            pw.Text(right, style: style),
          ],
        ),
      );
    }

    pw.Widget centered(String text, double size, {bool bold = false}) =>
        pw.Center(
          child: pw.Text(
            text,
            textAlign: pw.TextAlign.center,
            style: pw.TextStyle(
              fontSize: size,
              fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
            ),
          ),
        );

    doc.addPage(
      pw.MultiPage(
        pageFormat: _rollFormat(
          detail.items.length + detail.payments.length + 2,
          settings.printPaperMm,
        ),
        build: (context) => [
          if (settings.printLogoText.isNotEmpty)
            centered(settings.printLogoText, 14, bold: true),
          centered(settings.shopName, 16, bold: true),
          if (settings.address.isNotEmpty) centered(settings.address, 10),
          if (settings.phone.isNotEmpty) centered(settings.phone, 10),
          if (settings.receiptHeader.isNotEmpty)
            centered(settings.receiptHeader, 10),
          pw.Divider(),
          row(en ? 'Receipt' : 'ဘောက်ချာ', sale.receiptNo),
          row(en ? 'Date' : 'ရက်စွဲ', _dateTime(sale.createdAt)),
          if (sale.customerName.isNotEmpty)
            row(en ? 'Customer' : 'ဝယ်သူ', sale.customerName),
          if (detail.payments.length > 1)
            for (final payment in detail.payments)
              row(payment.method.label(en), money(payment.amount))
          else
            row(
              en ? 'Payment' : 'ငွေပေးချေမှု',
              sale.paymentMethod.label(en),
            ),
          if (sale.actor.isNotEmpty)
            row(en ? 'Cashier' : 'အရောင်းဝန်ထမ်း', sale.actor),
          pw.Divider(),
          for (final item in detail.items) ...[
            pw.Text(
              '${item.productName} (${item.unitName})',
              style: const pw.TextStyle(fontSize: 10),
            ),
            row(
              '  ${formatQty(item.qty)} x ${money(item.unitPrice)}',
              money(item.lineTotal),
            ),
          ],
          pw.Divider(),
          row(en ? 'Subtotal' : 'စုစုပေါင်း', money(sale.subtotal)),
          if (sale.discountAmount > 0)
            row(
              en ? 'Discount' : 'လျှော့ဈေး',
              '-${money(sale.discountAmount)}',
            ),
          if (sale.taxAmount > 0)
            row(en ? 'Tax' : 'အခွန်', money(sale.taxAmount)),
          if (sale.serviceFeeAmount > 0)
            row(en ? 'Service fee' : 'ဝန်ဆောင်ခ',
                money(sale.serviceFeeAmount)),
          row(
            en ? 'TOTAL' : 'ကျသင့်ငွေ',
            money(sale.total),
            bold: true,
          ),
          row(en ? 'Paid' : 'ပေးငွေ', money(sale.paidAmount)),
          if (sale.changeAmount > 0)
            row(en ? 'Change' : 'ပြန်အမ်းငွေ', money(sale.changeAmount)),
          if (_creditLeft(detail) > 0)
            row(
              en ? 'Credit left' : 'အကြွေး ကျန်',
              money(_creditLeft(detail)),
              bold: true,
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
            pw.SizedBox(height: 4),
            pw.Text(sale.note, style: const pw.TextStyle(fontSize: 10)),
          ],
          pw.Divider(),
          if (settings.receiptFooter.isNotEmpty)
            centered(settings.receiptFooter, 11, bold: true),
        ],
      ),
    );
    return doc.save();
  }

  /// Opens the platform print dialog (works with 80mm thermal printers
  /// installed as system printers, and with save-as-PDF).
  /// System print dialog / save-as-PDF. Only used when no thermal
  /// printer is connected (direct print is the Print button's job).
  static Future<void> printReceipt({
    required SaleDetail detail,
    required ShopSettings settings,
    BuildContext? context,
  }) async {
    await Printing.layoutPdf(
      name: 'receipt-${detail.sale.receiptNo}',
      format: _rollFormat(detail.items.length + detail.payments.length + 2,
          settings.printPaperMm),
      onLayout: (_) => buildReceiptPdf(
          detail: detail, settings: settings, context: context),
    );
  }

  static Future<void> shareReceiptPdf({
    required SaleDetail detail,
    required ShopSettings settings,
    BuildContext? context,
  }) async {
    final bytes = await buildReceiptPdf(
        detail: detail, settings: settings, context: context);
    await Printing.sharePdf(
      bytes: bytes,
      filename: 'receipt-${detail.sale.receiptNo}.pdf',
    );
  }
}
