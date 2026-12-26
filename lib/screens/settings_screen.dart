import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;

import '../db/app_database.dart';
import '../domain/licence.dart';
import '../models/models.dart';
import '../services/backup_service.dart';
import '../services/bluetooth_printer_service.dart';
import '../services/escpos_service.dart';
import '../state/app_state.dart';
import '../widgets/common.dart';
import 'suppliers_screen.dart';

/// Small inset on compact screens so dialogs stay usable at 320dp
/// (the default 40dp inset leaves only ~192dp of content there).
EdgeInsets _dialogInset(BuildContext context) =>
    MediaQuery.sizeOf(context).width < 400
    ? const EdgeInsets.symmetric(horizontal: 12, vertical: 24)
    : const EdgeInsets.symmetric(horizontal: 40, vertical: 24);

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _shopName;
  late final TextEditingController _address;
  late final TextEditingController _phone;
  late final TextEditingController _header;
  late final TextEditingController _footer;
  late final TextEditingController _tax;
  late final TextEditingController _currency;
  late final TextEditingController _licence;
  late final TextEditingController _printerIp;
  late final TextEditingController _serviceFee;
  late final TextEditingController _tableCount;
  late final TextEditingController _printFont;
  late final TextEditingController _printLine;
  late final TextEditingController _printPaperSpace;
  late final TextEditingController _logoText;
  late final TextEditingController _labelText;
  List<Staff> _staff = [];
  List<AuditEntry> _audit = [];
  bool _hasSample = false;
  List<BtDevice> _btDevices = [];
  bool _btBusy = false;
  bool _btConnected = false;
  bool _btScanned = false;
  bool _btShowAll = false;
  BtDiagnostics? _btDiag;
  int _seenRevision = -1;

  @override
  void initState() {
    super.initState();
    _shopName = TextEditingController();
    _address = TextEditingController();
    _phone = TextEditingController();
    _header = TextEditingController();
    _footer = TextEditingController();
    _tax = TextEditingController();
    _currency = TextEditingController();
    _licence = TextEditingController();
    _printerIp = TextEditingController();
    _serviceFee = TextEditingController();
    _tableCount = TextEditingController();
    _printFont = TextEditingController();
    _printLine = TextEditingController();
    _printPaperSpace = TextEditingController();
    _logoText = TextEditingController();
    _labelText = TextEditingController();
  }

  @override
  void dispose() {
    for (final c in [
      _shopName,
      _address,
      _phone,
      _header,
      _footer,
      _tax,
      _currency,
      _licence,
      _printerIp,
      _serviceFee,
      _tableCount,
      _printFont,
      _printLine,
      _printPaperSpace,
      _logoText,
      _labelText,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _fillFrom(AppState state) {
    final settings = state.settings;
    _shopName.text = settings.shopName;
    _address.text = settings.address;
    _phone.text = settings.phone;
    _header.text = settings.receiptHeader;
    _footer.text = settings.receiptFooter;
    _tax.text = '${settings.taxPercent}';
    _currency.text = settings.currencyLabel;
    _licence.text = settings.licenceKey;
    _printerIp.text = settings.printerIp;
    _serviceFee.text = '${settings.serviceFeePercent}';
    _tableCount.text = '${settings.tableCount}';
    _printFont.text = '${settings.printFontScale}';
    _printLine.text = '${settings.printLineSpacing}';
    _printPaperSpace.text = '${settings.printPaperSpacing}';
    _logoText.text = settings.printLogoText;
    _labelText.text = settings.labelText;
  }

  Future<void> _loadExtra(AppState state) async {
    final staff = await state.repo.listStaff();
    final audit = state.isOwner
        ? await state.repo.listAudit(limit: 100)
        : <AuditEntry>[];
    final hasSample = await state.repo.hasSampleData();
    if (!mounted) return;
    setState(() {
      _staff = staff;
      _audit = audit;
      _hasSample = hasSample;
    });
  }

  Future<void> _saveShop(AppState state) async {
    await state.updateSettings(
      state.settings.copyWith(
        shopName: _shopName.text.trim(),
        address: _address.text.trim(),
        phone: _phone.text.trim(),
        receiptHeader: _header.text.trim(),
        receiptFooter: _footer.text.trim(),
        taxPercent: int.tryParse(_tax.text.trim()) ?? 0,
        currencyLabel: _currency.text.trim().isEmpty
            ? 'MMK'
            : _currency.text.trim(),
        printerIp: _printerIp.text.trim(),
        serviceFeePercent: int.tryParse(_serviceFee.text.trim()) ?? 0,
        tableCount: (int.tryParse(_tableCount.text.trim()) ?? 10).clamp(1, 200),
        printFontScale: (int.tryParse(_printFont.text.trim()) ?? 100).clamp(
          50,
          200,
        ),
        printLineSpacing: (int.tryParse(_printLine.text.trim()) ?? 100).clamp(
          50,
          300,
        ),
        printPaperSpacing: (int.tryParse(_printPaperSpace.text.trim()) ?? 0)
            .clamp(0, 20),
        printLogoText: _logoText.text.trim(),
        labelText: _labelText.text.trim(),
      ),
    );
    if (mounted) showSnack(context, state.s.saved);
  }

  Future<void> _staffForm(AppState state, Staff? existing) async {
    final s = state.s;
    final name = TextEditingController(text: existing?.name ?? '');
    final pin = TextEditingController();
    var role = existing?.role ?? StaffRole.cashier;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          insetPadding: _dialogInset(ctx),
          title: Text(existing == null ? s.addStaff : s.edit),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: name,
                    decoration: InputDecoration(labelText: s.name),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<StaffRole>(
                    isExpanded: true,
                    initialValue: role,
                    decoration: InputDecoration(labelText: s.role),
                    items: StaffRole.values
                        .map(
                          (r) => DropdownMenuItem(
                            value: r,
                            child: Text(
                              r.label(s.en),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (v) => setLocal(() => role = v ?? role),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: pin,
                    keyboardType: TextInputType.number,
                    obscureText: true,
                    decoration: InputDecoration(
                      labelText: existing == null
                          ? s.pin
                          : '${s.pin} (${s.edit})',
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            if (existing != null)
              TextButton(
                onPressed: () async {
                  final yes = await confirmDialog(
                    ctx,
                    s: s,
                    title: s.deleteConfirm,
                    destructive: true,
                  );
                  if (!yes) return;
                  try {
                    await state.repo.deleteStaff(
                      existing.id ?? 0,
                      actor: state.actor,
                    );
                    if (ctx.mounted) Navigator.pop(ctx, true);
                  } catch (e) {
                    if (ctx.mounted) showSnack(ctx, '${s.error}: $e');
                  }
                },
                child: Text(s.delete),
              ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(s.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(s.save),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    if (name.text.trim().isEmpty ||
        (existing == null && pin.text.trim().isEmpty)) {
      showSnack(context, s.required);
      return;
    }
    try {
      await state.repo.saveStaff(
        id: existing?.id,
        name: name.text.trim(),
        role: role,
        pin: pin.text.trim().isEmpty ? null : pin.text.trim(),
      );
      state.bump();
    } catch (e) {
      if (mounted) showSnack(context, '${s.error}: $e');
    }
  }

  Future<void> _btScan(AppState state) async {
    setState(() => _btBusy = true);
    try {
      final devices = await BluetoothPrinterService.pairedDevices();
      final connected = BluetoothPrinterService.isConnected;
      final diag = await BluetoothPrinterService.diagnostics(state.settings);
      if (!mounted) return;
      setState(() {
        _btDevices = devices;
        _btConnected = connected;
        _btScanned = true;
        _btDiag = diag;
      });
      if (devices.isEmpty) showSnack(context, state.s.btNoneFound);
    } on BtPrintException catch (e) {
      if (mounted) {
        showSnack(context, printerErrorMessage(e, state.s));
      }
    } finally {
      if (mounted) setState(() => _btBusy = false);
    }
  }

  Future<void> _btConnect(AppState state, BtDevice device) async {
    setState(() => _btBusy = true);
    // Save the picked printer BEFORE connecting: diagnostics and
    // test/print must never show "none" after the user picks it,
    // even when the connect itself is refused (MP211, 2026-12-25).
    final samePrinter = state.settings.btPrinterMac == device.mac;
    await state.updateSettings(
      state.settings.copyWith(
        btPrinterMac: device.mac,
        btPrinterName: device.name,
        btPrinterTransport: samePrinter
            ? state.settings.btPrinterTransport
            : '',
      ),
    );
    try {
      final kind = await BluetoothPrinterService.connect(
        device.mac,
        name: device.name,
        remembered: btTransportKindFromName(state.settings.btPrinterTransport),
      );
      // Do NOT remember the transport yet: a connect probe is not
      // proof writes work (MP211 connects SPP, refuses writes).
      // Test print / receipt print saves it after a real write.
      if (!mounted) return;
      setState(() => _btConnected = true);
      showSnack(context, '${state.s.btConnected} (${kind.name.toUpperCase()})');
    } on BtPrintException catch (e) {
      if (mounted) {
        setState(() => _btConnected = false);
        showSnack(context, printerErrorMessage(e, state.s));
      }
    } finally {
      if (mounted) {
        // Refresh diagnostics so a screenshot shows the real stage.
        final diag = await BluetoothPrinterService.diagnostics(state.settings);
        if (mounted) {
          setState(() {
            _btDiag = diag;
            _btBusy = false;
          });
        }
      }
    }
  }

  Future<void> _btTestPrint(AppState state) async {
    setState(() => _btBusy = true);
    try {
      final kind = await BluetoothPrinterService.testPrint(
        state.settings.btPrinterMac,
        name: state.settings.btPrinterName,
        remembered: btTransportKindFromName(state.settings.btPrinterTransport),
        // Remembered transport refused before printing anything:
        // forget it so the next attempt tries the other one first.
        onTransportInvalidated: (_) => state.updateSettings(
          state.settings.copyWith(btPrinterTransport: ''),
        ),
      );
      if (kind.name != state.settings.btPrinterTransport) {
        await state.updateSettings(
          state.settings.copyWith(btPrinterTransport: kind.name),
        );
      }
      if (!mounted) return;
      setState(() => _btConnected = true);
      showSnack(context, state.s.printDone);
    } on BtPrintException catch (e) {
      if (mounted) {
        showSnack(context, printerErrorMessage(e, state.s));
      }
    } finally {
      if (mounted) {
        final diag = await BluetoothPrinterService.diagnostics(state.settings);
        if (mounted) {
          setState(() {
            _btDiag = diag;
            _btBusy = false;
          });
        }
      }
    }
  }

  Widget _printerCard(AppState state) {
    final s = state.s;
    final savedMac = state.settings.btPrinterMac;
    final savedName = state.settings.btPrinterName;
    return SectionCard(
      title: s.printer,
      icon: Icons.print_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            s.bluetoothPrinter,
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 8),
          if (!BluetoothPrinterService.isSupported)
            Text(s.btAndroidOnly)
          else ...[
            Text(s.btPairedHint, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 8),
            if (savedMac.isNotEmpty)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  _btConnected
                      ? Icons.bluetooth_connected
                      : Icons.bluetooth_outlined,
                  color: _btConnected ? Colors.green : null,
                ),
                title: Text(
                  savedName.isEmpty ? savedMac : savedName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  '${_btConnected ? s.btConnected : s.btDisconnected} · $savedMac',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            OutlinedButton.icon(
              icon: _btBusy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.bluetooth_searching),
              label: Text(
                s.btScan,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
              onPressed: _btBusy ? null : () => _btScan(state),
            ),
            if (_btScanned && _btDevices.isEmpty) ...[
              const SizedBox(height: 8),
              Text(s.btNoneFound),
            ],
            if (_btScanned && _btDevices.isNotEmpty)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(s.btShowAllDevices),
                value: _btShowAll,
                onChanged: (v) => setState(() => _btShowAll = v),
              ),
            for (final device in _btDevices.where(
              (d) =>
                  _btShowAll ||
                  d.likelyPrinter ||
                  d.mac == savedMac ||
                  !_btDevices.any((x) => x.likelyPrinter),
            ))
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  device.likelyPrinter
                      ? Icons.print_outlined
                      : Icons.bluetooth_outlined,
                ),
                title: Text(
                  device.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  device.mac,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: device.mac == savedMac && _btConnected
                    ? const Icon(Icons.check_circle, color: Colors.green)
                    : TextButton(
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          minimumSize: const Size(0, 48),
                        ),
                        onPressed: _btBusy
                            ? null
                            : () => _btConnect(state, device),
                        child: Text(
                          s.btConnect,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                onTap: _btBusy ? null : () => _btConnect(state, device),
              ),
            if (savedMac.isNotEmpty) ...[
              const SizedBox(height: 8),
              // Two icon+label buttons side by side squeeze their labels
              // at 320dp; stack them on compact widths.
              if (MediaQuery.sizeOf(context).width < 420) ...[
                OutlinedButton.icon(
                  icon: const Icon(Icons.print_outlined),
                  label: Text(
                    s.testPrint,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: _btBusy ? null : () => _btTestPrint(state),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  icon: const Icon(Icons.bluetooth_disabled),
                  label: Text(
                    s.btDisconnect,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: _btBusy
                      ? null
                      : () async {
                          await BluetoothPrinterService.disconnect();
                          if (mounted) {
                            setState(() => _btConnected = false);
                          }
                        },
                ),
              ] else
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.print_outlined),
                        label: Text(
                          s.testPrint,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(48),
                        ),
                        onPressed: _btBusy ? null : () => _btTestPrint(state),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.bluetooth_disabled),
                        label: Text(
                          s.btDisconnect,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(48),
                        ),
                        onPressed: _btBusy
                            ? null
                            : () async {
                                await BluetoothPrinterService.disconnect();
                                if (mounted) {
                                  setState(() => _btConnected = false);
                                }
                              },
                      ),
                    ),
                  ],
                ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    s.btDiagnostics,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                TextButton.icon(
                  icon: const Icon(Icons.refresh, size: 18),
                  label: Text(s.btDiagRefresh),
                  onPressed: () async {
                    final diag = await BluetoothPrinterService.diagnostics(
                      state.settings,
                    );
                    if (mounted) {
                      setState(() {
                        _btDiag = diag;
                        _btConnected = diag.trackedConnected;
                      });
                    }
                  },
                ),
              ],
            ),
            Builder(
              builder: (context) {
                final d = _btDiag;
                final lines = <String>[
                  '${s.btDiagSaved}: ${savedName.isEmpty ? s.btDiagNone : savedName} · ${savedMac.isEmpty ? s.btDiagNone : savedMac}',
                  if (d != null) ...[
                    '${s.btDiagPermission}: ${d.permission}',
                    '${s.btDiagBluetooth}: ${d.bluetoothOn == null
                        ? '?'
                        : d.bluetoothOn!
                        ? s.btDiagOn
                        : s.btDiagOff}',
                    '${s.btDiagConnection}: ${d.trackedConnected ? '${s.btConnected} · ${d.connectedMac ?? ''}' : s.btDisconnected}',
                    '${s.btDiagTransport}: ${d.transport}',
                    '${s.btDiagBle}: ${d.bleState}',
                    '${s.btDiagLastError}: ${d.lastError ?? s.btDiagNone}',
                  ],
                ];
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final line in lines)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 2),
                        child: SelectableText(
                          line,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = state.s;
    if (!state.isOwner) return OwnerOnlyPage(title: s.settings, s: s);
    if (_seenRevision != state.revision) {
      final first = _seenRevision == -1;
      _seenRevision = state.revision;
      if (first) _fillFrom(state);
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => mounted ? _loadExtra(state) : null,
      );
    }
    Widget field(
      TextEditingController c,
      String label, {
      TextInputType? keyboard,
    }) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: c,
        keyboardType: keyboard,
        decoration: InputDecoration(labelText: label),
      ),
    );
    final licence = _licence.text.trim();
    return Scaffold(
      appBar: AppBar(
        title: Text(s.settings, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              SectionCard(
                title: s.suppliers,
                icon: Icons.local_shipping_outlined,
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.local_shipping_outlined),
                  title: Text(
                    s.suppliers,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const SuppliersScreen()),
                  ),
                ),
              ),
              SectionCard(
                title: s.shopInfo,
                icon: Icons.storefront_outlined,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    field(_shopName, s.shopName),
                    field(_address, s.address),
                    field(_phone, s.phone, keyboard: TextInputType.phone),
                    field(_header, s.receiptHeader),
                    field(_footer, s.receiptFooter),
                    if (MediaQuery.sizeOf(context).width < 420) ...[
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: NumberField(
                          controller: _tax,
                          label: s.taxPercent,
                        ),
                      ),
                      field(_currency, s.currencyLabel),
                    ] else
                      Row(
                        children: [
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: NumberField(
                                controller: _tax,
                                label: s.taxPercent,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(child: field(_currency, s.currencyLabel)),
                        ],
                      ),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: NumberField(
                        controller: _serviceFee,
                        label: s.serviceFeePercent,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: TextField(
                        controller: _printerIp,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: s.printerIp,
                          hintText: s.printerIpHint,
                          prefixIcon: const Icon(Icons.print_outlined),
                        ),
                      ),
                    ),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.print_outlined),
                      label: Text(
                        s.testPrint,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                      ),
                      onPressed: () async {
                        final ip = _printerIp.text.trim();
                        if (ip.isEmpty) {
                          showSnack(context, '${s.printerIp}: ${s.required}');
                          return;
                        }
                        try {
                          await EscPosService.testPrint(ip);
                          if (context.mounted) showSnack(context, s.printDone);
                        } catch (_) {
                          if (context.mounted)
                            showSnack(context, s.printFailed);
                        }
                      },
                    ),
                    const SizedBox(height: 8),
                    FilledButton.icon(
                      icon: const Icon(Icons.save_outlined),
                      label: Text(
                        s.save,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onPressed: () => _saveShop(state),
                    ),
                  ],
                ),
              ),
              _printerCard(state),
              SectionCard(
                title: s.language,
                icon: Icons.language_outlined,
                child: SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<String>(
                    showSelectedIcon: false,
                    segments: [
                      ButtonSegment(
                        value: 'my',
                        label: Text(
                          s.myanmar,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      ButtonSegment(
                        value: 'en',
                        label: Text(
                          s.english,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                    selected: {state.settings.language},
                    onSelectionChanged: (v) async {
                      await state.updateSettings(
                        state.settings.copyWith(language: v.first),
                      );
                      if (mounted) _fillFrom(state);
                    },
                  ),
                ),
              ),
              if (state.isOwner)
                SectionCard(
                  title: s.users,
                  icon: Icons.badge_outlined,
                  trailing: IconButton(
                    icon: const Icon(Icons.person_add_outlined),
                    onPressed: () => _staffForm(state, null),
                  ),
                  child: _staff.isEmpty
                      ? Text(s.noData)
                      : Column(
                          children: _staff
                              .map(
                                (member) => ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  leading: const Icon(Icons.person_outline),
                                  title: Text(
                                    member.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  subtitle: Text(
                                    member.role.label(s.en),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  trailing: const Icon(Icons.edit_outlined),
                                  onTap: () => _staffForm(state, member),
                                ),
                              )
                              .toList(),
                        ),
                ),

              SectionCard(
                title: s.featureSettings,
                icon: Icons.tune_outlined,
                child: Column(
                  children: [
                    for (final (label, value, apply)
                        in <
                          (
                            String,
                            bool,
                            ShopSettings Function(ShopSettings, bool),
                          )
                        >[
                          (
                            s.discount,
                            state.settings.featureDiscount,
                            (st, v) => st.copyWith(featureDiscount: v),
                          ),
                          (
                            s.tax,
                            state.settings.featureTax,
                            (st, v) => st.copyWith(featureTax: v),
                          ),
                          (
                            s.serviceFee,
                            state.settings.featureServiceFee,
                            (st, v) => st.copyWith(featureServiceFee: v),
                          ),
                          (
                            s.customer,
                            state.settings.featureCustomer,
                            (st, v) => st.copyWith(featureCustomer: v),
                          ),
                          (
                            s.supplier,
                            state.settings.featureSupplier,
                            (st, v) => st.copyWith(featureSupplier: v),
                          ),
                          (
                            s.category,
                            state.settings.featureCategory,
                            (st, v) => st.copyWith(featureCategory: v),
                          ),
                          (
                            s.unit,
                            state.settings.featureUnit,
                            (st, v) => st.copyWith(featureUnit: v),
                          ),
                          (
                            s.printLabels,
                            state.settings.featureLabel,
                            (st, v) => st.copyWith(featureLabel: v),
                          ),
                          (
                            s.expiryDate,
                            state.settings.featureExpiry,
                            (st, v) => st.copyWith(featureExpiry: v),
                          ),
                          (
                            s.scanBarcode,
                            state.settings.barcodeScanner,
                            (st, v) => st.copyWith(barcodeScanner: v),
                          ),
                        ])
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        value: value,
                        onChanged: (v) =>
                            state.updateSettings(apply(state.settings, v)),
                      ),
                  ],
                ),
              ),
              SectionCard(
                title: s.themeColor,
                icon: Icons.palette_outlined,
                child: Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final color in const [
                      0xFF00796B,
                      0xFF1565C0,
                      0xFF6A1B9A,
                      0xFFC62828,
                      0xFFEF6C00,
                      0xFF2E7D32,
                      0xFF37474F,
                      0xFFAD1457,
                    ])
                      InkWell(
                        onTap: () => state.updateSettings(
                          state.settings.copyWith(themeColor: color),
                        ),
                        borderRadius: BorderRadius.circular(24),
                        child: Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: Color(color),
                            shape: BoxShape.circle,
                            border: Border.all(
                              width: state.settings.themeColor == color ? 4 : 1,
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                          ),
                          child: state.settings.themeColor == color
                              ? const Icon(Icons.check, color: Colors.white)
                              : null,
                        ),
                      ),
                  ],
                ),
              ),
              SectionCard(
                title: s.tableMode,
                icon: Icons.table_restaurant_outlined,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(s.tableMode),
                      value: state.settings.tableMode,
                      onChanged: (v) => state.updateSettings(
                        state.settings.copyWith(tableMode: v),
                      ),
                    ),
                    NumberField(
                      controller: _tableCount,
                      label: s.numberOfTables,
                    ),
                    const SizedBox(height: 8),
                    FilledButton(
                      onPressed: () => _saveShop(state),
                      child: Text(s.save),
                    ),
                  ],
                ),
              ),
              SectionCard(
                title: s.printSettings,
                icon: Icons.print_outlined,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      s.paperWidth,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 8),
                    SegmentedButton<int>(
                      segments: const [
                        ButtonSegment(value: 58, label: Text('58mm')),
                        ButtonSegment(value: 80, label: Text('80mm')),
                      ],
                      selected: {state.settings.printPaperMm == 58 ? 58 : 80},
                      onSelectionChanged: (v) => state.updateSettings(
                        state.settings.copyWith(printPaperMm: v.first),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      s.btPaperNote,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 12),
                    field(_logoText, s.logoText),
                    field(_header, s.headerText),
                    field(_footer, s.footerText),
                    field(_labelText, s.labelText),
                    NumberField(controller: _printFont, label: s.fontSize),
                    const SizedBox(height: 12),
                    NumberField(controller: _printLine, label: s.lineSpacing),
                    const SizedBox(height: 12),
                    NumberField(
                      controller: _printPaperSpace,
                      label: s.paperSpacing,
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(s.cutPaper),
                      value: state.settings.printCutPaper,
                      onChanged: (v) => state.updateSettings(
                        state.settings.copyWith(printCutPaper: v),
                      ),
                    ),
                    FilledButton(
                      onPressed: () => _saveShop(state),
                      child: Text(s.save),
                    ),
                  ],
                ),
              ),
              SectionCard(
                title: s.backup,
                icon: Icons.backup_outlined,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    InfoRow(
                      label: s.lastBackup,
                      value: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 170),
                        child: Text(
                          state.settings.lastBackupAt == null
                              ? s.never
                              : fmtDateTime(
                                  DateTime.tryParse(
                                        state.settings.lastBackupAt!,
                                      ) ??
                                      DateTime.now(),
                                ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.end,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    FilledButton.icon(
                      icon: const Icon(Icons.upload_file_outlined),
                      label: Text(
                        s.backupExport,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onPressed: () async {
                        final path = await BackupService.exportDatabase(
                          state.dbPath,
                          schemaVersion: AppDatabase.schemaVersion,
                        );
                        if (path == null || !context.mounted) return;
                        await state.updateSettings(
                          state.settings.copyWith(
                            lastBackupAt: DateTime.now().toIso8601String(),
                          ),
                        );
                        if (context.mounted) showSnack(context, s.backupDone);
                      },
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.file_download_outlined),
                      label: Text(
                        s.backupRestore,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onPressed: () async {
                        final source =
                            await BackupService.pickBackupFile();
                        if (source == null || !context.mounted) return;
                        final preview =
                            await BackupService.inspectBackup(source);
                        if (!context.mounted) return;
                        if (preview == null) {
                          showSnack(context, s.backupInvalid);
                          return;
                        }
                        final ok = await confirmDialog(
                          context,
                          s: s,
                          title: s.backupRestore,
                          message:
                              '${preview.describe(s.en)}\n\n'
                              '${s.restoreWarning}',
                          destructive: true,
                        );
                        if (!ok || !context.mounted) return;
                        try {
                          final restored = await state.restoreFrom(source);
                          if (restored && context.mounted) {
                            showSnack(context, s.restoreDone);
                          }
                        } catch (e) {
                          if (context.mounted) {
                            showSnack(context, '${s.error}: $e');
                          }
                        }
                      },
                    ),
                  ],
                ),
              ),
              FutureBuilder<bool>(
                future: state.hasRollbackBackup(),
                builder: (context, snap) {
                  if (snap.data != true) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.undo_outlined),
                      label: Text(
                        s.backupRollback,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onPressed: () async {
                        final ok = await confirmDialog(
                          context,
                          s: s,
                          title: s.backupRollback,
                          message: s.restoreWarning,
                          destructive: true,
                        );
                        if (!ok || !context.mounted) return;
                        try {
                          final restored = await state.restoreFrom(
                            '${state.dbPath}.bak',
                          );
                          if (restored && context.mounted) {
                            showSnack(context, s.restoreDone);
                          }
                        } catch (e) {
                          if (context.mounted) {
                            showSnack(context, '${s.error}: $e');
                          }
                        }
                      },
                    ),
                  );
                },
              ),
              if (_hasSample && state.isOwner)
                SectionCard(
                  title: s.sampleData,
                  icon: Icons.science_outlined,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(s.sampleDataNote),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.delete_outline),
                        label: Text(
                          s.clearSampleData,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        onPressed: () async {
                          final ok = await confirmDialog(
                            context,
                            s: s,
                            title: s.clearSampleData,
                            message: s.deleteConfirm,
                            destructive: true,
                          );
                          if (!ok || !context.mounted) return;
                          await state.repo.clearSampleData(actor: state.actor);
                          state.bump();
                        },
                      ),
                    ],
                  ),
                ),

              if (state.isOwner)
                SectionCard(
                  title: s.wipeData,
                  icon: Icons.delete_forever_outlined,
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.delete_forever_outlined),
                    label: Text(s.wipeData),
                    onPressed: () async {
                      final pin = await promptText(
                        context,
                        s: s,
                        title: s.wipeData,
                        label: s.wipeWarning,
                        numeric: true,
                      );
                      if (pin == null || !context.mounted) return;
                      final staff = await state.repo.staffByPin(pin.trim());
                      if (staff == null || staff.role != StaffRole.owner) {
                        if (context.mounted) showSnack(context, s.wrongPin);
                        return;
                      }
                      await state.repo.wipeAllData(actor: state.actor);
                      state.bump();
                      if (context.mounted) showSnack(context, s.deleted);
                    },
                  ),
                ),
              SectionCard(
                title: s.aboutLicence,
                icon: Icons.verified_outlined,
                child: Builder(
                  builder: (context) {
                    final verdict = licence.isEmpty
                        ? null
                        : checkLicenceKey(
                            licence,
                            deviceCode: state.settings.deviceCode,
                          );
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(s.licenceNote),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: SelectableText(
                                '${s.deviceCode}: ${state.settings.deviceCode}',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.copy_outlined),
                              tooltip: s.copy,
                              onPressed: () async {
                                await Clipboard.setData(
                                  ClipboardData(
                                    text: state.settings.deviceCode,
                                  ),
                                );
                                if (context.mounted)
                                  showSnack(context, s.copied);
                              },
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _licence,
                          decoration: InputDecoration(
                            labelText: s.licenceKey,
                            hintText: 'MMSHOP-ALL-XXXX-XXXX-...',
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                        if (verdict != null) ...[
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Icon(
                                verdict == LicenceVerdict.valid
                                    ? Icons.check_circle_outline
                                    : Icons.error_outline,
                                color: verdict == LicenceVerdict.valid
                                    ? Colors.green
                                    : Theme.of(context).colorScheme.error,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(switch (verdict) {
                                  LicenceVerdict.valid => s.licenceActivated,
                                  LicenceVerdict.wrongDevice =>
                                    s.licenceWrongDevice,
                                  LicenceVerdict.invalid => s.licenceInvalid,
                                }),
                              ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          icon: const Icon(Icons.verified_outlined),
                          label: Text(
                            s.activate,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          onPressed: () async {
                            await state.updateSettings(
                              state.settings.copyWith(licenceKey: licence),
                            );
                            if (mounted) {
                              showSnack(
                                context,
                                verdict == LicenceVerdict.valid
                                    ? s.licenceActivated
                                    : s.saved,
                              );
                            }
                          },
                        ),
                      ],
                    );
                  },
                ),
              ),
              if (state.isOwner)
                SectionCard(
                  title: s.auditLog,
                  icon: Icons.history_outlined,
                  child: _audit.isEmpty
                      ? Text(s.noData)
                      : Column(
                          children: _audit
                              .map(
                                (entry) => ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  dense: true,
                                  title: Text(
                                    entry.action,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  subtitle: Text(
                                    '${entry.detail}\n${entry.actor} · ${fmtDateTime(entry.createdAt)}',
                                    maxLines: 3,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  isThreeLine: true,
                                ),
                              )
                              .toList(),
                        ),
                ),
              SectionCard(
                title: s.about,
                icon: Icons.info_outline,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    InfoRow(label: s.appName, value: const Text('Mm Shop POS')),
                    InfoRow(label: s.version, value: const Text('1.3.7')),
                    Text(s.offlineNote),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
