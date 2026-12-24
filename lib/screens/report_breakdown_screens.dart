import 'package:flutter/material.dart';

import '../domain/money.dart';
import '../l10n/strings.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import '../widgets/common.dart';
import 'ledger_screens.dart';

/// Report breakdown screens (v1.3.0): sales / purchase reports with a
/// pure-widget 7-day bar chart, the profit report, and an all-reports
/// menu. Each screen owns its Scaffold so the More grid can push it
/// directly.

String _t(Strings s, String my, String en) => s.en ? en : my;

// ---------------------------------------------------------------------------
// Shared range presets + bar chart + breakdown table
// ---------------------------------------------------------------------------

enum _Preset { today, week, month, custom }

DateTimeRange _rangeFor(_Preset preset, DateTimeRange current) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  return switch (preset) {
    _Preset.today => DateTimeRange(start: today, end: today),
    _Preset.week => DateTimeRange(
      start: today.subtract(const Duration(days: 6)),
      end: today,
    ),
    _Preset.month => DateTimeRange(
      start: DateTime(now.year, now.month, 1),
      end: today,
    ),
    _Preset.custom => current,
  };
}

class _RangeBar extends StatelessWidget {
  final Strings s;
  final _Preset preset;
  final DateTimeRange range;
  final ValueChanged<_Preset> onPreset;
  final VoidCallback onCustom;
  const _RangeBar({
    required this.s,
    required this.preset,
    required this.range,
    required this.onPreset,
    required this.onCustom,
  });

  @override
  Widget build(BuildContext context) {
    Widget chip(_Preset value, String label, IconData icon) => ChoiceChip(
      avatar: Icon(icon, size: 18),
      label: Text(label),
      selected: preset == value,
      onSelected: (_) => value == _Preset.custom ? onCustom() : onPreset(value),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              chip(_Preset.today, s.today, Icons.today_outlined),
              chip(_Preset.week, s.thisWeek, Icons.view_week_outlined),
              chip(_Preset.month, s.thisMonth, Icons.calendar_month_outlined),
              chip(_Preset.custom, s.customRange, Icons.date_range_outlined),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Icon(
                Icons.date_range_outlined,
                size: 18,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '${s.dateRange}: ${fmtDate(range.start)} – ${fmtDate(range.end)}',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 7-day bar chart built from plain widgets. Bars scale to the week's
/// maximum; labels shrink instead of overflowing at 320dp / 1.3x.
class _WeekBars extends StatelessWidget {
  final List<int> values; // oldest first, today last
  final String currencyLabel;
  const _WeekBars({required this.values, required this.currencyLabel});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final maxValue = values.fold<int>(1, (m, v) => v > m ? v : m);
    const chartHeight = 110.0;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (var i = 0; i < values.length; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(
                child: Builder(
                  builder: (context) {
                    final day = today.subtract(
                      Duration(days: values.length - 1 - i),
                    );
                    final isToday = i == values.length - 1;
                    final fraction = values[i] / maxValue;
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            formatMmk(values[i], ''),
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: isToday
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Container(
                          height: 4 + (chartHeight - 4) * fraction,
                          decoration: BoxDecoration(
                            color: isToday ? scheme.tertiary : scheme.primary,
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(6),
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            '${day.day}/${day.month}',
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: isToday
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

enum _RowKind { money, qty, count }

class _BreakdownEntry {
  final String title;
  final IconData icon;
  final List<BreakdownRow> rows;
  final _RowKind kind;
  const _BreakdownEntry(this.title, this.icon, this.rows, this.kind);
}

class _BreakdownScreen extends StatelessWidget {
  final String title;
  final List<BreakdownRow> rows;
  final _RowKind kind;
  const _BreakdownScreen({
    required this.title,
    required this.rows,
    required this.kind,
  });

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = state.s;
    final scheme = Theme.of(context).colorScheme;
    final label = state.settings.currencyLabel;
    final total = rows.fold<int>(0, (sum, r) => sum + r.value);
    String valueText(int v) =>
        kind == _RowKind.money ? formatMmk(v, label) : formatQty(v);
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: rows.isEmpty
          ? EmptyState(icon: Icons.table_chart_outlined, message: s.noData)
          : ListView.builder(
              padding: const EdgeInsets.only(top: 8, bottom: 16),
              itemCount: rows.length,
              itemBuilder: (context, i) {
                final row = rows[i];
                final fraction = total == 0 ? 0.0 : row.value / total;
                return Card(
                  margin: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 5,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            CircleAvatar(
                              radius: 16,
                              backgroundColor: scheme.primaryContainer,
                              child: Text(
                                '${i + 1}',
                                style: TextStyle(
                                  fontSize: 13,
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
                                    row.label.isEmpty
                                        ? s.walkInCustomer
                                        : row.label,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(
                                      context,
                                    ).textTheme.titleMedium,
                                  ),
                                  if (row.count > 0)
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
                            const SizedBox(width: 8),
                            moneyCap(
                              Text(
                                valueText(row.value),
                                maxLines: 1,
                                style: Theme.of(context).textTheme.titleMedium
                                    ?.copyWith(fontWeight: FontWeight.bold),
                              ),
                              150,
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: LinearProgressIndicator(
                            value: fraction.clamp(0.0, 1.0).toDouble(),
                            minHeight: 6,
                            backgroundColor: scheme.surfaceContainerHighest,
                            color: scheme.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
      bottomNavigationBar: Material(
        color: scheme.surfaceContainerHighest,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    s.grandTotal,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                moneyCap(
                  Text(
                    valueText(total),
                    maxLines: 1,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EntryTile extends StatelessWidget {
  final _BreakdownEntry entry;
  const _EntryTile({required this.entry});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = state.s;
    final scheme = Theme.of(context).colorScheme;
    final label = state.settings.currencyLabel;
    final total = entry.rows.fold<int>(0, (sum, r) => sum + r.value);
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: scheme.primaryContainer,
          child: Icon(entry.icon, color: scheme.onPrimaryContainer),
        ),
        title: Text(entry.title, maxLines: 2, overflow: TextOverflow.ellipsis),
        subtitle: Text('${s.itemCount}: ${formatQty(entry.rows.length)}'),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            moneyCap(
              Text(
                entry.kind == _RowKind.money
                    ? formatMmk(total, label)
                    : formatQty(total),
                maxLines: 1,
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
              ),
              140,
            ),
            const Icon(Icons.chevron_right),
          ],
        ),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => _BreakdownScreen(
              title: entry.title,
              rows: entry.rows,
              kind: entry.kind,
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Sales report
// ---------------------------------------------------------------------------

class SalesReportScreen extends StatefulWidget {
  const SalesReportScreen({super.key});

  @override
  State<SalesReportScreen> createState() => _SalesReportScreenState();
}

class _SalesReportScreenState extends State<SalesReportScreen> {
  Future<SalesBreakdown>? _future;
  int _seenRevision = -1;
  _Preset _preset = _Preset.month;
  late DateTimeRange _range;

  @override
  void initState() {
    super.initState();
    _range = _rangeFor(
      _preset,
      DateTimeRange(start: DateTime.now(), end: DateTime.now()),
    );
  }

  void _reload(AppState state) => setState(
    () =>
        _future = state.repo.salesBreakdown(from: _range.start, to: _range.end),
  );

  Future<void> _pickCustom(AppState state) async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      initialDateRange: _range,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _preset = _Preset.custom;
      _range = picked;
    });
    _reload(state);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = state.s;
    if (_future == null || _seenRevision != state.revision) {
      _seenRevision = state.revision;
      _future = state.repo.salesBreakdown(from: _range.start, to: _range.end);
    }
    return Scaffold(
      appBar: AppBar(title: Text(s.salesReport)),
      body: Column(
        children: [
          _RangeBar(
            s: s,
            preset: _preset,
            range: _range,
            onPreset: (p) {
              setState(() {
                _preset = p;
                _range = _rangeFor(p, _range);
              });
              _reload(state);
            },
            onCustom: () => _pickCustom(state),
          ),
          Expanded(
            child: FutureBuilder<SalesBreakdown>(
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
                final data = snap.data!;
                final entries = <_BreakdownEntry>[
                  _BreakdownEntry(
                    s.byProductValue,
                    Icons.inventory_2_outlined,
                    data.byProductValue,
                    _RowKind.money,
                  ),
                  _BreakdownEntry(
                    s.byProductQty,
                    Icons.shopping_basket_outlined,
                    data.byProductQty,
                    _RowKind.qty,
                  ),
                  if (state.isOwner)
                    _BreakdownEntry(
                      s.byProductProfit,
                      Icons.trending_up_outlined,
                      data.byProductProfit,
                      _RowKind.money,
                    ),
                  _BreakdownEntry(
                    s.byCustomerValue,
                    Icons.person_outline,
                    data.byCustomerValue,
                    _RowKind.money,
                  ),
                  _BreakdownEntry(
                    s.byCustomerCount,
                    Icons.people_outline,
                    data.byCustomerCount,
                    _RowKind.count,
                  ),
                  _BreakdownEntry(
                    s.byDate,
                    Icons.calendar_today_outlined,
                    data.byDay,
                    _RowKind.money,
                  ),
                  _BreakdownEntry(
                    s.byMonth,
                    Icons.calendar_month_outlined,
                    data.byMonth,
                    _RowKind.money,
                  ),
                  _BreakdownEntry(
                    s.byYear,
                    Icons.event_note_outlined,
                    data.byYear,
                    _RowKind.money,
                  ),
                ];
                return ListView(
                  padding: const EdgeInsets.only(bottom: 16),
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                      child: Row(
                        children: [
                          Icon(
                            Icons.bar_chart_outlined,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              s.last7Days,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ),
                        ],
                      ),
                    ),
                    _WeekBars(
                      values: data.last7,
                      currencyLabel: state.settings.currencyLabel,
                    ),
                    for (final entry in entries) _EntryTile(entry: entry),
                  ],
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
// Purchase report
// ---------------------------------------------------------------------------

class PurchaseReportScreen extends StatefulWidget {
  const PurchaseReportScreen({super.key});

  @override
  State<PurchaseReportScreen> createState() => _PurchaseReportScreenState();
}

class _PurchaseReportScreenState extends State<PurchaseReportScreen> {
  Future<PurchaseBreakdown>? _future;
  int _seenRevision = -1;
  _Preset _preset = _Preset.month;
  late DateTimeRange _range;

  @override
  void initState() {
    super.initState();
    _range = _rangeFor(
      _preset,
      DateTimeRange(start: DateTime.now(), end: DateTime.now()),
    );
  }

  void _reload(AppState state) => setState(
    () => _future = state.repo.purchaseBreakdown(
      from: _range.start,
      to: _range.end,
    ),
  );

  Future<void> _pickCustom(AppState state) async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      initialDateRange: _range,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _preset = _Preset.custom;
      _range = picked;
    });
    _reload(state);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = state.s;
    if (!state.isOwner) {
      return OwnerOnlyPage(title: s.purchaseReport, s: s);
    }
    if (_future == null || _seenRevision != state.revision) {
      _seenRevision = state.revision;
      _future = state.repo.purchaseBreakdown(
        from: _range.start,
        to: _range.end,
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(s.purchaseReport)),
      body: Column(
        children: [
          _RangeBar(
            s: s,
            preset: _preset,
            range: _range,
            onPreset: (p) {
              setState(() {
                _preset = p;
                _range = _rangeFor(p, _range);
              });
              _reload(state);
            },
            onCustom: () => _pickCustom(state),
          ),
          Expanded(
            child: FutureBuilder<PurchaseBreakdown>(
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
                final data = snap.data!;
                final entries = <_BreakdownEntry>[
                  _BreakdownEntry(
                    s.byProductValue,
                    Icons.inventory_2_outlined,
                    data.byProductValue,
                    _RowKind.money,
                  ),
                  _BreakdownEntry(
                    s.byProductQty,
                    Icons.shopping_basket_outlined,
                    data.byProductQty,
                    _RowKind.qty,
                  ),
                  _BreakdownEntry(
                    s.bySupplierValue,
                    Icons.storefront_outlined,
                    data.bySupplierValue,
                    _RowKind.money,
                  ),
                  _BreakdownEntry(
                    s.bySupplierCount,
                    Icons.local_shipping_outlined,
                    data.bySupplierCount,
                    _RowKind.count,
                  ),
                ];
                return ListView(
                  padding: const EdgeInsets.only(bottom: 16),
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                      child: Row(
                        children: [
                          Icon(
                            Icons.bar_chart_outlined,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _t(
                                s,
                                'နောက်ဆုံး ၇ ရက် အဝင်',
                                'Last 7 days purchases',
                              ),
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ),
                        ],
                      ),
                    ),
                    _WeekBars(
                      values: data.last7,
                      currencyLabel: state.settings.currencyLabel,
                    ),
                    for (final entry in entries) _EntryTile(entry: entry),
                  ],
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
// Profit report
// ---------------------------------------------------------------------------

class _ProfitData {
  final List<Staff> staff;
  final ProfitReport report;
  const _ProfitData(this.staff, this.report);
}

class ProfitReportScreen extends StatefulWidget {
  const ProfitReportScreen({super.key});

  @override
  State<ProfitReportScreen> createState() => _ProfitReportScreenState();
}

class _ProfitReportScreenState extends State<ProfitReportScreen> {
  Future<_ProfitData>? _future;
  int _seenRevision = -1;
  _Preset _preset = _Preset.month;
  late DateTimeRange _range;
  String? _cashier; // null = all cashiers

  @override
  void initState() {
    super.initState();
    _range = _rangeFor(
      _preset,
      DateTimeRange(start: DateTime.now(), end: DateTime.now()),
    );
  }

  Future<_ProfitData> _load(AppState state) async {
    final results = await Future.wait<dynamic>([
      state.repo.listStaff(),
      state.repo.profitReport(
        from: _range.start,
        to: _range.end,
        actor: _cashier,
      ),
    ]);
    return _ProfitData(results[0] as List<Staff>, results[1] as ProfitReport);
  }

  void _reload(AppState state) => setState(() => _future = _load(state));

  Future<void> _pickCustom(AppState state) async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      initialDateRange: _range,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _preset = _Preset.custom;
      _range = picked;
    });
    _reload(state);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = state.s;
    if (!state.isOwner) {
      return OwnerOnlyPage(title: s.profitReport, s: s);
    }
    if (_future == null || _seenRevision != state.revision) {
      _seenRevision = state.revision;
      _future = _load(state);
    }
    final scheme = Theme.of(context).colorScheme;
    final label = state.settings.currencyLabel;
    return Scaffold(
      appBar: AppBar(title: Text(s.profitReport)),
      body: Column(
        children: [
          _RangeBar(
            s: s,
            preset: _preset,
            range: _range,
            onPreset: (p) {
              setState(() {
                _preset = p;
                _range = _rangeFor(p, _range);
              });
              _reload(state);
            },
            onCustom: () => _pickCustom(state),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: FutureBuilder<_ProfitData>(
              future: _future,
              builder: (context, snap) {
                final staff = snap.data?.staff ?? const <Staff>[];
                return DropdownButtonFormField<String?>(
                  initialValue: _cashier,
                  isExpanded: true,
                  isDense: true,
                  decoration: InputDecoration(
                    labelText: s.cashier,
                    prefixIcon: const Icon(
                      Icons.point_of_sale_outlined,
                      size: 20,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  items: [
                    DropdownMenuItem<String?>(
                      value: null,
                      child: Text(s.allCashiers),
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
                    setState(() => _cashier = v);
                    _reload(state);
                  },
                );
              },
            ),
          ),
          Expanded(
            child: FutureBuilder<_ProfitData>(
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
                final r = snap.data!.report;
                Widget row(
                  String title,
                  int amount, {
                  bool bold = false,
                  IconData? icon,
                }) {
                  final color = amount < 0 ? scheme.error : null;
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: InfoRow(
                      label: title,
                      bold: bold,
                      value: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (icon != null) ...[
                            Icon(icon, size: 18, color: color),
                            const SizedBox(width: 6),
                          ],
                          Flexible(
                            child: MoneyText(
                              amount,
                              label: label,
                              style: TextStyle(color: color),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                  children: [
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                        child: Column(
                          children: [
                            row(
                              s.totalSales,
                              r.totalSales,
                              icon: Icons.point_of_sale_outlined,
                            ),
                            row(
                              s.totalPurchases,
                              r.totalPurchases,
                              icon: Icons.local_shipping_outlined,
                            ),
                            const Divider(),
                            row(
                              s.receivables,
                              r.receivables,
                              icon: Icons.call_received_outlined,
                            ),
                            row(
                              s.payables,
                              r.payables,
                              icon: Icons.call_made_outlined,
                            ),
                            const Divider(),
                            row(
                              s.discount,
                              r.discount,
                              icon: Icons.percent_outlined,
                            ),
                            row(
                              s.serviceFee,
                              r.serviceFee,
                              icon: Icons.room_service_outlined,
                            ),
                            row(
                              s.expenses,
                              r.expenses,
                              icon: Icons.receipt_outlined,
                            ),
                            row(
                              s.staffExpenses,
                              r.staffExpenses,
                              icon: Icons.badge_outlined,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Card(
                      color: scheme.primaryContainer,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                        child: Column(
                          children: [
                            row(s.grossProfit1, r.grossProfit1),
                            row(s.grossProfit2, r.grossProfit2),
                            row(s.grossProfit3, r.grossProfit3, bold: true),
                            const Divider(),
                            row(
                              s.netProfit,
                              r.netProfit,
                              bold: true,
                              icon: Icons.trending_up_outlined,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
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
                              'အမြတ် ၁ = ကုန်ပစ္စည်း အမြတ် (လျှော့ဈေး မနုတ်မီ) · အမြတ် ၂ = အမြတ် ၁ − လျှော့ဈေး · '
                                  'အမြတ် ၃ = အမြတ် ၂ − ကုန်ကျစရိတ် − ဝန်ထမ်း ကုန်ကျစရိတ် · '
                                  'အသားတင် အမြတ် = အမြတ် ၃ + ဝန်ဆောင်ခ (အခွန် မပါ)',
                              'Gross profit 1 = product profit before discount · '
                                  'Gross profit 2 = GP1 − discount · '
                                  'Gross profit 3 = GP2 − expenses − staff expenses · '
                                  'Net profit = GP3 + service fee (tax excluded)',
                            ),
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                        ),
                      ],
                    ),
                  ],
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
// All reports menu
// ---------------------------------------------------------------------------

class AllReportsScreen extends StatelessWidget {
  const AllReportsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = state.s;
    final scheme = Theme.of(context).colorScheme;
    final items = <(IconData, String, Widget)>[
      (Icons.point_of_sale_outlined, s.salesReport, const SalesReportScreen()),
      if (state.isOwner)
        (
          Icons.local_shipping_outlined,
          s.purchaseReport,
          const PurchaseReportScreen(),
        ),
      if (state.isOwner)
        (
          Icons.trending_up_outlined,
          s.profitReport,
          const ProfitReportScreen(),
        ),
      (Icons.calendar_today_outlined, s.dailySales, const DailySalesScreen()),
      if (state.isOwner)
        (
          Icons.calendar_month_outlined,
          s.dailyPurchases,
          const DailyPurchasesScreen(),
        ),
      (Icons.call_received_outlined, s.receivables, const ReceivablesScreen()),
      if (state.isOwner)
        (Icons.call_made_outlined, s.payables, const PayablesScreen()),
    ];
    return Scaffold(
      appBar: AppBar(title: Text(s.allReports)),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final columns = constraints.maxWidth >= 900
              ? 3
              : constraints.maxWidth >= 560
              ? 2
              : 1;
          if (columns == 1) {
            return ListView(
              padding: const EdgeInsets.only(top: 8, bottom: 16),
              children: [
                for (final (icon, title, page) in items)
                  Card(
                    margin: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 5,
                    ),
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: scheme.primaryContainer,
                        child: Icon(icon, color: scheme.onPrimaryContainer),
                      ),
                      title: Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => page),
                      ),
                    ),
                  ),
              ],
            );
          }
          return GridView.count(
            crossAxisCount: columns,
            padding: const EdgeInsets.all(16),
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 2.4,
            children: [
              for (final (icon, title, page) in items)
                Card(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => page),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          CircleAvatar(
                            backgroundColor: scheme.primaryContainer,
                            child: Icon(icon, color: scheme.onPrimaryContainer),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ),
                          const Icon(Icons.chevron_right),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
