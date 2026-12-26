import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import '../domain/cart.dart';
import '../domain/money.dart';
import '../l10n/strings.dart';
import '../domain/payments.dart';
import '../models/models.dart';
import '../services/receipt_service.dart';
import '../state/app_state.dart';
import '../widgets/common.dart';
import '../services/bluetooth_printer_service.dart';
import '../widgets/print_action.dart';
import '../widgets/widget_capture.dart';
import 'table_screen.dart';
import 'scanner_screen.dart';

class PosScreen extends StatefulWidget {
  const PosScreen({super.key});

  @override
  State<PosScreen> createState() => _PosScreenState();
}

class _PosScreenState extends State<PosScreen> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  final _search = TextEditingController();
  final _discount = TextEditingController();
  final _paid = TextEditingController();
  final _paid2 = TextEditingController();
  final _ref = TextEditingController();
  final _ref2 = TextEditingController();
  final _redeem = TextEditingController();

  List<Product> _products = [];
  List<Category> _categories = [];
  Map<int, List<ProductUnit>> _units = {};
  List<Customer> _customers = [];
  bool _loading = true;
  Object? _error;
  int _seenRevision = -1;

  int? _categoryId;
  bool _wholesale = false;
  bool _discountIsPercent = true;
  final List<CartLine> _cart = [];
  PaymentMethod _method = PaymentMethod.cash;
  bool _split = false;
  PaymentMethod _method2 = PaymentMethod.kbzPay;
  Customer? _customer;
  bool _checkingOut = false;
  String _voucherNote = '';
  int? _tableNo;
  bool _payFull = false;

  @override
  void dispose() {
    _search.dispose();
    _discount.dispose();
    _paid.dispose();
    _paid2.dispose();
    _ref.dispose();
    _ref2.dispose();
    _redeem.dispose();
    super.dispose();
  }

  Future<void> _load(AppState state) async {
    try {
      final results = await Future.wait<dynamic>([
        state.repo.listProducts(),
        state.repo.listCategories(),
        state.repo.allUnits(),
        state.repo.listCustomers(),
      ]);
      if (!mounted) return;
      setState(() {
        _products = results[0] as List<Product>;
        _categories = results[1] as List<Category>;
        _units = results[2] as Map<int, List<ProductUnit>>;
        _customers = results[3] as List<Customer>;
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

  int _basePrice(Product p) => _wholesale ? p.wholesalePrice : p.retailPrice;

  Future<void> _addProduct(Product product) async {
    final state = AppScope.of(context);
    final units = _units[product.id] ?? const <ProductUnit>[];
    ProductUnit? unit;
    var price = _basePrice(product);
    if (units.isNotEmpty && state.settings.featureUnit) {
      final choice = await showDialog<int>(
        context: context,
        builder: (ctx) => SimpleDialog(
          insetPadding: dialogInset(ctx),
          title: Text(state.s.selectUnit),
          children: [
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, -1),
              child: ListTile(
                title: Text(
                  product.baseUnit,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: moneyCap(
                  MoneyText(price, label: state.settings.currencyLabel),
                ),
              ),
            ),
            for (var i = 0; i < units.length; i++)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, i),
                child: ListTile(
                  title: Text(
                    '${units[i].name} (${formatQty(units[i].factor)} ${product.baseUnit})',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: moneyCap(
                    MoneyText(
                      units[i].price,
                      label: state.settings.currencyLabel,
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
      if (choice == null || !mounted) return;
      if (choice >= 0) {
        unit = units[choice];
        price = unit.price;
      }
    }
    setState(() {
      final i = _cart.indexWhere(
        (l) => l.product.id == product.id && l.unit?.id == unit?.id,
      );
      if (i >= 0) {
        _cart[i] = _cart[i].copyWith(qty: _cart[i].qty + 1);
      } else {
        _cart.add(
          CartLine(product: product, unit: unit, qty: 1, unitPrice: price),
        );
      }
    });
  }

  Future<void> _lookupBarcode(String code) async {
    final state = AppScope.of(context);
    final trimmed = code.trim();
    if (trimmed.isEmpty) return;
    final product = await state.repo.productByBarcode(trimmed);
    if (!mounted) return;
    if (product != null) {
      _search.clear();
      setState(() {});
      await _addProduct(product);
    } else {
      // Fall back to name search with the typed text.
      final matches = _products
          .where(
            (p) =>
                p.name.toLowerCase().contains(trimmed.toLowerCase()) ||
                p.nameEn.toLowerCase().contains(trimmed.toLowerCase()),
          )
          .toList();
      if (matches.length == 1) {
        _search.clear();
        setState(() {});
        await _addProduct(matches.first);
      } else if (matches.isEmpty) {
        showSnack(context, state.s.productNotFound);
      } else {
        setState(() {});
      }
    }
  }

  Future<void> _scan() async {
    final code = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const ScannerScreen()),
    );
    if (code != null && mounted) await _lookupBarcode(code);
  }

  int get _discountAmount {
    final subtotal = _cart.fold(0, (sum, l) => sum + l.lineTotal);
    if (_discountIsPercent) {
      final percent = int.tryParse(_discount.text.trim()) ?? 0;
      return percentDiscount(subtotal, percent);
    }
    return parseMmk(_discount.text) ?? 0;
  }

  /// Points the cashier typed, clamped to the customer's balance.
  int get _redeemPoints {
    final raw = int.tryParse(_redeem.text.trim()) ?? 0;
    final available = _customer?.points ?? 0;
    if (raw <= 0 || available <= 0) return 0;
    return raw > available ? available : raw;
  }

  CartTotals _totals(AppState state) => calculateCart(
    _cart,
    discountAmount:
        (state.settings.featureDiscount ? _discountAmount : 0) +
        loyaltyRedeemValue(_redeemPoints),
    taxPercent: state.settings.featureTax ? state.settings.taxPercent : 0,
    serviceFeePercent: state.settings.featureServiceFee
        ? state.settings.serviceFeePercent
        : 0,
  );

  Future<void> _pickCustomer() async {
    final state = AppScope.of(context);
    final picked = await showDialog<Customer?>(
      context: context,
      builder: (ctx) => SimpleDialog(
        insetPadding: dialogInset(ctx),
        title: Text(state.s.selectCustomer),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, null),
            child: ListTile(title: Text(state.s.walkInCustomer)),
          ),
          for (final c in _customers)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, c),
              child: ListTile(
                title: Text(
                  c.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  c.phone,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: moneyCap(
                  MoneyText(c.balance, label: state.settings.currencyLabel),
                ),
              ),
            ),
        ],
      ),
    );
    // SimpleDialog returns null both for walk-in and dismiss; only apply
    // when a customer was chosen, walk-in clears via the clear button.
    if (picked != null && mounted) setState(() => _customer = picked);
  }

  Future<void> _holdCart() async {
    final state = AppScope.of(context);
    if (_cart.isEmpty) return;
    final name = _tableNo != null
        ? 'Table $_tableNo'
        : await promptText(
            context,
            s: state.s,
            title: state.s.holdCart,
            label: state.s.holdName,
          );
    if (name == null || name.isEmpty || !mounted) return;
    // Replace any older held cart for the same table.
    for (final h in await state.repo.listHeldCarts()) {
      if (h.name == name) await state.repo.deleteHeldCart(h.id ?? 0);
    }
    if (!mounted) return;
    await state.repo.saveHeldCart(
      name,
      jsonEncode(_cart.map((l) => l.toJson()).toList()),
    );
    if (!mounted) return;
    setState(() {
      _cart.clear();
      _discount.clear();
      _paid.clear();
      _paid2.clear();
      _redeem.clear();
      _split = false;
      _customer = null;
      _tableNo = null;
      _voucherNote = '';
    });
    showSnack(context, state.s.saved);
  }

  Future<void> _resumeHeld() async {
    final state = AppScope.of(context);
    final held = await state.repo.listHeldCarts();
    if (!mounted) return;
    if (held.isEmpty) {
      showSnack(context, state.s.noData);
      return;
    }
    final picked = await showDialog<HeldCart>(
      context: context,
      builder: (ctx) => AlertDialog(
        insetPadding: dialogInset(ctx),
        title: Text(state.s.heldCarts),
        content: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 420,
            maxHeight: ctx.screenHeight * 0.6,
          ),
          child: ListView(
            shrinkWrap: true,
            children: held
                .map(
                  (h) => ListTile(
                    title: Text(
                      h.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(fmtDateTime(h.createdAt)),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () async {
                        await state.repo.deleteHeldCart(h.id ?? 0);
                        if (ctx.mounted) Navigator.pop(ctx);
                      },
                    ),
                    onTap: () => Navigator.pop(ctx, h),
                  ),
                )
                .toList(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(state.s.cancel),
          ),
        ],
      ),
    );
    if (picked == null || !mounted) return;
    try {
      final decoded = jsonDecode(picked.linesJson) as List<dynamic>;
      final lines = <CartLine>[];
      for (final raw in decoded) {
        final map = Map<String, dynamic>.from(raw as Map);
        final productId =
            (map['productId'] ?? map['product_id'] ?? map['id']) as int?;
        if (productId == null) continue;
        final product = await state.repo.productById(productId);
        if (product != null) lines.add(CartLine.fromJson(map, product));
      }
      if (!mounted) return;
      setState(() {
        _cart
          ..clear()
          ..addAll(lines);
      });
      await state.repo.deleteHeldCart(picked.id ?? 0);
    } catch (e) {
      if (mounted) showSnack(context, '${state.s.error}: $e');
    }
  }

  Future<void> _checkout() async {
    final state = AppScope.of(context);
    final s = state.s;
    if (_cart.isEmpty || _checkingOut) return;
    if ((_method == PaymentMethod.credit ||
            (_split && _method2 == PaymentMethod.credit)) &&
        _customer == null) {
      showSnack(context, s.creditNeedsCustomer);
      return;
    }
    // Stock check, aggregated per product in base units.
    final needed = <int, int>{};
    for (final line in _cart) {
      final pid = line.product.id ?? 0;
      needed[pid] = (needed[pid] ?? 0) + line.baseQty;
    }
    final short = _cart
        .map((l) => l.product)
        .toSet()
        .where((p) => (needed[p.id ?? 0] ?? 0) > p.stockBaseQty)
        .toList();
    if (short.isNotEmpty) {
      if (!state.isOwner) {
        showSnack(
          context,
          '${s.insufficientStock}: ${short.map((p) => p.name).join(', ')}',
        );
        return;
      }
      final ok = await confirmDialog(
        context,
        s: s,
        title: s.insufficientStock,
        message: '${short.map((p) => p.name).join(', ')}\n${s.overrideStock}',
      );
      if (!ok || !mounted) return;
    }
    final totals = _totals(state);
    final redeemRaw = int.tryParse(_redeem.text.trim()) ?? 0;
    if (redeemRaw < 0 || redeemRaw > (_customer?.points ?? 0)) {
      showSnack(context, '${s.redeemPoints}: ${s.invalidNumber}');
      return;
    }
    final paid1 = _paid.text.trim().isEmpty
        ? (_split || _method == PaymentMethod.credit ? 0 : totals.total)
        : (parseMmk(_paid.text) ?? 0);
    final paid2 = _split ? (parseMmk(_paid2.text) ?? 0) : 0;
    final paid = paid1 + paid2;
    final hasCredit =
        _method == PaymentMethod.credit ||
        (_split && _method2 == PaymentMethod.credit);
    if (!hasCredit && paid < totals.total) {
      showSnack(context, '${s.paid}: ${s.invalidNumber}');
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        insetPadding: dialogInset(ctx),
        title: Text(s.confirmPayment),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              InfoRow(
                label: s.grand,
                bold: true,
                value: MoneyText(
                  totals.total,
                  label: state.settings.currencyLabel,
                ),
              ),
              InfoRow(
                label: s.paid,
                value: MoneyText(paid, label: state.settings.currencyLabel),
              ),
              InfoRow(
                label: s.balanceDue,
                bold: true,
                value: MoneyText(
                  totals.total - paid > 0 ? totals.total - paid : 0,
                  label: state.settings.currencyLabel,
                ),
              ),
              InfoRow(
                label: s.change,
                value: MoneyText(
                  changeFor(total: totals.total, paid: paid),
                  label: state.settings.currencyLabel,
                ),
              ),
            ],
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
    if (confirmed != true || !mounted) return;
    final splits = _split
        ? <PaymentSplit>[
            if (paid1 > 0)
              PaymentSplit(_method, paid1, reference: _ref.text.trim()),
            if (paid2 > 0)
              PaymentSplit(_method2, paid2, reference: _ref2.text.trim()),
          ]
        : null;
    setState(() => _checkingOut = true);
    try {
      final sale = await state.repo.checkout(
        lines: List.of(_cart),
        discountAmount: totals.discountAmount,
        taxPercent: state.settings.featureTax ? state.settings.taxPercent : 0,
        serviceFeePercent: state.settings.featureServiceFee
            ? state.settings.serviceFeePercent
            : 0,
        paymentMethod: _method,
        paidAmount: paid,
        paymentReference: _ref.text.trim(),
        payments: splits,
        redeemPoints: _redeemPoints,
        customerId: _customer?.id,
        actor: state.actor,
        note: [
          if (_tableNo != null) 'Table $_tableNo',
          _voucherNote,
        ].where((e) => e.isNotEmpty).join(' · '),
      );
      if (_tableNo != null) {
        for (final h in await state.repo.listHeldCarts()) {
          if (h.name == 'Table $_tableNo') {
            await state.repo.deleteHeldCart(h.id ?? 0);
          }
        }
      }
      final detail = await state.repo.saleDetail(sale.id ?? 0);
      if (!mounted) return;
      final linesSnapshot = List<CartLine>.of(_cart);
      setState(() {
        _cart.clear();
        _discount.clear();
        _paid.clear();
        _paid2.clear();
        _ref.clear();
        _ref2.clear();
        _redeem.clear();
        _split = false;
        _customer = null;
        _tableNo = null;
        _voucherNote = '';
        _payFull = false;
        _method = PaymentMethod.cash;
        _method2 = PaymentMethod.kbzPay;
      });
      state.bump();
      await _showReceipt(state, sale, detail, linesSnapshot);
    } on StateError catch (e) {
      if (!mounted) return;
      if (e.message.contains('credit_limit_exceeded')) {
        showSnack(context, s.creditLimitExceeded);
      } else {
        showSnack(context, '${s.error}: $e');
      }
    } catch (e) {
      if (mounted) showSnack(context, '${s.error}: $e');
    } finally {
      if (mounted) setState(() => _checkingOut = false);
    }
  }

  Future<void> _showReceipt(
    AppState state,
    Sale sale,
    SaleDetail? detail,
    List<CartLine> lines,
  ) async {
    if (detail == null) return;
    await Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => _PrintPreviewScreen(detail: detail)),
    );
  }

  Future<void> _editVoucher(AppState state) async {
    final s = state.s;
    final note = TextEditingController(text: _voucherNote);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        insetPadding: dialogInset(ctx),
        title: Text(s.newVoucher),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              InfoRow(label: s.date, value: Text(fmtDateTime(DateTime.now()))),
              if (_tableNo != null)
                InfoRow(label: s.table, value: Text('$_tableNo')),
              const SizedBox(height: 12),
              TextField(
                controller: note,
                decoration: InputDecoration(labelText: s.note),
              ),
            ],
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
      ),
    );
    if (ok == true && mounted) setState(() => _voucherNote = note.text.trim());
    note.dispose();
  }

  Future<void> _pickTable(AppState state) async {
    final picked = await Navigator.push<int>(
      context,
      MaterialPageRoute(builder: (_) => const TablesScreen()),
    );
    if (picked == null || !mounted) return;
    // Load that table's held cart if it has one.
    final held = await state.repo.listHeldCarts();
    final match = held.where((h) => h.name == 'Table $picked').toList();
    if (!mounted) return;
    if (match.isEmpty) {
      setState(() {
        _tableNo = picked;
        _cart.clear();
      });
      return;
    }
    try {
      final decoded = jsonDecode(match.first.linesJson) as List<dynamic>;
      final lines = <CartLine>[];
      for (final raw in decoded) {
        final map = Map<String, dynamic>.from(raw as Map);
        final pid =
            (map['productId'] ?? map['product_id'] ?? map['id']) as int?;
        if (pid == null) continue;
        final product = await state.repo.productById(pid);
        if (product != null) lines.add(CartLine.fromJson(map, product));
      }
      if (!mounted) return;
      setState(() {
        _tableNo = picked;
        _cart
          ..clear()
          ..addAll(lines);
      });
    } catch (e) {
      if (mounted) showSnack(context, '${state.s.error}: $e');
    }
  }

  Future<void> _editLine(AppState state, int i) async {
    final s = state.s;
    var line = _cart[i];
    final price = TextEditingController(text: '${line.unitPrice}');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          insetPadding: dialogInset(ctx),
          title: Text(
            line.product.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                InfoRow(
                  label: s.stockQty,
                  value: Text(
                    '${formatQty(line.product.stockBaseQty)} ${line.product.baseUnit}',
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(child: Text(s.qty)),
                    QtyStepper(
                      value: line.qty,
                      onChanged: (q) =>
                          setLocal(() => line = line.copyWith(qty: q)),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                NumberField(
                  controller: price,
                  label: s.price,
                  suffix: state.settings.currencyLabel,
                  onChanged: (_) => setLocal(() {}),
                ),
                const SizedBox(height: 12),
                InfoRow(
                  label: s.amount,
                  bold: true,
                  value: MoneyText(
                    line.qty * (parseMmk(price.text) ?? line.unitPrice),
                    label: state.settings.currencyLabel,
                  ),
                ),
              ],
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
        ),
      ),
    );
    if (ok == true && mounted) {
      setState(
        () => _cart[i] = line.copyWith(
          unitPrice: parseMmk(price.text) ?? line.unitPrice,
        ),
      );
    }
    price.dispose();
  }

  Widget _sectionTitle(String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 10),
      child: Text(
        text,
        style: Theme.of(
          context,
        ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
      ),
    );
  }

  Widget _paymentChips(
    Strings s,
    PaymentMethod selected,
    ValueChanged<PaymentMethod> onPick,
  ) {
    final icons = <PaymentMethod, IconData>{
      PaymentMethod.cash: Icons.payments_outlined,
      PaymentMethod.kbzPay: Icons.phone_android_outlined,
      PaymentMethod.wavePay: Icons.phone_android_outlined,
      PaymentMethod.cbPay: Icons.phone_android_outlined,
      PaymentMethod.mmqr: Icons.qr_code_2_outlined,
      PaymentMethod.ayaPay: Icons.phone_android_outlined,
      PaymentMethod.other: Icons.more_horiz_outlined,
      PaymentMethod.credit: Icons.handshake_outlined,
    };
    // 3 columns only when the panel is wide enough for avatar +
    // label ("Wave Pay" needs ~112dp): in a 294dp drawer on a
    // 320dp phone the panel inner width is 254dp, so 3 columns
    // gave 79dp tiles and labels ellipsised to "KB…". Two columns
    // there, three in the 400dp wide panel / 430dp drawer.
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 360 ? 3 : 2;
        return GridView.count(
          crossAxisCount: columns,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: columns == 3 ? 1.7 : 2.3,
          children: [
            for (final m in PaymentMethod.values)
              ChoiceChip(
                showCheckmark: false,
                avatar: Icon(icons[m], size: 18),
                label: Text(
                  m.label(s.en),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                selected: selected == m,
                onSelected: (_) => onPick(m),
              ),
          ],
        );
      },
    );
  }

  Widget _cartPanel(AppState state) {
    final s = state.s;
    final label = state.settings.currencyLabel;
    final totals = _totals(state);
    final paid1 = _paid.text.trim().isEmpty
        ? (_split || _method == PaymentMethod.credit ? 0 : totals.total)
        : (parseMmk(_paid.text) ?? 0);
    final paid2 = _split ? (parseMmk(_paid2.text) ?? 0) : 0;
    final paid = paid1 + paid2;
    final change = changeFor(total: totals.total, paid: paid);
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 8, 8),
          child: Row(
            children: [
              Icon(Icons.shopping_cart_outlined, color: scheme.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${s.voucherNo}: ${_tableNo != null ? '${s.table} $_tableNo' : '-'}'
                      ' · ${formatQty(_cart.length)} ${s.itemCount}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      fmtDateTime(DateTime.now()),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: s.newVoucher,
                icon: const Icon(Icons.receipt_long_outlined),
                onPressed: () => _editVoucher(state),
              ),
              IconButton(
                tooltip: s.holdCart,
                icon: const Icon(Icons.pause_circle_outline),
                onPressed: _cart.isEmpty ? null : _holdCart,
              ),
              IconButton(
                tooltip: s.heldCarts,
                icon: const Icon(Icons.playlist_play_outlined),
                onPressed: _resumeHeld,
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            children: [
              if (_cart.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 32),
                  child: EmptyState(
                    icon: Icons.shopping_cart_outlined,
                    message: s.cartEmpty,
                  ),
                )
              else
                for (var i = 0; i < _cart.length; i++) ...[
                  _cartLineCard(state, i),
                  const SizedBox(height: 10),
                ],
              if (state.settings.featureDiscount) ...[
                _sectionTitle(s.discount),
                // Field + %/MMK toggle side by side squeezes the field
                // to ~90dp in a 320dp drawer; stack them when narrow.
                LayoutBuilder(
                  builder: (context, constraints) {
                    final field = NumberField(
                      controller: _discount,
                      label: _discountIsPercent
                          ? s.discountPercent
                          : s.discountAmount,
                      onChanged: (_) => setState(() {}),
                    );
                    final toggle = SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment(value: true, label: Text('%')),
                        ButtonSegment(value: false, label: Text('MMK')),
                      ],
                      selected: {_discountIsPercent},
                      onSelectionChanged: (v) =>
                          setState(() => _discountIsPercent = v.first),
                    );
                    if (constraints.maxWidth < 340) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [field, const SizedBox(height: 10), toggle],
                      );
                    }
                    return Row(
                      children: [
                        Expanded(child: field),
                        const SizedBox(width: 10),
                        toggle,
                      ],
                    );
                  },
                ),
              ],
              _sectionTitle(s.paymentMethod),
              _paymentChips(s, _method, (m) => setState(() => _method = m)),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(s.splitPayment),
                value: _split,
                onChanged: (v) => setState(() => _split = v),
              ),
              if (_split) ...[
                Text(
                  s.secondPayment,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 10),
                _paymentChips(s, _method2, (m) => setState(() => _method2 = m)),
                const SizedBox(height: 12),
                NumberField(
                  controller: _paid2,
                  label: s.secondPayment,
                  suffix: label,
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _ref2,
                  decoration: InputDecoration(
                    labelText: s.paymentReference,
                    border: const OutlineInputBorder(),
                  ),
                ),
                InfoRow(
                  label: s.remaining,
                  bold: true,
                  value: MoneyText(totals.total - paid, label: label),
                ),
              ],
              if (state.settings.featureCustomer) ...[
                _sectionTitle(s.customer),
                OutlinedButton.icon(
                  icon: const Icon(Icons.person_outline),
                  label: Text(
                    _customer?.name ?? s.walkInCustomer,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(54),
                  ),
                  onPressed: _pickCustomer,
                ),
                if (_customer != null)
                  TextButton(
                    onPressed: () => setState(() {
                      _customer = null;
                      _redeem.clear();
                    }),
                    child: Text(s.walkInCustomer),
                  ),
                if (_customer != null && _method == PaymentMethod.credit)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      '${s.balance}: ${formatMmk(_customer!.balance, label)}'
                      '${_customer!.creditLimit > 0 ? ' / ${s.creditLimit}: ${formatMmk(_customer!.creditLimit, label)}' : ''}',
                    ),
                  ),
                if (_customer != null && _customer!.points > 0) ...[
                  const SizedBox(height: 12),
                  Text(
                    '${s.loyaltyPoints}: ${formatQty(_customer!.points)} ${s.points}',
                  ),
                  const SizedBox(height: 10),
                  NumberField(
                    controller: _redeem,
                    label: s.redeemPoints,
                    suffix: s.points,
                    onChanged: (_) => setState(() {}),
                  ),
                  if (_redeemPoints > 0)
                    InfoRow(
                      label: s.pointsValue,
                      value: MoneyText(
                        -loyaltyRedeemValue(_redeemPoints),
                        label: label,
                      ),
                    ),
                ],
              ],
              _sectionTitle(_split ? s.firstPayment : s.paid),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(s.payFullAmount),
                value: _payFull,
                onChanged: (v) => setState(() {
                  _payFull = v ?? false;
                  if (_payFull) _paid.text = '${totals.total}';
                }),
              ),
              NumberField(
                controller: _paid,
                label: _split ? s.firstPayment : s.paid,
                suffix: label,
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _ref,
                decoration: InputDecoration(
                  labelText: s.paymentReference,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ActionChip(
                    label: Text(s.exact),
                    onPressed: () => setState(
                      () => _paid.text =
                          '${totals.total - paid2 < 0 ? 0 : totals.total - paid2}',
                    ),
                  ),
                  for (final amount in [1000, 5000, 10000, 20000, 50000])
                    ActionChip(
                      label: Text('+${formatMmk(amount)}'),
                      onPressed: () => setState(() {
                        final current = parseMmk(_paid.text) ?? 0;
                        _paid.text = '${current + amount}';
                      }),
                    ),
                ],
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        // Footer (totals + checkout) is capped at half the screen
        // height and scrolls, so discount+tax rows at 1.3x text in
        // a ~360dp-high landscape drawer cannot overflow the panel.
        ConstrainedBox(
          constraints: BoxConstraints(maxHeight: context.screenHeight * 0.52),
          child: SingleChildScrollView(
            child: Container(
              color: scheme.surfaceContainerLow,
              padding: EdgeInsets.fromLTRB(
                20,
                14,
                20,
                14 + MediaQuery.paddingOf(context).bottom,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  InfoRow(
                    label: s.subtotal,
                    value: MoneyText(totals.subtotal, label: label),
                  ),
                  if (totals.discountAmount > 0)
                    InfoRow(
                      label: s.discount,
                      value: MoneyText(-totals.discountAmount, label: label),
                    ),
                  if (totals.taxAmount > 0)
                    InfoRow(
                      label: s.tax,
                      value: MoneyText(totals.taxAmount, label: label),
                    ),
                  if (totals.serviceFeeAmount > 0)
                    InfoRow(
                      label: s.serviceFee,
                      value: MoneyText(totals.serviceFeeAmount, label: label),
                    ),
                  InfoRow(
                    label: s.total,
                    bold: true,
                    value: MoneyText(totals.total, label: label),
                  ),
                  InfoRow(
                    label: s.paid,
                    value: MoneyText(paid, label: label),
                  ),
                  InfoRow(
                    label: s.balanceDue,
                    value: MoneyText(
                      totals.total - paid > 0 ? totals.total - paid : 0,
                      label: label,
                    ),
                  ),
                  InfoRow(
                    label: s.change,
                    value: MoneyText(change, label: label),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    icon: _checkingOut
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.point_of_sale),
                    label: Text(
                      s.checkout,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(58),
                    ),
                    onPressed: _cart.isEmpty || _checkingOut ? null : _checkout,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _cartLineCard(AppState state, int i) {
    final s = state.s;
    final label = state.settings.currencyLabel;
    final line = _cart[i];
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _editLine(state, i),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 6, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          line.product.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${line.unitName} · ${formatMmk(line.unitPrice, label)}',
                          style: TextStyle(
                            color: Theme.of(
                              context,
                            ).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  moneyCap(
                    MoneyText(
                      line.lineTotal,
                      label: label,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                    150,
                  ),
                ],
              ),
              // Wrap, not Row: stepper (~130dp, more at 1.3x text or
              // 3-digit qty) + edit/delete (96dp) can exceed the
              // ~234dp card inner width in a 320dp drawer.
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  QtyStepper(
                    value: line.qty,
                    onChanged: (qty) =>
                        setState(() => _cart[i] = line.copyWith(qty: qty)),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (state.isOwner)
                        IconButton(
                          tooltip: s.editPrice,
                          icon: const Icon(Icons.edit_outlined),
                          onPressed: () async {
                            final text = await promptText(
                              context,
                              s: s,
                              title: s.editPrice,
                              initial: '${line.unitPrice}',
                              numeric: true,
                            );
                            final price = text == null ? null : parseMmk(text);
                            if (price != null && mounted) {
                              setState(
                                () =>
                                    _cart[i] = line.copyWith(unitPrice: price),
                              );
                            }
                          },
                        ),
                      IconButton(
                        tooltip: s.delete,
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () => setState(() => _cart.removeAt(i)),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = state.s;
    if (_seenRevision != state.revision) {
      _seenRevision = state.revision;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _load(state);
      });
    }
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return ErrorRetry(s: s, error: _error!, onRetry: () => _load(state));
    }
    final query = _search.text.trim().toLowerCase();
    final visible = _products.where((p) {
      if (_categoryId != null && p.categoryId != _categoryId) return false;
      if (query.isEmpty) return true;
      return p.name.toLowerCase().contains(query) ||
          p.nameEn.toLowerCase().contains(query) ||
          p.barcode.contains(query);
    }).toList();
    final canScan =
        state.settings.barcodeScanner &&
        (Platform.isAndroid || Platform.isMacOS);
    // Wide POS layout by width actually available: the shell rail
    // takes 89dp from 600dp up. Side-by-side from 760dp available
    // (848dp screen), with a narrower cart panel until there is
    // room for the full 400dp one, so the product grid keeps
    // usable tile widths at 900dp instead of being squeezed.
    final screenWidth = context.screenWidth;
    final available = screenWidth - (screenWidth >= 600 ? 89 : 0);
    final wide = available >= 760;
    final cartWidth = available >= 1150
        ? 400.0
        : (available >= 900 ? 380.0 : 340.0);
    final productsPane = Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _search,
                  decoration: InputDecoration(
                    labelText: s.searchHint,
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _search.text.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: () => setState(_search.clear),
                          ),
                  ),
                  onChanged: (_) => setState(() {}),
                  onSubmitted: _lookupBarcode,
                ),
              ),
              if (canScan)
                IconButton(
                  tooltip: s.scanBarcode,
                  icon: const Icon(Icons.qr_code_scanner),
                  iconSize: 30,
                  constraints: const BoxConstraints(
                    minWidth: 56,
                    minHeight: 56,
                  ),
                  onPressed: _scan,
                ),
            ],
          ),
        ),
        if (state.settings.featureCategory || state.settings.tableMode)
          SizedBox(
            height: 52,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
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
                      label: Text(c.name),
                      selected: _categoryId == c.id,
                      onSelected: (_) => setState(() => _categoryId = c.id),
                    ),
                  ),
                if (state.settings.tableMode)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ActionChip(
                      avatar: const Icon(
                        Icons.table_restaurant_outlined,
                        size: 18,
                      ),
                      label: Text(
                        _tableNo == null ? s.tables : '${s.table} $_tableNo',
                      ),
                      onPressed: () => _pickTable(state),
                    ),
                  ),
                FilterChip(
                  label: Text(s.wholesale),
                  selected: _wholesale,
                  onSelected: (v) => setState(() => _wholesale = v),
                ),
              ],
            ),
          ),
        Expanded(
          child: visible.isEmpty
              ? EmptyState(icon: Icons.inventory_2_outlined, message: s.noData)
              : GridView.builder(
                  padding: EdgeInsets.fromLTRB(16, 8, 16, wide ? 24 : 96),
                  gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 220,
                    // Fixed height must grow with text scale or the
                    // name/variant/price/stock column overflows the
                    // tile at 1.3x.
                    mainAxisExtent: 188 + 90 * (context.clampedTextScale - 1),
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                  ),
                  itemCount: visible.length,
                  itemBuilder: (context, i) {
                    final p = visible[i];
                    final low = p.stockBaseQty <= p.lowStockThreshold;
                    return Card(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () => _addProduct(p),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                p.name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleMedium
                                    ?.copyWith(fontWeight: FontWeight.bold),
                              ),
                              if (p.variantLabel.isNotEmpty)
                                Text(
                                  p.variantLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              const Spacer(),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: MoneyText(
                                  _basePrice(p),
                                  label: state.settings.currencyLabel,
                                  style: Theme.of(context).textTheme.titleLarge
                                      ?.copyWith(
                                        fontWeight: FontWeight.bold,
                                        color: Theme.of(
                                          context,
                                        ).colorScheme.primary,
                                      ),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: p.stockBaseQty <= 0
                                      ? Theme.of(
                                          context,
                                        ).colorScheme.errorContainer
                                      : low
                                      ? Theme.of(
                                          context,
                                        ).colorScheme.tertiaryContainer
                                      : Theme.of(
                                          context,
                                        ).colorScheme.secondaryContainer,
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  p.stockBaseQty <= 0
                                      ? s.outOfStock
                                      : '${formatQty(p.stockBaseQty)} ${p.baseUnit}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(fontWeight: FontWeight.bold),
                                ),
                              ),
                              if (p.isSample) ...[
                                const SizedBox(height: 6),
                                SampleBadge(s.sample),
                              ],
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
    final cartTotal = _totals(state).total;
    return Scaffold(
      key: _scaffoldKey,
      endDrawer: wide
          ? null
          : Drawer(
              width: screenWidth * 0.92 > 430 ? 430 : screenWidth * 0.92,
              child: SafeArea(child: _cartPanel(state)),
            ),
      body: wide
          ? Row(
              children: [
                Expanded(child: productsPane),
                const VerticalDivider(width: 1),
                SizedBox(width: cartWidth, child: _cartPanel(state)),
              ],
            )
          : productsPane,
      floatingActionButton: wide
          ? null
          : FloatingActionButton.extended(
              icon: const Icon(Icons.shopping_cart_outlined),
              // Cap + scale the label so a large cart total cannot
              // overflow the FAB on a 320dp phone.
              label: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: screenWidth - 140),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '${s.cart} (${formatQty(_cart.length)}) · ${formatMmk(cartTotal, state.settings.currencyLabel)}',
                    maxLines: 1,
                  ),
                ),
              ),
              onPressed: () => _scaffoldKey.currentState?.openEndDrawer(),
            ),
    );
  }
}

class _PrintPreviewScreen extends StatelessWidget {
  final SaleDetail detail;
  const _PrintPreviewScreen({required this.detail});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = state.s;
    final sale = detail.sale;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          '${s.printPreview} · ${sale.receiptNo}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Builder(
              builder: (context) {
                // Tracked state only: probing the plugin writes a
                // byte and can kill a stale socket without closing
                // it, which then blocks reconnect/print.
                final connected = BluetoothPrinterService.isConnected;
                final hasPrinter =
                    state.settings.btPrinterMac.isNotEmpty ||
                    state.settings.printerIp.isNotEmpty;
                return Row(
                  children: [
                    Icon(
                      connected || hasPrinter
                          ? Icons.bluetooth_connected_outlined
                          : Icons.bluetooth_disabled_outlined,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        state.settings.btPrinterName.isNotEmpty
                            ? '${s.bluetoothPrinter}: ${state.settings.btPrinterName} · ${connected ? s.btConnected : s.btDisconnected}'
                            : hasPrinter
                            ? '${s.printer}: ${state.settings.printerIp}'
                            : s.noPrinter,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Card(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: SizedBox(
                        width: state.settings.printPaperMm == 58 ? 384 : 576,
                        child: ReceiptPaper(
                          detail: detail,
                          settings: state.settings,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Wrap(
                spacing: 10,
                runSpacing: 10,
                alignment: WrapAlignment.center,
                children: [
                  FilledButton.icon(
                    icon: const Icon(Icons.print_outlined),
                    label: Text(s.printReceipt),
                    onPressed: () => handleReceiptPrint(
                      context,
                      detail: detail,
                      settings: state.settings,
                      s: s,
                      onTransport: (kind) => state.updateSettings(
                        state.settings.copyWith(btPrinterTransport: kind.name),
                      ),
                      onTransportInvalidated: (_) => state.updateSettings(
                        state.settings.copyWith(btPrinterTransport: ''),
                      ),
                    ),
                  ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.share_outlined),
                    label: Text(s.exportReceipt),
                    onPressed: () => ReceiptService.shareReceiptPdf(
                      detail: detail,
                      settings: state.settings,
                      context: context,
                    ),
                  ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.check_outlined),
                    label: Text(s.finish),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
