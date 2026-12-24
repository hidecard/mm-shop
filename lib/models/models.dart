/// Plain data models for Mm Shop POS.
///
/// Money is always an integer amount of MMK. Percentages (tax / discount)
/// are the only non-money numbers and their results are rounded back to
/// integer MMK in `lib/domain/cart.dart`.
library;

// ---------------------------------------------------------------------------
// Enums
// ---------------------------------------------------------------------------

enum PaymentMethod { cash, kbzPay, wavePay, cbPay, credit }

extension PaymentMethodX on PaymentMethod {
  String get dbValue => switch (this) {
        PaymentMethod.cash => 'cash',
        PaymentMethod.kbzPay => 'kbz_pay',
        PaymentMethod.wavePay => 'wave_pay',
        PaymentMethod.cbPay => 'cb_pay',
        PaymentMethod.credit => 'credit',
      };

  static PaymentMethod fromDb(String value) => switch (value) {
        'kbz_pay' => PaymentMethod.kbzPay,
        'wave_pay' => PaymentMethod.wavePay,
        'cb_pay' => PaymentMethod.cbPay,
        'credit' => PaymentMethod.credit,
        _ => PaymentMethod.cash,
      };

  String label(bool en) => switch (this) {
        PaymentMethod.cash => en ? 'Cash' : 'ငွေသား',
        PaymentMethod.kbzPay => 'KBZ Pay',
        PaymentMethod.wavePay => 'Wave Pay',
        PaymentMethod.cbPay => 'CB Pay',
        PaymentMethod.credit => en ? 'Credit' : 'အကြွေး',
      };
}

enum StaffRole { owner, cashier }

extension StaffRoleX on StaffRole {
  String get dbValue => switch (this) {
        StaffRole.owner => 'owner',
        StaffRole.cashier => 'cashier',
      };

  static StaffRole fromDb(String value) =>
      value == 'owner' ? StaffRole.owner : StaffRole.cashier;

  String label(bool en) => switch (this) {
        StaffRole.owner => en ? 'Owner' : 'ဆိုင်ရှင်',
        StaffRole.cashier => en ? 'Cashier' : 'အရောင်းဝန်ထမ်း',
      };
}

enum SaleStatus { completed, refunded, voided }

extension SaleStatusX on SaleStatus {
  String get dbValue => switch (this) {
        SaleStatus.completed => 'completed',
        SaleStatus.refunded => 'refunded',
        SaleStatus.voided => 'voided',
      };

  static SaleStatus fromDb(String value) => switch (value) {
        'refunded' => SaleStatus.refunded,
        'voided' => SaleStatus.voided,
        _ => SaleStatus.completed,
      };

  String label(bool en) => switch (this) {
        SaleStatus.completed => en ? 'Completed' : 'ရောင်းပြီး',
        SaleStatus.refunded => en ? 'Refunded' : 'ငွေပြန်အမ်းပြီး',
        SaleStatus.voided => en ? 'Voided' : 'ဖျက်သိမ်းပြီး',
      };
}

// ---------------------------------------------------------------------------
// Small parsing helpers for fromMap factories
// ---------------------------------------------------------------------------

int _int(Object? v, [int fallback = 0]) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v) ?? fallback;
  return fallback;
}

int? _intOrNull(Object? v) {
  if (v == null) return null;
  if (v is int) return v;
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v);
  return null;
}

String _str(Object? v, [String fallback = '']) =>
    v == null ? fallback : v.toString();

String? _strOrNull(Object? v) {
  if (v == null) return null;
  final s = v.toString();
  return s.isEmpty ? null : s;
}

bool _bool(Object? v, [bool fallback = false]) {
  if (v is bool) return v;
  if (v is num) return v != 0;
  if (v is String) return v == '1' || v.toLowerCase() == 'true';
  return fallback;
}

DateTime _date(Object? v) {
  if (v is DateTime) return v;
  if (v is String) return DateTime.tryParse(v) ?? DateTime.now();
  return DateTime.now();
}

// ---------------------------------------------------------------------------
// Catalog
// ---------------------------------------------------------------------------

class Category {
  const Category({this.id, required this.name, this.sortOrder = 0});

  final int? id;
  final String name;
  final int sortOrder;

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'name': name,
        'sort_order': sortOrder,
      };

  factory Category.fromMap(Map<String, Object?> map) => Category(
        id: _intOrNull(map['id']),
        name: _str(map['name']),
        sortOrder: _int(map['sort_order']),
      );

  Category copyWith({int? id, String? name, int? sortOrder}) => Category(
        id: id ?? this.id,
        name: name ?? this.name,
        sortOrder: sortOrder ?? this.sortOrder,
      );
}

class Product {
  const Product({
    this.id,
    required this.name,
    this.nameEn = '',
    this.barcode = '',
    this.categoryId,
    this.costPrice = 0,
    this.retailPrice = 0,
    this.wholesalePrice = 0,
    this.baseUnit = 'ခု',
    this.stockBaseQty = 0,
    this.lowStockThreshold = 5,
    this.expiryDate,
    this.variantLabel = '',
    this.isActive = true,
    this.isSample = false,
  });

  final int? id;
  final String name;
  final String nameEn;
  final String barcode;
  final int? categoryId;

  /// Integer MMK per base unit.
  final int costPrice;
  final int retailPrice;
  final int wholesalePrice;

  /// Smallest selling unit, e.g. လုံး (egg), ဗူး (bottle), ထုပ် (pack).
  final String baseUnit;

  /// Stock counted in base units.
  final int stockBaseQty;
  final int lowStockThreshold;

  /// `yyyy-MM-dd`, or null when the product has no expiry tracking.
  final String? expiryDate;

  /// e.g. size / colour / flavour: `M`, `အနီ`, `500ml`.
  final String variantLabel;
  final bool isActive;
  final bool isSample;

  bool get isLowStock => stockBaseQty <= lowStockThreshold;

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'name': name,
        'name_en': nameEn,
        'barcode': barcode,
        'category_id': categoryId,
        'cost_price': costPrice,
        'retail_price': retailPrice,
        'wholesale_price': wholesalePrice,
        'base_unit': baseUnit,
        'stock_base_qty': stockBaseQty,
        'low_stock_threshold': lowStockThreshold,
        'expiry_date': expiryDate,
        'variant_label': variantLabel,
        'is_active': isActive ? 1 : 0,
        'is_sample': isSample ? 1 : 0,
      };

  factory Product.fromMap(Map<String, Object?> map) => Product(
        id: _intOrNull(map['id']),
        name: _str(map['name']),
        nameEn: _str(map['name_en']),
        barcode: _str(map['barcode']),
        categoryId: _intOrNull(map['category_id']),
        costPrice: _int(map['cost_price']),
        retailPrice: _int(map['retail_price']),
        wholesalePrice: _int(map['wholesale_price']),
        baseUnit: _str(map['base_unit'], 'ခု'),
        stockBaseQty: _int(map['stock_base_qty']),
        lowStockThreshold: _int(map['low_stock_threshold'], 5),
        expiryDate: _strOrNull(map['expiry_date']),
        variantLabel: _str(map['variant_label']),
        isActive: _bool(map['is_active'], true),
        isSample: _bool(map['is_sample']),
      );

  Product copyWith({
    int? id,
    String? name,
    String? nameEn,
    String? barcode,
    int? categoryId,
    bool clearCategory = false,
    int? costPrice,
    int? retailPrice,
    int? wholesalePrice,
    String? baseUnit,
    int? stockBaseQty,
    int? lowStockThreshold,
    String? expiryDate,
    bool clearExpiry = false,
    String? variantLabel,
    bool? isActive,
    bool? isSample,
  }) =>
      Product(
        id: id ?? this.id,
        name: name ?? this.name,
        nameEn: nameEn ?? this.nameEn,
        barcode: barcode ?? this.barcode,
        categoryId: clearCategory ? null : (categoryId ?? this.categoryId),
        costPrice: costPrice ?? this.costPrice,
        retailPrice: retailPrice ?? this.retailPrice,
        wholesalePrice: wholesalePrice ?? this.wholesalePrice,
        baseUnit: baseUnit ?? this.baseUnit,
        stockBaseQty: stockBaseQty ?? this.stockBaseQty,
        lowStockThreshold: lowStockThreshold ?? this.lowStockThreshold,
        expiryDate: clearExpiry ? null : (expiryDate ?? this.expiryDate),
        variantLabel: variantLabel ?? this.variantLabel,
        isActive: isActive ?? this.isActive,
        isSample: isSample ?? this.isSample,
      );
}

/// A larger selling unit for a product, e.g. 1 ဖာ (case) = 24 ဗူး.
class ProductUnit {
  const ProductUnit({
    this.id,
    required this.productId,
    required this.name,
    this.factor = 1,
    this.price = 0,
  });

  final int? id;
  final int productId;
  final String name;

  /// Base units contained in one of this unit. Always >= 1.
  final int factor;

  /// Integer MMK per this unit.
  final int price;

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'product_id': productId,
        'name': name,
        'factor': factor < 1 ? 1 : factor,
        'price': price,
      };

  factory ProductUnit.fromMap(Map<String, Object?> map) => ProductUnit(
        id: _intOrNull(map['id']),
        productId: _int(map['product_id']),
        name: _str(map['name']),
        factor: _int(map['factor'], 1) < 1 ? 1 : _int(map['factor'], 1),
        price: _int(map['price']),
      );

  ProductUnit copyWith({
    int? id,
    int? productId,
    String? name,
    int? factor,
    int? price,
  }) =>
      ProductUnit(
        id: id ?? this.id,
        productId: productId ?? this.productId,
        name: name ?? this.name,
        factor: factor ?? this.factor,
        price: price ?? this.price,
      );
}

// ---------------------------------------------------------------------------
// People
// ---------------------------------------------------------------------------

class Customer {
  const Customer({
    this.id,
    required this.name,
    this.phone = '',
    this.address = '',
    this.creditLimit = 0,
    this.balance = 0,
    this.points = 0,
    this.isSample = false,
  });

  final int? id;
  final String name;
  final String phone;
  final String address;

  /// Integer MMK. 0 means no explicit limit was set.
  final int creditLimit;

  /// Loyalty points balance (1 point per full 1000 MMK spent).
  final int points;

  /// Computed from the credit ledger (positive = customer owes the shop).
  /// Never stored as a column; [fromMap] reads it when a query provides it.
  final int balance;
  final bool isSample;

  /// [balance] is deliberately excluded: it lives in the credit ledger.
  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'name': name,
        'phone': phone,
        'address': address,
        'credit_limit': creditLimit,
        'points': points,
        'is_sample': isSample ? 1 : 0,
      };

  factory Customer.fromMap(Map<String, Object?> map) => Customer(
        id: _intOrNull(map['id']),
        name: _str(map['name']),
        phone: _str(map['phone']),
        address: _str(map['address']),
        creditLimit: _int(map['credit_limit']),
        balance: _int(map['balance']),
        points: _int(map['points']),
        isSample: _bool(map['is_sample']),
      );

  Customer copyWith({
    int? id,
    String? name,
    String? phone,
    String? address,
    int? creditLimit,
    int? balance,
    int? points,
    bool? isSample,
  }) =>
      Customer(
        id: id ?? this.id,
        name: name ?? this.name,
        phone: phone ?? this.phone,
        address: address ?? this.address,
        creditLimit: creditLimit ?? this.creditLimit,
        balance: balance ?? this.balance,
        points: points ?? this.points,
        isSample: isSample ?? this.isSample,
      );
}

class Supplier {
  const Supplier({
    this.id,
    required this.name,
    this.phone = '',
    this.address = '',
    this.balance = 0,
    this.isSample = false,
  });

  final int? id;
  final String name;
  final String phone;
  final String address;

  /// Computed from the supplier ledger (positive = shop owes the supplier).
  final int balance;
  final bool isSample;

  /// [balance] is deliberately excluded: it lives in the supplier ledger.
  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'name': name,
        'phone': phone,
        'address': address,
        'is_sample': isSample ? 1 : 0,
      };

  factory Supplier.fromMap(Map<String, Object?> map) => Supplier(
        id: _intOrNull(map['id']),
        name: _str(map['name']),
        phone: _str(map['phone']),
        address: _str(map['address']),
        balance: _int(map['balance']),
        isSample: _bool(map['is_sample']),
      );

  Supplier copyWith({
    int? id,
    String? name,
    String? phone,
    String? address,
    int? balance,
    bool? isSample,
  }) =>
      Supplier(
        id: id ?? this.id,
        name: name ?? this.name,
        phone: phone ?? this.phone,
        address: address ?? this.address,
        balance: balance ?? this.balance,
        isSample: isSample ?? this.isSample,
      );
}

// ---------------------------------------------------------------------------
// Sales
// ---------------------------------------------------------------------------

class Sale {
  const Sale({
    this.id,
    required this.receiptNo,
    required this.createdAt,
    this.customerId,
    this.customerName = '',
    required this.paymentMethod,
    this.subtotal = 0,
    this.discountAmount = 0,
    this.taxAmount = 0,
    this.serviceFeeAmount = 0,
    this.total = 0,
    this.paidAmount = 0,
    this.changeAmount = 0,
    this.profitEstimate = 0,
    this.status = SaleStatus.completed,
    this.actor = '',
    this.note = '',
    this.pointsEarned = 0,
    this.pointsRedeemed = 0,
  });

  final int? id;
  final String receiptNo;
  final DateTime createdAt;
  final int? customerId;

  /// Snapshot of the customer name at sale time ('' for walk-ins).
  final String customerName;
  final PaymentMethod paymentMethod;

  /// All integer MMK.
  final int subtotal;
  final int discountAmount;
  final int taxAmount;
  final int serviceFeeAmount;
  final int total;
  final int paidAmount;
  final int changeAmount;

  /// (subtotal - discount) - cost of goods, integer MMK.
  final int profitEstimate;
  final SaleStatus status;

  /// Staff name who made the sale.
  final String actor;
  final String note;

  /// Loyalty points earned / redeemed on this sale (0 for walk-ins).
  final int pointsEarned;
  final int pointsRedeemed;

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'receipt_no': receiptNo,
        'created_at': createdAt.toIso8601String(),
        'customer_id': customerId,
        'customer_name': customerName,
        'payment_method': paymentMethod.dbValue,
        'subtotal': subtotal,
        'discount_amount': discountAmount,
        'tax_amount': taxAmount,
        'service_fee_amount': serviceFeeAmount,
        'total': total,
        'paid_amount': paidAmount,
        'change_amount': changeAmount,
        'profit_estimate': profitEstimate,
        'status': status.dbValue,
        'actor': actor,
        'note': note,
        'points_earned': pointsEarned,
        'points_redeemed': pointsRedeemed,
      };

  factory Sale.fromMap(Map<String, Object?> map) => Sale(
        id: _intOrNull(map['id']),
        receiptNo: _str(map['receipt_no']),
        createdAt: _date(map['created_at']),
        customerId: _intOrNull(map['customer_id']),
        customerName: _str(map['customer_name']),
        paymentMethod:
            PaymentMethodX.fromDb(_str(map['payment_method'], 'cash')),
        subtotal: _int(map['subtotal']),
        discountAmount: _int(map['discount_amount']),
        taxAmount: _int(map['tax_amount']),
        serviceFeeAmount: _int(map['service_fee_amount']),
        total: _int(map['total']),
        paidAmount: _int(map['paid_amount']),
        changeAmount: _int(map['change_amount']),
        profitEstimate: _int(map['profit_estimate']),
        status: SaleStatusX.fromDb(_str(map['status'], 'completed')),
        actor: _str(map['actor']),
        note: _str(map['note']),
        pointsEarned: _int(map['points_earned']),
        pointsRedeemed: _int(map['points_redeemed']),
      );
}

class SaleItem {
  const SaleItem({
    this.id,
    required this.saleId,
    required this.productId,
    required this.productName,
    required this.unitName,
    this.unitFactor = 1,
    required this.qty,
    required this.unitPrice,
    this.costPrice = 0,
    required this.lineTotal,
  });

  final int? id;
  final int saleId;
  final int productId;

  /// Snapshot name, kept even if the product is later renamed/deleted.
  final String productName;
  final String unitName;

  /// Base units per sold unit.
  final int unitFactor;
  final int qty;

  /// Integer MMK per sold unit.
  final int unitPrice;

  /// Integer MMK cost per base unit at sale time.
  final int costPrice;
  final int lineTotal;

  int get baseQty => qty * unitFactor;

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'sale_id': saleId,
        'product_id': productId,
        'product_name': productName,
        'unit_name': unitName,
        'unit_factor': unitFactor,
        'qty': qty,
        'unit_price': unitPrice,
        'cost_price': costPrice,
        'line_total': lineTotal,
      };

  factory SaleItem.fromMap(Map<String, Object?> map) => SaleItem(
        id: _intOrNull(map['id']),
        saleId: _int(map['sale_id']),
        productId: _int(map['product_id']),
        productName: _str(map['product_name']),
        unitName: _str(map['unit_name']),
        unitFactor: _int(map['unit_factor'], 1),
        qty: _int(map['qty']),
        unitPrice: _int(map['unit_price']),
        costPrice: _int(map['cost_price']),
        lineTotal: _int(map['line_total']),
      );
}

class SaleDetail {
  const SaleDetail({
    required this.sale,
    required this.items,
    this.payments = const [],
  });

  final Sale sale;
  final List<SaleItem> items;

  /// How the sale was tendered (split payments included). Rows sum to
  /// the sale total; a credit row is the amount left owing.
  final List<SalePayment> payments;
}

/// One tendered portion of a sale (see `sale_payments` table). For a
/// split sale there is one row per method; the cash row is already
/// reduced by any change handed back.
class SalePayment {
  const SalePayment({
    this.id,
    required this.saleId,
    required this.method,
    required this.amount,
  });

  final int? id;
  final int saleId;
  final PaymentMethod method;

  /// Integer MMK.
  final int amount;

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'sale_id': saleId,
        'method': method.dbValue,
        'amount': amount,
      };

  factory SalePayment.fromMap(Map<String, Object?> map) => SalePayment(
        id: _intOrNull(map['id']),
        saleId: _int(map['sale_id']),
        method: PaymentMethodX.fromDb(_str(map['method'], 'cash')),
        amount: _int(map['amount']),
      );
}

/// One line of the in-progress cart. [qty] counts selling units
/// ([unit] when chosen, otherwise the product's base unit).
class CartLine {
  CartLine({
    required this.product,
    this.unit,
    this.qty = 1,
    required this.unitPrice,
  });

  final Product product;
  final ProductUnit? unit;
  final int qty;

  /// Integer MMK per selling unit. Editable (e.g. wholesale price).
  final int unitPrice;

  String get unitName => unit?.name ?? product.baseUnit;
  int get unitFactor => unit?.factor ?? 1;
  int get baseQty => qty * unitFactor;
  int get lineTotal => qty * unitPrice;

  /// Cost of the whole line in integer MMK (base qty x base cost).
  int get lineCost => baseQty * product.costPrice;

  CartLine copyWith({int? qty, int? unitPrice}) => CartLine(
        product: product,
        unit: unit,
        qty: qty ?? this.qty,
        unitPrice: unitPrice ?? this.unitPrice,
      );

  /// Snapshot for held carts. Stores the product id plus every field needed
  /// to rebuild the line; pair with [CartLine.fromJson] and a freshly
  /// loaded [Product] so prices/stock stay current.
  Map<String, Object?> toJson() => {
        'productId': product.id,
        'productName': product.name,
        'baseUnit': product.baseUnit,
        'costPrice': product.costPrice,
        'unitId': unit?.id,
        'unitName': unitName,
        'unitFactor': unitFactor,
        'qty': qty,
        'unitPrice': unitPrice,
      };

  factory CartLine.fromJson(Map<String, dynamic> json, Product product) {
    final factor = _int(json['unitFactor'], 1);
    final unitName = _str(json['unitName'], product.baseUnit);
    final isBaseUnit = factor <= 1 && unitName == product.baseUnit;
    return CartLine(
      product: product,
      unit: isBaseUnit
          ? null
          : ProductUnit(
              id: _intOrNull(json['unitId']),
              productId: product.id ?? _int(json['productId']),
              name: unitName,
              factor: factor < 1 ? 1 : factor,
              price: _int(json['unitPrice']),
            ),
      qty: _int(json['qty'], 1),
      unitPrice: _int(json['unitPrice']),
    );
  }
}

// ---------------------------------------------------------------------------
// Stock / purchases / ledgers
// ---------------------------------------------------------------------------

class StockMovement {
  const StockMovement({
    this.id,
    required this.productId,
    this.productName = '',
    required this.deltaBaseQty,
    required this.reason,
    this.actor = '',
    required this.createdAt,
  });

  final int? id;
  final int productId;
  final String productName;

  /// Signed change in base units (+ in, - out).
  final int deltaBaseQty;
  final String reason;
  final String actor;
  final DateTime createdAt;

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'product_id': productId,
        'product_name': productName,
        'delta_base_qty': deltaBaseQty,
        'reason': reason,
        'actor': actor,
        'created_at': createdAt.toIso8601String(),
      };

  factory StockMovement.fromMap(Map<String, Object?> map) => StockMovement(
        id: _intOrNull(map['id']),
        productId: _int(map['product_id']),
        productName: _str(map['product_name']),
        deltaBaseQty: _int(map['delta_base_qty']),
        reason: _str(map['reason']),
        actor: _str(map['actor']),
        createdAt: _date(map['created_at']),
      );
}

/// Input type for recording a purchase: quantity is in base units and
/// [unitCost] is integer MMK per base unit.
class PurchaseLine {
  const PurchaseLine({
    required this.product,
    required this.qtyBase,
    required this.unitCost,
  });

  final Product product;
  final int qtyBase;
  final int unitCost;

  int get lineTotal => qtyBase * unitCost;
}

class Purchase {
  const Purchase({
    this.id,
    required this.createdAt,
    this.supplierId,
    this.supplierName = '',
    this.total = 0,
    this.paidAmount = 0,
    this.actor = '',
    this.note = '',
  });

  final int? id;
  final DateTime createdAt;
  final int? supplierId;
  final String supplierName;

  /// Integer MMK.
  final int total;
  final int paidAmount;
  final String actor;
  final String note;

  int get unpaidAmount => total - paidAmount;

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'created_at': createdAt.toIso8601String(),
        'supplier_id': supplierId,
        'supplier_name': supplierName,
        'total': total,
        'paid_amount': paidAmount,
        'actor': actor,
        'note': note,
      };

  factory Purchase.fromMap(Map<String, Object?> map) => Purchase(
        id: _intOrNull(map['id']),
        createdAt: _date(map['created_at']),
        supplierId: _intOrNull(map['supplier_id']),
        supplierName: _str(map['supplier_name']),
        total: _int(map['total']),
        paidAmount: _int(map['paid_amount']),
        actor: _str(map['actor']),
        note: _str(map['note']),
      );
}

class CreditEntry {
  const CreditEntry({
    this.id,
    required this.customerId,
    required this.amount,
    this.note = '',
    this.saleId,
    this.actor = '',
    required this.createdAt,
  });

  final int? id;
  final int customerId;

  /// Integer MMK: positive = customer took credit, negative = repayment.
  final int amount;
  final String note;
  final int? saleId;
  final String actor;
  final DateTime createdAt;

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'customer_id': customerId,
        'amount': amount,
        'note': note,
        'sale_id': saleId,
        'actor': actor,
        'created_at': createdAt.toIso8601String(),
      };

  factory CreditEntry.fromMap(Map<String, Object?> map) => CreditEntry(
        id: _intOrNull(map['id']),
        customerId: _int(map['customer_id']),
        amount: _int(map['amount']),
        note: _str(map['note']),
        saleId: _intOrNull(map['sale_id']),
        actor: _str(map['actor']),
        createdAt: _date(map['created_at']),
      );
}

class SupplierEntry {
  const SupplierEntry({
    this.id,
    required this.supplierId,
    required this.amount,
    this.note = '',
    this.purchaseId,
    this.actor = '',
    required this.createdAt,
  });

  final int? id;
  final int supplierId;

  /// Integer MMK: positive = shop owes more, negative = shop paid.
  final int amount;
  final String note;
  final int? purchaseId;
  final String actor;
  final DateTime createdAt;

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'supplier_id': supplierId,
        'amount': amount,
        'note': note,
        'purchase_id': purchaseId,
        'actor': actor,
        'created_at': createdAt.toIso8601String(),
      };

  factory SupplierEntry.fromMap(Map<String, Object?> map) => SupplierEntry(
        id: _intOrNull(map['id']),
        supplierId: _int(map['supplier_id']),
        amount: _int(map['amount']),
        note: _str(map['note']),
        purchaseId: _intOrNull(map['purchase_id']),
        actor: _str(map['actor']),
        createdAt: _date(map['created_at']),
      );
}

// ---------------------------------------------------------------------------
// Staff / audit / held carts / settings
// ---------------------------------------------------------------------------

/// Staff member. The PIN hash is stored in the database only and is never
/// exposed on this model.
class Staff {
  const Staff({
    this.id,
    required this.name,
    required this.role,
    this.isActive = true,
  });

  final int? id;
  final String name;
  final StaffRole role;
  final bool isActive;

  factory Staff.fromMap(Map<String, Object?> map) => Staff(
        id: _intOrNull(map['id']),
        name: _str(map['name']),
        role: StaffRoleX.fromDb(_str(map['role'], 'cashier')),
        isActive: _bool(map['is_active'], true),
      );

  Staff copyWith({int? id, String? name, StaffRole? role, bool? isActive}) =>
      Staff(
        id: id ?? this.id,
        name: name ?? this.name,
        role: role ?? this.role,
        isActive: isActive ?? this.isActive,
      );
}

class AuditEntry {
  const AuditEntry({
    this.id,
    required this.action,
    this.detail = '',
    this.actor = '',
    required this.createdAt,
  });

  final int? id;
  final String action;
  final String detail;
  final String actor;
  final DateTime createdAt;

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'action': action,
        'detail': detail,
        'actor': actor,
        'created_at': createdAt.toIso8601String(),
      };

  factory AuditEntry.fromMap(Map<String, Object?> map) => AuditEntry(
        id: _intOrNull(map['id']),
        action: _str(map['action']),
        detail: _str(map['detail']),
        actor: _str(map['actor']),
        createdAt: _date(map['created_at']),
      );
}

class HeldCart {
  const HeldCart({
    this.id,
    required this.name,
    required this.linesJson,
    required this.createdAt,
  });

  final int? id;
  final String name;

  /// JSON array of [CartLine.toJson] maps.
  final String linesJson;
  final DateTime createdAt;

  factory HeldCart.fromMap(Map<String, Object?> map) => HeldCart(
        id: _intOrNull(map['id']),
        name: _str(map['name']),
        linesJson: _str(map['lines_json']),
        createdAt: _date(map['created_at']),
      );
}

class ShopSettings {
  const ShopSettings({
    this.shopName = 'Mm Shop',
    this.address = '',
    this.phone = '',
    this.receiptHeader = '',
    this.receiptFooter = 'ကျေးဇူးတင်ပါသည်',
    this.taxPercent = 0,
    this.serviceFeePercent = 0,
    this.featureDiscount = true,
    this.featureTax = true,
    this.featureServiceFee = false,
    this.featureCustomer = true,
    this.featureSupplier = true,
    this.featureCategory = true,
    this.featureUnit = true,
    this.featureLabel = true,
    this.featureExpiry = true,
    this.barcodeScanner = true,
    this.tableMode = false,
    this.tableCount = 10,
    this.themeColor = 0xFF00796B,
    this.printPaperMm = 80,
    this.printFontScale = 100,
    this.printLineSpacing = 100,
    this.printPaperSpacing = 0,
    this.printCutPaper = true,
    this.printLogoText = '',
    this.labelText = '',
    this.currencyLabel = 'MMK',
    this.language = 'my',
    this.licenceKey = '',
    this.deviceCode = '',
    this.printerIp = '',
    this.btPrinterMac = '',
    this.btPrinterName = '',
    this.lastBackupAt,
    this.sampleSeeded = false,
  });

  final String shopName;
  final String address;
  final String phone;
  final String receiptHeader;
  final String receiptFooter;

  /// Commercial tax percent applied at checkout (0 = no tax).
  final int taxPercent;
  final int serviceFeePercent;
  final bool featureDiscount;
  final bool featureTax;
  final bool featureServiceFee;
  final bool featureCustomer;
  final bool featureSupplier;
  final bool featureCategory;
  final bool featureUnit;
  final bool featureLabel;
  final bool featureExpiry;
  final bool barcodeScanner;
  final bool tableMode;
  final int tableCount;
  final int themeColor;
  final int printPaperMm;
  final int printFontScale;
  final int printLineSpacing;
  final int printPaperSpacing;
  final bool printCutPaper;
  final String printLogoText;
  final String labelText;
  final String currencyLabel;

  /// 'my' (Burmese) or 'en' (English).
  final String language;
  final String licenceKey;

  /// Stable per-install Device code for the 1-device-1-key licence
  /// ('' until first run generates it; reinstall = new code).
  final String deviceCode;

  /// LAN receipt-printer IP address ('' = no network printer set).
  final String printerIp;

  /// Saved Bluetooth thermal printer ('' = none chosen).
  final String btPrinterMac;
  final String btPrinterName;

  /// ISO-8601 timestamp of the last successful backup export.
  final String? lastBackupAt;

  /// True once the first-run sample data has been seeded (even if the
  /// sample data was later cleared, so it is never re-seeded).
  final bool sampleSeeded;

  bool get isEnglish => language == 'en';

  ShopSettings copyWith({
    String? shopName,
    String? address,
    String? phone,
    String? receiptHeader,
    String? receiptFooter,
    int? taxPercent,
    int? serviceFeePercent,
    bool? featureDiscount,
    bool? featureTax,
    bool? featureServiceFee,
    bool? featureCustomer,
    bool? featureSupplier,
    bool? featureCategory,
    bool? featureUnit,
    bool? featureLabel,
    bool? featureExpiry,
    bool? barcodeScanner,
    bool? tableMode,
    int? tableCount,
    int? themeColor,
    int? printPaperMm,
    int? printFontScale,
    int? printLineSpacing,
    int? printPaperSpacing,
    bool? printCutPaper,
    String? printLogoText,
    String? labelText,
    String? currencyLabel,
    String? language,
    String? licenceKey,
    String? deviceCode,
    String? printerIp,
    String? btPrinterMac,
    String? btPrinterName,
    String? lastBackupAt,
    bool? sampleSeeded,
  }) =>
      ShopSettings(
        shopName: shopName ?? this.shopName,
        address: address ?? this.address,
        phone: phone ?? this.phone,
        receiptHeader: receiptHeader ?? this.receiptHeader,
        receiptFooter: receiptFooter ?? this.receiptFooter,
        taxPercent: taxPercent ?? this.taxPercent,
        serviceFeePercent: serviceFeePercent ?? this.serviceFeePercent,
        featureDiscount: featureDiscount ?? this.featureDiscount,
        featureTax: featureTax ?? this.featureTax,
        featureServiceFee: featureServiceFee ?? this.featureServiceFee,
        featureCustomer: featureCustomer ?? this.featureCustomer,
        featureSupplier: featureSupplier ?? this.featureSupplier,
        featureCategory: featureCategory ?? this.featureCategory,
        featureUnit: featureUnit ?? this.featureUnit,
        featureLabel: featureLabel ?? this.featureLabel,
        featureExpiry: featureExpiry ?? this.featureExpiry,
        barcodeScanner: barcodeScanner ?? this.barcodeScanner,
        tableMode: tableMode ?? this.tableMode,
        tableCount: tableCount ?? this.tableCount,
        themeColor: themeColor ?? this.themeColor,
        printPaperMm: printPaperMm ?? this.printPaperMm,
        printFontScale: printFontScale ?? this.printFontScale,
        printLineSpacing: printLineSpacing ?? this.printLineSpacing,
        printPaperSpacing: printPaperSpacing ?? this.printPaperSpacing,
        printCutPaper: printCutPaper ?? this.printCutPaper,
        printLogoText: printLogoText ?? this.printLogoText,
        labelText: labelText ?? this.labelText,
        currencyLabel: currencyLabel ?? this.currencyLabel,
        language: language ?? this.language,
        licenceKey: licenceKey ?? this.licenceKey,
        deviceCode: deviceCode ?? this.deviceCode,
        printerIp: printerIp ?? this.printerIp,
        btPrinterMac: btPrinterMac ?? this.btPrinterMac,
        btPrinterName: btPrinterName ?? this.btPrinterName,
        lastBackupAt: lastBackupAt ?? this.lastBackupAt,
        sampleSeeded: sampleSeeded ?? this.sampleSeeded,
      );
}

// ---------------------------------------------------------------------------
// Reports
// ---------------------------------------------------------------------------

class DashboardData {
  const DashboardData({
    this.todaySales = 0,
    this.todayProfit = 0,
    this.todayExpenses = 0,
    this.todayCount = 0,
    this.lowStockCount = 0,
    this.expiringCount = 0,
    this.creditOutstanding = 0,
    this.supplierOwed = 0,
    this.stockValue = 0,
  });

  /// All integer MMK except the counts.
  final int todaySales;
  final int todayProfit;

  /// Today's recorded expenses, integer MMK.
  final int todayExpenses;
  final int todayCount;

  /// Gross profit minus today's expenses.
  int get todayNetProfit => todayProfit - todayExpenses;
  final int lowStockCount;

  /// Products expiring within 30 days (or already expired) with stock left.
  final int expiringCount;

  /// Sum of positive customer credit balances.
  final int creditOutstanding;

  /// Sum of positive supplier balances (what the shop owes).
  final int supplierOwed;

  /// Stock on hand valued at cost.
  final int stockValue;
}

class DaySummary {
  const DaySummary({
    required this.day,
    this.totalSales = 0,
    this.profit = 0,
    this.saleCount = 0,
    this.byMethod = const {},
    this.cashExpected = 0,
    this.creditGiven = 0,
    this.refundsTotal = 0,
    this.expenses = 0,
    this.openingFloat = 0,
    this.cashIn = 0,
    this.cashOut = 0,
    this.cashSales = 0,
    this.cashRefunds = 0,
    this.cashExpenses = 0,
  });

  final DateTime day;

  /// Completed sales only, integer MMK.
  final int totalSales;
  final int profit;
  final int saleCount;

  /// Completed-sale totals per payment method (all methods present).
  final Map<PaymentMethod, int> byMethod;

  /// Cash that should be in the drawer: opening float + cash payments
  /// - cash refunds - cash expenses + cash in - cash out.
  final int cashExpected;

  /// Recorded expenses for the day, integer MMK (all payment methods).
  final int expenses;

  /// Cash movements for the day, integer MMK.
  final int openingFloat;
  final int cashIn;
  final int cashOut;

  /// Drawer breakdown so a low/negative [cashExpected] is explainable:
  /// cashExpected = openingFloat + cashSales - cashRefunds
  /// - cashExpenses + cashIn - cashOut. Non-cash methods (KBZPay,
  /// WavePay, CBPay, credit) never touch the drawer.
  final int cashSales;
  final int cashRefunds;
  final int cashExpenses;

  /// Gross profit minus expenses.
  int get netProfit => profit - expenses;

  /// New credit given today (positive credit-ledger entries).
  final int creditGiven;

  /// Total of sales made today that were refunded.
  final int refundsTotal;
}

class RangeSummary {
  const RangeSummary({
    this.totalSales = 0,
    this.profit = 0,
    this.saleCount = 0,
    this.byMethod = const {},
    this.expenses = 0,
  });

  final int totalSales;
  final int profit;
  final int saleCount;
  final Map<PaymentMethod, int> byMethod;

  /// Recorded expenses in the range, integer MMK.
  final int expenses;

  /// Gross profit minus expenses.
  int get netProfit => profit - expenses;
}

class TopProduct {
  const TopProduct({
    required this.name,
    this.qtyBase = 0,
    this.revenue = 0,
  });

  final String name;

  /// Quantity sold in base units.
  final int qtyBase;

  /// Integer MMK.
  final int revenue;
}

class MonthSummary {
  const MonthSummary({
    required this.year,
    required this.month,
    this.totalSales = 0,
    this.profit = 0,
    this.saleCount = 0,
    this.expenses = 0,
  });

  final int year;

  /// 1-12.
  final int month;
  final int totalSales;
  final int profit;
  final int saleCount;

  /// Recorded expenses in the month, integer MMK.
  final int expenses;

  /// Gross profit minus expenses.
  int get netProfit => profit - expenses;
}

// ---------------------------------------------------------------------------
// Expenses / cash movements / staff & reorder reports
// ---------------------------------------------------------------------------

/// A shop expense (rent, transport, electricity, ...), integer MMK.
class Expense {
  const Expense({
    this.id,
    required this.category,
    required this.amount,
    this.note = '',
    this.paymentMethod = PaymentMethod.cash,
    this.actor = '',
    this.isSample = false,
    required this.createdAt,
  });

  final int? id;
  final String category;

  /// Integer MMK.
  final int amount;
  final String note;
  final PaymentMethod paymentMethod;
  final String actor;
  final bool isSample;
  final DateTime createdAt;

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'category': category,
        'amount': amount,
        'note': note,
        'payment_method': paymentMethod.dbValue,
        'actor': actor,
        'is_sample': isSample ? 1 : 0,
        'created_at': createdAt.toIso8601String(),
      };

  factory Expense.fromMap(Map<String, Object?> map) => Expense(
        id: _intOrNull(map['id']),
        category: _str(map['category']),
        amount: _int(map['amount']),
        note: _str(map['note']),
        paymentMethod:
            PaymentMethodX.fromDb(_str(map['payment_method'], 'cash')),
        actor: _str(map['actor']),
        isSample: _bool(map['is_sample']),
        createdAt: _date(map['created_at']),
      );
}

/// A manual cash-drawer movement. [kind] is `opening` (start-of-day
/// float), `in` (cash added) or `out` (cash taken out, e.g. banked).
/// [amount] is always positive; the kind gives the direction.
class CashMovement {
  const CashMovement({
    this.id,
    required this.kind,
    required this.amount,
    this.note = '',
    this.actor = '',
    required this.createdAt,
  });

  final int? id;
  final String kind;

  /// Positive integer MMK.
  final int amount;
  final String note;
  final String actor;
  final DateTime createdAt;

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'kind': kind,
        'amount': amount,
        'note': note,
        'actor': actor,
        'created_at': createdAt.toIso8601String(),
      };

  factory CashMovement.fromMap(Map<String, Object?> map) => CashMovement(
        id: _intOrNull(map['id']),
        kind: _str(map['kind']),
        amount: _int(map['amount']),
        note: _str(map['note']),
        actor: _str(map['actor']),
        createdAt: _date(map['created_at']),
      );
}

/// Completed-sales totals for one staff member over a range.
class StaffSales {
  const StaffSales({
    required this.actor,
    this.totalSales = 0,
    this.saleCount = 0,
    this.profit = 0,
  });

  final String actor;

  /// Integer MMK.
  final int totalSales;
  final int saleCount;
  final int profit;
}

/// A low-stock product with a suggested reorder quantity (base units).
class ReorderItem {
  const ReorderItem({required this.product, required this.suggestedQty});

  final Product product;
  final int suggestedQty;
}

// --- v1.3 SAS-parity report/catalog models ---
class StaffExpense {
  const StaffExpense({this.id, required this.staffName, required this.amount, this.note = '', this.actor = '', required this.createdAt});
  final int? id; final String staffName; final int amount; final String note; final String actor; final DateTime createdAt;
  Map<String, Object?> toMap() => {if (id != null) 'id': id, 'staff_name': staffName, 'amount': amount, 'note': note, 'actor': actor, 'created_at': createdAt.toIso8601String()};
  factory StaffExpense.fromMap(Map<String, Object?> m) => StaffExpense(id: _intOrNull(m['id']), staffName: _str(m['staff_name']), amount: _int(m['amount']), note: _str(m['note']), actor: _str(m['actor']), createdAt: _date(m['created_at']));
}
class CategorySummary { const CategorySummary({required this.category, this.productCount = 0, this.stockValue = 0}); final Category category; final int productCount; final int stockValue; }
class UnitSummary { const UnitSummary({required this.name, this.itemCount = 0, this.conversionNote = ''}); final String name; final int itemCount; final String conversionNote; }
class PersonBalance { const PersonBalance({required this.id, required this.name, this.phone = '', this.amount = 0, this.itemCount = 0}); final int id; final String name; final String phone; final int amount; final int itemCount; }
class DailyTotal { const DailyTotal({required this.day, this.total = 0, this.count = 0}); final DateTime day; final int total; final int count; }
class BreakdownRow { const BreakdownRow({required this.label, this.value = 0, this.count = 0}); final String label; final int value; final int count; }
class SalesBreakdown { const SalesBreakdown({this.last7 = const [], this.byProductValue = const [], this.byProductQty = const [], this.byProductProfit = const [], this.byCustomerValue = const [], this.byCustomerCount = const [], this.byDay = const [], this.byMonth = const [], this.byYear = const []}); final List<int> last7; final List<BreakdownRow> byProductValue; final List<BreakdownRow> byProductQty; final List<BreakdownRow> byProductProfit; final List<BreakdownRow> byCustomerValue; final List<BreakdownRow> byCustomerCount; final List<BreakdownRow> byDay; final List<BreakdownRow> byMonth; final List<BreakdownRow> byYear; }
class PurchaseBreakdown { const PurchaseBreakdown({this.last7 = const [], this.byProductValue = const [], this.byProductQty = const [], this.bySupplierValue = const [], this.bySupplierCount = const []}); final List<int> last7; final List<BreakdownRow> byProductValue; final List<BreakdownRow> byProductQty; final List<BreakdownRow> bySupplierValue; final List<BreakdownRow> bySupplierCount; }
/// Profit formulas (completed sales in range; purchases/expenses in range;
/// receivables/payables are current outstanding balances):
/// gross1 = SUM(sale_items line_total - qty*unit_factor*cost) [= profit_estimate + discount]
/// gross2 = gross1 - discount; gross3 = gross2 - expenses - staffExpenses;
/// net = gross3 + serviceFee. Tax excluded (not shop income).
class ProfitReport { const ProfitReport({this.totalSales = 0, this.totalPurchases = 0, this.receivables = 0, this.payables = 0, this.discount = 0, this.serviceFee = 0, this.expenses = 0, this.staffExpenses = 0, this.grossProfit1 = 0, this.grossProfit2 = 0, this.grossProfit3 = 0, this.netProfit = 0}); final int totalSales; final int totalPurchases; final int receivables; final int payables; final int discount; final int serviceFee; final int expenses; final int staffExpenses; final int grossProfit1; final int grossProfit2; final int grossProfit3; final int netProfit; }
