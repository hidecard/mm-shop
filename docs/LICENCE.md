# Mm Shop licence — 1 device 1 key

Lifetime, fully offline. Ed25519-signed, device-bound keys (same pattern
as Mm Exam, separate seed/keypair — an Mm Exam key never works here).

## How it works

1. Buyer opens **Settings → Licence** and copies the **Device code**
   (e.g. `K7XF-H5CO-KCUW-UIQP`). It is a persisted random ID — no
   hardware fingerprinting. **Reinstalling the app generates a new code**,
   so a key must be re-issued after reinstall.
2. Buyer sends the Device code to Smith.
3. Smith issues a key in the **Mm Shop Admin** app (`tools/admin_app`):
   buyer name + Device code → key.
4. Buyer pastes the key in Settings → Licence and taps **Activate**.
   The app verifies offline against the embedded public key and shows
   activated / invalid / wrong-device (Burmese + English).

**No hard lock yet (Smith's decision, 2026-12-24):** activation is
status-only; every POS feature works without a key. Locking can be
switched on later without changing the key format.

Note: restoring a backup onto another device also carries the Device
code + key in the database, so treat backup files as licence-bearing.

## Key format

```
MMSHOP-ALL-<SERIAL8>-<DEV8>-<base32 signature, grouped by 4>
```

- `DEV8` = first 8 base32 chars of SHA-512(normalized Device code).
- Signature = Ed25519 over UTF-8
  `MMSHOP|v1|ALL|<SERIAL>|<first 16 bytes of SHA-512(Device code), hex>`.
- Public key is embedded in `lib/domain/licence.dart`
  (`licencePublicKeyHex`). The private seed lives only with Smith,
  outside this repo, pasted into the Admin app (stored app-private).
  **Never commit the seed.** `private/` and `*.hex` are gitignored.

## Issuing (Smith)

Use the Mm Shop Admin app: PIN-locked, seed paste, issue + copy,
key checker, sales log with search and CSV export/import. See
`tools/admin_app/README.md`. Back the seed up offline — losing it means
no new keys can be issued for this public key.
