import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart' show BuildContext;
import 'package:flutter/services.dart' show MethodChannel, PlatformException;
import 'package:permission_handler/permission_handler.dart';
import 'package:universal_ble/universal_ble.dart';

import '../models/models.dart';
import 'escpos_service.dart';

/// One paired Bluetooth device shown in Settings.
class BtDevice {
  final String name;
  final String mac;
  const BtDevice(this.name, this.mac);

  /// Heuristic: does this paired device look like a thermal printer?
  /// Used only to sort/filter the Settings list (with a "show all"
  /// toggle), never to hide a device the user explicitly picks.
  bool get likelyPrinter => isLikelyPrinterName(name);
}

/// Name patterns of common SPP thermal printers (MP211, RPP02,
/// POS-58, XP-80, Goojprt, Xprinter, ...). Watch/earbuds/mouse
/// names intentionally do not match.
bool isLikelyPrinterName(String name) {
  final n = name.toUpperCase();
  const patterns = [
    'PRINTER',
    'THERMAL',
    'POS',
    'RPP',
    'MP2',
    'MP3',
    'XP-',
    'XPRINTER',
    'GOOJPRT',
    'MTP',
    'PT-',
    '58MM',
    '80MM',
    'RECEIPT',
    'BT-PRINT',
    'INNERPRINTER',
    'SUNMI',
    'EPSON',
    'STAR ',
    'BIXOLON',
    'CITIZEN',
  ];
  return patterns.any(n.contains);
}

/// Printers first, then alphabetical — Settings list order.
List<BtDevice> sortBtDevices(List<BtDevice> devices) {
  final sorted = [...devices];
  sorted.sort((a, b) {
    if (a.likelyPrinter != b.likelyPrinter) {
      return a.likelyPrinter ? -1 : 1;
    }
    return a.name.toLowerCase().compareTo(b.name.toLowerCase());
  });
  return sorted;
}

/// Failure with the exact stage that failed, so the UI message and
/// the Settings diagnostics tell the truth instead of one generic
/// "could not connect" for permission/connect/write alike.
///
/// [stage]: `permission`, `permission_permanent`, `off`,
/// `android_only`, `no_printer`, `connect` (SPP refused), `write`,
/// `timeout`, `ble_not_found`, `ble_connect`, `ble_no_writable`,
/// `ble_write`.
class BtPrintException implements Exception {
  final String stage;
  final String detail;

  /// Payload bytes the printer had already accepted when this
  /// failure happened (0 for connect/scan failures and for a write
  /// refused at the very first chunk). This decides whether the
  /// other transport may safely retry the whole payload: byte 0
  /// means nothing printed, so fallback cannot duplicate; >0 may
  /// have partially printed, so fallback is blocked.
  final int bytesSent;
  const BtPrintException(this.stage, [this.detail = '', this.bytesSent = 0]);

  BtPrintException withBytesSent(int sent) =>
      BtPrintException(stage, detail, sent);

  @override
  String toString() => detail.isEmpty
      ? 'BtPrintException($stage)'
      : 'BtPrintException($stage: $detail)';
}

/// Result of one native SPP operation. [detail] carries the
/// socket type tried and the native exception message so
/// diagnostics show the real failure (the old plugin returned a
/// bare false). [bytesWritten] is payload bytes accepted by the
/// printer during a write call.
class BtOpResult {
  final bool ok;
  final String detail;
  final int bytesWritten;
  const BtOpResult(this.ok, {this.detail = '', this.bytesWritten = 0});
}

/// Transport seam over the own Android SPP platform channel
/// (SppPrinterChannel.kt) so connect/write/retry logic is
/// unit-testable with a fake.
///
/// Why own transport: print_bluetooth_thermal 1.2.1 failed on
/// Smith's MP211 (classic-only, beeps twice, connect OK, write
/// refused at byte 0, 2026-12-25) and hid the native error; it
/// also leaked half-open sockets via its connectionStatus probe.
/// The native channel tries secure/insecure/reflection RFCOMM in
/// order, cancels discovery first, and reports stage detail.
abstract class BtTransport {
  Future<BtOpResult> connect(String mac);
  Future<BtOpResult> write(List<int> bytes);
  Future<bool> disconnect();
}

/// Dart side of the native SPP channel. Method names/keys are the
/// contract with SppPrinterChannel.kt — keep in sync.
class SppPrinterChannel {
  SppPrinterChannel([MethodChannel? channel])
    : _channel = channel ?? const MethodChannel(channelName);

  static const channelName = 'com.hidecard.mmshop/spp_printer';
  final MethodChannel _channel;

  Future<bool> isEnabled() async {
    try {
      return await _channel.invokeMethod<bool>('isEnabled') ?? false;
    } on PlatformException {
      return false;
    }
  }

  Future<bool> isConnected() async {
    try {
      return await _channel.invokeMethod<bool>('isConnected') ?? false;
    } on PlatformException {
      return false;
    }
  }

  /// Paired devices from native. Throws [BtPrintException]
  /// permission/off with the native message.
  Future<List<BtDevice>> pairedDevices() async {
    final List<dynamic>? raw;
    try {
      raw = await _channel.invokeListMethod<dynamic>('pairedDevices');
    } on PlatformException catch (e) {
      throw BtPrintException(
        e.code == 'off' ? 'off' : 'permission',
        e.message ?? e.code,
      );
    }
    return [
      for (final entry in raw ?? const [])
        if (entry is Map && (entry['mac'] as String? ?? '').isNotEmpty)
          BtDevice(
            (entry['name'] as String?)?.isNotEmpty == true
                ? entry['name'] as String
                : entry['mac'] as String,
            entry['mac'] as String,
          ),
    ];
  }

  Future<BtOpResult> connect(String mac) => _op('connect', {'mac': mac});

  Future<BtOpResult> write(List<int> bytes) =>
      _op('write', {'bytes': Uint8List.fromList(bytes)});

  Future<bool> disconnect() async {
    try {
      return await _channel.invokeMethod<bool>('disconnect') ?? false;
    } on PlatformException {
      return false;
    }
  }

  Future<BtOpResult> _op(String method, Map<String, Object?> args) async {
    final Map<dynamic, dynamic>? raw;
    try {
      raw = await _channel.invokeMapMethod<dynamic, dynamic>(method, args);
    } on PlatformException catch (e) {
      return BtOpResult(false, detail: '${e.code}: ${e.message ?? ''}'.trim());
    }
    if (raw == null) return const BtOpResult(false, detail: 'no native reply');
    final ok = raw['ok'] == true;
    final socketType = raw['socketType'] as String?;
    final error = raw['error'] as String?;
    final detail = [
      if (socketType != null && socketType.isNotEmpty) 'socket=$socketType',
      if (error != null && error.isNotEmpty) error,
    ].join(' ');
    return BtOpResult(
      ok,
      detail: detail,
      bytesWritten: (raw['bytesWritten'] as num?)?.toInt() ?? 0,
    );
  }
}

class _NativeSppTransport implements BtTransport {
  _NativeSppTransport(this._channel);
  final SppPrinterChannel _channel;

  @override
  Future<BtOpResult> connect(String mac) => _channel.connect(mac);

  @override
  Future<BtOpResult> write(List<int> bytes) => _channel.write(bytes);

  @override
  Future<bool> disconnect() => _channel.disconnect();
}

/// Chunked write + fresh-connection + one full retry logic.
/// Pure Dart apart from the injected [BtTransport] and [delay].
class BtPrinterCore {
  BtPrinterCore(
    this.transport, {
    Future<void> Function(Duration)? delay,
    this.chunkSize = 256,
    this.chunkDelay = const Duration(milliseconds: 25),
    this.reconnectSettle = const Duration(milliseconds: 500),
    this.connectTimeout = const Duration(seconds: 20),
    this.writeTimeout = const Duration(seconds: 15),
  }) : _delay = delay ?? Future<void>.delayed;

  final BtTransport transport;
  final Future<void> Function(Duration) _delay;

  /// Small chunks: SPP printer buffers overflow on one huge raster
  /// payload; the native channel flushes after every call.
  final int chunkSize;
  final Duration chunkDelay;

  /// Pause after disconnect so the printer frees the RFCOMM
  /// channel before we reconnect (MP211-class printers reject an
  /// instant reconnect while the old session is closing).
  final Duration reconnectSettle;
  final Duration connectTimeout;
  final Duration writeTimeout;

  /// MAC of the last successful connect through this core, and
  /// whether we believe the socket is still open. Tracked here —
  /// never probed natively (a probe write can kill the session).
  String? connectedMac;
  String? lastError;
  DateTime? lastAttemptAt;

  bool get isConnected => connectedMac != null;

  Future<void> disconnect() async {
    try {
      await transport.disconnect().timeout(const Duration(seconds: 5));
    } catch (_) {
      // Already gone; nothing to surface.
    }
    connectedMac = null;
  }

  /// Always a fresh socket: disconnect whatever exists (stale or
  /// to another device), settle, then connect to [mac]. One
  /// connect retry after a longer settle.
  Future<void> connectFresh(String mac) async {
    lastAttemptAt = DateTime.now();
    await disconnect();
    await _delay(reconnectSettle);
    for (var attempt = 1; attempt <= 2; attempt++) {
      BtOpResult result;
      try {
        result = await transport.connect(mac).timeout(connectTimeout);
      } on TimeoutException {
        lastError = 'connect timeout (attempt $attempt)';
        if (attempt == 2) {
          throw BtPrintException('timeout', 'connect attempt $attempt');
        }
        await disconnect();
        await _delay(const Duration(milliseconds: 900));
        continue;
      } catch (e) {
        lastError = 'connect error: $e (attempt $attempt)';
        if (attempt == 2) {
          throw BtPrintException('connect', '$e');
        }
        await disconnect();
        await _delay(const Duration(milliseconds: 900));
        continue;
      }
      if (result.ok) {
        connectedMac = mac;
        // Let the printer finish opening the channel before data.
        await _delay(const Duration(milliseconds: 300));
        return;
      }
      // Native detail names every socket type tried + exception.
      lastError = 'connect failed (attempt $attempt) ${result.detail}'.trim();
      if (attempt == 2) {
        throw BtPrintException('connect', result.detail);
      }
      await disconnect();
      await _delay(const Duration(milliseconds: 900));
    }
  }

  Future<void> _writeChunked(List<int> bytes) async {
    for (var i = 0; i < bytes.length; i += chunkSize) {
      final end = i + chunkSize > bytes.length ? bytes.length : i + chunkSize;
      BtOpResult result;
      try {
        result = await transport
            .write(bytes.sublist(i, end))
            .timeout(writeTimeout);
      } on TimeoutException {
        lastError = 'write timeout at byte $i/${bytes.length}';
        throw BtPrintException('timeout', 'write at byte $i', i);
      } catch (e) {
        lastError = 'write error at byte $i/${bytes.length}: $e';
        throw BtPrintException('write', 'byte $i: $e', i);
      }
      if (!result.ok) {
        // Native may have accepted part of this chunk before the
        // failure; that counts toward bytesSent (fallback rule).
        final sent = i + result.bytesWritten.clamp(0, end - i);
        lastError =
            'write failed at byte $sent/${bytes.length} ${result.detail}'
                .trim();
        throw BtPrintException(
          'write',
          'byte $sent of ${bytes.length} ${result.detail}'.trim(),
          sent,
        );
      }
      if (end < bytes.length) await _delay(chunkDelay);
    }
  }

  /// Fresh connection, then write. On a write failure the socket
  /// is assumed dead: disconnect, reconnect, rewrite the whole
  /// payload once. (A partially printed receipt may repeat — that
  /// beats a silently lost one, and the retry only fires when the
  /// plugin reported the write as failed.)
  Future<void> printBytes(String mac, List<int> bytes) async {
    lastAttemptAt = DateTime.now();
    await connectFresh(mac);
    try {
      await _writeChunked(bytes);
      lastError = null;
    } on BtPrintException catch (first) {
      connectedMac = null;
      await connectFresh(mac);
      try {
        await _writeChunked(bytes);
      } on BtPrintException catch (second) {
        // Bytes accepted across BOTH attempts count: if attempt 1
        // printed part of the receipt and the rewrite then failed
        // at byte 0, the other transport must not reprint it all.
        final sent = first.bytesSent + second.bytesSent;
        if (sent > second.bytesSent) throw second.withBytesSent(sent);
        rethrow;
      }
      lastError = null;
    }
  }
}

/// Which Bluetooth transport a printer speaks. Many 58mm mini
/// printers (MP211 class) are BLE-only or refuse classic SPP
/// secure sockets, so both are tried and the working one is
/// remembered per printer in settings (`bt_printer_transport`).
enum BtTransportKind { spp, ble }

BtTransportKind? btTransportKindFromName(String name) => switch (name) {
  'spp' => BtTransportKind.spp,
  'ble' => BtTransportKind.ble,
  _ => null,
};

/// Order to try transports: remembered working one first, else
/// SPP (classic printers) then BLE (MP211-class mini printers).
List<BtTransportKind> btTransportOrder(BtTransportKind? remembered) =>
    remembered == BtTransportKind.ble
    ? const [BtTransportKind.ble, BtTransportKind.spp]
    : const [BtTransportKind.spp, BtTransportKind.ble];

/// Fallback to the other transport only when nothing was printed:
/// connect/scan/discovery failures, and write failures at byte 0
/// (MP211, 2026-12-25: SPP connect succeeds but the first write is
/// refused — nothing reached paper, so BLE must still be tried).
/// A write failure after bytes were accepted may have partially
/// printed, so it is NOT retried on the other transport (that
/// would duplicate the receipt).
bool btStageAllowsFallback(String stage, {int bytesSent = 0}) {
  if (bytesSent > 0) return false;
  return const {
    'connect',
    'timeout',
    'write',
    'ble_not_found',
    'ble_connect',
    'ble_no_writable',
    'ble_write',
  }.contains(stage);
}

/// BLE payload chunk for a negotiated MTU: ATT payload is MTU-3,
/// default MTU 23 → 20 bytes, capped at the 512-byte GATT limit.
int bleChunkSize(int mtu) {
  final payload = mtu - 3;
  if (payload < 20) return 20;
  if (payload > 512) return 512;
  return payload;
}

class BleCharInfo {
  final String uuid;
  final bool canWrite;
  final bool canWriteWithoutResponse;
  const BleCharInfo(
    this.uuid, {
    this.canWrite = false,
    this.canWriteWithoutResponse = false,
  });
  bool get writable => canWrite || canWriteWithoutResponse;
}

class BleSvcInfo {
  final String uuid;
  final List<BleCharInfo> characteristics;
  const BleSvcInfo(this.uuid, this.characteristics);
}

class BleWriteTarget {
  final String serviceUuid;
  final String characteristicUuid;
  final bool withoutResponse;
  const BleWriteTarget(
    this.serviceUuid,
    this.characteristicUuid, {
    required this.withoutResponse,
  });
}

String _uuid16(String uuid) {
  final u = uuid.toLowerCase();
  // 0000fff1-0000-1000-8000-00805f9b34fb → fff1
  if (u.length == 36 && u.startsWith('0000')) return u.substring(4, 8);
  return u;
}

/// Known BLE thermal-printer service/characteristic pairs, in
/// preference order (FFF0, 18F0, AE30, ISSC/Microchip, Nordic UART).
const _knownBlePrinterPairs = <(String, String)>[
  ('fff0', 'fff1'),
  ('fff0', 'fff2'),
  ('18f0', '2af1'),
  ('ae30', 'ae01'),
  ('ae30', 'ae03'),
  (
    '49535343-fe7d-4ae5-8fa9-9fafd205e455',
    '49535343-8841-43f4-a8d4-ecbe34729bb3',
  ),
  (
    '6e400001-b5a3-f393-e0a9-e50e24dcca9e',
    '6e400002-b5a3-f393-e0a9-e50e24dcca9e',
  ),
];

/// Picks the characteristic to print to: a known printer pair
/// first, else the first writable characteristic (skipping the
/// standard GAP/GATT services 1800/1801). Prefers write-with-
/// response (acknowledged) when the characteristic supports it.
BleWriteTarget? pickBleWriteTarget(List<BleSvcInfo> services) {
  for (final (svc, chr) in _knownBlePrinterPairs) {
    for (final s in services) {
      if (_uuid16(s.uuid) != svc) continue;
      for (final c in s.characteristics) {
        if (_uuid16(c.uuid) == chr && c.writable) {
          return BleWriteTarget(s.uuid, c.uuid, withoutResponse: !c.canWrite);
        }
      }
    }
  }
  for (final s in services) {
    final short = _uuid16(s.uuid);
    if (short == '1800' || short == '1801') continue;
    for (final c in s.characteristics) {
      if (c.writable) {
        return BleWriteTarget(s.uuid, c.uuid, withoutResponse: !c.canWrite);
      }
    }
  }
  return null;
}

class BleFoundDevice {
  final String id;
  final String name;
  const BleFoundDevice(this.id, this.name);
}

/// BLE transport seam (universal_ble in production, fake in tests).
abstract class BleTransport {
  /// Scans until a device matching [mac] or [name] appears.
  Future<BleFoundDevice?> scanFor({
    required String mac,
    required String name,
    required Duration timeout,
  });
  Future<void> connect(String deviceId);
  Future<List<BleSvcInfo>> discover(String deviceId);
  Future<int> requestMtu(String deviceId, int mtu);
  Future<void> write(
    String deviceId,
    BleWriteTarget target,
    List<int> bytes, {
    required bool withoutResponse,
  });
  Future<void> disconnect(String deviceId);
}

class _UniversalBleTransport implements BleTransport {
  @override
  Future<BleFoundDevice?> scanFor({
    required String mac,
    required String name,
    required Duration timeout,
  }) async {
    final wantMac = mac.trim().toLowerCase();
    final wantName = name.trim().toLowerCase();
    final completer = Completer<BleFoundDevice?>();
    late StreamSubscription<BleDevice> sub;
    sub = UniversalBle.scanStream.listen((d) {
      final id = d.deviceId.toLowerCase();
      final n = (d.name ?? '').trim().toLowerCase();
      final match =
          (wantMac.isNotEmpty && id == wantMac) ||
          (wantName.isNotEmpty &&
              n.isNotEmpty &&
              (n == wantName || n.startsWith(wantName)));
      if (match && !completer.isCompleted) {
        completer.complete(BleFoundDevice(d.deviceId, d.name ?? ''));
      }
    }, onError: (_) {});
    try {
      await UniversalBle.startScan(skipDuplicates: true);
      return await completer.future.timeout(timeout, onTimeout: () => null);
    } finally {
      await sub.cancel();
      try {
        await UniversalBle.stopScan();
      } catch (_) {}
    }
  }

  @override
  Future<void> connect(String deviceId) =>
      UniversalBle.connect(deviceId, timeout: const Duration(seconds: 20));

  @override
  Future<List<BleSvcInfo>> discover(String deviceId) async {
    final services = await UniversalBle.discoverServices(deviceId);
    return [
      for (final s in services)
        BleSvcInfo(s.uuid, [
          for (final c in s.characteristics)
            BleCharInfo(
              c.uuid,
              canWrite: c.properties.contains(CharacteristicProperty.write),
              canWriteWithoutResponse: c.properties.contains(
                CharacteristicProperty.writeWithoutResponse,
              ),
            ),
        ]),
    ];
  }

  @override
  Future<int> requestMtu(String deviceId, int mtu) =>
      UniversalBle.requestMtu(deviceId, mtu);

  @override
  Future<void> write(
    String deviceId,
    BleWriteTarget target,
    List<int> bytes, {
    required bool withoutResponse,
  }) => UniversalBle.write(
    deviceId,
    target.serviceUuid,
    target.characteristicUuid,
    Uint8List.fromList(bytes),
    withoutResponse: withoutResponse,
  );

  @override
  Future<void> disconnect(String deviceId) => UniversalBle.disconnect(deviceId);
}

/// BLE print path: scan → connect → discover → MTU → chunked
/// write, one full retry. Tracks state for diagnostics.
class BlePrinterCore {
  BlePrinterCore(
    this.transport, {
    Future<void> Function(Duration)? delay,
    this.scanTimeout = const Duration(seconds: 12),
  }) : _delay = delay ?? Future<void>.delayed;

  final BleTransport transport;
  final Future<void> Function(Duration) _delay;
  final Duration scanTimeout;

  String? connectedId;
  String? lastStage; // scan/connect/discover/write/done
  String? lastError;
  int? lastMtu;
  String? lastTarget;

  bool get isConnected => connectedId != null;

  Future<void> disconnect() async {
    final id = connectedId;
    connectedId = null;
    if (id == null) return;
    try {
      await transport.disconnect(id).timeout(const Duration(seconds: 5));
    } catch (_) {}
  }

  Future<void> _attempt(
    String mac,
    String name,
    List<int> bytes, {
    required bool connectOnly,
  }) async {
    lastStage = 'scan';
    final found = await transport.scanFor(
      mac: mac,
      name: name,
      timeout: scanTimeout,
    );
    if (found == null) {
      lastError = 'BLE scan: $name/$mac not found';
      throw BtPrintException('ble_not_found', '$name $mac'.trim());
    }
    lastStage = 'connect';
    try {
      await transport.connect(found.id).timeout(const Duration(seconds: 25));
    } catch (e) {
      lastError = 'BLE connect: $e';
      throw BtPrintException('ble_connect', '$e');
    }
    connectedId = found.id;
    lastStage = 'discover';
    final List<BleSvcInfo> services;
    try {
      services = await transport
          .discover(found.id)
          .timeout(const Duration(seconds: 20));
    } catch (e) {
      lastError = 'BLE discover: $e';
      throw BtPrintException('ble_connect', 'discover: $e');
    }
    final target = pickBleWriteTarget(services);
    if (target == null) {
      lastError =
          'BLE no writable characteristic in '
          '${services.map((s) => _uuid16(s.uuid)).join(',')}';
      throw BtPrintException('ble_no_writable', lastError!);
    }
    lastTarget =
        '${_uuid16(target.serviceUuid)}/${_uuid16(target.characteristicUuid)}';
    var mtu = 23;
    try {
      mtu = await transport
          .requestMtu(found.id, 512)
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      // MTU request is best-effort; default 23 still prints.
    }
    lastMtu = mtu;
    if (connectOnly) {
      lastStage = 'connected';
      lastError = null;
      return;
    }
    lastStage = 'write';
    final chunk = bleChunkSize(mtu);
    var withoutResponse = target.withoutResponse;
    var i = 0;
    while (i < bytes.length) {
      final end = i + chunk > bytes.length ? bytes.length : i + chunk;
      try {
        await transport
            .write(
              found.id,
              target,
              bytes.sublist(i, end),
              withoutResponse: withoutResponse,
            )
            .timeout(const Duration(seconds: 15));
      } catch (e) {
        // Acknowledged write refused → try unacknowledged once
        // before giving up (some MP211 firmware only takes WNR).
        if (!withoutResponse && i == 0) {
          withoutResponse = true;
          continue;
        }
        lastError = 'BLE write at byte $i/${bytes.length}: $e';
        throw BtPrintException('ble_write', 'byte $i: $e', i);
      }
      i = end;
      if (i < bytes.length) {
        // Pace unacknowledged writes so the printer buffer drains.
        await _delay(Duration(milliseconds: withoutResponse ? 25 : 8));
      }
    }
    lastStage = 'done';
    lastError = null;
  }

  /// Scan/connect/discover only (Settings "Connect" probe).
  Future<void> connectProbe(String mac, String name) async {
    try {
      await _attempt(mac, name, const [], connectOnly: true);
    } on BtPrintException {
      await disconnect();
      rethrow;
    }
  }

  Future<void> printBytes(String mac, String name, List<int> bytes) async {
    try {
      await _attempt(mac, name, bytes, connectOnly: false);
    } on BtPrintException catch (e) {
      await disconnect();
      // Retry once on transient BLE failures, but not when the
      // printer simply is not advertising / has no print channel.
      if (e.stage == 'ble_not_found' || e.stage == 'ble_no_writable') {
        rethrow;
      }
      await _delay(const Duration(milliseconds: 700));
      try {
        await _attempt(mac, name, bytes, connectOnly: false);
      } on BtPrintException catch (second) {
        await disconnect();
        // Same cumulative rule as SPP: partial output from the
        // first attempt blocks cross-transport fallback.
        final sent = e.bytesSent + second.bytesSent;
        if (sent > second.bytesSent) throw second.withBytesSent(sent);
        rethrow;
      }
    }
  }
}

/// Tries SPP/BLE in [btTransportOrder], falling back only when
/// nothing printed, and reports the working transport so the
/// caller can remember it per printer.
class BtDualCore {
  BtDualCore(this.spp, this.ble);

  final BtPrinterCore spp;
  final BlePrinterCore ble;

  BtTransportKind? lastTransport;
  String? lastError;

  /// Remembered transport that just failed before printing
  /// anything (e.g. remembered SPP refused the first write).
  /// Callers clear it from settings via `onTransportInvalidated`
  /// so the next print does not waste time on it first — a
  /// connect probe succeeding does not prove writes work.
  BtTransportKind? invalidatedTransport;

  Future<BtTransportKind> printBytes({
    required String mac,
    required String name,
    required List<int> bytes,
    BtTransportKind? remembered,
    Future<void> Function(BtTransportKind kind)? onTransportInvalidated,
  }) async {
    BtPrintException? firstError;
    invalidatedTransport = null;
    for (final kind in btTransportOrder(remembered)) {
      try {
        if (kind == BtTransportKind.spp) {
          await spp.printBytes(mac, bytes);
        } else {
          await ble.printBytes(mac, name, bytes);
        }
        lastTransport = kind;
        lastError = null;
        return kind;
      } on BtPrintException catch (e) {
        lastError = '${kind.name}: ${e.stage} ${e.detail}'.trim();
        firstError ??= e;
        if (!btStageAllowsFallback(e.stage, bytesSent: e.bytesSent)) {
          rethrow;
        }
        if (kind == remembered && invalidatedTransport == null) {
          invalidatedTransport = kind;
          await onTransportInvalidated?.call(kind);
        }
      }
    }
    throw firstError ?? const BtPrintException('connect');
  }

  /// Connect probe for Settings: same fallback order, no payload.
  /// A successful probe does NOT set [lastTransport]: MP211
  /// connects over SPP yet refuses writes, so a transport is only
  /// "working" (and remembered) after a successful write.
  Future<BtTransportKind> connectProbe({
    required String mac,
    required String name,
    BtTransportKind? remembered,
  }) async {
    BtPrintException? firstError;
    for (final kind in btTransportOrder(remembered)) {
      try {
        if (kind == BtTransportKind.spp) {
          await spp.connectFresh(mac);
        } else {
          await ble.connectProbe(mac, name);
        }
        lastError = null;
        return kind;
      } on BtPrintException catch (e) {
        lastError = '${kind.name}: ${e.stage} ${e.detail}'.trim();
        firstError ??= e;
        if (!btStageAllowsFallback(e.stage)) rethrow;
      }
    }
    throw firstError ?? const BtPrintException('connect');
  }
}

/// Snapshot for the Settings diagnostics block, so a screenshot
/// from the shop shows exactly where printing stands.
class BtDiagnostics {
  final bool supported;
  final String savedMac;
  final String savedName;
  final String permission; // granted / denied / permanent / n/a
  final bool? bluetoothOn;
  final bool trackedConnected;
  final String? connectedMac;
  final String? lastError;
  final DateTime? lastAttemptAt;
  final String transport; // remembered/working: spp / ble / unknown
  final String bleState; // last BLE stage + mtu/target summary

  const BtDiagnostics({
    required this.supported,
    required this.savedMac,
    required this.savedName,
    required this.permission,
    required this.bluetoothOn,
    required this.trackedConnected,
    required this.connectedMac,
    required this.lastError,
    required this.lastAttemptAt,
    this.transport = 'unknown',
    this.bleState = 'unknown',
  });
}

/// Bluetooth thermal receipt printer (SPP + BLE), Android only.
///
/// Uses the exact same ESC/POS raster payload as the LAN printer
/// ([EscPosService.buildReceiptPayload]), so Burmese receipts print
/// identically. On Windows/macOS every entry point throws
/// [BtPrintException] `android_only` instead of touching native
/// Bluetooth, so desktop builds never crash.
class BluetoothPrinterService {
  BluetoothPrinterService._();

  static final SppPrinterChannel _sppChannel = SppPrinterChannel();
  static final BtPrinterCore _core = BtPrinterCore(
    _NativeSppTransport(_sppChannel),
  );
  static final BlePrinterCore _bleCore = BlePrinterCore(
    _UniversalBleTransport(),
  );
  static final BtDualCore _dual = BtDualCore(_core, _bleCore);

  static bool get isSupported => Platform.isAndroid;

  /// Tracked connection state (no native probe — a probe write
  /// can kill the session; see [BtTransport]).
  static bool get isConnected => _core.isConnected || _bleCore.isConnected;
  static String? get connectedMac => _core.connectedMac ?? _bleCore.connectedId;
  static String? get lastError => _dual.lastError ?? _core.lastError;
  static BtTransportKind? get lastTransport => _dual.lastTransport;

  static void _guard() {
    if (!isSupported) throw const BtPrintException('android_only');
  }

  /// Android 12+ BLUETOOTH_CONNECT. Only CONNECT is needed for
  /// paired-device listing + RFCOMM; SCAN is not requested.
  static Future<void> _ensurePermission() async {
    _guard();
    var status = await Permission.bluetoothConnect.status;
    if (!status.isGranted) {
      status = await Permission.bluetoothConnect.request();
    }
    if (status.isPermanentlyDenied || status.isRestricted) {
      throw const BtPrintException('permission_permanent');
    }
    if (!await _sppChannel.isEnabled()) {
      throw const BtPrintException('off');
    }
    if (!status.isGranted) {
      // Older Android: permission_handler may report denied while
      // the install-time BLUETOOTH permission is fine. Prove it by
      // listing paired devices natively (needs CONNECT on 12+).
      await _sppChannel.pairedDevices();
    }
  }

  /// BLE scan needs BLUETOOTH_SCAN on Android 12+ (neverForLocation
  /// in the manifest) and location on Android 11 and below.
  static Future<void> _ensureBlePermission() async {
    await _ensurePermission();
    var scan = await Permission.bluetoothScan.status;
    if (!scan.isGranted) scan = await Permission.bluetoothScan.request();
    if (scan.isGranted) return;
    // Android <=11: no BLUETOOTH_SCAN runtime permission; BLE scan
    // results require location permission instead.
    var loc = await Permission.locationWhenInUse.status;
    if (!loc.isGranted) loc = await Permission.locationWhenInUse.request();
    if (loc.isGranted) return;
    if (scan.isPermanentlyDenied || loc.isPermanentlyDenied) {
      throw const BtPrintException('permission_permanent');
    }
    // Plugin-level request as a last resort (handles OEM quirks).
    try {
      await UniversalBle.requestPermissions();
      if (await UniversalBle.hasPermissions()) return;
    } catch (_) {}
    throw const BtPrintException('permission');
  }

  /// Paired Bluetooth devices (pair in phone Settings first),
  /// likely printers first.
  static Future<List<BtDevice>> pairedDevices() async {
    await _ensurePermission();
    try {
      final list = await _sppChannel.pairedDevices().timeout(
        const Duration(seconds: 10),
      );
      return sortBtDevices(list);
    } on BtPrintException {
      rethrow;
    } catch (e) {
      throw BtPrintException('connect', 'paired list: $e');
    }
  }

  /// Connect probe — SPP fresh socket, BLE scan/connect on
  /// refusal. Returns the transport that connected for display
  /// only; callers must NOT remember it until a write succeeds
  /// (MP211 connects SPP, refuses writes). The caller saves
  /// name/MAC BEFORE calling this.
  static Future<BtTransportKind> connect(
    String mac, {
    String name = '',
    BtTransportKind? remembered,
  }) async {
    await _ensureBlePermission();
    return _dual.connectProbe(mac: mac, name: name, remembered: remembered);
  }

  static Future<void> disconnect() async {
    _guard();
    await _core.disconnect();
    await _bleCore.disconnect();
  }

  /// Bluetooth thermal printers in the field (MP211 class) are
  /// 58mm / 384 dots. A saved 80mm setting (the old default,
  /// persisted on Smith's phone) sent a 576-dot raster to a
  /// 384-dot head: test print readable but clipped, real receipt
  /// printed black and stopped (2026-12-25). Clamp the Bluetooth
  /// transport to 58mm always; the saved setting still governs
  /// LAN network printers and PDF, where 80mm heads exist.
  static ShopSettings bluetoothSettings(ShopSettings settings) =>
      settings.printPaperMm == 58
      ? settings
      : settings.copyWith(printPaperMm: 58);

  /// Connects fresh to the saved printer and prints [detail].
  static Future<void> printReceipt({
    required SaleDetail detail,
    required ShopSettings settings,
    BuildContext? context,
    Future<void> Function(BtTransportKind kind)? onTransport,
    Future<void> Function(BtTransportKind kind)? onTransportInvalidated,
  }) async {
    _guard();
    final mac = settings.btPrinterMac.trim();
    if (mac.isEmpty) throw const BtPrintException('no_printer');
    await _ensureBlePermission();
    final payload = await EscPosService.buildReceiptPayload(
      detail: detail,
      settings: bluetoothSettings(settings),
      context: context,
    );
    final kind = await _dual.printBytes(
      mac: mac,
      name: settings.btPrinterName,
      bytes: payload,
      remembered: btTransportKindFromName(settings.btPrinterTransport),
      onTransportInvalidated: onTransportInvalidated,
    );
    if (kind.name != settings.btPrinterTransport) {
      await onTransport?.call(kind);
    }
  }

  /// Small test page through the exact same path as a receipt.
  static Future<BtTransportKind> testPrint(
    String mac, {
    String name = '',
    BtTransportKind? remembered,
    Future<void> Function(BtTransportKind kind)? onTransportInvalidated,
  }) async {
    _guard();
    if (mac.trim().isEmpty) throw const BtPrintException('no_printer');
    await _ensureBlePermission();
    return _dual.printBytes(
      mac: mac,
      name: name,
      bytes: EscPosService.testPayload(
        'Bluetooth printer OK',
        // Same 384-dot clamp as receipts (see bluetoothSettings).
        paperMm: 58,
      ),
      remembered: remembered,
      onTransportInvalidated: onTransportInvalidated,
    );
  }

  static Future<BtDiagnostics> diagnostics(ShopSettings settings) async {
    var permission = 'n/a';
    bool? bluetoothOn;
    if (isSupported) {
      final status = await Permission.bluetoothConnect.status;
      permission = status.isGranted
          ? 'granted'
          : status.isPermanentlyDenied
          ? 'permanent'
          : 'denied';
      bluetoothOn = await _sppChannel.isEnabled();
    }
    return BtDiagnostics(
      supported: isSupported,
      savedMac: settings.btPrinterMac,
      savedName: settings.btPrinterName,
      permission: permission,
      bluetoothOn: bluetoothOn,
      trackedConnected: isConnected,
      connectedMac: connectedMac,
      lastError: lastError,
      lastAttemptAt: _core.lastAttemptAt,
      transport:
          _dual.lastTransport?.name ??
          (settings.btPrinterTransport.isEmpty
              ? 'unknown (SPP→BLE)'
              : settings.btPrinterTransport),
      bleState:
          '${_bleCore.lastStage ?? 'idle'}'
          '${_bleCore.lastTarget == null ? '' : ' ${_bleCore.lastTarget}'}'
          '${_bleCore.lastMtu == null ? '' : ' mtu=${_bleCore.lastMtu}'}',
    );
  }
}

/// Thermal print entry point for checkout/reprint: Bluetooth first
/// (when a printer is saved on Android), LAN IP as fallback.
/// Throws the last [BtPrintException] for the UI to translate.
Future<void> printThermalReceipt({
  required SaleDetail detail,
  required ShopSettings settings,
  BuildContext? context,
  Future<void> Function(BtTransportKind kind)? onTransport,
  Future<void> Function(BtTransportKind kind)? onTransportInvalidated,
}) async {
  BtPrintException? lastError;
  if (BluetoothPrinterService.isSupported &&
      settings.btPrinterMac.trim().isNotEmpty) {
    try {
      await BluetoothPrinterService.printReceipt(
        detail: detail,
        settings: settings,
        context: context,
        onTransport: onTransport,
        onTransportInvalidated: onTransportInvalidated,
      );
      return;
    } on BtPrintException catch (e) {
      lastError = e;
    }
  }
  if (settings.printerIp.trim().isNotEmpty) {
    await EscPosService.printReceiptNetwork(
      detail: detail,
      settings: settings,
      context: context,
    );
    return;
  }
  throw lastError ?? const BtPrintException('no_printer');
}

/// Maps a printer failure to a user message naming the stage.
String printerErrorMessage(Object error, dynamic s) {
  if (error is BtPrintException) {
    final base = switch (error.stage) {
      'off' => s.btOff as String,
      'permission' => s.btPermission as String,
      'permission_permanent' => s.btPermissionPermanent as String,
      'android_only' => s.btAndroidOnly as String,
      'connect' => s.btConnectFailed as String,
      'ble_not_found' => s.btBleNotFound as String,
      'ble_connect' => s.btConnectFailed as String,
      'ble_no_writable' => s.btBleNoWritable as String,
      'ble_write' => s.btBleWriteFailed as String,
      'write' => s.btWriteFailed as String,
      'timeout' => s.btTimeout as String,
      _ => s.btFailed as String,
    };
    return error.detail.isEmpty ? base : '$base (${error.detail})';
  }
  // Legacy StateError codes from the LAN path etc.
  if (error is StateError) return s.btFailed as String;
  return s.btFailed as String;
}
