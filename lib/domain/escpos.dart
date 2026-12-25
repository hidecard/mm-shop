/// Pure-Dart ESC/POS byte builders for network thermal printers.
///
/// No Flutter imports: this file only turns values into the byte
/// sequences a thermal printer understands, so it can be unit-tested
/// on its own (see `test/gap_features_test.dart`).
///
/// Burmese note: a thermal printer's built-in text mode uses its own
/// code pages and cannot render Burmese script. Receipts are therefore
/// rendered to an image first (the receipt PDF, rasterised) and sent
/// as a raster bit image with [packRasterRows]. [escPosTextLine] is
/// only for plain-ASCII diagnostics such as the test print.
library;

import 'dart:typed_data';

/// ESC @ — initialise / reset the printer to its power-on state.
Uint8List escPosInit() => Uint8List.fromList(const [0x1B, 0x40]);

/// ESC d n — print and feed [lines] lines (clamped to 0–255).
Uint8List escPosFeedLines(int lines) => Uint8List.fromList([
  0x1B,
  0x64,
  lines < 0 ? 0 : (lines > 255 ? 255 : lines),
]);

/// GS V 0 — full paper cut. Feed first with [escPosFeedLines] so the
/// last printed line clears the cutter.
Uint8List escPosCut() => Uint8List.fromList(const [0x1D, 0x56, 0x00]);

/// ESC p 0 25 250 — cash-drawer kick pulse on drawer pin 2
/// (25 × 2 ms on, 250 × 2 ms off), the usual drawer-open command.
Uint8List escPosDrawerKick() =>
    Uint8List.fromList(const [0x1B, 0x70, 0x00, 25, 250]);

/// One line of printer text mode, terminated with LF.
///
/// ASCII only: any character outside printable ASCII (32–126) is
/// replaced with `?`, because printer code pages cannot represent
/// Burmese (or most other scripts). Use raster printing for receipts.
Uint8List escPosTextLine(String text) {
  final bytes = <int>[
    for (final unit in text.codeUnits)
      (unit >= 0x20 && unit <= 0x7E) ? unit : 0x3F, // '?'
    0x0A, // LF
  ];
  return Uint8List.fromList(bytes);
}

/// Packs grayscale rows into an ESC/POS raster bit image (GS v 0).
///
/// [grayscaleRows] is one list per printed row, one 0–255 value per
/// pixel (0 = black, 255 = white). A pixel darker than [threshold]
/// prints as a black dot (bit 1); anything else stays white (bit 0).
///
/// Output layout:
///
///     1D 76 30 00 xL xH yL yH <packed bits>
///
/// where `xL + xH * 256` is the row width in **bytes** and
/// `yL + yH * 256` is the height in rows. Bits are packed MSB first:
/// the leftmost pixel of each group of 8 is the most significant bit.
///
/// Ragged rows are padded with white pixels up to the widest row, and
/// the width is padded up to a multiple of 8 pixels. Empty input
/// produces just the 8-byte header with zero width and height.
Uint8List packRasterRows(List<List<int>> grayscaleRows, {int threshold = 128}) {
  var maxWidth = 0;
  for (final row in grayscaleRows) {
    if (row.length > maxWidth) maxWidth = row.length;
  }
  final widthBytes = (maxWidth + 7) ~/ 8;
  final height = grayscaleRows.length;

  final out = BytesBuilder(copy: false);
  out.add([
    0x1D, 0x76, 0x30, 0x00, // GS v 0, normal mode
    widthBytes & 0xFF, (widthBytes >> 8) & 0xFF, // xL xH
    height & 0xFF, (height >> 8) & 0xFF, // yL yH
  ]);

  for (final row in grayscaleRows) {
    for (var byteIndex = 0; byteIndex < widthBytes; byteIndex++) {
      var packed = 0;
      for (var bit = 0; bit < 8; bit++) {
        final x = byteIndex * 8 + bit;
        // Missing pixels (ragged row / width padding) are white.
        final value = x < row.length ? row[x] : 255;
        if (value < threshold) {
          packed |= 1 << (7 - bit);
        }
      }
      out.addByte(packed);
    }
  }
  return out.toBytes();
}

/// ESC J n — print and feed [dots] dot rows (chunked at 255).
/// Used to skip blank paper inside a raster receipt instead of
/// sending hundreds of all-white raster rows over Bluetooth.
Uint8List escPosFeedDots(int dots) {
  final out = BytesBuilder(copy: false);
  var left = dots;
  while (left > 0) {
    final n = left > 255 ? 255 : left;
    out.add([0x1B, 0x4A, n]);
    left -= n;
  }
  return out.toBytes();
}

/// Raster payload for a whole receipt: [packRasterRows] bands
/// of at most 32 rows (cheap MP211-class firmware has a small
/// input buffer; one 256-row / 12KB GS v 0 block overflows it,
/// bytes drop mid-raster and every following row shifts —
/// Smith phone 2026-12-25 printed a uniform noise rectangle),
/// but long all-white runs (the generous Myanmar line spacing
/// leaves many) are replaced by an ESC J feed, and leading /
/// trailing blank rows are dropped. A 2-item receipt at 576 dots
/// was 114,405 bytes of mostly white rows (Smith MP211,
/// 2026-12-25); skipping white runs cuts Bluetooth transfer time
/// roughly in proportion to the blank fraction. Short white gaps
/// (< [whiteRunMin] rows) stay in the raster so line spacing
/// inside text is untouched.
Uint8List packRasterReceipt(
  List<List<int>> grayscaleRows, {
  int threshold = 128,
  int bandRows = 32,
  int whiteRunMin = 20,
}) {
  bool isWhite(List<int> row) => row.every((v) => v >= threshold);
  var start = 0;
  var end = grayscaleRows.length;
  while (start < end && isWhite(grayscaleRows[start])) {
    start++;
  }
  while (end > start && isWhite(grayscaleRows[end - 1])) {
    end--;
  }
  final out = BytesBuilder(copy: false);
  var i = start;
  while (i < end) {
    // Collect an ink band up to the next long white run / cap.
    final bandStart = i;
    var whiteRun = 0;
    while (i < end && i - bandStart < bandRows) {
      whiteRun = isWhite(grayscaleRows[i]) ? whiteRun + 1 : 0;
      i++;
      if (whiteRun >= whiteRunMin) {
        i -= whiteRun;
        break;
      }
    }
    if (i > bandStart) {
      out.add(
        packRasterRows(
          grayscaleRows.sublist(bandStart, i),
          threshold: threshold,
        ),
      );
    }
    // Skip the white run as a dot feed.
    var skip = 0;
    while (i < end && isWhite(grayscaleRows[i])) {
      i++;
      skip++;
    }
    if (skip >= whiteRunMin && i < end) {
      out.add(escPosFeedDots(skip));
    } else if (skip > 0 && i < end) {
      // Short gap that ended the band only via the band cap:
      // keep it as raster rows at the start of the next band.
      i -= skip;
    }
  }
  return out.toBytes();
}
