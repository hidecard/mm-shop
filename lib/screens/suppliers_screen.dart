import 'package:flutter/material.dart';

import '../domain/credit.dart';
import '../domain/money.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import '../widgets/common.dart';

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
        title: Text(existing == null ? s.addSupplier : s.edit),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                  controller: name,
                  decoration: InputDecoration(labelText: s.name)),
              const SizedBox(height: 12),
              TextField(
                  controller: phone,
                  keyboardType: TextInputType.phone,
                  decoration: InputDecoration(labelText: s.phone)),
              const SizedBox(height: 12),
              TextField(
                  controller: address,
                  decoration: InputDecoration(labelText: s.address)),
            ],
          ),
        ),
        actions: [
          if (existing != null && state.isOwner)
            TextButton(
              onPressed: () async {
                final yes = await confirmDialog(ctx,
                    s: s, title: s.deleteConfirm, destructive: true);
                if (!yes) return;
                await state.repo
                    .deleteSupplier(existing.id ?? 0, actor: state.actor);
                if (ctx.mounted) Navigator.pop(ctx, true);
              },
              child: Text(s.delete),
            ),
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(s.cancel)),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true), child: Text(s.save)),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    if (name.text.trim().isEmpty) {
      showSnack(context, '${s.name}: ${s.required}');
      return;
    }
    await state.repo.saveSupplier(Supplier(
      id: existing?.id,
      name: name.text.trim(),
      phone: phone.text.trim(),
      address: address.text.trim(),
      balance: existing?.balance ?? 0,
      isSample: existing?.isSample ?? false,
    ));
    state.bump();
  }

  Future<void> _pay(AppState state, Supplier supplier) async {
    final s = state.s;
    final amount = TextEditingController();
    final note = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.paySupplier),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                  '${supplier.name} · ${s.owed}: ${formatMmk(supplier.balance, state.settings.currencyLabel)}'),
              const SizedBox(height: 12),
              NumberField(controller: amount, label: s.amount),
              const SizedBox(height: 12),
              TextField(
                  controller: note,
                  decoration: InputDecoration(labelText: s.note)),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(s.cancel)),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(s.confirm)),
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
        title: Text(supplier.name),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (supplier.phone.isNotEmpty)
                  ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.phone_outlined),
                      title: Text(supplier.phone)),
                if (supplier.address.isNotEmpty)
                  ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.place_outlined),
                      title: Text(supplier.address)),
                InfoRow(
                    label: s.owed,
                    bold: true,
                    value: MoneyText(balance,
                        label: state.settings.currencyLabel)),
                const Divider(),
                Text(s.ledger, style: Theme.of(ctx).textTheme.titleMedium),
                if (entries.isEmpty) Text(s.noData),
                for (final e in entries)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(e.note.isEmpty
                        ? (e.amount >= 0 ? s.purchaseIn : s.paySupplier)
                        : e.note),
                    subtitle: Text('${fmtDateTime(e.createdAt)} · ${e.actor}'),
                    trailing: MoneyText(e.amount,
                        label: state.settings.currencyLabel),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: Text(s.close)),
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
    if (_seenRevision != state.revision) {
      _seenRevision = state.revision;
      WidgetsBinding.instance
          .addPostFrameCallback((_) => mounted ? _load(state) : null);
    }
    final query = _search.text.trim().toLowerCase();
    final visible = _suppliers
        .where((sup) =>
            query.isEmpty ||
            sup.name.toLowerCase().contains(query) ||
            sup.phone.contains(query))
        .toList();
    return Scaffold(
      appBar: AppBar(title: Text(s.suppliers)),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add),
        label: Text(s.addSupplier),
        onPressed: () => _form(state, null),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              controller: _search,
              decoration: InputDecoration(
                  labelText: s.searchHint,
                  prefixIcon: const Icon(Icons.search)),
              onChanged: (_) => setState(() {}),
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? ErrorRetry(
                        s: s, error: _error!, onRetry: () => _load(state))
                    : visible.isEmpty
                        ? EmptyState(
                            icon: Icons.local_shipping_outlined,
                            message: s.noData,
                            actionLabel: s.addSupplier,
                            onAction: () => _form(state, null))
                        : RefreshIndicator(
                            onRefresh: () => _load(state),
                            child: ListView.builder(
                              itemCount: visible.length,
                              itemBuilder: (context, i) {
                                final sup = visible[i];
                                return ListTile(
                                  leading: const Icon(
                                      Icons.local_shipping_outlined),
                                  title: Row(
                                    children: [
                                      Flexible(child: Text(sup.name)),
                                      if (sup.isSample) ...[
                                        const SizedBox(width: 8),
                                        Chip(label: Text(s.sample)),
                                      ],
                                    ],
                                  ),
                                  subtitle: Text(sup.phone),
                                  trailing: MoneyText(sup.balance,
                                      label: state.settings.currencyLabel,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.bold)),
                                  onTap: () => _detail(state, sup),
                                );
                              },
                            ),
                          ),
          ),
        ],
      ),
    );
  }
}
