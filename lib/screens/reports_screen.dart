import 'package:flutter/material.dart';

import '../domain/money.dart';
import '../models/models.dart';
import '../services/backup_service.dart';
import '../services/csv_service.dart';
import '../state/app_state.dart';
import '../widgets/common.dart';

class _ReportData {
  final DaySummary day;
  final RangeSummary range;
  final List<MonthSummary> months;
  final List<TopProduct> top;
  final int stockValue;
  const _ReportData(
      this.day, this.range, this.months, this.top, this.stockValue);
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
    ]);
    return _ReportData(
      r[0] as DaySummary,
      r[1] as RangeSummary,
      r[2] as List<MonthSummary>,
      r[3] as List<TopProduct>,
      r[4] as int,
    );
  }

  void _reload(AppState state) => setState(() => _future = _load(state));

  Future<void> _exportSales(AppState state) async {
    final sales = await state.repo
        .listSales(from: _range.start, to: _range.end, limit: 10000);
    final path = await BackupService.exportTextFile(
      suggestedName: 'sales.csv',
      content: salesToCsv(sales),
    );
    if (mounted && path != null) showSnack(context, state.s.saved);
  }

  Widget _byMethod(AppState state, Map<PaymentMethod, int> byMethod) {
    final s = state.s;
    return Column(
      children: [
        for (final method in PaymentMethod.values)
          InfoRow(
            label: method.label(s.en),
            value: MoneyText(byMethod[method] ?? 0,
                label: state.settings.currencyLabel),
          ),
      ],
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
              s: s, error: snap.error!, onRetry: () => _reload(state));
        }
        final data = snap.data!;
        final counted = parseMmk(_counted.text);
        return RefreshIndicator(
          onRefresh: () async => _reload(state),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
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
                        value:
                            MoneyText(data.day.totalSales, label: label)),
                    if (state.isOwner)
                      InfoRow(
                          label: s.profit,
                          value: MoneyText(data.day.profit, label: label)),
                    InfoRow(
                        label: s.saleCount,
                        value: Text(formatQty(data.day.saleCount))),
                    const Divider(),
                    Text(s.byPaymentMethod,
                        style: Theme.of(context).textTheme.titleSmall),
                    _byMethod(state, data.day.byMethod),
                    const Divider(),
                    InfoRow(
                        label: s.cashExpected,
                        bold: true,
                        value:
                            MoneyText(data.day.cashExpected, label: label)),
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
                        value: MoneyText(counted - data.day.cashExpected,
                            label: label),
                      ),
                    InfoRow(
                        label: s.creditGiven,
                        value:
                            MoneyText(data.day.creditGiven, label: label)),
                    InfoRow(
                        label: s.refunds,
                        value:
                            MoneyText(data.day.refundsTotal, label: label)),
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
                            '${fmtDate(_range.start)} – ${fmtDate(_range.end)}')),
                    InfoRow(
                        label: s.total,
                        bold: true,
                        value:
                            MoneyText(data.range.totalSales, label: label)),
                    if (state.isOwner)
                      InfoRow(
                          label: s.profit,
                          value: MoneyText(data.range.profit, label: label)),
                    InfoRow(
                        label: s.saleCount,
                        value: Text(formatQty(data.range.saleCount))),
                    const Divider(),
                    _byMethod(state, data.range.byMethod),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.upload_file_outlined),
                      label: Text(s.exportCsv),
                      onPressed: () => _exportSales(state),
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
                          for (var i = 0; i < data.top.length; i++)
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: CircleAvatar(child: Text('${i + 1}')),
                              title: Text(data.top[i].name),
                              subtitle:
                                  Text(formatQty(data.top[i].qtyBase)),
                              trailing:
                                  MoneyText(data.top[i].revenue, label: label),
                            ),
                        ],
                      ),
              ),
              SectionCard(
                title: '${s.monthlySummary} · ${_day.year}',
                icon: Icons.bar_chart_outlined,
                child: data.months.isEmpty
                    ? Text(s.noData)
                    : SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: DataTable(
                          columns: [
                            DataColumn(label: Text(s.month)),
                            DataColumn(label: Text(s.total), numeric: true),
                            if (state.isOwner)
                              DataColumn(
                                  label: Text(s.profit), numeric: true),
                            DataColumn(
                                label: Text(s.saleCount), numeric: true),
                          ],
                          rows: data.months
                              .map((m) => DataRow(cells: [
                                    DataCell(Text('${m.year}-${m.month}')),
                                    DataCell(
                                        Text(formatMmk(m.totalSales, label))),
                                    if (state.isOwner)
                                      DataCell(
                                          Text(formatMmk(m.profit, label))),
                                    DataCell(
                                        Text(formatQty(m.saleCount))),
                                  ]))
                              .toList(),
                        ),
                      ),
              ),
              SectionCard(
                title: s.stockValue,
                icon: Icons.inventory_2_outlined,
                child: InfoRow(
                    label: s.stockValue,
                    bold: true,
                    value: MoneyText(data.stockValue, label: label)),
              ),
            ],
          ),
        );
      },
    );
  }
}
