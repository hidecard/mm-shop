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
}

/// Bluetooth (SPP) thermal receipt printer, Android only.
///
/// Uses the exact same ESC/POS raster payload as the LAN printer
/// ([EscPosService.buildReceiptPayload]), so Burmese receipts print
/// identically. On Windows/macOS every entry point throws
/// [StateError] `bt_android_only` instead of touching the plugin,
/// so desktop builds never crash; Settings shows a clear message.
///
/// Errors are [StateError] codes the UI maps to Burmese text:
/// `bt_android_only`, `bt_off`, `bt_permission`, `bt_failed`.
class BluetoothPrinterService {
  BluetoothPrinterService._();

  static bool get isSupported => Platform.isAndroid;

  static void _guard() {
    if (!isSupported) throw StateError('bt_android_only');
  }

  static Future<void> _ensurePermission() async {
    _guard();
    // Android 12+ runtime permissions; on older Android these
    // resolve as granted/not applicable via permission_handler.
    final connect = await Permission.bluetoothConnect.request();
    final scan = await Permission.bluetoothScan.request();
    if (!connect.isGranted && !scan.isGranted) {
      final granted =
          await PrintBluetoothThermal.isPermissionBluetoothGranted;
      if (!granted) throw StateError('bt_permission');
    }
    if (!await PrintBluetoothThermal.bluetoothEnabled) {
      throw StateError('bt_off');
    }
  }

  /// Paired Bluetooth devices (pair in phone Settings first).
  static Future<List<BtDevice>> pairedDevices() async {
    await _ensurePermission();
    try {
      final list = await PrintBluetoothThermal.pairedBluetooths;
      return [
        for (final d in list)
          if (d.macAdress.isNotEmpty)
            BtDevice(d.name.isEmpty ? d.macAdress : d.name, d.macAdress),
      ];
    } on StateError {
      rethrow;
    } catch (_) {
      throw StateError('bt_failed');
    }
  }

  static Future<bool> get isConnected async {
    if (!isSupported) return false;
    try {
      return await PrintBluetoothThermal.connectionStatus;
    } catch (_) {
      return false;
    }
  }

  static Future<void> connect(String mac) async {
    await _ensurePermission();
    if (await isConnected) return;
    bool ok;
    try {
      ok = await PrintBluetoothThermal.connect(macPrinterAddress: mac);
    } catch (_) {
      throw StateError('bt_failed');
    }
    if (!ok) throw StateError('bt_failed');
  }

  static Future<void> disconnect() async {
    _guard();
    try {
      await PrintBluetoothThermal.disconnect;
    } catch (_) {
      // Already disconnected; nothing to surface.
    }
  }

  static Future<void> _write(List<int> bytes) async {
    // Chunked writes: small printer buffers overflow on one huge
    // raster payload over SPP.
    const chunk = 512;
    for (var i = 0; i < bytes.length; i += chunk) {
      final end = i + chunk > bytes.length ? bytes.length : i + chunk;
      final ok =
          await PrintBluetoothThermal.writeBytes(bytes.sublist(i, end));
      if (!ok) throw StateError('bt_failed');
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  }

  /// Connects to the saved printer (if needed) and prints [detail].
  static Future<void> printReceipt({
    required SaleDetail detail,
    required ShopSettings settings,
    BuildContext? context,
  }) async {
    _guard();
    final mac = settings.btPrinterMac.trim();
    if (mac.isEmpty) throw StateError('bt_failed');
    await connect(mac);
    try {
      final payload = await EscPosService.buildReceiptPayload(
        detail: detail,
        settings: settings,
        context: context,
      );
      await _write(payload);
    } on StateError {
      rethrow;
    } catch (_) {
      throw StateError('bt_failed');
    }
  }

  static Future<void> testPrint(String mac) async {
    await connect(mac);
    try {
      await _write(EscPosService.testPayload('Bluetooth printer OK'));
    } on StateError {
      rethrow;
    } catch (_) {
      throw StateError('bt_failed');
    }
  }
}

/// Thermal print entry point for checkout/reprint: Bluetooth first
/// (when a printer is saved on Android), LAN IP as fallback.
/// Throws the last [StateError] code for the UI to translate.
Future<void> printThermalReceipt({
  required SaleDetail detail,
  required ShopSettings settings,
  BuildContext? context,
}) async {
  StateError? lastError;
  if (BluetoothPrinterService.isSupported &&
      settings.btPrinterMac.trim().isNotEmpty) {
    try {
      await BluetoothPrinterService.printReceipt(
          detail: detail, settings: settings, context: context);
      return;
    } on StateError catch (e) {
      lastError = e;
    }
  }
  if (settings.printerIp.trim().isNotEmpty) {
    await EscPosService.printReceiptNetwork(
        detail: detail, settings: settings, context: context);
    return;
  }
  throw lastError ?? StateError('bt_failed');
}

/// Maps printer [StateError] codes to a user message.
String printerErrorMessage(String code, dynamic s) => switch (code) {
      'bt_off' => s.btOff as String,
      'bt_permission' => s.btPermission as String,
      'bt_android_only' => s.btAndroidOnly as String,
      _ => s.btFailed as String,
    };
