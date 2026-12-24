import '../models/models.dart';

/// Role permission matrix (owner = ဆိုင်ရှင်, cashier = အရောင်းဝန်ထမ်း).
///
/// Cashier CAN: POS/sell, products (retail/wholesale price, stock qty,
/// add/edit without cost), customers + receivables, sales history
/// (view/reprint, no void/refund/delete), held sales, daily sales,
/// sales report (totals only), stock view (low stock/expiry/reorder
/// qty), categories/units/expiry lists, tables.
/// Cashier CANNOT: cost/purchase prices, profit/net-profit reports,
/// stock value, purchase report/daily purchases, suppliers/payables,
/// expenses/staff expenses, settings, users/staff, licence,
/// backup/restore, wipe/reset, void/refund/delete sales, bulk price,
/// CSV import/export, purchase-in/adjust/stocktake, audit log.
/// Owner can do everything.
class Permissions {
  final StaffRole? role;
  const Permissions(this.role);

  bool get isOwner => role == StaffRole.owner;
  bool get isCashier => role == StaffRole.cashier;

  bool get canSeeCost => isOwner;
  bool get canSeeProfit => isOwner;
  bool get canSeeStockValue => isOwner;
  bool get canSeePurchases => isOwner;
  bool get canManageSuppliers => isOwner;
  bool get canSeePayables => isOwner;
  bool get canSeeExpenses => isOwner;
  bool get canOpenSettings => isOwner;
  bool get canManageUsers => isOwner;
  bool get canManageLicence => isOwner;
  bool get canBackupRestore => isOwner;
  bool get canWipe => isOwner;
  bool get canVoidSale => isOwner;
  bool get canBulkPrice => isOwner;
  bool get canImportExport => isOwner;
  bool get canPurchaseIn => isOwner;
  bool get canAdjustStock => isOwner;
  bool get canDelete => isOwner;
}
