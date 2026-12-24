import 'package:flutter/material.dart';

import '../l10n/strings.dart';
import '../state/app_state.dart';
import '../widgets/common.dart';
import 'catalog_screens.dart';
import 'customers_screen.dart';
import 'dashboard_screen.dart';
import 'expenses_screen.dart';
import 'ledger_screens.dart';
import 'pos_screen.dart';
import 'products_screen.dart';
import 'report_breakdown_screens.dart';
import 'reports_screen.dart';
import 'sales_screen.dart';
import 'settings_screen.dart';
import 'stock_screen.dart';
import 'suppliers_screen.dart';
import 'table_screen.dart';

/// Form-factor layouts (Smith design order):
/// - Phone (<600dp): bottom nav (5) + top app bar, single column.
/// - Tablet (600-1024dp): navigation rail, short labels.
/// - Desktop (>=1024dp): permanent expanded side nav bar with
///   grouped sections, shop header and user footer; no top bar.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _Dest {
  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final int? pageIndex;
  final Widget Function()? builder;
  final bool ownerOnly;
  const _Dest(
    this.icon,
    this.selectedIcon,
    this.label, {
    this.pageIndex,
    this.builder,
    this.ownerOnly = false,
  });
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  static const _pages = <Widget>[
    DashboardScreen(),
    PosScreen(),
    ProductsScreen(),
    ReportsScreen(),
    _MoreScreen(),
  ];

  List<(String, List<_Dest>)> _groups(AppState state, Strings s) {
    final f = state.settings;
    final groups = <(String, List<_Dest>)>[
      (
        '',
        [
          _Dest(
            Icons.dashboard_outlined,
            Icons.dashboard,
            s.navHome,
            pageIndex: 0,
          ),
          _Dest(
            Icons.shopping_cart_outlined,
            Icons.shopping_cart,
            s.navPos,
            pageIndex: 1,
          ),
          if (f.tableMode)
            _Dest(
              Icons.table_restaurant_outlined,
              Icons.table_restaurant,
              s.tables,
              builder: () => const TablesScreen(),
            ),
          _Dest(
            Icons.inventory_2_outlined,
            Icons.inventory_2,
            s.navProducts,
            pageIndex: 2,
          ),
        ],
      ),
      (
        s.stock,
        [
          _Dest(
            Icons.warehouse_outlined,
            Icons.warehouse,
            s.stock,
            builder: () => const StockScreen(),
          ),
          if (f.featureCategory)
            _Dest(
              Icons.category_outlined,
              Icons.category,
              s.categories,
              builder: () => const CategoriesScreen(),
            ),
          if (f.featureUnit)
            _Dest(
              Icons.layers_outlined,
              Icons.layers,
              s.unitsList,
              builder: () => const UnitsScreen(),
            ),
          if (f.featureExpiry)
            _Dest(
              Icons.event_outlined,
              Icons.event,
              s.expiryList,
              builder: () => const ExpiryScreen(),
            ),
          _Dest(
            Icons.price_change_outlined,
            Icons.price_change,
            s.purchasePriceList,
            builder: () => const PurchasePriceScreen(),
            ownerOnly: true,
          ),
        ],
      ),
      (
        s.customers,
        [
          if (f.featureCustomer)
            _Dest(
              Icons.people_outline,
              Icons.people,
              s.customers,
              builder: () => const CustomersScreen(),
            ),
          _Dest(
            Icons.handshake_outlined,
            Icons.handshake,
            s.receivables,
            builder: () => const ReceivablesScreen(),
          ),
          if (f.featureSupplier)
            _Dest(
              Icons.local_shipping_outlined,
              Icons.local_shipping,
              s.suppliers,
              builder: () => const SuppliersScreen(),
              ownerOnly: true,
            ),
          _Dest(
            Icons.account_balance_wallet_outlined,
            Icons.account_balance_wallet,
            s.payables,
            builder: () => const PayablesScreen(),
            ownerOnly: true,
          ),
        ],
      ),
      (
        s.sales,
        [
          _Dest(
            Icons.receipt_long_outlined,
            Icons.receipt_long,
            s.sales,
            builder: () => const SalesScreen(),
          ),
          _Dest(
            Icons.pause_circle_outline,
            Icons.pause_circle,
            s.heldSales,
            builder: () => const HeldSalesScreen(),
          ),
          _Dest(
            Icons.calendar_month_outlined,
            Icons.calendar_month,
            s.dailySales,
            builder: () => const DailySalesScreen(),
          ),
          _Dest(
            Icons.shopping_bag_outlined,
            Icons.shopping_bag,
            s.dailyPurchases,
            builder: () => const DailyPurchasesScreen(),
            ownerOnly: true,
          ),
        ],
      ),
      (
        s.reports,
        [
          _Dest(
            Icons.bar_chart_outlined,
            Icons.bar_chart,
            s.navReports,
            pageIndex: 3,
          ),
          _Dest(
            Icons.trending_up_outlined,
            Icons.trending_up,
            s.salesReport,
            builder: () => const SalesReportScreen(),
          ),
          _Dest(
            Icons.shopping_cart_checkout_outlined,
            Icons.shopping_cart_checkout,
            s.purchaseReport,
            builder: () => const PurchaseReportScreen(),
            ownerOnly: true,
          ),
          _Dest(
            Icons.savings_outlined,
            Icons.savings,
            s.profitReport,
            builder: () => const ProfitReportScreen(),
            ownerOnly: true,
          ),
          _Dest(
            Icons.payments_outlined,
            Icons.payments,
            s.expenses,
            builder: () => const ExpensesScreen(),
            ownerOnly: true,
          ),
          _Dest(
            Icons.badge_outlined,
            Icons.badge,
            s.staffExpenses,
            builder: () => const StaffExpensesScreen(),
            ownerOnly: true,
          ),
        ],
      ),
      (
        '',
        [
          _Dest(
            Icons.grid_view_outlined,
            Icons.grid_view,
            s.navMore,
            pageIndex: 4,
          ),
          _Dest(
            Icons.settings_outlined,
            Icons.settings,
            s.settings,
            builder: () => const SettingsScreen(),
            ownerOnly: true,
          ),
        ],
      ),
    ];
    if (state.isOwner) return groups;
    // Cashier: hide every owner-only destination (cost/profit/
    // settings/users/licence/backup/wipe live behind these).
    return [
      for (final (title, dests) in groups)
        (title, dests.where((d) => !d.ownerOnly).toList()),
    ].where((g) => g.$2.isNotEmpty).toList();
  }

  void _open(_Dest d) {
    if (d.pageIndex != null) {
      setState(() => _index = d.pageIndex!);
      return;
    }
    // No wrapping Scaffold here: each pushed screen owns exactly
    // one AppBar (wrapping caused the duplicate title/back rows).
    Navigator.push(context, MaterialPageRoute(builder: (_) => d.builder!()));
  }

  String _staffPill(AppState state, Strings s) {
    final role = state.isOwner ? s.owner : s.cashier;
    final name = state.currentStaff?.name.trim() ?? '';
    if (name.isEmpty || name == role) return role;
    return '$name · $role';
  }

  Widget _sideNav(AppState state, Strings s) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 264,
      color: scheme.surfaceContainerLow,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    Icons.storefront_outlined,
                    color: scheme.onPrimaryContainer,
                    size: 28,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    state.settings.shopName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(vertical: 8),
              children: [
                for (final (title, dests) in _groups(state, s)) ...[
                  if (title.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 6),
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  for (final d in dests)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 2,
                      ),
                      child: ListTile(
                        dense: true,
                        minTileHeight: 48,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        selected: d.pageIndex == _index,
                        selectedTileColor: scheme.primaryContainer,
                        leading: Icon(
                          d.pageIndex == _index ? d.selectedIcon : d.icon,
                        ),
                        title: Text(
                          d.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        onTap: () => _open(d),
                      ),
                    ),
                ],
              ],
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 8, 16),
            child: Row(
              children: [
                const Icon(Icons.person_outline),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _staffPill(state, s),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IconButton(
                  tooltip: s.logout,
                  icon: const Icon(Icons.logout),
                  onPressed: state.signOut,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = state.s;
    final width = context.screenWidth;
    final desktop = width >= 1024;
    final tablet = width >= 600 && !desktop;
    final body = IndexedStack(index: _index, children: _pages);
    final primary = <(IconData, IconData, String)>[
      (Icons.dashboard_outlined, Icons.dashboard, s.navHome),
      (Icons.shopping_cart_outlined, Icons.shopping_cart, s.navPos),
      (Icons.inventory_2_outlined, Icons.inventory_2, s.navProducts),
      (Icons.bar_chart_outlined, Icons.bar_chart, s.navReports),
      (Icons.grid_view_outlined, Icons.grid_view, s.navMore),
    ];

    if (desktop) {
      return Scaffold(
        body: Row(
          children: [
            _sideNav(state, s),
            const VerticalDivider(width: 1),
            Expanded(child: body),
          ],
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(
          state.settings.shopName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: width < 400 ? 118 : 220),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Text(
                  _staffPill(state, s),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13),
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: s.logout,
            icon: const Icon(Icons.logout),
            onPressed: state.signOut,
          ),
        ],
      ),
      body: tablet
          ? Row(
              children: [
                NavigationRail(
                  selectedIndex: _index,
                  onDestinationSelected: (i) => setState(() => _index = i),
                  minWidth: 88,
                  labelType: context.screenHeight < 480
                      ? NavigationRailLabelType.selected
                      : NavigationRailLabelType.all,
                  destinations: primary
                      .map(
                        (d) => NavigationRailDestination(
                          icon: Icon(d.$1),
                          selectedIcon: Icon(d.$2),
                          label: Text(
                            d.$3,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                ),
                const VerticalDivider(width: 1),
                Expanded(child: body),
              ],
            )
          : body,
      bottomNavigationBar: tablet
          ? null
          : NavigationBar(
              selectedIndex: _index,
              onDestinationSelected: (i) => setState(() => _index = i),
              destinations: primary
                  .map(
                    (d) => NavigationDestination(
                      icon: Icon(d.$1),
                      selectedIcon: Icon(d.$2),
                      label: d.$3,
                    ),
                  )
                  .toList(),
            ),
    );
  }
}

/// Phone/tablet "More" page: grouped card grid of every section.
/// Desktop reaches the same screens from the side nav bar.
class _MoreScreen extends StatelessWidget {
  const _MoreScreen();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = state.s;
    final shell = context.findAncestorStateOfType<_HomeShellState>();
    final groups = shell?._groups(state, s) ?? const [];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        for (final (title, dests) in groups)
          if (dests.any((d) => d.pageIndex == null)) ...[
            if (title.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 16, 4, 10),
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            LayoutBuilder(
              builder: (context, constraints) {
                final columns = constraints.maxWidth >= 900
                    ? 4
                    : constraints.maxWidth >= 560
                    ? 3
                    : 2;
                final items = dests.where((d) => d.pageIndex == null).toList();
                return GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columns,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                    mainAxisExtent: 118 + 44 * (context.clampedTextScale - 1),
                  ),
                  itemCount: items.length,
                  itemBuilder: (context, i) {
                    final d = items[i];
                    return Card(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () => shell?._open(d),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(9),
                                decoration: BoxDecoration(
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.primaryContainer,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Icon(
                                  d.icon,
                                  size: 26,
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.onPrimaryContainer,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                d.label,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleMedium
                                    ?.copyWith(fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ],
      ],
    );
  }
}
