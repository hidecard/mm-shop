# Mm Shop — Architecture

Mm Shop V1 is a fully offline Flutter app for Android, Windows and
macOS. There is no backend, no account system, no analytics and no
network code. All state lives in a single local SQLite database.

## Layers (`lib/`)

| Layer | Responsibility |
| --- | --- |
| `lib/models/` | Plain data classes (Product, Sale, Customer, …) with `toMap`/`fromMap` for SQLite rows. No business logic, no Flutter imports beyond what a model truly needs. |
| `lib/domain/` | Pure business rules: cart totals, unit conversion, credit balance maths, refund/void rules, daily-close aggregation. Testable without a database or UI. |
| `lib/db/` | SQLite opening, schema creation and migrations (`sqflite` on Android, `sqflite_common_ffi` on Windows/macOS). Owns the schema version and upgrade path. |
| `lib/data/` | Repositories: one per aggregate (products, sales, customers, suppliers, stock, staff, settings). All SQL lives here; screens never write SQL. |
| `lib/services/` | Cross-cutting services: backup/restore, CSV import/export, receipt PDF generation/printing, barcode scanning, PIN hashing, audit logging, sample-data seeding, licence placeholder. |
| `lib/screens/` | Flutter UI screens and widgets. Screens call repositories/services and render state; they contain no SQL and no money maths of their own. |

Dependency direction is one-way: `screens → services/data → db`,
`domain` and `models` are depended on by everything and depend on
nothing (except each other). This keeps the money and stock rules
unit-testable in `test/` without a device.

## Money rule: integer MMK

All money is stored and computed as **integer kyat (MMK)** — never
as `double`. Prices, costs, totals, discounts, credit balances and
payments are `int` end to end (database columns are `INTEGER`).
Formatting (thousands separators, "ကျပ်" suffix) happens only at
display time. This avoids floating-point rounding errors in totals
and credit ledgers, which matters more than sub-kyat precision for
a small shop. Quantities that can be fractional (e.g. weight-based
units) are the exception and must be handled explicitly in
`lib/domain/`, never by quietly switching money to `double`.

## SQLite schema overview

One database file in the app documents directory
(`path_provider`), opened through sqflite / sqflite_common_ffi
depending on platform. Foreign keys are enabled. Core tables:

- `products` — name, barcode, base unit, cost/sell price (int MMK),
  stock quantity, expiry date, active flag.
- `product_units` — extra sellable units per product (pack, carton…)
  with conversion factor to the base unit and their own price.
- `product_variants` — variant rows (size/colour…) belonging to a
  product, each with its own barcode/stock where needed.
- `stock_movements` — every stock change (sale, purchase,
  adjustment, refund) with reason and timestamp; current stock is
  reconciled from movements.
- `suppliers`, `purchases`, `purchase_items` — who stock was bought
  from, when, at what cost.
- `customers`, `credit_entries` — customer records and the credit
  ledger (charges and payments, int MMK, running balance derivable
  from entries).
- `sales`, `sale_items`, `payments` — completed sales with line
  items (price snapshots at time of sale), tender type, and links
  for refunds/voids (a refund references the original sale; rows are
  never silently deleted).
- `daily_closes` — end-of-day summary snapshots.
- `staff`, `audit_log` — staff accounts (PIN stored hashed, never
  plain text), roles, and an append-only audit trail of sensitive
  actions (voids, refunds, price/stock edits, logins).
- `settings` — key/value shop settings.
- `licence` — placeholder licence state for V1.

Schema changes go through numbered migrations in `lib/db/`; the
database version only ever moves forward, and migrations must keep
existing shop data intact.

## Offline design

- No INTERNET permission on Android; no network entitlements in the
  macOS release build; no HTTP client dependency in `pubspec.yaml`.
- Fonts (Noto Sans Myanmar) are bundled as assets so Burmese text
  renders with no downloads.
- Backup/restore and CSV export are plain files the user moves
  themselves (file picker / share sheet). That is the only way data
  leaves the device in V1.
- Barcode scanning is on-device camera (`mobile_scanner`) or a USB
  scanner acting as a keyboard. Receipts use the system print
  dialog / PDF.

## Sync-ready notes for V2 (not implemented)

V2 may add optional online sync. V1 prepares for it without
implementing any of it:

- Every row should have a stable UUID primary key (not only a
  device-local autoincrement), so rows created on two devices can
  merge without ID collisions.
- Rows carry `created_at` / `updated_at` timestamps, and deletes
  are soft (`deleted_at`) where a record could need to propagate.
- Ledger-style tables (`stock_movements`, `credit_entries`,
  `audit_log`) are append-only, which is the easiest shape to sync.
- Money stays integer MMK on the wire as well as on disk.
- Nothing in V1 talks to a server, stores server credentials, or
  assumes an account exists; adding sync must remain optional so
  the lifetime offline promise still holds.
