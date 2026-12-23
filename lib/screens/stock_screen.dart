import 'package:flutter/material.dart';

import '../domain/money.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import '../widgets/common.dart';

class _StockData {
  final List<Product> lowStock;
  final List<Product> expiring;
  final List<StockMovement> movements;
  final List<Purchase> purchases;
  final List<Product> products;
  final List<Supplier> suppliers;
  const _StockData(this.lowStock, this.expiring, this.movements,
      this.purchases, this.products, this.suppliers);
}

class _PurchaseRow {
  Product? product;
  final qty = TextEditingController();
  final cost = TextEditingController();
  void dispose() {
    qty.dispose();
    cost.dispose();
  }
}

class StockScreen extends StatefulWidget {
  const StockScreen({super.key});

  @override
  State<StockScreen> createState() => _StockScreenState();
}

class _StockScreenState extends State<StockScreen> {
  Future<_StockData>? _future;
  int _seenRevision = -1;

  Future<_StockData> _load(AppState state) async {
    final r = await Future.wait<dynamic>([
      state.repo.lowStock(),
      state.repo.expiringSoon(30),
      state.repo.movements(limit: 100),
      state.repo.listPurchases(limit: 50),
      state.repo.listProducts(),
      state.repo.listSuppliers(),
    ]);
    return _StockData(
      r[0] as List<Product>,
      r[1] as List<Product>,
      r[2] as List<StockMovement>,
      r[3] as List<Purchase>,
      r[4] as List<Product>,
      r[5] as List<Supplier>,
    );
  }

  Future<void> _adjust(AppState state, List<Product> products,
      [Product? preset]) async {
    final s = state.s;
    Product? product = preset;
    final delta = TextEditingController();
    final reason = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(s.adjustStock),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<Product>(
                  initialValue: product,
                  decoration: InputDecoration(labelText: s.products),
                  items: products
                      .map((p) => DropdownMenuItem(
                          value: p,
                          child: Text(
                              '${p.name} (${formatQty(p.stockBaseQty)} ${p.baseUnit})')))
                      .toList(),
                  onChanged: (v) => setLocal(() => product = v),
                ),
                const SizedBox(height: 12),
                NumberField(controller: delta, label: s.deltaQty, signed: true),
                const SizedBox(height: 12),
                TextField(
                  controller: reason,
                  decoration: InputDecoration(labelText: s.reason),
                ),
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
      ),
    );
    if (ok != true || !mounted) return;
    final amount = int.tryParse(delta.text.trim());
    if (product == null || amount == null || amount == 0) {
      showSnack(context, s.invalidNumber);
      return;
    }
    await state.repo.adjustStock(
      productId: product!.id ?? 0,
      deltaBaseQty: amount,
      reason: reason.text.trim(),
      actor: state.actor,
    );
    state.bump();
  }

  Future<void> _purchaseIn(AppState state, _StockData data) async {
    final s = state.s;
    Supplier? supplier;
    final rows = <_PurchaseRow>[_PurchaseRow()];
    final paid = TextEditingController();
    final note = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          var total = 0;
          for (final row in rows) {
            total += (int.tryParse(row.qty.text.trim()) ?? 0) *
                (parseMmk(row.cost.text) ?? 0);
          }
          return AlertDialog(
            title: Text(s.purchaseIn),
            content: SizedBox(
              width: 560,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DropdownButtonFormField<Supplier?>(
                      initialValue: supplier,
                      decoration: InputDecoration(labelText: s.supplier),
                      items: [
                        DropdownMenuItem<Supplier?>(
                            value: null, child: Text(s.noData)),
                        for (final sup in data.suppliers)
                          DropdownMenuItem<Supplier?>(
                              value: sup, child: Text(sup.name)),
                      ],
                      onChanged: (v) => setLocal(() => supplier = v),
                    ),
                    const SizedBox(height: 12),
                    for (var i = 0; i < rows.length; i++) ...[
                      DropdownButtonFormField<Product>(
                        initialValue: rows[i].product,
                        decoration: InputDecoration(labelText: s.products),
                        items: data.products
                            .map((p) => DropdownMenuItem(
                                value: p, child: Text(p.name)))
                            .toList(),
                        onChanged: (v) => setLocal(() {
                          rows[i].product = v;
                          if (v != null && rows[i].cost.text.isEmpty) {
                            rows[i].cost.text = '${v.costPrice}';
                          }
                        }),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: NumberField(
                              controller: rows[i].qty,
                              label:
                                  '${s.qty} (${rows[i].product?.baseUnit ?? s.baseUnit})',
                              onChanged: (_) => setLocal(() {}),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: NumberField(
                              controller: rows[i].cost,
                              label: s.costPrice,
                              onChanged: (_) => setLocal(() {}),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline),
                            onPressed: rows.length == 1
                                ? null
                                : () => setLocal(
                                    () => rows.removeAt(i).dispose()),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                    ],
                    OutlinedButton.icon(
                      icon: const Icon(Icons.add),
                      label: Text(s.add),
                      onPressed: () => setLocal(() => rows.add(_PurchaseRow())),
                    ),
                    const SizedBox(height: 12),
                    InfoRow(
                        label: s.total,
                        bold: true,
                        value: MoneyText(total,
                            label: state.settings.currencyLabel)),
                    NumberField(controller: paid, label: s.paid),
                    const SizedBox(height: 12),
                    TextField(
                      controller: note,
                      decoration: InputDecoration(labelText: s.note),
                    ),
                    if (supplier != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                            '${s.remainingCredit}: ${formatMmk(total - (parseMmk(paid.text) ?? 0), state.settings.currencyLabel)}'),
                      ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: Text(s.cancel)),
              FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: Text(s.save)),
            ],
          );
        },
      ),
    );
    if (ok != true || !mounted) {
      for (final r in rows) {
        r.dispose();
      }
      return;
    }
    final items = <PurchaseLine>[];
    for (final row in rows) {
      final qty = int.tryParse(row.qty.text.trim()) ?? 0;
      if (row.product != null && qty > 0) {
        items.add(PurchaseLine(
          product: row.product!,
          qtyBase: qty,
          unitCost: parseMmk(row.cost.text) ?? 0,
        ));
      }
      row.dispose();
    }
    if (items.isEmpty) {
      showSnack(context, s.noData);
      return;
    }
    try {
      await state.repo.recordPurchase(
        supplierId: supplier?.id,
        items: items,
        paidAmount: parseMmk(paid.text) ?? 0,
        actor: state.actor,
        note: note.text.trim(),
      );
      state.bump();
      if (mounted) showSnack(context, s.saved);
    } catch (e) {
      if (mounted) showSnack(context, '${s.error}: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = state.s;
    if (_future == null || _seenRevision != state.revision) {
      _seenRevision = state.revision;
      _future = _load(state);
    }
    return FutureBuilder<_StockData>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) {
          return ErrorRetry(
              s: s,
              error: snap.error!,
              onRetry: () => setState(() => _future = _load(state)));
        }
        final data = snap.data!;
        return RefreshIndicator(
          onRefresh: () async => setState(() => _future = _load(state)),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  FilledButton.icon(
                    icon: const Icon(Icons.move_to_inbox_outlined),
                    label: Text(s.purchaseIn),
                    onPressed: () => _purchaseIn(state, data),
                  ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.tune_outlined),
                    label: Text(s.adjustStock),
                    onPressed: () => _adjust(state, data.products),
                  ),
                ],
              ),
              SectionCard(
                title: s.lowStock,
                icon: Icons.warning_amber_outlined,
                child: data.lowStock.isEmpty
                    ? Text(s.noData)
                    : Column(
                        children: data.lowStock
                            .map((p) => ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: Text(p.name),
                                  subtitle: Text(
                                      '${formatQty(p.stockBaseQty)} ${p.baseUnit}'),
                                  trailing: IconButton(
                                    tooltip: s.adjustStock,
                                    icon: const Icon(Icons.tune_outlined),
                                    onPressed: () =>
                                        _adjust(state, data.products, p),
                                  ),
                                ))
                            .toList(),
                      ),
              ),
              SectionCard(
                title: s.expiring,
                icon: Icons.schedule_outlined,
                child: data.expiring.isEmpty
                    ? Text(s.noData)
                    : Column(
                        children: data.expiring
                            .map((p) => ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: Text(p.name),
                                  subtitle: Text(
                                      '${s.expiryDate}: ${p.expiryDate ?? '-'} · ${formatQty(p.stockBaseQty)} ${p.baseUnit}'),
                                ))
                            .toList(),
                      ),
              ),
              SectionCard(
                title: s.purchases,
                icon: Icons.local_shipping_outlined,
                child: data.purchases.isEmpty
                    ? Text(s.noData)
                    : Column(
                        children: data.purchases
                            .map((p) => ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: Text(p.supplierName.isEmpty
                                      ? s.supplier
                                      : p.supplierName),
                                  subtitle: Text(
                                      '${fmtDateTime(p.createdAt)} · ${s.paid}: ${formatMmk(p.paidAmount, state.settings.currencyLabel)}'),
                                  trailing: MoneyText(p.total,
                                      label: state.settings.currencyLabel),
                                ))
                            .toList(),
                      ),
              ),
              SectionCard(
                title: s.movements,
                icon: Icons.swap_vert_outlined,
                child: data.movements.isEmpty
                    ? Text(s.noData)
                    : Column(
                        children: data.movements
                            .map((m) => ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  leading: Icon(
                                    m.deltaBaseQty >= 0
                                        ? Icons.arrow_downward
                                        : Icons.arrow_upward,
                                    color: m.deltaBaseQty >= 0
                                        ? Colors.green
                                        : Theme.of(context)
                                            .colorScheme
                                            .error,
                                  ),
                                  title: Text(m.productName),
                                  subtitle: Text(
                                      '${m.reason} · ${m.actor} · ${fmtDateTime(m.createdAt)}'),
                                  trailing: Text(
                                      '${m.deltaBaseQty >= 0 ? '+' : ''}${formatQty(m.deltaBaseQty)}'),
                                ))
                            .toList(),
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}
