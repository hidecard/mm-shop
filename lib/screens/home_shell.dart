import 'package:flutter/material.dart';

import '../state/app_state.dart';
import 'customers_screen.dart';
import 'dashboard_screen.dart';
import 'pos_screen.dart';
import 'products_screen.dart';
import 'reports_screen.dart';
import 'sales_screen.dart';
import 'settings_screen.dart';
import 'stock_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  static const _pages = <Widget>[
    DashboardScreen(),
    PosScreen(),
    ProductsScreen(),
    StockScreen(),
    CustomersScreen(),
    SalesScreen(),
    ReportsScreen(),
    SettingsScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = state.s;
    final destinations = <(IconData, String)>[
      (Icons.dashboard_outlined, s.dashboard),
      (Icons.point_of_sale, s.pos),
      (Icons.inventory_2_outlined, s.products),
      (Icons.warehouse_outlined, s.stock),
      (Icons.people_outline, s.customers),
      (Icons.receipt_long_outlined, s.sales),
      (Icons.bar_chart_outlined, s.reports),
      (Icons.settings_outlined, s.more),
    ];
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final body = IndexedStack(index: _index, children: _pages);
    return Scaffold(
      appBar: AppBar(
        title: Text(state.settings.shopName),
        actions: [
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                '${state.currentStaff?.name ?? ''} · ${state.isOwner ? s.owner : s.cashier}',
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
      body: wide
          ? Row(
              children: [
                NavigationRail(
                  selectedIndex: _index,
                  onDestinationSelected: (i) => setState(() => _index = i),
                  labelType: NavigationRailLabelType.all,
                  destinations: destinations
                      .map((d) => NavigationRailDestination(
                            icon: Icon(d.$1),
                            label: Text(d.$2),
                          ))
                      .toList(),
                ),
                const VerticalDivider(width: 1),
                Expanded(child: body),
              ],
            )
          : body,
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: _index,
              onDestinationSelected: (i) => setState(() => _index = i),
              destinations: destinations
                  .map((d) => NavigationDestination(
                        icon: Icon(d.$1),
                        label: d.$2,
                      ))
                  .toList(),
            ),
    );
  }
}
