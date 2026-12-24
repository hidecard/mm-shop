import 'package:flutter/material.dart';

import '../domain/money.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import '../widgets/common.dart';
import 'customers_screen.dart';
import 'expenses_screen.dart';
import 'pos_screen.dart';
import 'products_screen.dart';
import 'stock_screen.dart';

class _DashData {
  final DashboardData data;
  final List<Product> lowStock;
  final List<Product> expiring;
  final bool hasSample;
  final List<int> last7;
  const _DashData(
      this.data, this.lowStock, this.expiring, this.hasSample, this.last7);
}

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  Future<_DashData>? _future;
  int _seenRevision = -1;

  Future<_DashData> _load(AppState state) async {
    final results = await Future.wait<dynamic>([
      state.repo.dashboard(),
      state.repo.lowStock(),
      state.repo.expiringSoon(30),
      state.repo.hasSampleData(),
      state.repo.last7DaysSales(),
    ]);
    return _DashData(
      results[0] as DashboardData,
      results[1] as List<Product>,
      results[2] as List<Product>,
      results[3] as bool,
      results[4] as List<int>,
    );
  }

  Widget _heroCard(AppState state, _DashData d, String label) {
    final s = state.s;
    final scheme = Theme.of(context).colorScheme;
    final maxV = d.last7.fold<int>(0, (a, b) => a > b ? a : b);
    return Card(
      color: scheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(s.todaySales,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: scheme.onPrimaryContainer)),
            const SizedBox(height: 4),
            Text(formatMmk(d.data.todaySales, label),
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: scheme.onPrimaryContainer)),
            Text('${s.saleCount}: ${formatQty(d.data.todayCount)}',
                style: TextStyle(color: scheme.onPrimaryContainer)),
            const SizedBox(height: 16),
            Text(s.last7Days,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onPrimaryContainer)),
            const SizedBox(height: 8),
            SizedBox(
              height: 72,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var i = 0; i < d.last7.length; i++)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Container(
                              height: maxV == 0
                                  ? 4
                                  : 8 + 48.0 * d.last7[i] / maxV,
                              decoration: BoxDecoration(
                                color: i == d.last7.length - 1
                                    ? scheme.primary
                                    : scheme.primary.withValues(alpha: 0.45),
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                                '${DateTime.now().subtract(Duration(days: 6 - i)).day}',
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(
                                        color: scheme.onPrimaryContainer)),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _quickActions(AppState state) {
    final s = state.s;
    final actions = <(IconData, String, Widget)>[
      (Icons.point_of_sale, s.newSale, const PosScreen()),
      (Icons.add_box_outlined, s.addProduct, const ProductsScreen()),
      (Icons.payments_outlined, s.expenses, const ExpensesScreen()),
      (Icons.fact_check_outlined, s.stocktake, const StockScreen()),
      (Icons.people_outline, s.customers, const CustomersScreen()),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final a in actions)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: FilledButton.tonalIcon(
                  icon: Icon(a.$1),
                  label: Text(a.$2),
                  style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 48)),
                  onPressed: () => Navigator.push(context,
                      MaterialPageRoute(builder: (_) => a.$3)),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _statCard(String label, String value, IconData icon) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon,
                  size: 24,
                  color:
                      Theme.of(context).colorScheme.onPrimaryContainer),
            ),
            const SizedBox(height: 10),
            Text(value,
                style: Theme.of(context).textTheme.headlineSmall,
                maxLines: 1,
                overflow: TextOverflow.ellipsis),
            Text(label, style: Theme.of(context).textTheme.bodyMedium),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = state.s;
    if (_future == null || _seenRevision != state.revision) {
      _seenRevision = state.revision;
      _future = _load(state);
    }
    final lastBackup = state.settings.lastBackupAt;
    final backupOld = lastBackup == null ||
        (DateTime.tryParse(lastBackup) == null) ||
        DateTime.now().difference(DateTime.parse(lastBackup)).inDays > 7;
    return RefreshIndicator(
      onRefresh: () async => setState(() => _future = _load(state)),
      child: FutureBuilder<_DashData>(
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
          final d = snap.data!;
          final data = d.data;
          final label = state.settings.currencyLabel;
          final width = MediaQuery.sizeOf(context).width;
          final columns = width >= 1100 ? 4 : (width >= 600 ? 3 : 2);
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (backupOld)
                Card(
                  color: Theme.of(context).colorScheme.errorContainer,
                  child: ListTile(
                    leading: const Icon(Icons.backup_outlined),
                    title: Text(s.backupReminder),
                    subtitle: Text(
                        '${s.lastBackup}: ${lastBackup ?? s.never}'),
                  ),
                ),
              if (d.hasSample)
                Card(
                  color: Theme.of(context).colorScheme.secondaryContainer,
                  child: ListTile(
                    leading: const Icon(Icons.science_outlined),
                    title: Text(s.sampleData),
                    subtitle: Text(s.sampleDataNote),
                    trailing: state.isOwner
                        ? FilledButton(
                            onPressed: () async {
                              final ok = await confirmDialog(context,
                                  s: s,
                                  title: s.clearSampleData,
                                  message: s.deleteConfirm,
                                  destructive: true);
                              if (!ok || !context.mounted) return;
                              await state.repo
                                  .clearSampleData(actor: state.actor);
                              state.bump();
                            },
                            child: Text(s.clearSampleData),
                          )
                        : null,
                  ),
                ),
              _heroCard(state, d, label),
              _quickActions(state),
              GridView.count(
                crossAxisCount: columns,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                childAspectRatio: 1.25,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                children: [
                  if (state.isOwner)
                    _statCard(s.profit, formatMmk(data.todayProfit, label),
                        Icons.trending_up),
                  if (state.isOwner)
                    _statCard(s.todayExpenses,
                        formatMmk(data.todayExpenses, label),
                        Icons.payments_outlined),
                  if (state.isOwner)
                    _statCard(s.netProfit,
                        formatMmk(data.todayNetProfit, label),
                        Icons.account_balance_wallet_outlined),
                  _statCard(s.saleCount, formatQty(data.todayCount),
                      Icons.receipt_long_outlined),
                  _statCard(s.creditOutstanding,
                      formatMmk(data.creditOutstanding, label),
                      Icons.handshake_outlined),
                  _statCard(s.supplierOwed,
                      formatMmk(data.supplierOwed, label),
                      Icons.local_shipping_outlined),
                  _statCard(s.stockValue, formatMmk(data.stockValue, label),
                      Icons.inventory_2_outlined),
                  _statCard(s.lowStock, formatQty(data.lowStockCount),
                      Icons.warning_amber_outlined),
                  _statCard(s.expiring, formatQty(data.expiringCount),
                      Icons.schedule_outlined),
                ],
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: FilledButton.icon(
                  icon: const Icon(Icons.payments_outlined),
                  label: Text(s.expenses),
                  style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(52)),
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const ExpensesScreen()),
                  ),
                ),
              ),
              SectionCard(
                title: s.lowStock,
                icon: Icons.warning_amber_outlined,
                child: d.lowStock.isEmpty
                    ? Text(s.noData)
                    : Column(
                        children: d.lowStock
                            .map((p) => ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  onTap: () => Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                          builder: (_) =>
                                              const StockScreen())),
                                  title: Text(p.name),
                                  subtitle: Text(
                                      '${s.stockQty}: ${formatQty(p.stockBaseQty)} ${p.baseUnit}'),
                                  trailing: p.isSample ? SampleBadge(s.sample) : null,
                                ))
                            .toList(),
                      ),
              ),
              SectionCard(
                title: s.expiring,
                icon: Icons.schedule_outlined,
                child: d.expiring.isEmpty
                    ? Text(s.noData)
                    : Column(
                        children: d.expiring
                            .map((p) => ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: Text(p.name),
                                  subtitle: Text(
                                      '${s.expiryDate}: ${p.expiryDate ?? '-'} · ${formatQty(p.stockBaseQty)} ${p.baseUnit}'),
                                  trailing: p.isSample ? SampleBadge(s.sample) : null,
                                ))
                            .toList(),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}
