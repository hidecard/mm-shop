# Mm Shop

A fully offline point-of-sale (POS), inventory and credit-ledger app
for small shops in Myanmar. One lifetime purchase, no subscription,
no account, no cloud: everything is stored in a local SQLite
database on the device, and the app makes no internet calls in V1.
The only network traffic is optional printing to a thermal printer
on the shop's own LAN, by IP address.

**မြန်မာလို အကျဉ်းချုပ်:** Mm Shop သည် မြန်မာနိုင်ငံရှိ ဆိုင်ငယ်များအတွက်
အင်တာနက်မလိုဘဲ အသုံးပြုနိုင်သော အရောင်း၊ ပစ္စည်းစာရင်းနှင့် အကြွေးစာရင်း
မှတ်တမ်းတင်သည့် app ဖြစ်သည်။ အချက်အလက်အားလုံးကို စက်ထဲမှာပဲ
သိမ်းထားပြီး cloud သို့မဟုတ် account မလိုပါ။ တစ်ကြိမ်ဝယ်ယူပြီး
တစ်သက်လုံး အသုံးပြုနိုင်ရန် ရည်ရွယ်ထားသည်။


## v1.3.1 fixes

- Single app bar on every sub-screen (duplicate title/back removed)
- Barcode label Myanmar names render correctly (bundled font, natural
  line height, no synthetic bold)
- Product add/edit barcode field has a camera scan button
- Owner vs cashier roles enforced (matrix below)
- Light/dark chip contrast fixed (payment/category/quick-amount chips)

## Roles: owner (ဆိုင်ရှင်) vs cashier (အရောင်းဝန်ထမ်း)

| Area | Owner | Cashier |
|---|---|---|
| POS / sell, tables, held sales | yes | yes |
| Products add/edit (retail/wholesale, stock qty) | yes | yes (no cost) |
| Cost / purchase prices, purchase report, daily purchases | yes | no |
| Profit / net-profit reports, stock value | yes | no |
| Sales history view/reprint | yes | yes |
| Void / refund / delete sale | yes | no |
| Customers, receivables | yes | yes |
| Suppliers, payables | yes | no |
| Expenses, staff expenses | yes | no |
| Stock view (low/expiry/reorder qty) | yes | yes |
| Purchase-in, adjust, stocktake | yes | no |
| Bulk price, CSV import/export | yes | no |
| Settings, users/staff, licence, backup/restore, wipe, audit | yes | no |

## v1.3.0 additions

- SAS-parity screens: categories, units + conversion, expiry list,
  purchase-price/stock-value list, receivables, payables, daily
  sales/purchases calendars, held (pending) sales, staff expenses
  (advances) with staff/date filters, expense category/date filters
- Sales/purchase report breakdowns (7-day chart; by product value/qty/
  profit, customer/supplier value/voucher count, date/month/year) and
  a detailed profit report (date range + cashier filter; gross profit
  1/2/3 and net profit — formulas documented in `ProfitReport`)
- Service fee % at checkout (receipt + profit report), feature
  toggles (discount/tax/service fee/customer/supplier/category/unit/
  label/expiry/barcode scanner), theme colour picker
- Table mode: table count setting, table grid with occupied state
  linked to held sales, tap a table to open its POS cart
- Print settings applied to receipt capture/ESC-POS: 58/80mm paper,
  logo/header/footer/label text, font scale, line/paper spacing,
  cut-paper toggle; print preview screen (Print / Export / Finish)
- Voucher flow: voucher header (no./items/date), note form, item
  edit (qty stepper + stock + price), pay-full checkbox, payment
  confirmation (total/paid/balance)
- Responsive form factors: desktop (>=1024dp) permanent grouped
  side nav bar, tablet (600-1024dp) navigation rail, phone (<600dp)
  bottom nav + cart drawer; wipe-data reset with owner PIN confirm
- Schema v3: `sales.service_fee_amount`, `staff_expenses` table

## Platforms

- Android
- Windows
- macOS

## Features (V1)

- Dashboard with today's sales, low-stock and credit summaries
- Fast POS checkout with barcode scanning (camera on Android/macOS,
  USB barcode scanner keyboard input on Windows)
- Split payments (cash + KBZ/Wave/CB Pay and/or credit in one sale)
  and loyalty points (earn per 1,000 MMK, redeem as a discount)
- Shift cash drawer (opening float, cash in/out, expected-cash check)
- Products with multiple units (e.g. piece / pack / carton),
  variants, barcodes and expiry dates
- Stock tracking, stock adjustments, stocktake with variance,
  reorder list and purchase orders from suppliers
- Barcode label printing (A4 PDF label sheet) and bulk price
  adjustment by percent
- Customers with credit (အကြွေး) ledger, payments, credit-limit
  enforcement and purchase history
- Suppliers and purchase history
- Sales history with refunds and voids
- Receipts via system print/PDF, or directly to a network thermal
  (ESC/POS) printer by IP with cash-drawer kick
- Reports, including a daily close (end-of-day summary), expenses
  ledger with net profit, staff sales and slow-moving products
- Staff accounts with PIN login, roles and an audit log
- Shop settings (name, receipt details, currency display)
- Backup / restore and CSV export/import
- Built-in sample data to explore the app
- Licence screen (placeholder in V1 — see Limitations)

See [docs/FEATURES.md](docs/FEATURES.md) for the full checklist and
[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for how the app is built.

## Offline and lifetime positioning

- **Fully offline in V1.** No cloud, no Firebase, no analytics, no
  internet calls. If the shop's internet is down, the till keeps
  working. (Printing to a LAN thermal printer by IP is local-network
  only and needs no internet.)
- **Lifetime, one-time.** V1 is designed as a single purchase with
  no recurring fee and no account to maintain.
- **Your data stays yours.** Backups and CSV exports are files you
  control; nothing leaves the device unless you share a file
  yourself.
- **V2 note:** an optional online/sync version may come later. V1
  deliberately ships without it, and the local database is designed
  so sync can be added without throwing away existing data.

## Build instructions

You need the Flutter SDK (stable channel, Dart ^3.9.2).

```sh
flutter pub get

# Run on a connected device / desktop
flutter run

# Release builds
flutter build apk --release       # Android
flutter build windows --release   # Windows (on a Windows machine)
flutter build macos --release     # macOS (on a Mac)
```

CI (`.github/workflows/ci.yml`) runs analyze + tests, then builds
all three platforms and uploads the artifacts.

### First run / sample PINs

On first run the app seeds clearly-labelled sample data so it can be
explored immediately (removable in Settings). Sample staff PINs:
**owner `1234`**, **cashier `1111`**. Change both PINs in
Settings → Staff before using the app in a real shop.

### Signing note

V1 release APKs are **debug-signed** so CI artifacts install
directly for testing. A real release keystore (kept outside the
repo) must be configured before any store submission. Windows and
macOS builds are likewise unsigned in V1.

## Known limitations (V1)

- **Camera barcode scanning** works where `mobile_scanner` supports
  it (Android, macOS). On **Windows**, use a USB barcode scanner —
  it types the barcode like a keyboard, and the POS search field
  accepts it.
- **Bluetooth thermal printers (Android): SPP + BLE.** Pair the
  printer in phone Bluetooth settings, then pick it in
  Settings > Printer. Classic SPP printers and BLE-only 58mm mini
  printers (MP211 class) are both supported: the app tries SPP,
  falls back to BLE when the printer refuses, and remembers the
  working transport per printer. Test print and receipt Print go
  straight to the printer (no dialog); Settings shows printer
  diagnostics (saved device, transport, BLE state, last error).
  On Windows/macOS use a network printer instead: set the printer
  IP in Settings and receipts print directly (ESC/POS) with a
  cash-drawer kick. Otherwise receipts go through the system
  print dialog or PDF export/share, and barcode labels print as
  an A4 PDF sheet.
- **Licence: 1 device 1 key** (Ed25519, offline). Settings shows a
  Device code; Smith issues a device-bound key with the Mm Shop Admin
  app (`tools/admin_app`). Activation is status-only for now — no POS
  feature is locked without a key. See [docs/LICENCE.md](docs/LICENCE.md).
- **No sync between devices.** Each device has its own database;
  move data with backup/restore files.
- App icons are placeholders carried over from project scaffolding
  and still need final Mm Shop artwork.

## Licence

MIT — see [LICENSE](LICENSE). Bundled font and package notices are
in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
