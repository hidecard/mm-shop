# Mm Shop decisions applied 2026-12-26 (Smith: all recommendations)

Source: competitor audit Group D spec. These are the documented
recommendations, applied as code/config where they imply it.

1. **Licence / hard-lock vs trial** — keep **status-only activation**
   (no hard lock). Every POS feature works without a key; that is the
   trial. A full hard lock with no trial would force buying blind,
   against free Myanmar POS competitors (Sine/DKN/Mini). Locking can
   still be switched on later without changing the key format
   (see LICENCE.md). No code change needed — this confirms current
   behaviour as the decision, not an unfinished state.
2. **Price** — lifetime, 1 device 1 key, justified by
   offline + credit ledger + Android/Windows/macOS + no monthly fee.
   The numeric price is set by Smith at sale time (Telegram) and is
   deliberately **not hardcoded** in the app; no price claim is shown
   in-app, so there is nothing stale to update.
3. **Icon** — final artwork still owed (placeholder scaffold icons).
   Not code-fixable here; tracked as BLOCKED-ARTWORK, README already
   states it honestly.
4. **Backup encryption** — **off / not added** (recommendation:
   default off). A forgotten password would lose the shop's only
   data copy. Instead this batch adds integrity: sidecar
   `.manifest.json` with sha256 + restore preview (shop/sales/
   products/latest sale) + table validation + one-tap rollback to
   the pre-restore `.bak`. Backup files remain licence-bearing
   (device code + key inside) — treat them as private.
5. **Payments** — MMQR + AYA Pay + Other added beside
   Cash/KBZ/Wave/CB/Credit; optional reference note per tender
   (wallet last-4) stored, shown on receipt, exported in sales CSV
   breakdown. Schema v4 adds `sale_payments.reference`.
6. **Exports** — credit ledger + customer balances CSV and
   stock-on-hand CSV added (Reports); sales CSV now carries the
   split breakdown. No .xlsx (CSV opens in Excel).
7. **Printer** — v1.3.7 58mm/384-dot Bluetooth clamp unchanged;
   real MP211 receipt retest on Smith's phone still owed
   (checklist in audit fixes/mm-shop/SPEC). Not claimed proven.
