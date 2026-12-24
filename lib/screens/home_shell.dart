import 'package:flutter/material.dart';

import '../l10n/strings.dart';
import '../widgets/common.dart';
import '../state/app_state.dart';
import 'customers_screen.dart';
import 'dashboard_screen.dart';
import 'expenses_screen.dart';
import 'pos_screen.dart';
import 'products_screen.dart';
import 'reports_screen.dart';
import 'sales_screen.dart';
import 'settings_screen.dart';
import 'stock_screen.dart';
import 'suppliers_screen.dart';

/// Five primary destinations only (Dashboard, POS, Products, Reports,
/// More) so Burmese labels stay on one readable line. Everything else
/// lives on the More page as large tappable cards.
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
    ReportsScreen(),
    _MoreScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = state.s;
    final destinations = <(IconData, IconData, String)>[
      (Icons.dashboard_outlined, Icons.dashboard, s.navHome),
      (Icons.shopping_cart_outlined, Icons.shopping_cart, s.navPos),
      (Icons.inventory_2_outlined, Icons.inventory_2, s.navProducts),
      (Icons.bar_chart_outlined, Icons.bar_chart, s.navReports),
      (Icons.grid_view_outlined, Icons.grid_view, s.navMore),
    ];
    // Rail from the medium breakpoint (600dp: foldables/tablets),
    // bottom bar only on compact phones. At 600-900dp five bottom
    // destinations also fit, but the rail frees vertical space and
    // matches the POS wide layout appearing in the same range.
    final wide = !context.isCompact;
    final shortHeight = context.screenHeight < 480;
    final body = IndexedStack(index: _index, children: _pages);
    return Scaffold(
      appBar: AppBar(
        title: Text(state.settings.shopName,
            maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          Center(
            // Cap the pill so a long staff name can never push the
            // shop title / logout button off a 320dp app bar.
            child: ConstrainedBox(
              constraints: BoxConstraints(
                  maxWidth: context.screenWidth < 400 ? 118 : 220),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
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
      body: wide
          ? Row(
              children: [
                NavigationRail(
                  selectedIndex: _index,
                  onDestinationSelected: (i) => setState(() => _index = i),
                  // Wider than the 72dp default so Burmese labels
                  // (ကုန်ပစ္စည်း) fit on one line; in short landscape
                  // heights show only the selected label so five
                  // destinations fit without scrolling.
                  minWidth: 88,
                  labelType: shortHeight
                      ? NavigationRailLabelType.selected
                      : NavigationRailLabelType.all,
                  destinations: destinations
                      .map((d) => NavigationRailDestination(
                            icon: Icon(d.$1),
                            selectedIcon: Icon(d.$2),
                            label: Text(d.$3,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis),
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
                        selectedIcon: Icon(d.$2),
                        label: d.$3,
                      ))
                  .toList(),
            ),
    );
  }
}

/// Secondary sections as a clean 2-column card grid. Screens without
/// their own AppBar get one from the wrapper route.
String _staffPill(AppState state, Strings s) {
  final role = state.isOwner ? s.owner : s.cashier;
  final name = state.currentStaff?.name.trim() ?? '';
  if (name.isEmpty || name == role) return role;
  return '$name · $role';
}

class _MoreScreen extends StatelessWidget {
  const _MoreScreen();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = state.s;
    final items = <(IconData, String, Widget, bool)>[
      (Icons.warehouse_outlined, s.stock, const StockScreen(), true),
      (Icons.people_outline, s.customers, const CustomersScreen(), true),
      // Suppliers/Expenses screens bring their own AppBar.
      (Icons.local_shipping_outlined, s.suppliers,
          const SuppliersScreen(), false),
      (Icons.receipt_long_outlined, s.sales, const SalesScreen(), true),
      (Icons.payments_outlined, s.expenses, const ExpensesScreen(), false),
      (Icons.settings_outlined, s.settings, const SettingsScreen(), true),
    ];
    // Columns from the width actually available (the rail eats
    // 88dp on medium/expanded), card height from the text scale:
    // a fixed 1.35 aspect ratio overflowed at 320dp (card 138x102
    // for ~114dp of icon + title) and at 1.3x text everywhere.
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final columns = width >= 1024 ? 4 : (width >= 640 ? 3 : 2);
        final extent = 136 + 52 * (context.clampedTextScale - 1);
        return GridView.builder(
          padding: const EdgeInsets.all(16),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            mainAxisExtent: extent,
          ),
      itemCount: items.length,
      itemBuilder: (context, i) {
        final item = items[i];
        return Card(
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => item.$4
                    ? Scaffold(
                        appBar: AppBar(
                            title: Text(item.$2,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis)),
                        body: item.$3,
                      )
                    : item.$3,
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color:
                          Theme.of(context).colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(item.$1,
                        size: 26,
                        color: Theme.of(context)
                            .colorScheme
                            .onPrimaryContainer),
                  ),
                  const SizedBox(height: 10),
                  Text(item.$2,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.bold)),
                ],
              ),
            ),
          ),
        );
          },
        );
      },
    );
  }
}
