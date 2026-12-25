import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart' show BuildContext;
import 'package:permission_handler/permission_handler.dart';
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';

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
/// `android_only`, `no_printer`, `connect`, `write`, `timeout`.
class BtPrintException implements Exception {
  final String stage;
  final String detail;
  const BtPrintException(this.stage, [this.detail = '']);

  @override
  String toString() => detail.isEmpty
      ? 'BtPrintException($stage)'
      : 'BtPrintException($stage: $detail)';
}

/// Transport seam over print_bluetooth_thermal so the
/// connect/write/retry logic is unit-testable with a fake.
///
/// Plugin 1.2.1 native semantics that shape this design (read from
/// the bundled Kotlin source):
/// - `connect` returns false immediately if a previous output
///   stream object still exists, even a dead one — so a stale
///   connection MUST be disconnected before connecting again.
/// - `connectionStatus` probes by writing a space byte; on failure
///   it nulls the stream WITHOUT closing the socket, leaking a
///   half-open RFCOMM session the printer then rejects on
///   reconnect. We therefore never probe; we track our own state
///   and always disconnect-then-connect fresh before printing.
/// - `writeBytes` returns false when there is no stream or the
///   socket write throws; it prepends a newline to every call.
/// - Without BLUETOOTH_CONNECT on Android 12+ most native calls
///   return without completing the future at all — permission is
///   checked/requested first, and every call has a timeout.
abstract class BtTransport {
  Future<bool> connect(String mac);
  Future<bool> write(List<int> bytes);
  Future<bool> disconnect();
}

class _PluginTransport implements BtTransport {
  @override
  Future<bool> connect(String mac) =>
      PrintBluetoothThermal.connect(macPrinterAddress: mac);

  @override
  Future<bool> write(List<int> bytes) =>
      PrintBluetoothThermal.writeBytes(bytes);

  @override
  Future<bool> disconnect() => PrintBluetoothThermal.disconnect;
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
  /// payload, and the plugin flushes after every call.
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
  /// never probed via the plugin (see [BtTransport] docs).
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
      bool ok;
      try {
        ok = await transport.connect(mac).timeout(connectTimeout);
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
      if (ok) {
        connectedMac = mac;
        // Let the printer finish opening the channel before data.
        await _delay(const Duration(milliseconds: 300));
        return;
      }
      lastError = 'connect returned false (attempt $attempt)';
      if (attempt == 2) {
        throw BtPrintException(
          'connect',
          'printer refused connection (attempt $attempt)',
        );
      }
      await disconnect();
      await _delay(const Duration(milliseconds: 900));
    }
  }

  Future<void> _writeChunked(List<int> bytes) async {
    for (var i = 0; i < bytes.length; i += chunkSize) {
      final end = i + chunkSize > bytes.length ? bytes.length : i + chunkSize;
      bool ok;
      try {
        ok = await transport.write(bytes.sublist(i, end)).timeout(writeTimeout);
      } on TimeoutException {
        lastError = 'write timeout at byte $i/${bytes.length}';
        throw BtPrintException('timeout', 'write at byte $i');
      } catch (e) {
        lastError = 'write error at byte $i/${bytes.length}: $e';
        throw BtPrintException('write', 'byte $i: $e');
      }
      if (!ok) {
        lastError = 'write returned false at byte $i/${bytes.length}';
        throw BtPrintException('write', 'byte $i of ${bytes.length}');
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
    } on BtPrintException {
      connectedMac = null;
      await connectFresh(mac);
      await _writeChunked(bytes);
      lastError = null;
    }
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
  });
}

/// Bluetooth (SPP) thermal receipt printer, Android only.
///
/// Uses the exact same ESC/POS raster payload as the LAN printer
/// ([EscPosService.buildReceiptPayload]), so Burmese receipts print
/// identically. On Windows/macOS every entry point throws
/// [BtPrintException] `android_only` instead of touching the
/// plugin, so desktop builds never crash.
class BluetoothPrinterService {
  BluetoothPrinterService._();

  static final BtPrinterCore _core = BtPrinterCore(_PluginTransport());

  static bool get isSupported => Platform.isAndroid;

  /// Tracked connection state (no plugin probe — probing can kill
  /// a stale socket without closing it; see [BtTransport]).
  static bool get isConnected => _core.isConnected;
  static String? get connectedMac => _core.connectedMac;
  static String? get lastError => _core.lastError;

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
    if (!status.isGranted) {
      // Older Android: permission_handler may report denied while
      // the plugin (install-time permission) is fine.
      final pluginGranted =
          await PrintBluetoothThermal.isPermissionBluetoothGranted;
      if (!pluginGranted) throw const BtPrintException('permission');
    }
    if (!await PrintBluetoothThermal.bluetoothEnabled) {
      throw const BtPrintException('off');
    }
  }

  /// Paired Bluetooth devices (pair in phone Settings first),
  /// likely printers first.
  static Future<List<BtDevice>> pairedDevices() async {
    await _ensurePermission();
    try {
      final list = await PrintBluetoothThermal.pairedBluetooths.timeout(
        const Duration(seconds: 10),
      );
      return sortBtDevices([
        for (final d in list)
          if (d.macAdress.isNotEmpty)
            BtDevice(d.name.isEmpty ? d.macAdress : d.name, d.macAdress),
      ]);
    } on BtPrintException {
      rethrow;
    } catch (e) {
      throw BtPrintException('connect', 'paired list: $e');
    }
  }

  /// Connect (fresh socket) — used by Settings "Connect".
  static Future<void> connect(String mac) async {
    await _ensurePermission();
    await _core.connectFresh(mac);
  }

  static Future<void> disconnect() async {
    _guard();
    await _core.disconnect();
  }

  /// Connects fresh to the saved printer and prints [detail].
  static Future<void> printReceipt({
    required SaleDetail detail,
    required ShopSettings settings,
    BuildContext? context,
  }) async {
    _guard();
    final mac = settings.btPrinterMac.trim();
    if (mac.isEmpty) throw const BtPrintException('no_printer');
    await _ensurePermission();
    final payload = await EscPosService.buildReceiptPayload(
      detail: detail,
      settings: settings,
      context: context,
    );
    await _core.printBytes(mac, payload);
  }

  /// Small test page through the exact same path as a receipt.
  static Future<void> testPrint(String mac) async {
    _guard();
    if (mac.trim().isEmpty) throw const BtPrintException('no_printer');
    await _ensurePermission();
    await _core.printBytes(
      mac,
      EscPosService.testPayload('Bluetooth printer OK'),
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
      try {
        bluetoothOn = await PrintBluetoothThermal.bluetoothEnabled;
      } catch (_) {
        bluetoothOn = null;
      }
    }
    return BtDiagnostics(
      supported: isSupported,
      savedMac: settings.btPrinterMac,
      savedName: settings.btPrinterName,
      permission: permission,
      bluetoothOn: bluetoothOn,
      trackedConnected: _core.isConnected,
      connectedMac: _core.connectedMac,
      lastError: _core.lastError,
      lastAttemptAt: _core.lastAttemptAt,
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
}) async {
  BtPrintException? lastError;
  if (BluetoothPrinterService.isSupported &&
      settings.btPrinterMac.trim().isNotEmpty) {
    try {
      await BluetoothPrinterService.printReceipt(
        detail: detail,
        settings: settings,
        context: context,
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
