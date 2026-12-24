import 'dart:typed_data';

import 'package:barcode/barcode.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../domain/money.dart';
import '../models/models.dart';
import '../widgets/widget_capture.dart';

/// Printable product barcode labels as an A4 PDF grid (3 columns).
///
/// Each label shows the shop name, product name, retail price and a
/// Code 128 barcode. The text block is captured from a Flutter
/// widget (correct Myanmar shaping; the pdf package breaks it) and
/// embedded as an image above the barcode. Print on A4 sticker/label paper through the
/// system print dialog, or share the PDF.
class LabelService {
  LabelService._();

  static const String _fontAsset = 'assets/fonts/NotoSansMyanmar-Regular.ttf';

  static const int _columns = 3;

  static Future<pw.Font> _loadFont() async {
    try {
      final data = await rootBundle.load(_fontAsset);
      return pw.Font.ttf(data);
    } catch (_) {
      return pw.Font.helvetica();
    }
  }

  /// Barcode data for [product]: its own barcode when set (and
  /// Code-128 encodable, i.e. printable ASCII), otherwise a stable
  /// generated code from the product id, e.g. `MM000042`.
  static String labelCode(Product product) {
    final barcode = product.barcode.trim();
    final encodable =
        barcode.isNotEmpty &&
        barcode.codeUnits.every((unit) => unit >= 0x20 && unit <= 0x7E);
    if (encodable) return barcode;
    return 'MM${(product.id ?? 0).toString().padLeft(6, '0')}';
  }

  /// Builds the A4 label sheet PDF. Throws [ArgumentError] when
  /// [products] is empty.
  static Future<Uint8List> buildLabelsPdf({
    required List<Product> products,
    required ShopSettings settings,
    BuildContext? context,
  }) async {
    // Capture each label's text block as an image (Myanmar shaping).
    final headerImages = <int, pw.MemoryImage>{};
    if (context != null && context.mounted) {
      for (var i = 0; i < products.length; i++) {
        if (!context.mounted) break;
        final product = products[i];
        final name = product.variantLabel.isEmpty
            ? product.name
            : '${product.name} (${product.variantLabel})';
        final png = await captureWidgetPng(
          context,
          LabelTextBlock(
            shop: settings.labelText.isEmpty
                ? settings.shopName
                : settings.labelText,
            name: name,
            price:
                '${formatMmk(product.retailPrice, settings.currencyLabel)}'
                ' / ${product.baseUnit}',
          ),
          width: 512,
        );
        if (png != null) headerImages[i] = pw.MemoryImage(png);
      }
    }
    if (products.isEmpty) {
      throw ArgumentError('no products to print labels for');
    }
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

    pw.Widget label(Product product, int index) {
      final name = product.variantLabel.isEmpty
          ? product.name
          : '${product.name} (${product.variantLabel})';
      return pw.Container(
        margin: const pw.EdgeInsets.all(4),
        padding: const pw.EdgeInsets.all(6),
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: PdfColors.grey400, width: 0.5),
          borderRadius: pw.BorderRadius.circular(4),
        ),
        child: pw.Column(
          mainAxisSize: pw.MainAxisSize.min,
          children: [
            if (headerImages[index] != null)
              pw.Image(
                headerImages[index]!,
                width: 150,
                height:
                    150 *
                    (headerImages[index]!.height ?? 1) /
                    (headerImages[index]!.width ?? 1),
              )
            else ...[
              pw.Text(
                settings.labelText.isEmpty
                    ? settings.shopName
                    : settings.labelText,
                maxLines: 1,
                style: const pw.TextStyle(
                  fontSize: 8,
                  color: PdfColors.grey700,
                ),
              ),
              pw.SizedBox(height: 2),
              pw.Text(
                name,
                maxLines: 2,
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(
                  fontSize: 11,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.SizedBox(height: 2),
              pw.Text(
                '${formatMmk(product.retailPrice, settings.currencyLabel)}'
                ' / ${product.baseUnit}',
                style: const pw.TextStyle(fontSize: 11),
              ),
            ],
            pw.SizedBox(height: 4),
            pw.BarcodeWidget(
              barcode: Barcode.code128(),
              data: labelCode(product),
              width: 140,
              height: 38,
              drawText: true,
            ),
          ],
        ),
      );
    }

    // Chunk into rows of [_columns] so MultiPage can break the sheet
    // between rows instead of overflowing one page.
    final rows = <pw.Widget>[];
    for (var i = 0; i < products.length; i += _columns) {
      final end = i + _columns > products.length
          ? products.length
          : i + _columns;
      final chunk = products.sublist(i, end);
      rows.add(
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            for (var j = 0; j < chunk.length; j++)
              pw.Expanded(child: label(chunk[j], i + j)),
            // Keep the last row's labels the same width as the rest.
            for (var pad = chunk.length; pad < _columns; pad++)
              pw.Expanded(child: pw.SizedBox()),
          ],
        ),
      );
    }

    doc.addPage(
      pw.MultiPage(pageFormat: PdfPageFormat.a4, build: (context) => rows),
    );
    return doc.save();
  }

  /// Opens the platform print dialog with the label sheet.
  static Future<void> printLabels({
    required List<Product> products,
    required ShopSettings settings,
    BuildContext? context,
  }) async {
    // Capture first (needs live context), then open the dialog.
    final bytes = await buildLabelsPdf(
      products: products,
      settings: settings,
      context: context,
    );
    await Printing.layoutPdf(
      name: 'labels',
      format: PdfPageFormat.a4,
      onLayout: (_) async => bytes,
    );
  }

  /// Shares the label sheet as a PDF file.
  static Future<void> shareLabels({
    required List<Product> products,
    required ShopSettings settings,
    BuildContext? context,
  }) async {
    final bytes = await buildLabelsPdf(
      products: products,
      settings: settings,
      context: context,
    );
    await Printing.sharePdf(bytes: bytes, filename: 'labels.pdf');
  }
}

/// Label text block captured as PNG (correct Myanmar shaping).
/// No bold + no forced line height: the bundled Noto Sans Myanmar
/// has no bold face (synthetic bold smears stacked glyphs) and its
/// metrics are ~2.18em tall, so a tight height clips them.
class LabelTextBlock extends StatelessWidget {
  final String shop;
  final String name;
  final String price;
  const LabelTextBlock({
    super.key,
    required this.shop,
    required this.name,
    required this.price,
  });

  static const _font = 'NotoSansMyanmar';

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            shop,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.black54,
              fontSize: 20,
              fontFamily: _font,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.black,
              fontSize: 34,
              fontFamily: _font,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            price,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.black,
              fontSize: 30,
              fontFamily: _font,
            ),
          ),
        ],
      ),
    );
  }
}
