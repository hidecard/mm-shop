import 'package:flutter/material.dart';

import '../l10n/strings.dart';
import '../models/models.dart';
import '../screens/settings_screen.dart';
import '../services/bluetooth_printer_service.dart';
import '../services/receipt_service.dart';
import 'common.dart';

/// The Print button's behaviour (Smith, 2026-12-24): tapping Print
/// prints DIRECTLY to the connected printer — Bluetooth when a
/// printer is saved on Android, else the LAN printer — with no
/// system print dialog. Only when no printer is connected or
/// configured does it offer Connect printer / Save PDF / Share.
Future<void> handleReceiptPrint(
  BuildContext context, {
  required SaleDetail detail,
  required ShopSettings settings,
  required Strings s,
  Future<void> Function(BtTransportKind kind)? onTransport,
  Future<void> Function(BtTransportKind kind)? onTransportInvalidated,
}) async {
  final hasBluetooth =
      BluetoothPrinterService.isSupported &&
      settings.btPrinterMac.trim().isNotEmpty;
  final hasLan = settings.printerIp.trim().isNotEmpty;

  if (hasBluetooth || hasLan) {
    try {
      await printThermalReceipt(
        detail: detail,
        settings: settings,
        context: context,
        onTransport: onTransport,
        onTransportInvalidated: onTransportInvalidated,
      );
      if (context.mounted) showSnack(context, s.printDone);
    } on BtPrintException catch (e) {
      if (context.mounted) {
        showSnack(context, printerErrorMessage(e, s));
      }
    } catch (_) {
      if (context.mounted) showSnack(context, s.printFailed);
    }
    return;
  }

  if (!context.mounted) return;
  final choice = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      insetPadding: dialogInset(ctx),
      title: Text(s.printer),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(s.noPrinter),
            const SizedBox(height: 16),
            FilledButton.icon(
              icon: const Icon(Icons.bluetooth_outlined),
              label: Text(
                s.connectPrinter,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              onPressed: () => Navigator.pop(ctx, 'connect'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              icon: const Icon(Icons.picture_as_pdf_outlined),
              label: Text(
                s.savePdf,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              onPressed: () => Navigator.pop(ctx, 'save'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              icon: const Icon(Icons.share_outlined),
              label: Text(
                s.sharePdf,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              onPressed: () => Navigator.pop(ctx, 'share'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(s.cancel)),
      ],
    ),
  );
  if (!context.mounted || choice == null) return;
  switch (choice) {
    case 'connect':
      // SettingsScreen owns its AppBar; wrapping it in another
      // Scaffold+AppBar showed TWO "ဆက်တင်" bars (Smith phone,
      // 2026-12-25). Push it directly, like every other route.
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const SettingsScreen()),
      );
    case 'save':
      await ReceiptService.printReceipt(
        detail: detail,
        settings: settings,
        context: context,
      );
    case 'share':
      await ReceiptService.shareReceiptPdf(
        detail: detail,
        settings: settings,
        context: context,
      );
  }
}
