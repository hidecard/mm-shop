import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart' show BuildContext;
import 'package:image/image.dart' as img;
import 'package:printing/printing.dart';

import '../domain/escpos.dart';
import '../models/models.dart';
import '../widgets/widget_capture.dart';
import 'receipt_service.dart';

/// Direct printing to a network (LAN) ESC/POS thermal printer.
///
/// The receipt PDF from [ReceiptService] is rasterised and sent as a
/// raster bit image, because printer text mode cannot render Burmese.
/// This talks to the printer over the shop LAN only (raw TCP port
/// 9100); it is not a cloud/internet feature. The same payload is
/// sent over Bluetooth by BluetoothPrinterService on Android.
///
/// Uses `dart:io` sockets, which matches the V1 targets
/// (Android / Windows / macOS).
class EscPosService {
  EscPosService._();

  /// Standard raw-printing TCP port on network thermal printers.
  static const int printerPort = 9100;

  /// Printable width in dots of a typical 80 mm thermal printer.
  /// Wider rasters are scaled down to this so nothing is clipped.
  static const int _printerDots = 576;

  /// Rows per GS v 0 raster band. Cheap printer buffers overflow
  /// on one huge raster (dropped bytes = noise rectangle), so
  /// tall receipts go in small bands with paced transport writes.
  static const int _bandRows = 32;

  /// Prints [detail] to the printer at `settings.printerIp` and kicks
  /// the cash drawer open afterwards.
  ///
  /// Throws [StateError] `printer_ip_not_set` when no printer IP is
  /// configured, and [StateError] `thermal_print_failed: …` for any
  /// connection/rendering failure, so the UI can show a clear message
  /// and fall back to the system print dialog.
  static Future<void> printReceiptNetwork({
    required SaleDetail detail,
    required ShopSettings settings,
    BuildContext? context,
  }) async {
    final ip = settings.printerIp.trim();
    if (ip.isEmpty) {
      throw StateError('printer_ip_not_set');
    }
    try {
      await _send(
        ip,
        await buildReceiptPayload(
          detail: detail,
          settings: settings,
          context: context,
        ),
      );
    } on StateError {
      rethrow;
    } catch (e) {
      throw StateError('thermal_print_failed: $e');
    }
  }

  /// Full ESC/POS receipt payload (raster image + feed + cut +
  /// drawer kick), shared by LAN and Bluetooth transports.
  static Future<Uint8List> buildReceiptPayload({
    required SaleDetail detail,
    required ShopSettings settings,
    BuildContext? context,
  }) async {
    // Prefer the Flutter-captured receipt PNG (correct Myanmar
    // shaping, exactly the paper dot width: 384 at 58mm, 576 at
    // 80mm); fall back to rasterising the text PDF when capture
    // is unavailable. Capture at pixelRatio 1 so the PNG is
    // already dot-exact: the old 2x capture (768/1152 wide) was
    // downscaled with linear interpolation, turning crisp text
    // edges into gray that thresholds into blotchy black.
    List<List<int>>? rows;
    if (context != null && context.mounted) {
      final png = await captureReceiptPng(
        context,
        detail: detail,
        settings: settings,
        pixelRatio: 1,
      );
      if (png != null) rows = _rowsFromPng(png, settings);
    }
    if (rows == null) {
      final pdfBytes = await ReceiptService.buildReceiptPdf(
        detail: detail,
        settings: settings,
      );
      rows = await _rasterizeFirstPage(pdfBytes, settings);
    }
    final payload = BytesBuilder(copy: false)..add(escPosInit());
    // White-run skipping: Myanmar line spacing leaves long blank
    // bands; feeding paper past them (ESC J) instead of sending
    // all-white raster rows cuts the Bluetooth payload heavily.
    payload.add(packRasterReceipt(rows, bandRows: _bandRows));
    payload.add(escPosFeedLines(3 + settings.printPaperSpacing));
    if (settings.printCutPaper) payload.add(escPosCut());
    payload.add(escPosDrawerKick());
    return payload.toBytes();
  }

  /// Short test page payload, shared by LAN and Bluetooth: ASCII
  /// text lines PLUS a raster pattern (border + checker + stripes
  /// at the selected paper width) so one phone test distinguishes
  /// text mode vs raster mode vs wrong paper width: text OK +
  /// pattern noise = raster/buffer problem; pattern clipped or
  /// wrapped = paper width setting wrong for this printer.
  static Uint8List testPayload(String line2, {int paperMm = 58}) {
    final dots = paperMm == 58 ? 384 : _printerDots;
    final payload = BytesBuilder(copy: false)
      ..add(escPosInit())
      ..add(escPosTextLine('Mm Shop test print'))
      ..add(escPosTextLine(line2))
      ..add(escPosTextLine('Paper: ${paperMm}mm / $dots dots'))
      ..add(packRasterRows(testPatternRows(dots)))
      ..add(escPosTextLine('Raster pattern above'))
      ..add(escPosFeedLines(3))
      ..add(escPosCut());
    return payload.toBytes();
  }

  /// Border + 24px checkerboard + vertical stripes, [dots] wide.
  static List<List<int>> testPatternRows(int dots) {
    const height = 96;
    return [
      for (var y = 0; y < height; y++)
        [
          for (var x = 0; x < dots; x++)
            (y < 3 || y >= height - 3 || x < 3 || x >= dots - 3)
                ? 0 // border: shows clipping/wrap at paper edges
                : y < 48
                ? (((x ~/ 24) + (y ~/ 24)) % 2 == 0 ? 0 : 255)
                : ((x ~/ 12) % 2 == 0 ? 0 : 255),
        ],
    ];
  }

  /// Sends a short ASCII test page to the printer at [ip] so the shop
  /// can check the IP/port without making a sale. ASCII only — printer
  /// text mode cannot render Burmese (receipts print as raster).
  static Future<void> testPrint(String ip) async {
    final host = ip.trim();
    if (host.isEmpty) {
      throw StateError('printer_ip_not_set');
    }
    final payload = BytesBuilder(copy: false)
      ..add(escPosInit())
      ..add(escPosTextLine('Mm Shop test print'))
      ..add(escPosTextLine('Network printer OK'))
      ..add(escPosTextLine('IP: $host  Port: $printerPort'))
      ..add(escPosFeedLines(3))
      ..add(escPosCut());
    try {
      await _send(host, payload.toBytes());
    } catch (e) {
      throw StateError('thermal_print_failed: $e');
    }
  }

  /// Rasterises page 1 of [pdfBytes] at 203 dpi (the native resolution
  /// of most 80 mm thermal heads) into grayscale rows, scaling down
  /// to the printable dot width and trimming blank paper at the end
  /// of the fixed-height roll page.
  static Future<List<List<int>>> _rasterizeFirstPage(
    Uint8List pdfBytes, [
    ShopSettings? settings,
  ]) async {
    final raster = await Printing.raster(
      pdfBytes,
      pages: const [0],
      dpi: 203,
    ).first;
    final png = await raster.toPng();
    return _rowsFromPng(png, settings);
  }

  /// PNG bytes → grayscale rows capped at the printable dot width,
  /// blank tail trimmed.
  static List<List<int>> _rowsFromPng(Uint8List png, [ShopSettings? settings]) {
    var decoded = img.decodePng(png);
    if (decoded == null) {
      throw StateError('thermal_print_failed: could not decode receipt');
    }
    final dots = settings?.printPaperMm == 58 ? 384 : _printerDots;
    if (decoded.width > dots) {
      decoded = img.copyResize(decoded, width: dots);
    }

    final rows = <List<int>>[
      for (var y = 0; y < decoded.height; y++)
        [
          for (var x = 0; x < decoded.width; x++)
            _luminance(decoded.getPixel(x, y)),
        ],
    ];

    // The roll page has a fixed estimated height, so the tail is
    // usually blank; keep a small white margin and drop the rest.
    var lastInk = rows.length - 1;
    while (lastInk > 0 && rows[lastInk].every((v) => v >= 128)) {
      lastInk--;
    }
    final keep = lastInk + 9; // last ink row + 8 blank rows
    return keep >= rows.length ? rows : rows.sublist(0, keep);
  }

  /// Luminance composited over white paper: a transparent pixel
  /// must print white, not black (alpha was ignored before, so
  /// any transparent region read as luminance 0 = solid black).
  static int _luminance(img.Pixel pixel) {
    final lum = 0.299 * pixel.r + 0.587 * pixel.g + 0.114 * pixel.b;
    final a = pixel.a / 255;
    return (a * lum + (1 - a) * 255).round();
  }

  static Future<void> _send(String ip, Uint8List bytes) async {
    final socket = await Socket.connect(
      ip,
      printerPort,
      timeout: const Duration(seconds: 5),
    );
    try {
      socket.add(bytes);
      await socket.flush();
    } finally {
      await socket.close();
      socket.destroy();
    }
  }
}
