import 'dart:convert';

import 'package:flutter/material.dart';

import '../domain/money.dart';
import '../l10n/strings.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import '../widgets/common.dart';

/// Ledger screens (v1.3.0): receivables / payables, daily sales /
/// purchases, held sales and staff expenses (advances). Each screen
/// owns its Scaffold so the More grid can push it directly.

String _t(Strings s, String my, String en) => s.en ? en : my;

bool _matches(String query, Iterable<String> fields) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return true;
  return fields.any((f) => f.toLowerCase().contains(q));
}

class _SearchField extends StatelessWidget {
  final Strings s;
  final ValueChanged<String> onChanged;
  const _SearchField({required this.s, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: TextField(
        onChanged: onChanged,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          prefixIcon: const Icon(Icons.search),
          hintText: s.searchHint,
          isDense: true,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
    );
  }
}

class _AccentCard extends StatelessWidget {
  final Color accent;
  final Widget child;
  final VoidCallback? onTap;
  const _AccentCard({required this.accent, required this.child, this.onTap});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 5, color: accent),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: child,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FooterBar extends StatelessWidget {
  final List<Widget> children;
  const _FooterBar({required this.children});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerHighest,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Wrap(
            spacing: 18,
            runSpacing: 4,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: children,
          ),
        ),
      ),
    );
  }
}

Widget _footerPair(BuildContext context, String label, Widget value) {
  final style = Theme.of(context).textTheme.titleMedium;
  return Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 190),
        child: Text(
          label,
          style: style,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      const SizedBox(width: 8),
      moneyCap(
        DefaultTextStyle(
          style:
              style?.copyWith(fontWeight: FontWeight.bold) ??
              const TextStyle(fontWeight: FontWeight.bold),
          child: value,
        ),
      ),
    ],
  );
}

// ---------------------------------------------------------------------------
// Receivables / Payables
// ---------------------------------------------------------------------------

class ReceivablesScreen extends StatelessWidget {
  const ReceivablesScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      const _PersonBalanceScreen(receivable: true);
}

class PayablesScreen extends StatelessWidget {
  const PayablesScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      const _PersonBalanceScreen(receivable: false);
}

class _PersonBalanceScreen extends StatefulWidget {
  final bool receivable;
  const _PersonBalanceScreen({required this.receivable});

  @override
  State<_PersonBalanceScreen> createState() => _PersonBalanceScreenState();
}

class _PersonBalanceScreenState extends State<_PersonBalanceScreen> {
  Future<List<PersonBalance>>? _future;
  int _seenRevision = -1;
  String _query = '';

  Future<List<PersonBalance>> _load(AppState state) =>
      widget.receivable ? state.repo.receivables() : state.repo.payables();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = state.s;
    if (!widget.receivable && !state.isOwner) {
      return OwnerOnlyPage(title: s.payables, s: s);
    }
    if (_future == null || _seenRevision != state.revision) {
      _seenRevision = state.revision;
      _future = _load(state);
    }
    final scheme = Theme.of(context).colorScheme;
    final accent = widget.receivable ? scheme.primary : scheme.error;
    final label = state.settings.currencyLabel;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.receivable ? s.receivables : s.payables),
      ),
      body: Column(
        children: [
          _SearchField(s: s, onChanged: (v) => setState(() => _query = v)),
          Expanded(
            child: FutureBuilder<List<PersonBalance>>(
              future: _future,
              builder: (context, snap) {
                if (snap.hasError) {
                  return ErrorRetry(
                    s: s,
                    error: snap.error!,
                    onRetry: () => setState(() => _future = _load(state)),
                  );
                }
                if (!snap.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final rows = snap.data!
                    .where((r) => _matches(_query, [r.name, r.phone]))
                    .toList();
                if (rows.isEmpty) {
                  return EmptyState(
                    icon: widget.receivable
                        ? Icons.call_received_outlined
                        : Icons.call_made_outlined,
                    message: s.noData,
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.only(top: 8, bottom: 16),
                  itemCount: rows.length,
                  itemBuilder: (context, i) {
                    final row = rows[i];
                    return _AccentCard(
                      accent: accent,
                      child: Row(
                        children: [
                          CircleAvatar(
                            backgroundColor: accent.withValues(alpha: 0.14),
                            child: Icon(
                              widget.receivable
                                  ? Icons.person_outline
                                  : Icons.storefront_outlined,
                              color: accent,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  row.name,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(
                                    context,
                                  ).textTheme.titleMedium,
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  [
                                    if (row.phone.isNotEmpty) row.phone,
                                    '${s.itemCount}: ${formatQty(row.itemCount)}',
                                  ].join('  ·  '),
                                  style: Theme.of(context).textTheme.bodyMedium
                                      ?.copyWith(
                                        color: scheme.onSurfaceVariant,
                                      ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          moneyCap(
                            MoneyText(
                              row.amount,
                              label: label,
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: accent,
                                  ),
                            ),
                            150,
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
      bottomNavigationBar: FutureBuilder<List<PersonBalance>>(
        future: _future,
        builder: (context, snap) {
          final all = snap.data ?? const <PersonBalance>[];
          final total = all.fold<int>(0, (sum, r) => sum + r.amount);
          final items = all.fold<int>(0, (sum, r) => sum + r.itemCount);
          return _FooterBar(
            children: [
              _footerPair(context, s.itemCount, Text(formatQty(items))),
              _footerPair(
                context,
                s.grandTotal,
                MoneyText(total, label: label),
              ),
            ],
          );
        },
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Daily sales / daily purchases (month view, tap a day for its vouchers)
// ---------------------------------------------------------------------------

class DailySalesScreen extends StatelessWidget {
  const DailySalesScreen({super.key});

  @override
  Widget build(BuildContext context) => const _DailyScreen(sales: true);
}

class DailyPurchasesScreen extends StatelessWidget {
  const DailyPurchasesScreen({super.key});

  @override
  Widget build(BuildContext context) => const _DailyScreen(sales: false);
}

class _DailyScreen extends StatefulWidget {
  final bool sales;
  const _DailyScreen({required this.sales});

  @override
  State<_DailyScreen> createState() => _DailyScreenState();
}

class _DailyScreenState extends State<_DailyScreen> {
  late DateTime _month;
  Future<List<DailyTotal>>? _future;
  int _seenRevision = -1;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _month = DateTime(now.year, now.month);
  }

  Future<List<DailyTotal>> _load(AppState state) => widget.sales
      ? state.repo.dailySalesTotals(_month.year, _month.month)
      : state.repo.dailyPurchaseTotals(_month.year, _month.month);

  void _shiftMonth(AppState state, int delta) {
    setState(() {
      _month = DateTime(_month.year, _month.month + delta);
      _future = _load(state);
    });
  }

  Future<void> _showDay(AppState state, DateTime date) async {
    final s = state.s;
    final label = state.settings.currencyLabel;
    final List<Widget> rows;
    try {
      if (widget.sales) {
        final sales = await state.repo.listSales(
          from: date,
          to: date,
          limit: 500,
        );
        rows = [
          for (final sale in sales)
            ListTile(
              dense: true,
              leading: const Icon(Icons.receipt_long_outlined),
              title: Text(
                sale.customerName.isEmpty
                    ? sale.receiptNo
                    : '${sale.receiptNo} · ${sale.customerName}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(fmtDateTime(sale.createdAt)),
              trailing: moneyCap(MoneyText(sale.total, label: label), 130),
            ),
        ];
      } else {
        final purchases = await state.repo.listPurchases(
          from: date,
          to: date,
          limit: 500,
        );
        rows = [
          for (final p in purchases)
            ListTile(
              dense: true,
              leading: const Icon(Icons.local_shipping_outlined),
              title: Text(
                p.supplierName.isEmpty ? s.purchases : p.supplierName,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                '${fmtDateTime(p.createdAt)} · ${s.paid}: '
                '${formatMmk(p.paidAmount, label)} · '
                '${_t(s, 'ကျန်', 'Unpaid')}: '
                '${formatMmk(p.unpaidAmount, label)}',
              ),
              trailing: moneyCap(MoneyText(p.total, label: label), 130),
            ),
        ];
      }
    } catch (e) {
      if (mounted) showSnack(context, '${s.error}: $e');
      return;
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        insetPadding: dialogInset(ctx),
        title: Text(fmtDate(date)),
        content: SizedBox(
          width: 460,
          child: rows.isEmpty
              ? EmptyState(icon: Icons.inbox_outlined, message: s.noData)
              : ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(ctx).height * 0.6,
                  ),
                  child: ListView(shrinkWrap: true, children: rows),
                ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(s.close)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = state.s;
    if (!widget.sales && !state.isOwner) {
      return OwnerOnlyPage(title: s.dailyPurchases, s: s);
    }
    if (_future == null || _seenRevision != state.revision) {
      _seenRevision = state.revision;
      _future = _load(state);
    }
    final scheme = Theme.of(context).colorScheme;
    final label = state.settings.currencyLabel;
    final monthLabel =
        '${_month.year}-${_month.month.toString().padLeft(2, '0')}';
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.sales ? s.dailySales : s.dailyPurchases),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
            child: Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.chevron_left),
                  tooltip: _t(s, 'ယခင်လ', 'Previous month'),
                  onPressed: () => _shiftMonth(state, -1),
                ),
                Expanded(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.calendar_month_outlined,
                        color: scheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          '$monthLabel · ${s.month}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.chevron_right),
                  tooltip: _t(s, 'နောက်လ', 'Next month'),
                  onPressed: () => _shiftMonth(state, 1),
                ),
              ],
            ),
          ),
          Expanded(
            child: FutureBuilder<List<DailyTotal>>(
              future: _future,
              builder: (context, snap) {
                if (snap.hasError) {
                  return ErrorRetry(
                    s: s,
                    error: snap.error!,
                    onRetry: () => setState(() => _future = _load(state)),
                  );
                }
                if (!snap.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final rows = [...snap.data!]
                  ..sort((a, b) => a.day.compareTo(b.day));
                if (rows.isEmpty) {
                  return EmptyState(
                    icon: Icons.calendar_month_outlined,
                    message: s.noData,
                  );
                }
                final maxTotal = rows.fold<int>(
                  1,
                  (m, r) => r.total > m ? r.total : m,
                );
                return ListView.builder(
                  padding: const EdgeInsets.only(top: 8, bottom: 16),
                  itemCount: rows.length,
                  itemBuilder: (context, i) {
                    final row = rows[i];
                    final date = row.day;
                    return _AccentCard(
                      accent: scheme.primary,
                      onTap: () => _showDay(state, row.day),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              CircleAvatar(
                                radius: 18,
                                backgroundColor: scheme.primaryContainer,
                                child: Text(
                                  '${row.day.day}',
                                  style: TextStyle(
                                    color: scheme.onPrimaryContainer,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      fmtDate(date),
                                      style: Theme.of(
                                        context,
                                      ).textTheme.titleMedium,
                                    ),
                                    Text(
                                      '${s.voucherCount}: ${formatQty(row.count)}',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyMedium
                                          ?.copyWith(
                                            color: scheme.onSurfaceVariant,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                              moneyCap(
                                MoneyText(
                                  row.total,
                                  label: label,
                                  style: Theme.of(context).textTheme.titleMedium
                                      ?.copyWith(fontWeight: FontWeight.bold),
                                ),
                                150,
                              ),
                              const Icon(Icons.chevron_right),
                            ],
                          ),
                          const SizedBox(height: 8),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: LinearProgressIndicator(
                              value: maxTotal == 0 ? 0 : row.total / maxTotal,
                              minHeight: 6,
                              backgroundColor: scheme.surfaceContainerHighest,
                              color: scheme.primary,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
      bottomNavigationBar: FutureBuilder<List<DailyTotal>>(
        future: _future,
        builder: (context, snap) {
          final all = snap.data ?? const <DailyTotal>[];
          final total = all.fold<int>(0, (sum, r) => sum + r.total);
          final count = all.fold<int>(0, (sum, r) => sum + r.count);
          return _FooterBar(
            children: [
              _footerPair(context, s.voucherCount, Text(formatQty(count))),
              _footerPair(
                context,
                s.grandTotal,
                MoneyText(total, label: label),
              ),
            ],
          );
        },
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Held sales
// ---------------------------------------------------------------------------

/// (line count, total qty, total amount) decoded from held-cart JSON.
(int, int, int) _heldTotals(String linesJson) {
  try {
    final decoded = jsonDecode(linesJson);
    if (decoded is! List) return (0, 0, 0);
    var qty = 0;
    var amount = 0;
    for (final line in decoded) {
      if (line is Map) {
        final q = (line['qty'] as num?)?.toInt() ?? 0;
        final price = (line['unitPrice'] as num?)?.toInt() ?? 0;
        qty += q;
        amount += q * price;
      }
    }
    return (decoded.length, qty, amount);
  } catch (_) {
    return (0, 0, 0);
  }
}

class HeldSalesScreen extends StatefulWidget {
  const HeldSalesScreen({super.key});

  @override
  State<HeldSalesScreen> createState() => _HeldSalesScreenState();
}

class _HeldSalesScreenState extends State<HeldSalesScreen> {
  Future<List<HeldCart>>? _future;
  int _seenRevision = -1;

  Future<void> _delete(AppState state, HeldCart cart) async {
    final s = state.s;
    final ok = await confirmDialog(
      context,
      s: s,
      title: s.deleteConfirm,
      message: cart.name,
      confirmLabel: s.delete,
      destructive: true,
    );
    if (!ok || cart.id == null) return;
    await state.repo.deleteHeldCart(cart.id!);
    state.bump();
    if (mounted) showSnack(context, s.deleted);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = state.s;
    if (_future == null || _seenRevision != state.revision) {
      _seenRevision = state.revision;
      _future = state.repo.listHeldCarts();
    }
    final scheme = Theme.of(context).colorScheme;
    final label = state.settings.currencyLabel;
    return Scaffold(
      appBar: AppBar(title: Text(s.heldSales)),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Row(
              children: [
                Icon(
                  Icons.info_outline,
                  size: 18,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _t(
                      s,
                      'ပြန်ယူရန် POS မျက်နှာပြင်မှ ဖွင့်ပါ',
                      'Resume a held sale from the POS screen',
                    ),
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: FutureBuilder<List<HeldCart>>(
              future: _future,
              builder: (context, snap) {
                if (snap.hasError) {
                  return ErrorRetry(
                    s: s,
                    error: snap.error!,
                    onRetry: () =>
                        setState(() => _future = state.repo.listHeldCarts()),
                  );
                }
                if (!snap.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final rows = snap.data!;
                if (rows.isEmpty) {
                  return EmptyState(
                    icon: Icons.pause_circle_outline,
                    message: s.noData,
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.only(top: 8, bottom: 16),
                  itemCount: rows.length,
                  itemBuilder: (context, i) {
                    final cart = rows[i];
                    final (lines, qty, amount) = _heldTotals(cart.linesJson);
                    return _AccentCard(
                      accent: scheme.tertiary,
                      child: Row(
                        children: [
                          CircleAvatar(
                            backgroundColor: scheme.tertiaryContainer,
                            child: Icon(
                              Icons.pause_circle_outline,
                              color: scheme.onTertiaryContainer,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  cart.name,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(
                                    context,
                                  ).textTheme.titleMedium,
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  '${fmtDateTime(cart.createdAt)} · '
                                  '${s.itemCount}: ${formatQty(lines)} · '
                                  '${s.qty}: ${formatQty(qty)}',
                                  style: Theme.of(context).textTheme.bodyMedium
                                      ?.copyWith(
                                        color: scheme.onSurfaceVariant,
                                      ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          moneyCap(
                            MoneyText(
                              amount,
                              label: label,
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.bold),
                            ),
                            130,
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline),
                            tooltip: s.delete,
                            onPressed: () => _delete(state, cart),
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Staff expenses (advances)
// ---------------------------------------------------------------------------

class _StaffExpensesData {
  final List<Staff> staff;
  final List<StaffExpense> expenses;
  const _StaffExpensesData(this.staff, this.expenses);
}

class StaffExpensesScreen extends StatefulWidget {
  const StaffExpensesScreen({super.key});

  @override
  State<StaffExpensesScreen> createState() => _StaffExpensesScreenState();
}

class _StaffExpensesScreenState extends State<StaffExpensesScreen> {
  Future<_StaffExpensesData>? _future;
  int _seenRevision = -1;
  String? _staffFilter; // null = all staff
  late DateTimeRange _range;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _range = DateTimeRange(
      start: DateTime(now.year, now.month, 1),
      end: DateTime(now.year, now.month, now.day),
    );
  }

  Future<_StaffExpensesData> _load(AppState state) async {
    final results = await Future.wait<dynamic>([
      state.repo.listStaff(),
      state.repo.staffExpenses(
        staffName: _staffFilter,
        from: _range.start,
        to: _range.end,
      ),
    ]);
    return _StaffExpensesData(
      results[0] as List<Staff>,
      results[1] as List<StaffExpense>,
    );
  }

  void _reload(AppState state) => setState(() => _future = _load(state));

  Future<void> _pickRange(AppState state) async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      initialDateRange: _range,
    );
    if (picked == null || !mounted) return;
    setState(() => _range = picked);
    _reload(state);
  }

  Future<void> _add(AppState state, List<Staff> staff) async {
    final s = state.s;
    final amount = TextEditingController();
    final note = TextEditingController();
    final nameText = TextEditingController();
    var pickedStaff = staff.isEmpty ? null : staff.first.name;
    var date = DateTime.now();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          insetPadding: dialogInset(ctx),
          scrollable: true,
          title: Text(s.staffExpense),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (staff.isEmpty)
                  TextField(
                    controller: nameText,
                    decoration: InputDecoration(
                      labelText: s.staff,
                      prefixIcon: const Icon(Icons.person_outline),
                    ),
                  )
                else
                  DropdownButtonFormField<String>(
                    initialValue: pickedStaff,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: s.staff,
                      prefixIcon: const Icon(Icons.person_outline),
                    ),
                    items: [
                      for (final member in staff)
                        DropdownMenuItem(
                          value: member.name,
                          child: Text(member.name),
                        ),
                    ],
                    onChanged: (v) => setLocal(() => pickedStaff = v),
                  ),
                const SizedBox(height: 12),
                NumberField(controller: amount, label: s.amount),
                const SizedBox(height: 12),
                TextField(
                  controller: note,
                  decoration: InputDecoration(
                    labelText: s.note,
                    prefixIcon: const Icon(Icons.notes_outlined),
                  ),
                ),
                const SizedBox(height: 12),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.calendar_month_outlined),
                  title: Text(s.date),
                  subtitle: Text(fmtDate(date)),
                  trailing: const Icon(Icons.edit_calendar_outlined),
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: ctx,
                      firstDate: DateTime(2020),
                      lastDate: DateTime.now().add(const Duration(days: 365)),
                      initialDate: date,
                    );
                    if (picked != null) setLocal(() => date = picked);
                  },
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
    if (ok != true || !mounted) return;
    final staffName = (pickedStaff ?? nameText.text).trim();
    final value = parseMmk(amount.text);
    if (staffName.isEmpty) {
      showSnack(context, s.required);
      return;
    }
    if (value == null || value <= 0) {
      showSnack(context, s.invalidNumber);
      return;
    }
    await state.repo.addStaffExpense(
      staffName: staffName,
      amount: value,
      note: note.text.trim(),
      actor: state.actor,
      createdAt: date,
    );
    state.bump();
    if (mounted) showSnack(context, s.saved);
  }

  Future<void> _delete(AppState state, StaffExpense expense) async {
    final s = state.s;
    final ok = await confirmDialog(
      context,
      s: s,
      title: s.deleteConfirm,
      message:
          '${expense.staffName} · ${formatMmk(expense.amount, state.settings.currencyLabel)}',
      confirmLabel: s.delete,
      destructive: true,
    );
    if (!ok || expense.id == null) return;
    await state.repo.deleteStaffExpense(expense.id!, actor: state.actor);
    state.bump();
    if (mounted) showSnack(context, s.deleted);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = state.s;
    if (!state.isOwner) {
      return OwnerOnlyPage(title: s.staffExpenses, s: s);
    }
    if (_future == null || _seenRevision != state.revision) {
      _seenRevision = state.revision;
      _future = _load(state);
    }
    final scheme = Theme.of(context).colorScheme;
    final label = state.settings.currencyLabel;
    return Scaffold(
      appBar: AppBar(title: Text(s.staffExpenses)),
      floatingActionButton: FutureBuilder<_StaffExpensesData>(
        future: _future,
        builder: (context, snap) => FloatingActionButton.extended(
          onPressed: () => _add(state, snap.data?.staff ?? const []),
          icon: const Icon(Icons.add),
          label: Text(s.add),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Wrap(
              spacing: 10,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FutureBuilder<_StaffExpensesData>(
                  future: _future,
                  builder: (context, snap) {
                    final staff = snap.data?.staff ?? const <Staff>[];
                    return ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 220),
                      child: DropdownButtonFormField<String?>(
                        initialValue: _staffFilter,
                        isExpanded: true,
                        isDense: true,
                        decoration: InputDecoration(
                          labelText: s.staff,
                          prefixIcon: const Icon(
                            Icons.person_outline,
                            size: 20,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        items: [
                          DropdownMenuItem<String?>(
                            value: null,
                            child: Text(s.all),
                          ),
                          for (final member in staff)
                            DropdownMenuItem<String?>(
                              value: member.name,
                              child: Text(
                                member.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (v) {
                          setState(() => _staffFilter = v);
                          _reload(state);
                        },
                      ),
                    );
                  },
                ),
                OutlinedButton.icon(
                  onPressed: () => _pickRange(state),
                  icon: const Icon(Icons.date_range_outlined),
                  label: Text(
                    '${fmtDate(_range.start)} – ${fmtDate(_range.end)}',
                  ),
                ),
                Chip(
                  avatar: const Icon(Icons.payments_outlined, size: 18),
                  label: Text(s.advance),
                ),
              ],
            ),
          ),
          Expanded(
            child: FutureBuilder<_StaffExpensesData>(
              future: _future,
              builder: (context, snap) {
                if (snap.hasError) {
                  return ErrorRetry(
                    s: s,
                    error: snap.error!,
                    onRetry: () => _reload(state),
                  );
                }
                if (!snap.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final rows = snap.data!.expenses;
                if (rows.isEmpty) {
                  return EmptyState(
                    icon: Icons.badge_outlined,
                    message: s.noData,
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.only(top: 8, bottom: 88),
                  itemCount: rows.length,
                  itemBuilder: (context, i) {
                    final e = rows[i];
                    return _AccentCard(
                      accent: scheme.secondary,
                      child: Row(
                        children: [
                          CircleAvatar(
                            backgroundColor: scheme.secondaryContainer,
                            child: Icon(
                              Icons.badge_outlined,
                              color: scheme.onSecondaryContainer,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  e.staffName,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(
                                    context,
                                  ).textTheme.titleMedium,
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  [
                                    fmtDate(e.createdAt),
                                    if (e.note.isNotEmpty) e.note,
                                    if (e.actor.isNotEmpty)
                                      '${s.actor}: ${e.actor}',
                                  ].join('  ·  '),
                                  style: Theme.of(context).textTheme.bodyMedium
                                      ?.copyWith(
                                        color: scheme.onSurfaceVariant,
                                      ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          moneyCap(
                            MoneyText(
                              e.amount,
                              label: label,
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.bold),
                            ),
                            130,
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline),
                            tooltip: s.delete,
                            onPressed: () => _delete(state, e),
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
      bottomNavigationBar: FutureBuilder<_StaffExpensesData>(
        future: _future,
        builder: (context, snap) {
          final rows = snap.data?.expenses ?? const <StaffExpense>[];
          final total = rows.fold<int>(0, (sum, e) => sum + e.amount);
          return _FooterBar(
            children: [
              _footerPair(context, s.itemCount, Text(formatQty(rows.length))),
              _footerPair(
                context,
                s.grandTotal,
                MoneyText(total, label: label),
              ),
            ],
          );
        },
      ),
    );
  }
}
