import 'package:flutter/material.dart';

import '../domain/money.dart';
import '../models/models.dart';
import '../services/backup_service.dart';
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

class _StockData {
  final List<Product> lowStock;
  final List<Product> expiring;
  final List<StockMovement> movements;
  final List<Purchase> purchases;
  final List<Product> products;
  final List<Supplier> suppliers;
  final List<ReorderItem> reorder;
  const _StockData(
    this.lowStock,
    this.expiring,
    this.movements,
    this.purchases,
    this.products,
    this.suppliers,
    this.reorder,
  );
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
      state.repo.reorderList(),
    ]);
    return _StockData(
      r[0] as List<Product>,
      r[1] as List<Product>,
      r[2] as List<StockMovement>,
      r[3] as List<Purchase>,
      r[4] as List<Product>,
      r[5] as List<Supplier>,
      r[6] as List<ReorderItem>,
    );
  }

  Future<void> _adjust(
    AppState state,
    List<Product> products, [
    Product? preset,
  ]) async {
    final s = state.s;
    Product? product = preset;
    final delta = TextEditingController();
    final reason = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          insetPadding: _dialogInset(ctx),
          title: Text(s.adjustStock),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<Product>(
                    isExpanded: true,
                    initialValue: product,
                    decoration: InputDecoration(labelText: s.products),
                    items: products
                        .map(
                          (p) => DropdownMenuItem(
                            value: p,
                            child: Text(
                              '${p.name} (${formatQty(p.stockBaseQty)} ${p.baseUnit})',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (v) => setLocal(() => product = v),
                  ),
                  const SizedBox(height: 12),
                  NumberField(
                    controller: delta,
                    label: s.deltaQty,
                    signed: true,
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: reason,
                    decoration: InputDecoration(labelText: s.reason),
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
            total +=
                (int.tryParse(row.qty.text.trim()) ?? 0) *
                (parseMmk(row.cost.text) ?? 0);
          }
          return AlertDialog(
            insetPadding: _dialogInset(ctx),
            title: Text(s.purchaseIn),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DropdownButtonFormField<Supplier?>(
                      isExpanded: true,
                      initialValue: supplier,
                      decoration: InputDecoration(labelText: s.supplier),
                      items: [
                        DropdownMenuItem<Supplier?>(
                          value: null,
                          child: Text(
                            s.noData,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        for (final sup in data.suppliers)
                          DropdownMenuItem<Supplier?>(
                            value: sup,
                            child: Text(
                              sup.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (v) => setLocal(() => supplier = v),
                    ),
                    const SizedBox(height: 12),
                    for (var i = 0; i < rows.length; i++) ...[
                      DropdownButtonFormField<Product>(
                        isExpanded: true,
                        initialValue: rows[i].product,
                        decoration: InputDecoration(labelText: s.products),
                        items: data.products
                            .map(
                              (p) => DropdownMenuItem(
                                value: p,
                                child: Text(
                                  p.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (v) => setLocal(() {
                          rows[i].product = v;
                          if (v != null && rows[i].cost.text.isEmpty) {
                            rows[i].cost.text = '${v.costPrice}';
                          }
                        }),
                      ),
                      const SizedBox(height: 8),
                      // Qty + cost + delete in one row leaves each field
                      // ~95dp at 320dp; stack them on compact widths.
                      if (MediaQuery.sizeOf(ctx).width < 420) ...[
                        NumberField(
                          controller: rows[i].qty,
                          label:
                              '${s.qty} (${rows[i].product?.baseUnit ?? s.baseUnit})',
                          onChanged: (_) => setLocal(() {}),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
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
                                      () => rows.removeAt(i).dispose(),
                                    ),
                            ),
                          ],
                        ),
                      ] else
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
                                      () => rows.removeAt(i).dispose(),
                                    ),
                            ),
                          ],
                        ),
                      const SizedBox(height: 12),
                    ],
                    OutlinedButton.icon(
                      icon: const Icon(Icons.add),
                      label: Text(
                        s.add,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onPressed: () => setLocal(() => rows.add(_PurchaseRow())),
                    ),
                    const SizedBox(height: 12),
                    InfoRow(
                      label: s.total,
                      bold: true,
                      value: _moneyCap(
                        MoneyText(total, label: state.settings.currencyLabel),
                      ),
                    ),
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
                          '${s.remainingCredit}: ${formatMmk(total - (parseMmk(paid.text) ?? 0), state.settings.currencyLabel)}',
                        ),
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
                child: Text(s.save),
              ),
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
        items.add(
          PurchaseLine(
            product: row.product!,
            qtyBase: qty,
            unitCost: parseMmk(row.cost.text) ?? 0,
          ),
        );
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

  Future<void> _exportReorder(AppState state, List<ReorderItem> items) async {
    String cell(String value) => '"${value.replaceAll('"', '""')}"';
    final buffer = StringBuffer('name,stock,suggested\n');
    for (final item in items) {
      buffer.writeln(
        '${cell(item.product.name)},${item.product.stockBaseQty},${item.suggestedQty}',
      );
    }
    final path = await BackupService.exportTextFile(
      suggestedName: 'reorder.csv',
      content: buffer.toString(),
    );
    if (mounted && path != null) showSnack(context, state.s.saved);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = state.s;
    if (_future == null || _seenRevision != state.revision) {
      _seenRevision = state.revision;
      _future = _load(state);
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(s.stock, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      body: FutureBuilder<_StockData>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return ErrorRetry(
              s: s,
              error: snap.error!,
              onRetry: () => setState(() => _future = _load(state)),
            );
          }
          final data = snap.data!;
          return Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: RefreshIndicator(
                onRefresh: () async => setState(() => _future = _load(state)),
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (state.isOwner)
                      Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          FilledButton.icon(
                            icon: const Icon(Icons.move_to_inbox_outlined),
                            label: Text(
                              s.purchaseIn,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            onPressed: () => _purchaseIn(state, data),
                          ),
                          OutlinedButton.icon(
                            icon: const Icon(Icons.tune_outlined),
                            label: Text(
                              s.adjustStock,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            onPressed: () => _adjust(state, data.products),
                          ),
                          OutlinedButton.icon(
                            icon: const Icon(Icons.fact_check_outlined),
                            label: Text(
                              s.stocktake,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) =>
                                    _StocktakeScreen(products: data.products),
                              ),
                            ),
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
                                  .map(
                                    (p) => ListTile(
                                      contentPadding: EdgeInsets.zero,
                                      title: Text(
                                        p.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      subtitle: Text(
                                        '${formatQty(p.stockBaseQty)} ${p.baseUnit}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      trailing: state.isOwner
                                          ? IconButton(
                                              tooltip: s.adjustStock,
                                              icon: const Icon(
                                                Icons.tune_outlined,
                                              ),
                                              onPressed: () => _adjust(
                                                state,
                                                data.products,
                                                p,
                                              ),
                                            )
                                          : null,
                                    ),
                                  )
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
                                  .map(
                                    (p) => ListTile(
                                      contentPadding: EdgeInsets.zero,
                                      title: Text(
                                        p.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      subtitle: Text(
                                        '${s.expiryDate}: ${p.expiryDate ?? '-'} · ${formatQty(p.stockBaseQty)} ${p.baseUnit}',
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  )
                                  .toList(),
                            ),
                    ),
                    SectionCard(
                      title: s.reorder,
                      icon: Icons.shopping_cart_checkout_outlined,
                      trailing: IconButton(
                        tooltip: s.exportCsv,
                        icon: const Icon(Icons.upload_file_outlined),
                        constraints: const BoxConstraints(
                          minWidth: 48,
                          minHeight: 48,
                        ),
                        onPressed: data.reorder.isEmpty
                            ? null
                            : () => _exportReorder(state, data.reorder),
                      ),
                      child: data.reorder.isEmpty
                          ? Text(s.noData)
                          : Column(
                              children: [
                                for (final item in data.reorder)
                                  ListTile(
                                    contentPadding: EdgeInsets.zero,
                                    leading: const Icon(
                                      Icons.inventory_2_outlined,
                                    ),
                                    title: Text(
                                      item.product.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    subtitle: Text(
                                      '${s.stockQty}: ${formatQty(item.product.stockBaseQty)} ${item.product.baseUnit}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    trailing: _moneyCap(
                                      Text(
                                        '${s.suggestedQty}: ${formatQty(item.suggestedQty)}',
                                        maxLines: 1,
                                        style: Theme.of(
                                          context,
                                        ).textTheme.titleMedium,
                                      ),
                                      130,
                                    ),
                                  ),
                              ],
                            ),
                    ),
                    if (state.isOwner)
                      SectionCard(
                        title: s.purchases,
                        icon: Icons.local_shipping_outlined,
                        child: data.purchases.isEmpty
                            ? Text(s.noData)
                            : Column(
                                children: data.purchases
                                    .map(
                                      (p) => ListTile(
                                        contentPadding: EdgeInsets.zero,
                                        title: Text(
                                          p.supplierName.isEmpty
                                              ? s.supplier
                                              : p.supplierName,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        subtitle: Text(
                                          '${fmtDateTime(p.createdAt)} · ${s.paid}: ${formatMmk(p.paidAmount, state.settings.currencyLabel)}',
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        trailing: _moneyCap(
                                          MoneyText(
                                            p.total,
                                            label: state.settings.currencyLabel,
                                          ),
                                        ),
                                      ),
                                    )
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
                                  .map(
                                    (m) => ListTile(
                                      contentPadding: EdgeInsets.zero,
                                      leading: Icon(
                                        m.deltaBaseQty >= 0
                                            ? Icons.arrow_downward
                                            : Icons.arrow_upward,
                                        color: m.deltaBaseQty >= 0
                                            ? Colors.green
                                            : Theme.of(
                                                context,
                                              ).colorScheme.error,
                                      ),
                                      title: Text(
                                        m.productName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      subtitle: Text(
                                        '${m.reason} · ${m.actor} · ${fmtDateTime(m.createdAt)}',
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      trailing: _moneyCap(
                                        Text(
                                          '${m.deltaBaseQty >= 0 ? '+' : ''}${formatQty(m.deltaBaseQty)}',
                                          maxLines: 1,
                                        ),
                                        90,
                                      ),
                                    ),
                                  )
                                  .toList(),
                            ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Full-screen stocktake: counted quantity per product, variance shown,
/// only changed entries are applied.
class _StocktakeScreen extends StatefulWidget {
  final List<Product> products;
  const _StocktakeScreen({required this.products});

  @override
  State<_StocktakeScreen> createState() => _StocktakeScreenState();
}

class _StocktakeScreenState extends State<_StocktakeScreen> {
  final Map<int, TextEditingController> _counted = {};
  bool _applying = false;

  @override
  void initState() {
    super.initState();
    for (final product in widget.products) {
      _counted[product.id ?? 0] = TextEditingController(
        text: '${product.stockBaseQty}',
      );
    }
  }

  @override
  void dispose() {
    for (final controller in _counted.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _apply(AppState state) async {
    final s = state.s;
    final changed = <int, int>{};
    for (final product in widget.products) {
      final id = product.id ?? 0;
      final counted = int.tryParse(_counted[id]?.text.trim() ?? '');
      if (counted == null || counted < 0) {
        showSnack(context, '${product.name}: ${s.invalidNumber}');
        return;
      }
      if (counted != product.stockBaseQty) changed[id] = counted;
    }
    if (changed.isEmpty) {
      showSnack(context, s.noData);
      return;
    }
    final ok = await confirmDialog(
      context,
      s: s,
      title: s.applyStocktake,
      message:
          '${s.variance}: ${formatQty(changed.length)}\n${s.stocktakeConfirm}',
    );
    if (!ok || !mounted) return;
    setState(() => _applying = true);
    try {
      final adjusted = await state.repo.applyStocktake(
        countedByProductId: changed,
        actor: state.actor,
      );
      state.bump();
      if (!mounted) return;
      showSnack(context, '${s.saved}: ${formatQty(adjusted)}');
      Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() => _applying = false);
        showSnack(context, '${s.error}: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = state.s;
    return Scaffold(
      appBar: AppBar(
        title: Text(s.stocktake, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      body: widget.products.isEmpty
          ? EmptyState(icon: Icons.fact_check_outlined, message: s.noData)
          : Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 900),
                child: ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: widget.products.length,
                  itemBuilder: (context, i) {
                    final product = widget.products[i];
                    final controller = _counted[product.id ?? 0]!;
                    final counted = int.tryParse(controller.text.trim());
                    final variance = counted == null
                        ? null
                        : counted - product.stockBaseQty;
                    return Card(
                      margin: const EdgeInsets.symmetric(vertical: 6),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              product.name,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            Text(
                              '${s.systemQty}: ${formatQty(product.stockBaseQty)} ${product.baseUnit}',
                            ),
                            const SizedBox(height: 8),
                            // Counted field + long variance label squeeze
                            // each other at 320dp; stack on compact widths.
                            if (MediaQuery.sizeOf(context).width < 420) ...[
                              NumberField(
                                controller: controller,
                                label: s.countedQty,
                                onChanged: (_) => setState(() {}),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                '${s.variance}: ${variance == null ? '-' : '${variance > 0 ? '+' : ''}${formatQty(variance)}'}',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: variance == null || variance == 0
                                      ? null
                                      : Theme.of(context).colorScheme.error,
                                ),
                              ),
                            ] else
                              Row(
                                children: [
                                  Expanded(
                                    child: NumberField(
                                      controller: controller,
                                      label: s.countedQty,
                                      onChanged: (_) => setState(() {}),
                                    ),
                                  ),
                                  const SizedBox(width: 16),
                                  Flexible(
                                    child: Text(
                                      '${s.variance}: ${variance == null ? '-' : '${variance > 0 ? '+' : ''}${formatQty(variance)}'}',
                                      textAlign: TextAlign.end,
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: variance == null || variance == 0
                                            ? null
                                            : Theme.of(
                                                context,
                                              ).colorScheme.error,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
      bottomNavigationBar: SafeArea(
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: FilledButton.icon(
                icon: _applying
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.fact_check_outlined),
                label: Text(
                  s.applyStocktake,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
                onPressed: _applying ? null : () => _apply(state),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
