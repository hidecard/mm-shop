import 'package:flutter/material.dart';

import '../domain/credit.dart';
import '../domain/money.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import '../widgets/common.dart';

/// Small inset on compact screens so dialogs stay usable at 320dp
/// (the default 40dp inset leaves only ~192dp of content there).
EdgeInsets _dialogInset(BuildContext context) =>
    MediaQuery.sizeOf(context).width < 400
    ? const EdgeInsets.symmetric(horizontal: 12, vertical: 24)
    : const EdgeInsets.symmetric(horizontal: 40, vertical: 24);

/// Caps a trailing amount so a long MMK value can never push the
/// title out of the row; it scales down instead of overflowing.
Widget _moneyCap(Widget child, [double maxWidth = 140]) => ConstrainedBox(
  constraints: BoxConstraints(maxWidth: maxWidth),
  child: FittedBox(
    fit: BoxFit.scaleDown,
    alignment: Alignment.centerRight,
    child: child,
  ),
);

/// Supplier list + ledger. Reached from Settings / More.
class SuppliersScreen extends StatefulWidget {
  const SuppliersScreen({super.key});

  @override
  State<SuppliersScreen> createState() => _SuppliersScreenState();
}

class _SuppliersScreenState extends State<SuppliersScreen> {
  final _search = TextEditingController();
  List<Supplier> _suppliers = [];
  bool _loading = true;
  Object? _error;
  int _seenRevision = -1;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load(AppState state) async {
    try {
      final suppliers = await state.repo.listSuppliers();
      if (!mounted) return;
      setState(() {
        _suppliers = suppliers;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = e;
        });
      }
    }
  }

  Future<void> _form(AppState state, Supplier? existing) async {
    final s = state.s;
    final name = TextEditingController(text: existing?.name ?? '');
    final phone = TextEditingController(text: existing?.phone ?? '');
    final address = TextEditingController(text: existing?.address ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        insetPadding: _dialogInset(ctx),
        title: Text(existing == null ? s.addSupplier : s.edit),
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
                TextField(
                  controller: phone,
                  keyboardType: TextInputType.phone,
                  decoration: InputDecoration(labelText: s.phone),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: address,
                  decoration: InputDecoration(labelText: s.address),
                ),
              ],
            ),
          ),
        ),
        actions: [
          if (existing != null && state.isOwner)
            TextButton(
              onPressed: () async {
                final yes = await confirmDialog(
                  ctx,
                  s: s,
                  title: s.deleteConfirm,
                  destructive: true,
                );
                if (!yes) return;
                await state.repo.deleteSupplier(
                  existing.id ?? 0,
                  actor: state.actor,
                );
                if (ctx.mounted) Navigator.pop(ctx, true);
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
    );
    if (ok != true || !mounted) return;
    if (name.text.trim().isEmpty) {
      showSnack(context, '${s.name}: ${s.required}');
      return;
    }
    await state.repo.saveSupplier(
      Supplier(
        id: existing?.id,
        name: name.text.trim(),
        phone: phone.text.trim(),
        address: address.text.trim(),
        balance: existing?.balance ?? 0,
        isSample: existing?.isSample ?? false,
      ),
    );
    state.bump();
  }

  Future<void> _pay(AppState state, Supplier supplier) async {
    final s = state.s;
    final amount = TextEditingController();
    final note = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        insetPadding: _dialogInset(ctx),
        title: Text(s.paySupplier),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${supplier.name} · ${s.owed}: ${formatMmk(supplier.balance, state.settings.currencyLabel)}',
                ),
                const SizedBox(height: 12),
                NumberField(controller: amount, label: s.amount),
                const SizedBox(height: 12),
                TextField(
                  controller: note,
                  decoration: InputDecoration(labelText: s.note),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(s.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(s.confirm),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final value = parseMmk(amount.text);
    if (value == null || value <= 0) {
      showSnack(context, s.invalidNumber);
      return;
    }
    await state.repo.addSupplierEntry(
      supplierId: supplier.id ?? 0,
      amount: -value,
      note: note.text.trim(),
      actor: state.actor,
    );
    state.bump();
  }

  Future<void> _detail(AppState state, Supplier supplier) async {
    final s = state.s;
    final entries = await state.repo.supplierEntries(supplier.id ?? 0);
    if (!mounted) return;
    final balance = creditBalance(entries.map((e) => e.amount));
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        insetPadding: _dialogInset(ctx),
        title: Text(
          supplier.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (supplier.phone.isNotEmpty)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.phone_outlined),
                    title: Text(
                      supplier.phone,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                if (supplier.address.isNotEmpty)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.place_outlined),
                    title: Text(
                      supplier.address,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                InfoRow(
                  label: s.owed,
                  bold: true,
                  value: _moneyCap(
                    MoneyText(balance, label: state.settings.currencyLabel),
                  ),
                ),
                const Divider(),
                Text(s.ledger, style: Theme.of(ctx).textTheme.titleMedium),
                if (entries.isEmpty) Text(s.noData),
                for (final e in entries)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      e.note.isEmpty
                          ? (e.amount >= 0 ? s.purchaseIn : s.paySupplier)
                          : e.note,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      '${fmtDateTime(e.createdAt)} · ${e.actor}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: _moneyCap(
                      MoneyText(e.amount, label: state.settings.currencyLabel),
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(s.close)),
          OutlinedButton(
            onPressed: () {
              Navigator.pop(ctx);
              _form(state, supplier);
            },
            child: Text(s.edit),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              _pay(state, supplier);
            },
            child: Text(s.paySupplier),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = state.s;
    if (!state.isOwner) return OwnerOnlyPage(title: s.suppliers, s: s);
    if (_seenRevision != state.revision) {
      _seenRevision = state.revision;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => mounted ? _load(state) : null,
      );
    }
    final query = _search.text.trim().toLowerCase();
    final visible = _suppliers
        .where(
          (sup) =>
              query.isEmpty ||
              sup.name.toLowerCase().contains(query) ||
              sup.phone.contains(query),
        )
        .toList();
    return Scaffold(
      appBar: AppBar(
        title: Text(s.suppliers, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add),
        label: Text(
          s.addSupplier,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        onPressed: () => _form(state, null),
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1000),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: TextField(
                  controller: _search,
                  decoration: InputDecoration(
                    labelText: s.searchHint,
                    prefixIcon: const Icon(Icons.search),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _error != null
                    ? ErrorRetry(
                        s: s,
                        error: _error!,
                        onRetry: () => _load(state),
                      )
                    : visible.isEmpty
                    ? EmptyState(
                        icon: Icons.local_shipping_outlined,
                        message: s.noData,
                        actionLabel: s.addSupplier,
                        onAction: () => _form(state, null),
                      )
                    : RefreshIndicator(
                        onRefresh: () => _load(state),
                        child: ListView.builder(
                          itemCount: visible.length,
                          itemBuilder: (context, i) {
                            final sup = visible[i];
                            return ListTile(
                              leading: const Icon(
                                Icons.local_shipping_outlined,
                              ),
                              title: Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      sup.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  if (sup.isSample) ...[
                                    const SizedBox(width: 8),
                                    SampleBadge(s.sample),
                                  ],
                                ],
                              ),
                              subtitle: Text(
                                sup.phone,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              trailing: _moneyCap(
                                MoneyText(
                                  sup.balance,
                                  label: state.settings.currencyLabel,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              onTap: () => _detail(state, sup),
                            );
                          },
                        ),
                      ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${s.suppliers}: ${formatQty(visible.length)}',
                      ),
                    ),
                    _moneyCap(
                      MoneyText(
                        visible.fold(
                          0,
                          (sum, e) => sum + (e.balance > 0 ? e.balance : 0),
                        ),
                        label: state.settings.currencyLabel,
                      ),
                    ),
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
