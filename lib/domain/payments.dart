import '../models/models.dart';

/// Pure payment / loyalty / pricing helpers. All amounts are integer MMK.

/// One tendered portion of a split payment, e.g. cash 5000 + KBZ Pay 3000.
class PaymentSplit {
  const PaymentSplit(this.method, this.amount, {this.reference = ''});

  final PaymentMethod method;

  /// Integer MMK tendered by this method. Zero splits are ignored by
  /// [validateSplit]; negative amounts are rejected.
  final int amount;

  /// Optional wallet reference note (transaction last-4 / note).
  final String reference;
}

/// Result of validating a split payment against a sale total.
class SplitResult {
  const SplitResult({
    required this.paidNow,
    required this.creditAmount,
    required this.change,
  });

  /// Money actually received now: non-credit splits minus [change].
  final int paidNow;

  /// Amount left on credit (sum of credit splits).
  final int creditAmount;

  /// Change to hand back. Only ever comes out of the cash portion.
  final int change;
}

/// Validates [splits] against [total] and returns the settled amounts.
///
/// Throws [ArgumentError] when there are no splits, any split is
/// negative, the splits underpay [total], or the overpayment (change)
/// exceeds the cash portion — change can only be handed back in cash,
/// so e.g. overpaying by KBZ Pay or credit alone is not allowed.
/// A credit split is fine here; checking that a customer exists (and
/// their credit limit) is the repository's job.
SplitResult validateSplit({
  required int total,
  required List<PaymentSplit> splits,
}) {
  if (total < 0) {
    throw ArgumentError('Total cannot be negative: $total');
  }
  if (splits.isEmpty) {
    throw ArgumentError('Payment needs at least one split');
  }
  var sum = 0;
  var cash = 0;
  var credit = 0;
  for (final split in splits) {
    if (split.amount < 0) {
      throw ArgumentError(
        'Payment split amount cannot be negative: ${split.amount}',
      );
    }
    if (split.amount == 0) continue;
    sum += split.amount;
    if (split.method == PaymentMethod.cash) cash += split.amount;
    if (split.method == PaymentMethod.credit) credit += split.amount;
  }
  if (sum < total) {
    throw ArgumentError('Paid $sum is less than total $total (underpaid)');
  }
  final change = sum - total;
  if (change > cash) {
    throw ArgumentError(
      'Change $change exceeds the cash portion $cash; '
      'change can only come from cash',
    );
  }
  return SplitResult(
    paidNow: sum - credit - change,
    creditAmount: credit,
    change: change,
  );
}

// ---------------------------------------------------------------------------
// Loyalty points
// ---------------------------------------------------------------------------

/// Points earned for a sale: 1 point per full 1000 MMK of [total].
int loyaltyPointsEarned(int total) => total <= 0 ? 0 : total ~/ 1000;

/// MMK value of one loyalty point when redeemed.
const int loyaltyPointValueMmk = 10;

/// MMK value of redeeming [points] points.
int loyaltyRedeemValue(int points) =>
    points <= 0 ? 0 : points * loyaltyPointValueMmk;

// ---------------------------------------------------------------------------
// Pricing / stock helpers
// ---------------------------------------------------------------------------

/// [price] adjusted by [percent] (positive = increase, negative =
/// decrease), integer MMK, never negative. A non-positive price or a
/// zero percent returns [price] unchanged.
int bulkAdjustedPrice(int price, int percent) {
  if (price <= 0 || percent == 0) return price;
  final adjusted = (price * (100 + percent)) ~/ 100;
  return adjusted < 0 ? 0 : adjusted;
}

/// Stocktake variance: positive = more on the shelf than the system
/// thought, negative = missing stock.
int stocktakeVariance({required int systemQty, required int countedQty}) =>
    countedQty - systemQty;

/// Suggested reorder quantity for a low-stock product: top up to twice
/// the threshold, at least the threshold itself. A non-positive
/// [threshold] falls back to 5.
int suggestedReorderQty({required int stockQty, required int threshold}) {
  final t = threshold <= 0 ? 5 : threshold;
  final s = t * 2 - stockQty;
  return s < t ? t : s;
}
