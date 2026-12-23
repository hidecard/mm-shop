# Mm Shop — V1 Feature Checklist

Fully offline, Android + Windows + macOS, lifetime one-time.
No cloud, account or analytics in V1, and no internet use. The only
network traffic is optional printing to a thermal printer on the
shop's own LAN, by IP address (see POS below).

## Dashboard

- [ ] Today's sales total and transaction count
- [ ] Low-stock warnings
- [ ] Outstanding customer credit summary
- [ ] Quick links to POS, products, reports

## POS (point of sale)

- [ ] Search products by name or barcode
- [ ] Camera barcode scanning (Android/macOS)
- [ ] USB barcode scanner input (Windows; keyboard-style input)
- [ ] Cart with quantity editing and per-line unit selection
- [ ] Discounts and grand total in integer MMK
- [ ] Cash payment with change calculation
- [ ] Credit sale charged to a customer
- [x] Split payments (one sale paid by cash + KBZ/Wave/CB Pay and/or
      credit in a single checkout; change only from the cash part)
- [x] Loyalty points (earn 1 point per 1,000 MMK, redeem at
      10 MMK per point)
- [ ] Receipt via system print dialog / PDF export and share
- [x] Network thermal (ESC/POS) receipt printing by printer IP,
      with cash-drawer kick after printing
- [x] Shift cash drawer: opening float, cash in / cash out during
      the shift, expected-cash check at close

## Products

- [ ] Create / edit / deactivate products
- [ ] Barcode per product
- [ ] Multiple units per product (piece / pack / carton) with
      conversion factors and per-unit prices
- [ ] Variants (e.g. size, colour)
- [ ] Expiry dates with near-expiry visibility
- [ ] Cost price and sell price (integer MMK)
- [x] Barcode label printing (A4 PDF label sheet, 3 columns,
      Code 128; generated code when a product has no barcode)
- [x] Bulk price adjustment (raise/lower prices by a percent across
      selected products or a category)
- [ ] CSV import/export of the product list

## Stock and purchases

- [ ] Current stock per product/variant
- [ ] Stock adjustments with reason
- [ ] Stock movement history
- [ ] Purchase orders / goods received from suppliers
- [ ] Low-stock threshold per product
- [x] Stocktake (count stock, see variance vs system quantity,
      apply adjustments)
- [x] Reorder list (products at/below threshold with a suggested
      reorder quantity)

## Customers and credit

- [ ] Customer records (name, phone, note)
- [ ] Credit ledger: charges, payments, running balance
- [ ] Credit sale from POS
- [x] Credit-limit enforcement (a credit sale that would pass the
      customer's limit is blocked/warned)
- [x] Customer purchase history (past sales per customer)
- [ ] Customer statement view

## Suppliers

- [ ] Supplier records
- [ ] Purchase history per supplier
- [ ] Amounts owed to suppliers, if tracked

## Sales history

- [ ] List and search past sales
- [ ] Sale detail with line items and payment
- [ ] Refund (full or partial) referencing the original sale
- [ ] Void a sale with reason (role-gated, audited)
- [ ] Reprint / re-share receipt

## Reports

- [ ] Daily sales report
- [ ] Daily close (end-of-day summary snapshot)
- [ ] Sales by product / category
- [ ] Stock valuation and low-stock report
- [ ] Credit outstanding report
- [x] Expenses ledger and net profit (sales profit minus recorded
      shop expenses)
- [x] Staff sales report (sales total/count per staff member)
- [x] Slow-moving products report (stock that is not selling)
- [ ] CSV export of reports

## Staff, PIN roles and audit

- [ ] Staff accounts with PIN login (PIN stored hashed)
- [ ] Roles (e.g. owner / cashier) gating sensitive actions
      (voids, refunds, price and stock edits, reports, settings)
- [ ] Audit log of sensitive actions

## Settings

- [ ] Shop name and receipt details
- [x] Network thermal printer IP (ESC/POS) with test print
- [ ] Currency / number display preferences
- [ ] Low-stock defaults
- [ ] Language/display preferences (Burmese-first UI)

## Backup, restore and CSV

- [ ] Full database backup to a file
- [ ] Restore from a backup file (with confirmation)
- [ ] CSV export (products, sales, customers)
- [ ] CSV import (products)

## Sample data

- [ ] Optional sample shop data to explore the app
- [ ] Clear sample data / start fresh

## Licence placeholder

- [ ] Licence screen present in settings/about
- [ ] No activation enforcement in V1 (placeholder only)

## Explicitly out of scope for V1

- Cloud sync / online accounts (V2, optional)
- Bluetooth thermal printer support (network ESC/POS by IP and
  system print/PDF are in V1; Bluetooth is not)
- Online payments / e-commerce (V2)
- Restaurant mode (tables, kitchen orders) (V2)
- Multi-branch management (V2)
