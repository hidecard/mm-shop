/// Ed25519 signed, DEVICE-BOUND licence keys (1 device = 1 key).
///
/// Key format:
///   `MMSHOP-ALL-<SERIAL8>-<DEV8>-<base32 signature, grouped by 4>`
/// DEV8 is the first 8 base32 chars of SHA-512(device code); the signature
/// is Ed25519 over the UTF-8 message
///   `"MMSHOP|v1|ALL|<SERIAL8>|<sha512(device code) hex, 32 chars>"`
/// made with Smith's private seed (offline only, in the Mm Shop Admin app;
/// never in this repo/app). The app shows a stable Device code (persisted
/// random ID — reinstalling generates a NEW code, so a key must be
/// re-issued after reinstall; no hardware fingerprinting). Buyer sends the
/// Device code to Smith, who issues a key bound to it; the key verifies
/// only on that device.
///
/// Activation is status-only for now: no POS feature is locked without a
/// key (Smith's decision, 2026-12-24). See docs/LICENCE.md.
library;

import 'dart:convert' show utf8;
import 'dart:math' show Random;

import 'ed25519.dart';
import 'sha512.dart';

/// Mm Shop licence public key (Ed25519, 32 bytes hex).
/// Generated 2026-12-24; private seed held by Smith outside this repo.
const licencePublicKeyHex =
    '080a00bb6445a30f8bcbd7779af1449f23146d45e152a7313ac3ddcc0d84471f';

const _base32Alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';

/// Normalizes a Device code for hashing: uppercase, alphanumerics only,
/// so dashes/spaces/case typed by the buyer do not matter.
String normalizeDeviceCode(String code) =>
    code.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

/// Formats raw device bytes as a copyable Device code, e.g.
/// `K7XF-H5CO-KCUW-UIQP` (10 bytes -> 16 base32 chars, grouped by 4).
String formatDeviceCode(List<int> bytes) {
  final encoded = base32Encode(bytes);
  return [
    for (var i = 0; i < encoded.length; i += 4)
      encoded.substring(i, i + 4 > encoded.length ? encoded.length : i + 4),
  ].join('-');
}

/// New random Device code for first run / reinstall.
String newDeviceCode() {
  final random = Random.secure();
  return formatDeviceCode([for (var i = 0; i < 10; i++) random.nextInt(256)]);
}

bool isValidDeviceCode(String code) {
  final clean = normalizeDeviceCode(code);
  return clean.length >= 12 &&
      clean.length <= 32 &&
      base32Decode(clean) != null;
}

/// First 16 bytes of SHA-512(device code), hex — bound into the signature.
String deviceCodeHash(String deviceCode) => hexEncode(
  sha512(utf8.encode(normalizeDeviceCode(deviceCode))).sublist(0, 16),
);

/// Short device tag embedded in the key text (first 8 base32 chars of
/// SHA-512(device code)) so a wrong-device key can be reported clearly.
String deviceTag(String deviceCode) => base32Encode(
  sha512(utf8.encode(normalizeDeviceCode(deviceCode))),
).substring(0, 8);

List<int> _licenceMessage(String serial, String deviceCode) =>
    utf8.encode('MMSHOP|v1|ALL|$serial|${deviceCodeHash(deviceCode)}');

String base32Encode(List<int> bytes) {
  final out = StringBuffer();
  var buffer = 0, bits = 0;
  for (final byte in bytes) {
    buffer = (buffer << 8) | byte;
    bits += 8;
    while (bits >= 5) {
      bits -= 5;
      out.write(_base32Alphabet[(buffer >> bits) & 31]);
    }
  }
  if (bits > 0) out.write(_base32Alphabet[(buffer << (5 - bits)) & 31]);
  return out.toString();
}

/// Returns null on any invalid character / impossible length.
List<int>? base32Decode(String text) {
  final out = <int>[];
  var buffer = 0, bits = 0;
  for (final unit in text.codeUnits) {
    final value = _base32Alphabet.indexOf(String.fromCharCode(unit));
    if (value < 0) return null;
    buffer = (buffer << 5) | value;
    bits += 5;
    if (bits >= 8) {
      bits -= 8;
      out.add((buffer >> bits) & 0xff);
    }
  }
  return out;
}

List<int> hexDecode(String hex) => [
  for (var i = 0; i + 1 < hex.length; i += 2)
    int.parse(hex.substring(i, i + 2), radix: 16),
];

String hexEncode(List<int> bytes) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

/// Builds a signed, device-bound licence key. [seed] is Smith's private
/// 32-byte seed — this runs in the Admin app (and tests), never in the
/// shop app UI.
String buildLicenceKey(
  String serial,
  List<int> seed, {
  required String deviceCode,
}) {
  final cleanSerial = serial.trim().toUpperCase();
  final signature = ed25519Sign(
    seed,
    _licenceMessage(cleanSerial, deviceCode),
  );
  final encoded = base32Encode(signature);
  final groups = <String>[
    for (var i = 0; i < encoded.length; i += 4)
      encoded.substring(i, i + 4 > encoded.length ? encoded.length : i + 4),
  ];
  return 'MMSHOP-ALL-$cleanSerial-${deviceTag(deviceCode)}-${groups.join('-')}';
}

enum LicenceVerdict { valid, invalid, wrongDevice }

/// Verify against an explicit public key (tests / key rotation) for the
/// device identified by [deviceCode].
LicenceVerdict checkLicenceKeyWith(
  String key,
  List<int> publicKey, {
  required String deviceCode,
}) {
  final cleaned = key.trim().toUpperCase().replaceAll(RegExp(r'\s+'), '');
  final parts = cleaned.split('-');
  if (parts.length < 5 || parts[0] != 'MMSHOP' || parts[1] != 'ALL') {
    return LicenceVerdict.invalid;
  }
  final serial = parts[2];
  if (!RegExp(r'^[A-Z0-9]{4,16}$').hasMatch(serial)) {
    return LicenceVerdict.invalid;
  }
  final tag = parts[3];
  if (tag.length != 8) return LicenceVerdict.invalid;
  if (tag != deviceTag(deviceCode)) return LicenceVerdict.wrongDevice;
  final signature = base32Decode(parts.sublist(4).join());
  if (signature == null || signature.length != 64) {
    return LicenceVerdict.invalid;
  }
  final ok = ed25519Verify(
    publicKey,
    _licenceMessage(serial, deviceCode),
    signature,
  );
  return ok ? LicenceVerdict.valid : LicenceVerdict.invalid;
}

/// Verify against the embedded Mm Shop public key for this device.
LicenceVerdict checkLicenceKey(String key, {required String deviceCode}) =>
    checkLicenceKeyWith(
      key,
      hexDecode(licencePublicKeyHex),
      deviceCode: deviceCode,
    );
