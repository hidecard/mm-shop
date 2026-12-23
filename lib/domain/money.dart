/// Money formatting/parsing. Money is integer MMK everywhere in the app;
/// these helpers only deal with display and user input.

String _grouped(int value) {
  final negative = value < 0;
  final digits = value.abs().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(',');
    buffer.write(digits[i]);
  }
  return negative ? '-$buffer' : buffer.toString();
}

/// `formatMmk(1250000)` -> `1,250,000 MMK`.
/// Pass an empty [label] for the number only.
String formatMmk(int amount, [String label = 'MMK']) {
  final number = _grouped(amount);
  return label.isEmpty ? number : '$number $label';
}

/// Parses user input such as `1,250,000`, ` 5000 ` or `-2,000`.
/// Returns null for empty or non-numeric input.
int? parseMmk(String input) {
  final cleaned = input.replaceAll(',', '').replaceAll(' ', '').trim();
  if (cleaned.isEmpty) return null;
  return int.tryParse(cleaned);
}

/// Quantity with thousand separators, e.g. `1,200`.
String formatQty(int qty) => _grouped(qty);
