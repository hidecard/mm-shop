import 'dart:io';

import 'package:flutter/material.dart';

import '../domain/money.dart';
import '../models/models.dart';
import '../services/backup_service.dart';
import '../services/csv_service.dart';
import '../services/label_service.dart';
import '../state/app_state.dart';
import '../widgets/common.dart';
import 'scanner_screen.dart';

/// Small inset on compact screens so dialogs stay usable at 320dp
/// (the default 40dp inset leaves only ~192dp of content there).
EdgeInsets _dialogInset(BuildContext context) =>
    MediaQuery.sizeOf(context).width < 400
    ? const EdgeInsets.symmetric(horizontal: 12, vertical: 24)
    : const EdgeInsets.symmetric(horizontal: 40, vertical: 24);

/// Caps a trailing amount so a long MMK value can never push the
/// title/column out of the row; it scales down instead of overflowing.
Widget _moneyCap(Widget child, [double maxWidth = 150]) => ConstrainedBox(
  constraints: BoxConstraints(maxWidth: maxWidth),
  child: FittedBox(
    fit: BoxFit.scaleDown,
    alignment: Alignment.centerRight,
    child: child,
  ),
);

class ProductsScreen extends StatefulWidget {
  const ProductsScreen({super.key});

  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> {
  final _search = TextEditingController();
  List<Product> _products = [];
  List<Category> _categories = [];
  int? _categoryId;
  bool _loading = true;
  bool _sortAz = true;
  Object? _error;
  int _seenRevision = -1;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load(AppState state) async {
    try {
      final results = await Future.wait<dynamic>([
        state.repo.listProducts(includeInactive: true),
        state.repo.listCategories(),
      ]);
      if (!mounted) return;
      setState(() {
        _products = results[0] as List<Product>;
        _categories = results[1] as List<Category>;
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

  Future<void> _exportCsv(AppState state) async {
    final map = await state.repo.allUnits();
    final path = await BackupService.exportTextFile(
      suggestedName: 'products.csv',
      content: productsToCsv(_products, map),
    );
    if (mounted && path != null) showSnack(context, state.s.saved);
  }

  Future<void> _importCsv(AppState state) async {
    final content = await BackupService.pickTextFileContent();
    if (content == null || !mounted) return;
    try {
      final parsed = parseProductsCsv(content);
      for (final p in parsed) {
        await state.repo.saveProduct(p, const [], actor: state.actor);
      }
      state.bump();
      if (mounted) showSnack(context, '${state.s.saved}: ${parsed.length}');
    } catch (e) {
      if (mounted) showSnack(context, '${state.s.error}: $e');
    }
  }

  Future<void> _bulkPrice(AppState state) async {
    final s = state.s;
    final percent = TextEditingController();
    int? categoryId;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          insetPadding: _dialogInset(ctx),
          title: Text(s.bulkPrice),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<int?>(
                    isExpanded: true,
                    initialValue: categoryId,
                    decoration: InputDecoration(labelText: s.category),
                    items: [
                      DropdownMenuItem<int?>(
                        value: null,
                        child: Text(
                          s.allCategories,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      for (final c in _categories)
                        DropdownMenuItem<int?>(
                          value: c.id,
                          child: Text(
                            c.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (v) => setLocal(() => categoryId = v),
                  ),
                  const SizedBox(height: 12),
                  NumberField(
                    controller: percent,
                    label: s.percentChange,
                    suffix: '%',
                    signed: true,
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
    final value = int.tryParse(percent.text.trim());
    if (value == null || value == 0) {
      showSnack(context, s.invalidNumber);
      return;
    }
    final confirmed = await confirmDialog(
      context,
      s: s,
      title: s.bulkPrice,
      message: '${value > 0 ? '+' : ''}$value%\n${s.bulkPriceConfirm}',
    );
    if (!confirmed || !mounted) return;
    try {
      final count = await state.repo.bulkAdjustPrices(
        categoryId: categoryId,
        percent: value,
        actor: state.actor,
      );
      state.bump();
      if (mounted) {
        showSnack(context, '${s.productsUpdated}: ${formatQty(count)}');
      }
    } catch (e) {
      if (mounted) showSnack(context, '${s.error}: $e');
    }
  }

  Future<void> _printLabels(AppState state, List<Product> visible) async {
    final s = state.s;
    final products = visible.where((p) => p.isActive).toList();
    if (products.isEmpty) {
      showSnack(context, s.noData);
      return;
    }
    try {
      await LabelService.printLabels(
        products: products,
        settings: state.settings,
        context: context,
      );
    } catch (e) {
      if (mounted) showSnack(context, '${s.printFailed}: $e');
    }
  }

  Future<void> _manageCategories(AppState state) async {
    final s = state.s;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          insetPadding: _dialogInset(ctx),
          title: Text(s.categories),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: _categories
                        .map(
                          (c) => ListTile(
                            title: Text(
                              c.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  icon: const Icon(Icons.edit_outlined),
                                  onPressed: () async {
                                    final name = await promptText(
                                      ctx,
                                      s: s,
                                      title: s.edit,
                                      initial: c.name,
                                      label: s.name,
                                    );
                                    if (name == null || name.isEmpty) return;
                                    await state.repo.saveCategory(
                                      Category(
                                        id: c.id,
                                        name: name,
                                        sortOrder: c.sortOrder,
                                      ),
                                    );
                                    await _load(state);
                                    setLocal(() {});
                                  },
                                ),
                                if (state.isOwner)
                                  IconButton(
                                    icon: const Icon(Icons.delete_outline),
                                    onPressed: () async {
                                      await state.repo.deleteCategory(
                                        c.id ?? 0,
                                      );
                                      await _load(state);
                                      setLocal(() {});
                                    },
                                  ),
                              ],
                            ),
                          ),
                        )
                        .toList(),
                  ),
                ),
                FilledButton.icon(
                  icon: const Icon(Icons.add),
                  label: Text(
                    s.addCategory,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onPressed: () async {
                    final name = await promptText(
                      ctx,
                      s: s,
                      title: s.addCategory,
                      label: s.name,
                    );
                    if (name == null || name.isEmpty) return;
                    await state.repo.saveCategory(
                      Category(name: name, sortOrder: _categories.length),
                    );
                    await _load(state);
                    setLocal(() {});
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(s.close),
            ),
          ],
        ),
      ),
    );
    state.bump();
  }

  bool _expirySoon(Product p) {
    final d = DateTime.tryParse(p.expiryDate ?? '');
    if (d == null) return false;
    return d.isBefore(DateTime.now().add(const Duration(days: 30)));
  }

  Widget _badge(BuildContext context, String text, Color bg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(
          context,
        ).textTheme.bodySmall?.copyWith(fontWeight: FontWeight.bold),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = state.s;
    if (_seenRevision != state.revision) {
      _seenRevision = state.revision;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => mounted ? _load(state) : null,
      );
    }
    final query = _search.text.trim().toLowerCase();
    final visible =
        _products.where((p) {
          if (_categoryId != null && p.categoryId != _categoryId) return false;
          if (query.isEmpty) return true;
          return p.name.toLowerCase().contains(query) ||
              p.nameEn.toLowerCase().contains(query) ||
              p.barcode.contains(query);
        }).toList()..sort(
          (a, b) => _sortAz
              ? a.name.toLowerCase().compareTo(b.name.toLowerCase())
              : b.name.toLowerCase().compareTo(a.name.toLowerCase()),
        );
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add),
        label: Text(s.addProduct, maxLines: 1, overflow: TextOverflow.ellipsis),
        onPressed: () => _openForm(state, null),
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1100),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final search = TextField(
                      controller: _search,
                      decoration: InputDecoration(
                        labelText: s.searchHint,
                        prefixIcon: const Icon(Icons.search),
                      ),
                      onChanged: (_) => setState(() {}),
                    );
                    // Up to five 48dp icon buttons beside the search field
                    // would leave it ~48dp wide on a 320dp phone, so on
                    // compact widths the actions move to their own row.
                    final actions = <Widget>[
                      IconButton(
                        tooltip: _sortAz ? s.sortAz : s.sortZa,
                        icon: Icon(_sortAz ? Icons.sort_by_alpha : Icons.sort),
                        constraints: const BoxConstraints(
                          minWidth: 48,
                          minHeight: 48,
                        ),
                        onPressed: () => setState(() => _sortAz = !_sortAz),
                      ),
                      if (state.settings.featureCategory)
                        IconButton(
                          tooltip: s.categories,
                          icon: const Icon(Icons.category_outlined),
                          constraints: const BoxConstraints(
                            minWidth: 48,
                            minHeight: 48,
                          ),
                          onPressed: () => _manageCategories(state),
                        ),
                      if (state.settings.featureLabel)
                        IconButton(
                          tooltip: s.printLabels,
                          icon: const Icon(Icons.label_outlined),
                          constraints: const BoxConstraints(
                            minWidth: 48,
                            minHeight: 48,
                          ),
                          onPressed: () => _printLabels(state, visible),
                        ),
                      if (state.isOwner)
                        IconButton(
                          tooltip: s.bulkPrice,
                          icon: const Icon(Icons.percent_outlined),
                          constraints: const BoxConstraints(
                            minWidth: 48,
                            minHeight: 48,
                          ),
                          onPressed: () => _bulkPrice(state),
                        ),
                      if (state.isOwner) ...[
                        IconButton(
                          tooltip: s.exportCsv,
                          icon: const Icon(Icons.upload_file_outlined),
                          constraints: const BoxConstraints(
                            minWidth: 48,
                            minHeight: 48,
                          ),
                          onPressed: () => _exportCsv(state),
                        ),
                        IconButton(
                          tooltip: s.importCsv,
                          icon: const Icon(Icons.file_download_outlined),
                          constraints: const BoxConstraints(
                            minWidth: 48,
                            minHeight: 48,
                          ),
                          onPressed: () => _importCsv(state),
                        ),
                      ],
                    ];
                    if (constraints.maxWidth < 560) {
                      return Column(
                        children: [
                          search,
                          Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: actions,
                          ),
                        ],
                      );
                    }
                    return Row(
                      children: [
                        Expanded(child: search),
                        ...actions,
                      ],
                    );
                  },
                ),
              ),
              if (state.settings.featureCategory)
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: Row(
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(s.allCategories),
                          selected: _categoryId == null,
                          onSelected: (_) => setState(() => _categoryId = null),
                        ),
                      ),
                      for (final c in _categories)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(
                              c.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            selected: _categoryId == c.id,
                            onSelected: (_) =>
                                setState(() => _categoryId = c.id),
                          ),
                        ),
                    ],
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
                        icon: Icons.inventory_2_outlined,
                        message: s.noData,
                        actionLabel: s.addProduct,
                        onAction: () => _openForm(state, null),
                      )
                    : RefreshIndicator(
                        onRefresh: () => _load(state),
                        child: ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                          itemCount: visible.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, i) {
                            final p = visible[i];
                            final low = p.stockBaseQty <= p.lowStockThreshold;
                            final scheme = Theme.of(context).colorScheme;
                            return Card(
                              child: InkWell(
                                borderRadius: BorderRadius.circular(16),
                                onTap: () => _openForm(state, p),
                                child: Padding(
                                  padding: const EdgeInsets.all(14),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.all(10),
                                        decoration: BoxDecoration(
                                          color: scheme.primaryContainer,
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                        ),
                                        child: Icon(
                                          p.isActive
                                              ? Icons.inventory_2_outlined
                                              : Icons.visibility_off_outlined,
                                          color: scheme.onPrimaryContainer,
                                        ),
                                      ),
                                      const SizedBox(width: 14),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Flexible(
                                                  child: Text(
                                                    p.name,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: Theme.of(context)
                                                        .textTheme
                                                        .titleMedium
                                                        ?.copyWith(
                                                          fontWeight:
                                                              FontWeight.bold,
                                                        ),
                                                  ),
                                                ),
                                                if (p.isSample) ...[
                                                  const SizedBox(width: 8),
                                                  SampleBadge(s.sample),
                                                ],
                                              ],
                                            ),
                                            const SizedBox(height: 4),
                                            Text(
                                              '${formatQty(p.stockBaseQty)} ${p.baseUnit} · ${s.atLeast} ${formatQty(p.lowStockThreshold)} ${p.baseUnit}'
                                              '${p.variantLabel.isEmpty ? '' : ' · ${p.variantLabel}'}'
                                              '${p.barcode.isEmpty ? '' : ' · ${p.barcode}'}',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: low
                                                    ? scheme.error
                                                    : scheme.onSurfaceVariant,
                                                fontWeight: low
                                                    ? FontWeight.bold
                                                    : FontWeight.normal,
                                              ),
                                            ),
                                            const SizedBox(height: 6),
                                            Wrap(
                                              spacing: 6,
                                              runSpacing: 6,
                                              children: [
                                                _badge(
                                                  context,
                                                  p.stockBaseQty <= 0
                                                      ? s.outOfStock
                                                      : low
                                                      ? s.lowStock
                                                      : s.inStock,
                                                  p.stockBaseQty <= 0
                                                      ? scheme.errorContainer
                                                      : low
                                                      ? scheme.tertiaryContainer
                                                      : scheme
                                                            .secondaryContainer,
                                                ),
                                                if (state
                                                        .settings
                                                        .featureExpiry &&
                                                    p.expiryDate != null)
                                                  _badge(
                                                    context,
                                                    '${s.expiryDate}: ${p.expiryDate}',
                                                    _expirySoon(p)
                                                        ? scheme.errorContainer
                                                        : scheme
                                                              .surfaceContainerHighest,
                                                  ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      _moneyCap(
                                        MoneyText(
                                          p.retailPrice,
                                          label: state.settings.currencyLabel,
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleMedium
                                              ?.copyWith(
                                                fontWeight: FontWeight.bold,
                                                color: scheme.primary,
                                              ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    '${s.products}: ${formatQty(visible.length)} ${s.itemCount}',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openForm(AppState state, Product? existing) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            ProductFormScreen(product: existing, categories: _categories),
      ),
    );
    if (saved == true) state.bump();
  }
}

class _UnitRow {
  final int? id;
  final TextEditingController name;
  final TextEditingController factor;
  final TextEditingController price;
  _UnitRow(this.id, String name, String factor, String price)
    : name = TextEditingController(text: name),
      factor = TextEditingController(text: factor),
      price = TextEditingController(text: price);
  void dispose() {
    name.dispose();
    factor.dispose();
    price.dispose();
  }
}

class ProductFormScreen extends StatefulWidget {
  final Product? product;
  final List<Category> categories;
  const ProductFormScreen({
    super.key,
    required this.product,
    required this.categories,
  });

  @override
  State<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _ProductFormScreenState extends State<ProductFormScreen> {
  late final TextEditingController _name;
  late final TextEditingController _nameEn;
  late final TextEditingController _barcode;
  late final TextEditingController _cost;
  late final TextEditingController _retail;
  late final TextEditingController _wholesale;
  late final TextEditingController _baseUnit;
  late final TextEditingController _stock;
  late final TextEditingController _threshold;
  late final TextEditingController _variant;
  int? _categoryId;
  String? _expiry;
  bool _active = true;
  final List<_UnitRow> _units = [];
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final p = widget.product;
    _name = TextEditingController(text: p?.name ?? '');
    _nameEn = TextEditingController(text: p?.nameEn ?? '');
    _barcode = TextEditingController(text: p?.barcode ?? '');
    _cost = TextEditingController(text: p == null ? '' : '${p.costPrice}');
    _retail = TextEditingController(text: p == null ? '' : '${p.retailPrice}');
    _wholesale = TextEditingController(
      text: p == null ? '' : '${p.wholesalePrice}',
    );
    _baseUnit = TextEditingController(text: p?.baseUnit ?? 'ခု');
    _stock = TextEditingController(text: p == null ? '0' : '${p.stockBaseQty}');
    _threshold = TextEditingController(
      text: p == null ? '5' : '${p.lowStockThreshold}',
    );
    _variant = TextEditingController(text: p?.variantLabel ?? '');
    _categoryId = p?.categoryId;
    _expiry = p?.expiryDate;
    _active = p?.isActive ?? true;
    if (p != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        final state = AppScope.of(context);
        final units = await state.repo.unitsFor(p.id ?? 0);
        if (!mounted) return;
        setState(() {
          for (final u in units) {
            _units.add(_UnitRow(u.id, u.name, '${u.factor}', '${u.price}'));
          }
        });
      });
    }
  }

  @override
  void dispose() {
    for (final c in [
      _name,
      _nameEn,
      _barcode,
      _cost,
      _retail,
      _wholesale,
      _baseUnit,
      _stock,
      _threshold,
      _variant,
    ]) {
      c.dispose();
    }
    for (final u in _units) {
      u.dispose();
    }
    super.dispose();
  }

  Future<void> _scanBarcode(AppState state) async {
    final s = state.s;
    if (!(Platform.isAndroid || Platform.isMacOS)) {
      showSnack(context, s.cameraNotAvailable);
      return;
    }
    final code = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const ScannerScreen()),
    );
    if (code != null && code.isNotEmpty && mounted) {
      setState(() => _barcode.text = code);
    }
  }

  Future<void> _save(AppState state) async {
    final s = state.s;
    if (_name.text.trim().isEmpty) {
      showSnack(context, '${s.name}: ${s.required}');
      return;
    }
    final retail = parseMmk(_retail.text);
    if (retail == null) {
      showSnack(context, '${s.retailPrice}: ${s.invalidNumber}');
      return;
    }
    setState(() => _saving = true);
    final existing = widget.product;
    final product = Product(
      id: existing?.id,
      name: _name.text.trim(),
      nameEn: _nameEn.text.trim(),
      barcode: _barcode.text.trim(),
      categoryId: _categoryId,
      costPrice: state.isOwner
          ? (parseMmk(_cost.text) ?? 0)
          : (existing?.costPrice ?? 0),
      retailPrice: retail,
      wholesalePrice: parseMmk(_wholesale.text) ?? retail,
      baseUnit: _baseUnit.text.trim().isEmpty ? 'ခု' : _baseUnit.text.trim(),
      stockBaseQty: int.tryParse(_stock.text.trim()) ?? 0,
      lowStockThreshold: int.tryParse(_threshold.text.trim()) ?? 0,
      expiryDate: _expiry,
      variantLabel: _variant.text.trim(),
      isActive: _active,
      isSample: existing?.isSample ?? false,
    );
    final units = <ProductUnit>[];
    for (final row in _units) {
      if (row.name.text.trim().isEmpty) continue;
      units.add(
        ProductUnit(
          id: row.id,
          productId: product.id ?? 0,
          name: row.name.text.trim(),
          factor: int.tryParse(row.factor.text.trim()) ?? 1,
          price: parseMmk(row.price.text) ?? 0,
        ),
      );
    }
    try {
      await state.repo.saveProduct(product, units, actor: state.actor);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        showSnack(context, '${s.error}: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = state.s;
    final existing = widget.product;
    Widget field(
      TextEditingController c,
      String label, {
      bool number = false,
      bool enabled = true,
    }) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: number
          ? NumberField(controller: c, label: label)
          : TextField(
              controller: c,
              enabled: enabled,
              decoration: InputDecoration(labelText: label),
            ),
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(
          existing == null ? s.addProduct : s.editProduct,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (existing != null && state.isOwner)
            IconButton(
              tooltip: s.delete,
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                final ok = await confirmDialog(
                  context,
                  s: s,
                  title: s.deleteConfirm,
                  message: existing.name,
                  destructive: true,
                );
                if (!ok || !context.mounted) return;
                await state.repo.deleteProduct(
                  existing.id ?? 0,
                  actor: state.actor,
                );
                if (context.mounted) Navigator.pop(context, true);
              },
            ),
        ],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 800),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              field(_name, s.name),
              field(_nameEn, s.nameEn),
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: TextField(
                  controller: _barcode,
                  decoration: InputDecoration(
                    labelText: s.barcode,
                    suffixIcon: state.settings.barcodeScanner
                        ? IconButton(
                            tooltip: s.scanBarcode,
                            icon: const Icon(Icons.qr_code_scanner),
                            onPressed: () => _scanBarcode(state),
                          )
                        : null,
                  ),
                ),
              ),
              if (state.settings.featureCategory)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: DropdownButtonFormField<int?>(
                    isExpanded: true,
                    initialValue: _categoryId,
                    decoration: InputDecoration(labelText: s.category),
                    items: [
                      DropdownMenuItem<int?>(
                        value: null,
                        child: Text(
                          s.allCategories,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      for (final c in widget.categories)
                        DropdownMenuItem<int?>(
                          value: c.id,
                          child: Text(
                            c.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (v) => setState(() => _categoryId = v),
                  ),
                ),
              if (state.isOwner) field(_cost, s.costPrice, number: true),
              field(_retail, s.retailPrice, number: true),
              field(_wholesale, s.wholesalePrice, number: true),
              if (MediaQuery.sizeOf(context).width < 380) ...[
                field(_baseUnit, s.baseUnit),
                field(_stock, s.stockQty, number: true),
              ] else
                Row(
                  children: [
                    Expanded(child: field(_baseUnit, s.baseUnit)),
                    const SizedBox(width: 12),
                    Expanded(child: field(_stock, s.stockQty, number: true)),
                  ],
                ),
              field(_threshold, s.lowStockThreshold, number: true),
              field(_variant, s.variant),
              if (state.settings.featureExpiry)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    s.expiryDate,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    _expiry ?? '-',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_expiry != null)
                        IconButton(
                          icon: const Icon(Icons.clear),
                          onPressed: () => setState(() => _expiry = null),
                        ),
                      IconButton(
                        icon: const Icon(Icons.calendar_month_outlined),
                        onPressed: () async {
                          final now = DateTime.now();
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: _expiry == null
                                ? now
                                : (DateTime.tryParse(_expiry!) ?? now),
                            firstDate: DateTime(now.year - 5),
                            lastDate: DateTime(now.year + 20),
                          );
                          if (picked != null && mounted) {
                            setState(() => _expiry = fmtDate(picked));
                          }
                        },
                      ),
                    ],
                  ),
                ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  s.active,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                value: _active,
                onChanged: (v) => setState(() => _active = v),
              ),
              if (state.settings.featureUnit)
                SectionCard(
                  title: s.units,
                  icon: Icons.layers_outlined,
                  trailing: IconButton(
                    icon: const Icon(Icons.add),
                    onPressed: () =>
                        setState(() => _units.add(_UnitRow(null, '', '', ''))),
                  ),
                  child: _units.isEmpty
                      ? Text(s.noData)
                      : Column(
                          children: [
                            for (var i = 0; i < _units.length; i++)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                // Three fields + delete in one row leaves each
                                // field ~55dp at 320dp; stack into two rows
                                // on compact widths instead.
                                child: MediaQuery.sizeOf(context).width < 520
                                    ? Column(
                                        children: [
                                          Row(
                                            children: [
                                              Expanded(
                                                child: TextField(
                                                  controller: _units[i].name,
                                                  decoration: InputDecoration(
                                                    labelText: s.unitName,
                                                  ),
                                                ),
                                              ),
                                              IconButton(
                                                icon: const Icon(
                                                  Icons.delete_outline,
                                                ),
                                                onPressed: () => setState(
                                                  () => _units
                                                      .removeAt(i)
                                                      .dispose(),
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 8),
                                          Row(
                                            children: [
                                              Expanded(
                                                child: NumberField(
                                                  controller: _units[i].factor,
                                                  label: s.unitFactor,
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Expanded(
                                                child: NumberField(
                                                  controller: _units[i].price,
                                                  label: s.price,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      )
                                    : Row(
                                        children: [
                                          Expanded(
                                            flex: 3,
                                            child: TextField(
                                              controller: _units[i].name,
                                              decoration: InputDecoration(
                                                labelText: s.unitName,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            flex: 2,
                                            child: NumberField(
                                              controller: _units[i].factor,
                                              label: s.unitFactor,
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            flex: 2,
                                            child: NumberField(
                                              controller: _units[i].price,
                                              label: s.price,
                                            ),
                                          ),
                                          IconButton(
                                            icon: const Icon(
                                              Icons.delete_outline,
                                            ),
                                            onPressed: () => setState(
                                              () =>
                                                  _units.removeAt(i).dispose(),
                                            ),
                                          ),
                                        ],
                                      ),
                              ),
                          ],
                        ),
                ),
              const SizedBox(height: 16),
              FilledButton.icon(
                icon: _saving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.save_outlined),
                label: Text(
                  s.save,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                onPressed: _saving ? null : () => _save(state),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
