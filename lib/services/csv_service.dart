import '../models/models.dart';

/// CSV export/import for products and sales.
///
/// Product CSV header (one product per row):
/// `name,name_en,barcode,category_id,cost_price,retail_price,`
/// `wholesale_price,base_unit,stock_base_qty,low_stock_threshold,`
/// `expiry_date,variant_label,units`
///
/// - Prices/stock are plain integers (MMK / base units), no separators.
/// - `expiry_date` is `yyyy-MM-dd` or empty.
/// - `units` lists pack units as `name:factor:price` separated by `;`,
///   e.g. `ဖာ:12:62000;ကတ်:24:23000`. It is written on export for
///   reference; [parseProductsCsv] returns products only, so pack units
///   are not recreated on import (add them in the product editor).
/// - Fields containing commas, quotes or newlines are quoted per RFC 4180.
///
/// Sales CSV header:
/// `receipt_no,created_at,customer_name,payment_method,subtotal,`
/// `discount_amount,tax_amount,total,paid_amount,change_amount,`
/// `profit_estimate,status,actor,note`

String _escape(Object? value) {
  final text = value?.toString() ?? '';
  if (text.contains(',') ||
      text.contains('"') ||
      text.contains('\n') ||
      text.contains('\r')) {
    return '"${text.replaceAll('"', '""')}"';
  }
  return text;
}

String _row(List<Object?> fields) => fields.map(_escape).join(',');

const List<String> _productHeader = [
  'name',
  'name_en',
  'barcode',
  'category_id',
  'cost_price',
  'retail_price',
  'wholesale_price',
  'base_unit',
  'stock_base_qty',
  'low_stock_threshold',
  'expiry_date',
  'variant_label',
  'units',
];

String productsToCsv(
  List<Product> products,
  Map<int, List<ProductUnit>> units,
) {
  final lines = <String>[_row(_productHeader)];
  for (final product in products) {
    final productUnits =
        product.id == null ? const <ProductUnit>[] : (units[product.id] ?? []);
    final unitsText = productUnits
        .map((u) => '${u.name}:${u.factor}:${u.price}')
        .join(';');
    lines.add(_row([
      product.name,
      product.nameEn,
      product.barcode,
      product.categoryId ?? '',
      product.costPrice,
      product.retailPrice,
      product.wholesalePrice,
      product.baseUnit,
      product.stockBaseQty,
      product.lowStockThreshold,
      product.expiryDate ?? '',
      product.variantLabel,
      unitsText,
    ]));
  }
  return lines.join('\r\n');
}

/// Parses product CSV (with header row, any column order). Unknown
/// columns are ignored, missing columns fall back to product defaults,
/// blank lines are skipped, and a leading UTF-8 BOM is tolerated.
/// Imported products are active and not sample data.
List<Product> parseProductsCsv(String content) {
  final rows = _parseCsv(content);
  if (rows.isEmpty) return [];
  final header = rows.first.map((h) => h.trim().toLowerCase()).toList();
  int col(String name) => header.indexOf(name);
  String cell(List<String> row, String name) {
    final index = col(name);
    if (index < 0 || index >= row.length) return '';
    return row[index].trim();
  }

  int intCell(List<String> row, String name, [int fallback = 0]) {
    final text = cell(row, name).replaceAll(',', '');
    return int.tryParse(text) ?? fallback;
  }

  final products = <Product>[];
  for (final row in rows.skip(1)) {
    if (row.every((field) => field.trim().isEmpty)) continue;
    final name = cell(row, 'name');
    if (name.isEmpty) continue;
    final expiry = cell(row, 'expiry_date');
    final categoryText = cell(row, 'category_id');
    final baseUnit = cell(row, 'base_unit');
    products.add(Product(
      name: name,
      nameEn: cell(row, 'name_en'),
      barcode: cell(row, 'barcode'),
      categoryId: categoryText.isEmpty ? null : int.tryParse(categoryText),
      costPrice: intCell(row, 'cost_price'),
      retailPrice: intCell(row, 'retail_price'),
      wholesalePrice: intCell(row, 'wholesale_price'),
      baseUnit: baseUnit.isEmpty ? 'ခု' : baseUnit,
      stockBaseQty: intCell(row, 'stock_base_qty'),
      lowStockThreshold: intCell(row, 'low_stock_threshold', 5),
      expiryDate: expiry.isEmpty ? null : expiry,
      variantLabel: cell(row, 'variant_label'),
    ));
  }
  return products;
}

/// Credit ledger CSV: one row per ledger entry plus customer balance
/// rows are exported separately by [customerBalancesToCsv].
String creditLedgerToCsv(List<(CreditEntry, String)> entries) {
  final lines = <String>[
    _row(const [
      'created_at',
      'customer_name',
      'customer_id',
      'amount',
      'note',
      'sale_id',
      'actor',
    ]),
  ];
  for (final (entry, customerName) in entries) {
    lines.add(_row([
      entry.createdAt.toIso8601String(),
      customerName,
      entry.customerId,
      entry.amount,
      entry.note,
      entry.saleId ?? '',
      entry.actor,
    ]));
  }
  return lines.join('\r\n');
}

/// Outstanding customer balances CSV (receivables).
String customerBalancesToCsv(List<PersonBalance> balances) {
  final lines = <String>[
    _row(const ['customer_id', 'name', 'phone', 'balance', 'entries']),
  ];
  for (final b in balances) {
    lines.add(_row([b.id, b.name, b.phone, b.amount, b.itemCount]));
  }
  return lines.join('\r\n');
}

/// Stock-on-hand CSV with stock value at cost and retail.
String stockToCsv(List<Product> products) {
  final lines = <String>[
    _row(const [
      'name',
      'barcode',
      'base_unit',
      'stock_base_qty',
      'low_stock_threshold',
      'cost_price',
      'retail_price',
      'stock_value_cost',
      'stock_value_retail',
      'expiry_date',
    ]),
  ];
  for (final p in products) {
    lines.add(_row([
      p.name,
      p.barcode,
      p.baseUnit,
      p.stockBaseQty,
      p.lowStockThreshold,
      p.costPrice,
      p.retailPrice,
      p.stockBaseQty * p.costPrice,
      p.stockBaseQty * p.retailPrice,
      p.expiryDate ?? '',
    ]));
  }
  return lines.join('\r\n');
}

String salesToCsv(
  List<Sale> sales, {
  Map<int, List<SalePayment>> paymentsBySale = const {},
}) {
  final lines = <String>[
    _row(const [
      'receipt_no',
      'created_at',
      'customer_name',
      'payment_method',
      'subtotal',
      'discount_amount',
      'tax_amount',
      'total',
      'paid_amount',
      'change_amount',
      'profit_estimate',
      'status',
      'actor',
      'note',
      'payments_breakdown',
    ]),
  ];
  for (final sale in sales) {
    final breakdown = (paymentsBySale[sale.id] ?? const <SalePayment>[])
        .map(
          (p) =>
              '${p.method.dbValue}:${p.amount}'
              '${p.reference.isEmpty ? '' : '(${p.reference})'}',
        )
        .join(';');
    lines.add(_row([
      sale.receiptNo,
      sale.createdAt.toIso8601String(),
      sale.customerName,
      sale.paymentMethod.dbValue,
      sale.subtotal,
      sale.discountAmount,
      sale.taxAmount,
      sale.total,
      sale.paidAmount,
      sale.changeAmount,
      sale.profitEstimate,
      sale.status.dbValue,
      sale.actor,
      sale.note,
      breakdown,
    ]));
  }
  return lines.join('\r\n');
}

/// Minimal RFC 4180 parser: quoted fields, doubled quotes, CRLF/LF.
List<List<String>> _parseCsv(String content) {
  var text = content;
  if (text.startsWith('\uFEFF')) text = text.substring(1);

  final rows = <List<String>>[];
  var row = <String>[];
  final field = StringBuffer();
  var inQuotes = false;
  var fieldStarted = false;

  void endField() {
    row.add(field.toString());
    field.clear();
    fieldStarted = false;
  }

  void endRow() {
    endField();
    rows.add(row);
    row = <String>[];
  }

  for (var i = 0; i < text.length; i++) {
    final ch = text[i];
    if (inQuotes) {
      if (ch == '"') {
        if (i + 1 < text.length && text[i + 1] == '"') {
          field.write('"');
          i++;
        } else {
          inQuotes = false;
        }
      } else {
        field.write(ch);
      }
    } else if (ch == '"' && !fieldStarted) {
      inQuotes = true;
      fieldStarted = true;
    } else if (ch == ',') {
      endField();
    } else if (ch == '\r') {
      if (i + 1 < text.length && text[i + 1] == '\n') i++;
      endRow();
    } else if (ch == '\n') {
      endRow();
    } else {
      field.write(ch);
      fieldStarted = true;
    }
  }
  if (fieldStarted || row.isNotEmpty) endRow();
  return rows;
}
