import 'package:flutter/material.dart';

import '../domain/money.dart';
import '../models/models.dart';
import '../services/backup_service.dart';
import '../services/csv_service.dart';
import '../state/app_state.dart';
import '../widgets/common.dart';
import 'expenses_screen.dart';
import 'report_breakdown_screens.dart';

class _ReportData {
  final DaySummary day;
  final RangeSummary range;
  final List<MonthSummary> months;
  final List<TopProduct> top;
  final int stockValue;
  final List<StaffSales> staffSales;
  final List<Product> slow;
  final List<CashMovement> cashMovements;
  const _ReportData(
    this.day,
    this.range,
    this.months,
    this.top,
    this.stockValue,
    this.staffSales,
    this.slow,
    this.cashMovements,
  );
}

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  DateTime _day = DateTime.now();
  late DateTimeRange _range;
  final _counted = TextEditingController();
  Future<_ReportData>? _future;
  int _seenRevision = -1;
  bool _showAllTop = false;
  bool _showAllSlow = false;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _range = DateTimeRange(start: DateTime(now.year, now.month, 1), end: now);
  }

  @override
  void dispose() {
    _counted.dispose();
    super.dispose();
  }

  Future<_ReportData> _load(AppState state) async {
    final r = await Future.wait<dynamic>([
      state.repo.daySummary(_day),
      state.repo.rangeSummary(_range.start, _range.end),
      state.repo.monthlySummary(_day.year),
      state.repo.topProducts(_range.start, _range.end, limit: 10),
      state.repo.stockValue(),
      state.repo.staffSales(_range.start, _range.end),
      state.repo.slowProducts(_range.start, _range.end, limit: 10),
      state.repo.listCashMovements(day: _day),
    ]);
    return _ReportData(
      r[0] as DaySummary,
      r[1] as RangeSummary,
      r[2] as List<MonthSummary>,
      r[3] as List<TopProduct>,
      r[4] as int,
      r[5] as List<StaffSales>,
      r[6] as List<Product>,
      r[7] as List<CashMovement>,
    );
  }

  void _reload(AppState state) => setState(() => _future = _load(state));

  Future<void> _exportSales(AppState state) async {
    final sales = await state.repo.listSales(
      from: _range.start,
      to: _range.end,
      limit: 10000,
    );
    final payments = await state.repo.salePaymentsFor([
      for (final sale in sales)
        if (sale.id != null) sale.id!,
    ]);
    final path = await BackupService.exportTextFile(
      suggestedName: 'sales.csv',
      content: salesToCsv(sales, paymentsBySale: payments),
    );
    if (mounted && path != null) showSnack(context, state.s.saved);
  }

  Future<void> _exportCredit(AppState state) async {
    final entries = await state.repo.creditLedgerWithNames();
    final balances = await state.repo.receivables();
    final path = await BackupService.exportTextFile(
      suggestedName: 'credit.csv',
      content:
          '${creditLedgerToCsv(entries)}\r\n\r\n'
          '${customerBalancesToCsv(balances)}',
    );
    if (mounted && path != null) showSnack(context, state.s.saved);
  }

  Future<void> _exportStock(AppState state) async {
    final products = await state.repo.listProducts();
    final path = await BackupService.exportTextFile(
      suggestedName: 'stock.csv',
      content: stockToCsv(products),
    );
    if (mounted && path != null) showSnack(context, state.s.saved);
  }

  Future<void> _addCashMovement(AppState state) async {
    final s = state.s;
    var kind = 'opening';
    final amount = TextEditingController();
    final note = TextEditingController();
    final kinds = <(String, String)>[
      ('opening', s.openingFloat),
      ('in', s.cashIn),
      ('out', s.cashOut),
    ];
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          insetPadding: dialogInset(ctx),
          scrollable: true,
          title: Text(s.addCashMovement),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final entry in kinds)
                      ChoiceChip(
                        label: Text(entry.$2),
                        selected: kind == entry.$1,
                        onSelected: (_) => setLocal(() => kind = entry.$1),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                NumberField(
                  controller: amount,
                  label: s.amount,
                  suffix: state.settings.currencyLabel,
                ),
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
      ),
    );
    if (ok != true || !mounted) return;
    final value = parseMmk(amount.text);
    if (value == null || value <= 0) {
      showSnack(context, s.invalidNumber);
      return;
    }
    try {
      await state.repo.addCashMovement(
        kind: kind,
        amount: value,
        note: note.text.trim(),
        actor: state.actor,
      );
      state.bump();
      if (mounted) showSnack(context, s.saved);
    } catch (e) {
      if (mounted) showSnack(context, '${s.error}: $e');
    }
  }

  String _cashKindLabel(AppState state, String kind) => switch (kind) {
    'opening' => state.s.openingFloat,
    'in' => state.s.cashIn,
    'out' => state.s.cashOut,
    _ => kind,
  };

  Widget _byMethod(AppState state, Map<PaymentMethod, int> byMethod) {
    final s = state.s;
    final entries = [
      for (final m in PaymentMethod.values)
        if ((byMethod[m] ?? 0) != 0) m,
    ];
    if (entries.isEmpty) {
      return Align(
        alignment: Alignment.centerLeft,
        child: Chip(
          label: Text(
            '${PaymentMethod.cash.label(s.en)} · ${formatMmk(0, state.settings.currencyLabel)}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      );
    }
    return Align(
      alignment: Alignment.centerLeft,
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final m in entries)
            Chip(
              label: Text(
                '${m.label(s.en)} · ${formatMmk(byMethod[m] ?? 0, state.settings.currencyLabel)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
      ),
    );
  }

  Widget _summaryBox(String label, String value, IconData icon) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20),
            const SizedBox(height: 6),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                maxLines: 1,
                style: Theme.of(
                  context,
                ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = state.s;
    final label = state.settings.currencyLabel;
    if (_future == null || _seenRevision != state.revision) {
      _seenRevision = state.revision;
      _future = _load(state);
    }
    return FutureBuilder<_ReportData>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) {
          return ErrorRetry(
            s: s,
            error: snap.error!,
            onRetry: () => _reload(state),
          );
        }
        final data = snap.data!;
        final counted = parseMmk(_counted.text);
        return RefreshIndicator(
          onRefresh: () async => _reload(state),
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1400),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.assessment_outlined),
                      label: Text(
                        s.allReports,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(52),
                      ),
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const AllReportsScreen(),
                        ),
                      ),
                    ),
                  ),
                  if (state.isOwner)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: FilledButton.icon(
                        icon: const Icon(Icons.payments_outlined),
                        label: Text(
                          s.expenses,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(52),
                        ),
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const ExpensesScreen(),
                          ),
                        ),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    // Three boxes at 320dp are ~90dp each: Burmese label
                    // and MMK value both truncate. Stack full-width
                    // below 400dp available, three-across above it.
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final boxes = [
                          _summaryBox(
                            s.todaySales,
                            formatMmk(data.day.totalSales, label),
                            Icons.trending_up_outlined,
                          ),
                          if (state.isOwner)
                            _summaryBox(
                              s.stockValue,
                              formatMmk(data.stockValue, label),
                              Icons.inventory_2_outlined,
                            )
                          else
                            _summaryBox(
                              s.rangeSummary,
                              formatMmk(data.range.totalSales, label),
                              Icons.date_range_outlined,
                            ),
                          _summaryBox(
                            s.saleCount,
                            formatQty(data.day.saleCount),
                            Icons.receipt_long_outlined,
                          ),
                        ];
                        if (constraints.maxWidth < 400) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              boxes[0],
                              const SizedBox(height: 8),
                              boxes[1],
                              const SizedBox(height: 8),
                              boxes[2],
                            ],
                          );
                        }
                        return Row(
                          children: [
                            Expanded(child: boxes[0]),
                            const SizedBox(width: 8),
                            Expanded(child: boxes[1]),
                            const SizedBox(width: 8),
                            Expanded(child: boxes[2]),
                          ],
                        );
                      },
                    ),
                  ),
                  SectionCard(
                    title: s.dailyClose,
                    icon: Icons.summarize_outlined,
                    trailing: IconButton(
                      tooltip: s.date,
                      icon: const Icon(Icons.calendar_month_outlined),
                      onPressed: () async {
                        final now = DateTime.now();
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: _day,
                          firstDate: DateTime(now.year - 5),
                          lastDate: DateTime(now.year + 1),
                        );
                        if (picked != null && mounted) {
                          setState(() => _day = picked);
                          _reload(state);
                        }
                      },
                    ),
                    child: Column(
                      children: [
                        InfoRow(label: s.date, value: Text(fmtDate(_day))),
                        InfoRow(
                          label: s.todaySales,
                          bold: true,
                          value: MoneyText(data.day.totalSales, label: label),
                        ),
                        if (state.isOwner)
                          InfoRow(
                            label: s.profit,
                            value: MoneyText(data.day.profit, label: label),
                          ),
                        InfoRow(
                          label: s.saleCount,
                          value: Text(formatQty(data.day.saleCount)),
                        ),
                        const Divider(),
                        Text(
                          s.byPaymentMethod,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        _byMethod(state, data.day.byMethod),
                        const Divider(),
                        InfoRow(
                          label: s.openingFloat,
                          value: MoneyText(data.day.openingFloat, label: label),
                        ),
                        InfoRow(
                          label: s.cashSales,
                          value: MoneyText(data.day.cashSales, label: label),
                        ),
                        if (data.day.cashRefunds > 0)
                          InfoRow(
                            label: s.cashRefunds,
                            value: MoneyText(
                              -data.day.cashRefunds,
                              label: label,
                            ),
                          ),
                        if (data.day.cashExpenses > 0)
                          InfoRow(
                            label: s.cashExpenses,
                            value: MoneyText(
                              -data.day.cashExpenses,
                              label: label,
                            ),
                          ),
                        if (data.day.cashIn > 0)
                          InfoRow(
                            label: s.cashIn,
                            value: MoneyText(data.day.cashIn, label: label),
                          ),
                        if (data.day.cashOut > 0)
                          InfoRow(
                            label: s.cashOut,
                            value: MoneyText(-data.day.cashOut, label: label),
                          ),
                        InfoRow(
                          label: s.cashExpected,
                          bold: true,
                          value: MoneyText(data.day.cashExpected, label: label),
                        ),
                        NumberField(
                          controller: _counted,
                          label: s.cashCounted,
                          suffix: label,
                          onChanged: (_) => setState(() {}),
                        ),
                        if (counted != null)
                          InfoRow(
                            label: s.difference,
                            bold: true,
                            value: MoneyText(
                              counted - data.day.cashExpected,
                              label: label,
                            ),
                          ),
                        if (data.day.creditGiven > 0)
                          InfoRow(
                            label: s.creditGiven,
                            value: MoneyText(
                              data.day.creditGiven,
                              label: label,
                            ),
                          ),
                        if (data.day.refundsTotal > 0)
                          InfoRow(
                            label: s.refunds,
                            value: MoneyText(
                              data.day.refundsTotal,
                              label: label,
                            ),
                          ),
                        if (state.isOwner) ...[
                          const Divider(),
                          InfoRow(
                            label: s.expenses,
                            value: MoneyText(data.day.expenses, label: label),
                          ),
                          InfoRow(
                            label: s.netProfit,
                            bold: true,
                            value: MoneyText(data.day.netProfit, label: label),
                          ),
                        ],
                        if (data.cashMovements.isNotEmpty) ...[
                          const Divider(),
                          Text(
                            s.cashMovement,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                        ],
                        for (final movement in data.cashMovements)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            dense: true,
                            leading: Icon(
                              movement.kind == 'out'
                                  ? Icons.arrow_upward
                                  : Icons.arrow_downward,
                            ),
                            title: Text(_cashKindLabel(state, movement.kind)),
                            subtitle: Text(
                              [
                                fmtDateTime(movement.createdAt),
                                if (movement.note.isNotEmpty) movement.note,
                                if (movement.actor.isNotEmpty) movement.actor,
                              ].join(' · '),
                            ),
                            trailing: moneyCap(
                              MoneyText(movement.amount, label: label),
                            ),
                          ),
                        if (state.isOwner) ...[
                          const SizedBox(height: 8),
                          OutlinedButton.icon(
                            icon: const Icon(Icons.add),
                            label: Text(
                              s.addCashMovement,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size.fromHeight(48),
                            ),
                            onPressed: () => _addCashMovement(state),
                          ),
                        ],
                      ],
                    ),
                  ),
                  SectionCard(
                    title: s.rangeSummary,
                    icon: Icons.date_range_outlined,
                    trailing: IconButton(
                      tooltip: s.customRange,
                      icon: const Icon(Icons.calendar_month_outlined),
                      onPressed: () async {
                        final now = DateTime.now();
                        final picked = await showDateRangePicker(
                          context: context,
                          firstDate: DateTime(now.year - 5),
                          lastDate: DateTime(now.year + 1),
                          initialDateRange: _range,
                        );
                        if (picked != null && mounted) {
                          setState(() => _range = picked);
                          _reload(state);
                        }
                      },
                    ),
                    child: Column(
                      children: [
                        InfoRow(
                          label: s.date,
                          value: Text(
                            '${fmtDate(_range.start)} – ${fmtDate(_range.end)}',
                          ),
                        ),
                        InfoRow(
                          label: s.total,
                          bold: true,
                          value: MoneyText(data.range.totalSales, label: label),
                        ),
                        if (state.isOwner) ...[
                          InfoRow(
                            label: s.profit,
                            value: MoneyText(data.range.profit, label: label),
                          ),
                          InfoRow(
                            label: s.expenses,
                            value: MoneyText(data.range.expenses, label: label),
                          ),
                          InfoRow(
                            label: s.netProfit,
                            bold: true,
                            value: MoneyText(
                              data.range.netProfit,
                              label: label,
                            ),
                          ),
                        ],
                        InfoRow(
                          label: s.saleCount,
                          value: Text(formatQty(data.range.saleCount)),
                        ),
                        const Divider(),
                        _byMethod(state, data.range.byMethod),
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          icon: const Icon(Icons.upload_file_outlined),
                          label: Text(
                            s.exportCsv,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          onPressed: () => _exportSales(state),
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          icon: const Icon(Icons.handshake_outlined),
                          label: Text(
                            s.exportCreditCsv,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          onPressed: () => _exportCredit(state),
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          icon: const Icon(Icons.inventory_2_outlined),
                          label: Text(
                            s.exportStockCsv,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          onPressed: () => _exportStock(state),
                        ),
                      ],
                    ),
                  ),
                  SectionCard(
                    title: s.topProducts,
                    icon: Icons.emoji_events_outlined,
                    child: data.top.isEmpty
                        ? Text(s.noData)
                        : Column(
                            children: [
                              for (
                                var i = 0;
                                i <
                                    (_showAllTop
                                        ? data.top.length
                                        : (data.top.length > 5
                                              ? 5
                                              : data.top.length));
                                i++
                              )
                                ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  dense: true,
                                  leading: CircleAvatar(
                                    radius: 14,
                                    child: Text('${i + 1}'),
                                  ),
                                  title: Text(
                                    data.top[i].name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  subtitle: Text(
                                    formatQty(data.top[i].qtyBase),
                                  ),
                                  trailing: moneyCap(
                                    MoneyText(
                                      data.top[i].revenue,
                                      label: label,
                                    ),
                                  ),
                                ),
                              if (data.top.length > 5)
                                TextButton(
                                  onPressed: () => setState(
                                    () => _showAllTop = !_showAllTop,
                                  ),
                                  child: Text(
                                    _showAllTop ? s.showLess : s.seeAll,
                                  ),
                                ),
                            ],
                          ),
                  ),
                  Builder(
                    builder: (context) {
                      final now = DateTime.now();
                      final months = [
                        for (final m in data.months)
                          if (m.totalSales != 0 ||
                              m.expenses != 0 ||
                              m.saleCount != 0 ||
                              (m.year == now.year && m.month == now.month))
                            m,
                      ];
                      final hasData = months.any(
                        (m) =>
                            m.totalSales != 0 ||
                            m.expenses != 0 ||
                            m.saleCount != 0,
                      );
                      return SectionCard(
                        title: '${s.monthlySummary} · ${_day.year}',
                        icon: Icons.bar_chart_outlined,
                        child: !hasData
                            ? Text(s.noData)
                            : Column(
                                children: [
                                  for (final m in months)
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 6,
                                      ),
                                      child: Row(
                                        children: [
                                          SizedBox(
                                            width: 64,
                                            child: Text(
                                              '${m.year}-${m.month}',
                                              maxLines: 1,
                                            ),
                                          ),
                                          Expanded(
                                            child: FittedBox(
                                              fit: BoxFit.scaleDown,
                                              alignment: Alignment.centerRight,
                                              child: Text(
                                                formatMmk(m.totalSales, label),
                                                maxLines: 1,
                                              ),
                                            ),
                                          ),
                                          if (state.isOwner)
                                            Expanded(
                                              child: FittedBox(
                                                fit: BoxFit.scaleDown,
                                                alignment:
                                                    Alignment.centerRight,
                                                child: Text(
                                                  formatMmk(m.netProfit, label),
                                                  maxLines: 1,
                                                  style: const TextStyle(
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                ],
                              ),
                      );
                    },
                  ),
                  Card(
                    margin: const EdgeInsets.symmetric(vertical: 8),
                    child: ExpansionTile(
                      leading: const Icon(Icons.badge_outlined),
                      title: Text(s.staffSales),
                      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      children: [
                        if (data.staffSales.isEmpty)
                          Align(
                            alignment: Alignment.centerLeft,
                            child: Text(s.noData),
                          )
                        else
                          for (final staff in data.staffSales)
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              dense: true,
                              leading: const Icon(Icons.person_outline),
                              title: Text(
                                staff.actor.isEmpty ? s.staff : staff.actor,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                '${s.saleCount}: ${formatQty(staff.saleCount)}'
                                '${state.isOwner ? ' · ${s.profit}: ${formatMmk(staff.profit, label)}' : ''}',
                              ),
                              trailing: moneyCap(
                                MoneyText(staff.totalSales, label: label),
                              ),
                            ),
                      ],
                    ),
                  ),
                  Card(
                    margin: const EdgeInsets.symmetric(vertical: 8),
                    child: ExpansionTile(
                      leading: const Icon(Icons.hourglass_empty_outlined),
                      title: Text(s.slowProducts),
                      subtitle: data.slow.isEmpty
                          ? null
                          : Text('${data.slow.length}'),
                      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      children: [
                        if (data.slow.isEmpty)
                          Align(
                            alignment: Alignment.centerLeft,
                            child: Text(s.noData),
                          )
                        else ...[
                          for (final product
                              in (_showAllSlow ? data.slow : data.slow.take(5)))
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              dense: true,
                              leading: const Icon(Icons.inventory_2_outlined),
                              title: Text(
                                product.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                '${s.stockQty}: ${formatQty(product.stockBaseQty)} ${product.baseUnit}',
                              ),
                              trailing: moneyCap(
                                MoneyText(product.retailPrice, label: label),
                              ),
                            ),
                          if (data.slow.length > 5)
                            TextButton(
                              onPressed: () =>
                                  setState(() => _showAllSlow = !_showAllSlow),
                              child: Text(_showAllSlow ? s.showLess : s.seeAll),
                            ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
