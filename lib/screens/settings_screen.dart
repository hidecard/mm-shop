import 'package:flutter/material.dart';

import '../domain/credit.dart';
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
  List<Staff> _staff = [];
  List<AuditEntry> _audit = [];
  bool _hasSample = false;
  List<BtDevice> _btDevices = [];
  bool _btBusy = false;
  bool _btConnected = false;
  bool _btScanned = false;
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
  }

  @override
  void dispose() {
    for (final c in [
      _shopName, _address, _phone, _header, _footer, _tax, _currency, _licence,
      _printerIp,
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
  }

  Future<void> _loadExtra(AppState state) async {
    final staff = await state.repo.listStaff();
    final audit =
        state.isOwner ? await state.repo.listAudit(limit: 100) : <AuditEntry>[];
    final hasSample = await state.repo.hasSampleData();
    if (!mounted) return;
    setState(() {
      _staff = staff;
      _audit = audit;
      _hasSample = hasSample;
    });
  }

  Future<void> _saveShop(AppState state) async {
    await state.updateSettings(state.settings.copyWith(
      shopName: _shopName.text.trim(),
      address: _address.text.trim(),
      phone: _phone.text.trim(),
      receiptHeader: _header.text.trim(),
      receiptFooter: _footer.text.trim(),
      taxPercent: int.tryParse(_tax.text.trim()) ?? 0,
      currencyLabel:
          _currency.text.trim().isEmpty ? 'MMK' : _currency.text.trim(),
      printerIp: _printerIp.text.trim(),
    ));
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
                    decoration: InputDecoration(labelText: s.name)),
                const SizedBox(height: 12),
                DropdownButtonFormField<StaffRole>(
                  isExpanded: true,
                  initialValue: role,
                  decoration: InputDecoration(labelText: s.role),
                  items: StaffRole.values
                      .map((r) => DropdownMenuItem(
                          value: r,
                          child: Text(r.label(s.en),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis)))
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
                  final yes = await confirmDialog(ctx,
                      s: s, title: s.deleteConfirm, destructive: true);
                  if (!yes) return;
                  try {
                    await state.repo
                        .deleteStaff(existing.id ?? 0, actor: state.actor);
                    if (ctx.mounted) Navigator.pop(ctx, true);
                  } catch (e) {
                    if (ctx.mounted) showSnack(ctx, '${s.error}: $e');
                  }
                },
                child: Text(s.delete),
              ),
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(s.cancel)),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(s.save)),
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
      final connected = await BluetoothPrinterService.isConnected;
      if (!mounted) return;
      setState(() {
        _btDevices = devices;
        _btConnected = connected;
        _btScanned = true;
      });
      if (devices.isEmpty) showSnack(context, state.s.btNoneFound);
    } on StateError catch (e) {
      if (mounted) {
        showSnack(context, printerErrorMessage(e.message, state.s));
      }
    } finally {
      if (mounted) setState(() => _btBusy = false);
    }
  }

  Future<void> _btConnect(AppState state, BtDevice device) async {
    setState(() => _btBusy = true);
    try {
      await BluetoothPrinterService.connect(device.mac);
      await state.updateSettings(state.settings.copyWith(
        btPrinterMac: device.mac,
        btPrinterName: device.name,
      ));
      if (!mounted) return;
      setState(() => _btConnected = true);
      showSnack(context, state.s.btConnected);
    } on StateError catch (e) {
      if (mounted) {
        showSnack(context, printerErrorMessage(e.message, state.s));
      }
    } finally {
      if (mounted) setState(() => _btBusy = false);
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
          Text(s.bluetoothPrinter,
              style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          if (!BluetoothPrinterService.isSupported)
            Text(s.btAndroidOnly)
          else ...[
            Text(s.btPairedHint,
                style: Theme.of(context).textTheme.bodySmall),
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
                title: Text(savedName.isEmpty ? savedMac : savedName,
                    maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text(
                    '${_btConnected ? s.btConnected : s.btDisconnected} · $savedMac',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
              ),
            OutlinedButton.icon(
              icon: _btBusy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.bluetooth_searching),
              label: Text(s.btScan,
                  maxLines: 1, overflow: TextOverflow.ellipsis),
              style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(48)),
              onPressed: _btBusy ? null : () => _btScan(state),
            ),
            if (_btScanned && _btDevices.isEmpty) ...[
              const SizedBox(height: 8),
              Text(s.btNoneFound),
            ],
            for (final device in _btDevices)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.print_outlined),
                title: Text(device.name,
                    maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text(device.mac,
                    maxLines: 1, overflow: TextOverflow.ellipsis),
                trailing: device.mac == savedMac && _btConnected
                    ? const Icon(Icons.check_circle, color: Colors.green)
                    : TextButton(
                        style: TextButton.styleFrom(
                          padding:
                              const EdgeInsets.symmetric(horizontal: 8),
                          minimumSize: const Size(0, 48),
                        ),
                        onPressed:
                            _btBusy ? null : () => _btConnect(state, device),
                        child: Text(s.btConnect,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis),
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
                  label: Text(s.testPrint,
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                  style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48)),
                  onPressed: _btBusy
                      ? null
                      : () async {
                          setState(() => _btBusy = true);
                          try {
                            await BluetoothPrinterService.testPrint(savedMac);
                            if (!mounted) return;
                            setState(() => _btConnected = true);
                            showSnack(context, s.printDone);
                          } on StateError catch (e) {
                            if (mounted) {
                              showSnack(context,
                                  printerErrorMessage(e.message, s));
                            }
                          } finally {
                            if (mounted) {
                              setState(() => _btBusy = false);
                            }
                          }
                        },
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  icon: const Icon(Icons.bluetooth_disabled),
                  label: Text(s.btDisconnect,
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                  style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48)),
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
                      label: Text(s.testPrint,
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                      style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(48)),
                      onPressed: _btBusy
                          ? null
                          : () async {
                              setState(() => _btBusy = true);
                              try {
                                await BluetoothPrinterService.testPrint(
                                    savedMac);
                                if (!mounted) return;
                                setState(() => _btConnected = true);
                                showSnack(context, s.printDone);
                              } on StateError catch (e) {
                                if (mounted) {
                                  showSnack(context,
                                      printerErrorMessage(e.message, s));
                                }
                              } finally {
                                if (mounted) {
                                  setState(() => _btBusy = false);
                                }
                              }
                            },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.bluetooth_disabled),
                      label: Text(s.btDisconnect,
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                      style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(48)),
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
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = state.s;
    if (_seenRevision != state.revision) {
      final first = _seenRevision == -1;
      _seenRevision = state.revision;
      if (first) _fillFrom(state);
      WidgetsBinding.instance
          .addPostFrameCallback((_) => mounted ? _loadExtra(state) : null);
    }
    Widget field(TextEditingController c, String label,
            {TextInputType? keyboard}) =>
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: TextField(
            controller: c,
            keyboardType: keyboard,
            decoration: InputDecoration(labelText: label),
          ),
        );
    final licence = _licence.text.trim();
    return Align(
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
            title: Text(s.suppliers,
                maxLines: 1, overflow: TextOverflow.ellipsis),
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
                  child: NumberField(controller: _tax, label: s.taxPercent),
                ),
                field(_currency, s.currencyLabel),
              ] else
                Row(
                  children: [
                    Expanded(
                        child: Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child:
                          NumberField(controller: _tax, label: s.taxPercent),
                    )),
                    const SizedBox(width: 12),
                    Expanded(child: field(_currency, s.currencyLabel)),
                  ],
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
                label: Text(s.testPrint,
                    maxLines: 1, overflow: TextOverflow.ellipsis),
                style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48)),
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
                    if (context.mounted) showSnack(context, s.printFailed);
                  }
                },
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                icon: const Icon(Icons.save_outlined),
                label: Text(s.save,
                    maxLines: 1, overflow: TextOverflow.ellipsis),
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
                  label: Text(s.myanmar,
                      maxLines: 1, overflow: TextOverflow.ellipsis)),
              ButtonSegment(
                  value: 'en',
                  label: Text(s.english,
                      maxLines: 1, overflow: TextOverflow.ellipsis)),
            ],
            selected: {state.settings.language},
            onSelectionChanged: (v) async {
              await state
                  .updateSettings(state.settings.copyWith(language: v.first));
              if (mounted) _fillFrom(state);
            },
            ),
          ),
        ),
        if (state.isOwner)
          SectionCard(
            title: s.staff,
            icon: Icons.badge_outlined,
            trailing: IconButton(
              icon: const Icon(Icons.person_add_outlined),
              onPressed: () => _staffForm(state, null),
            ),
            child: _staff.isEmpty
                ? Text(s.noData)
                : Column(
                    children: _staff
                        .map((member) => ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: const Icon(Icons.person_outline),
                              title: Text(member.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis),
                              subtitle: Text(member.role.label(s.en),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis),
                              trailing: const Icon(Icons.edit_outlined),
                              onTap: () => _staffForm(state, member),
                            ))
                        .toList(),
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
                          : fmtDateTime(DateTime.tryParse(
                                  state.settings.lastBackupAt!) ??
                              DateTime.now()),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.end),
                ),
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                icon: const Icon(Icons.upload_file_outlined),
                label: Text(s.backupExport,
                    maxLines: 1, overflow: TextOverflow.ellipsis),
                onPressed: () async {
                  final path =
                      await BackupService.exportDatabase(state.dbPath);
                  if (path == null || !context.mounted) return;
                  await state.updateSettings(state.settings.copyWith(
                      lastBackupAt: DateTime.now().toIso8601String()));
                  if (context.mounted) showSnack(context, s.backupDone);
                },
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                icon: const Icon(Icons.file_download_outlined),
                label: Text(s.backupRestore,
                    maxLines: 1, overflow: TextOverflow.ellipsis),
                onPressed: () async {
                  final ok = await confirmDialog(context,
                      s: s,
                      title: s.backupRestore,
                      message: s.restoreWarning,
                      destructive: true);
                  if (!ok || !context.mounted) return;
                  try {
                    final restored = await state.restoreBackup();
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
                  label: Text(s.clearSampleData,
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                  onPressed: () async {
                    final ok = await confirmDialog(context,
                        s: s,
                        title: s.clearSampleData,
                        message: s.deleteConfirm,
                        destructive: true);
                    if (!ok || !context.mounted) return;
                    await state.repo.clearSampleData(actor: state.actor);
                    state.bump();
                  },
                ),
              ],
            ),
          ),
        SectionCard(
          title: s.licence,
          icon: Icons.verified_outlined,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(s.licenceNote),
              const SizedBox(height: 12),
              TextField(
                controller: _licence,
                decoration: InputDecoration(
                  labelText: s.licenceKey,
                  hintText: 'MMSHOP-XXXX-XXXX-XXXX',
                ),
                onChanged: (_) => setState(() {}),
              ),
              if (licence.isNotEmpty) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    Icon(
                      isValidLicenceFormat(licence)
                          ? Icons.check_circle_outline
                          : Icons.error_outline,
                      color: isValidLicenceFormat(licence)
                          ? Colors.green
                          : Theme.of(context).colorScheme.error,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(isValidLicenceFormat(licence)
                          ? s.licenceValid
                          : s.licenceInvalid),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              FilledButton.icon(
                icon: const Icon(Icons.save_outlined),
                label: Text(s.save,
                    maxLines: 1, overflow: TextOverflow.ellipsis),
                onPressed: () async {
                  await state.updateSettings(
                      state.settings.copyWith(licenceKey: licence));
                  if (mounted) showSnack(context, s.saved);
                },
              ),
            ],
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
                        .map((entry) => ListTile(
                              contentPadding: EdgeInsets.zero,
                              dense: true,
                              title: Text(entry.action,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis),
                              subtitle: Text(
                                  '${entry.detail}\n${entry.actor} · ${fmtDateTime(entry.createdAt)}',
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis),
                              isThreeLine: true,
                            ))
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
              InfoRow(label: s.version, value: const Text('1.1.0')),
              Text(s.offlineNote),
            ],
          ),
        ),
      ],
        ),
      ),
    );
  }
}
