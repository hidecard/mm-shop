import '../models/models.dart';

/// Pure cart math. All amounts are integer MMK; the tax percent result is
/// rounded to the nearest kyat.

class CartTotals {
  const CartTotals({
    this.subtotal = 0,
    this.discountAmount = 0,
    this.taxable = 0,
    this.taxAmount = 0,
    this.serviceFeeAmount = 0,
    this.total = 0,
    this.profitEstimate = 0,
  });

  final int subtotal;

  /// Discount actually applied (clamped to 0..subtotal).
  final int discountAmount;

  /// subtotal - discountAmount.
  final int taxable;
  final int taxAmount;
  final int serviceFeeAmount;

  /// taxable + taxAmount + serviceFeeAmount. Customer pays this.
  final int total;

  /// taxable - cost of goods. Tax is not profit.
  final int profitEstimate;
}

CartTotals calculateCart(
  List<CartLine> lines, {
  int discountAmount = 0,
  int taxPercent = 0,
  int serviceFeePercent = 0,
}) {
  var subtotal = 0;
  var cost = 0;
  for (final line in lines) {
    subtotal += line.lineTotal;
    cost += line.lineCost;
  }
  final discount =
      discountAmount < 0 ? 0 : (discountAmount > subtotal ? subtotal : discountAmount);
  final taxable = subtotal - discount;
  final percent = taxPercent < 0 ? 0 : taxPercent;
  final tax = (taxable * percent + 50) ~/ 100; // rounded, integer-only
  final feePercent = serviceFeePercent < 0 ? 0 : serviceFeePercent;
  final serviceFee = (taxable * feePercent + 50) ~/ 100;
  return CartTotals(
    subtotal: subtotal,
    discountAmount: discount,
    taxable: taxable,
    taxAmount: tax,
    serviceFeeAmount: serviceFee,
    total: taxable + tax + serviceFee,
    profitEstimate: taxable - cost + serviceFee,
  );
}

/// Discount amount for a whole-number [percent] of [subtotal],
/// rounded to integer MMK. Percent is clamped to 0..100.
int percentDiscount(int subtotal, int percent) {
  if (subtotal <= 0 || percent <= 0) return 0;
  final clamped = percent > 100 ? 100 : percent;
  return (subtotal * clamped + 50) ~/ 100; // rounded, integer-only
}

/// Change to hand back. Never negative: underpayment returns 0.
int changeFor({required int total, required int paid}) =>
    paid > total ? paid - total : 0;

/// Whether checkout may proceed.
///
/// - The cart must have at least one line with qty > 0.
/// - Credit sales may be paid partially (or not at all) but need a
///   customer to owe the remainder, unless paid in full.
/// - Every other method must be paid in full.
bool canCheckout(
  List<CartLine> lines, {
  int total = 0,
  int paidAmount = 0,
  PaymentMethod paymentMethod = PaymentMethod.cash,
  int? customerId,
}) {
  if (lines.isEmpty) return false;
  if (lines.any((line) => line.qty <= 0)) return false;
  if (paymentMethod == PaymentMethod.credit) {
    return paidAmount >= total || customerId != null;
  }
  return paidAmount >= total;
}
