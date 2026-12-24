import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../lib/widgets/common.dart';

/// Overflow guard for the shared widgets every screen is built from,
/// at the widths Smith asked about (small phone → desktop) and 1.3x
/// text. Full screens need a seeded DB (AppState), so they are
/// covered by the phone gate instead; these rows/cards are where
/// long Burmese labels + MMK amounts used to overlap.
void main() {
  const sizes = <Size>[
    Size(320, 640),
    Size(360, 640),
    Size(430, 932),
    Size(640, 360), // landscape phone
    Size(800, 1280),
    Size(1280, 800),
  ];

  Widget harness(Size size, double textScale) {
    return MaterialApp(
      theme: ThemeData.dark(useMaterial3: true),
      home: MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(textScale),
        ),
        child: Scaffold(
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              SectionCard(
                title: 'နေ့စဉ် စာရင်းပိတ် အကျဉ်းချုပ်',
                icon: Icons.receipt_long_outlined,
                trailing: FilledButton(
                  onPressed: () {},
                  child: const Text('CSV ထုတ်ပါ'),
                ),
                child: Column(
                  children: [
                    InfoRow(
                      label: 'လက်ငင်း ရှိရမည်',
                      bold: true,
                      value: MoneyText(123456789, label: 'MMK'),
                    ),
                    InfoRow(
                      label: 'အကြွေး လက်ကျန် စုစုပေါင်း',
                      value: MoneyText(-17000, label: 'MMK'),
                    ),
                    InfoRow(
                      label: 'ရက်စွဲ',
                      value: Text('2026-12-24'),
                    ),
                  ],
                ),
              ),
              const EmptyState(
                icon: Icons.shopping_cart_outlined,
                message: 'ခြင်းတောင်း ဗလာ ဖြစ်နေပါတယ်',
              ),
              Row(
                children: [
                  const Expanded(child: Text('ကုန်ပစ္စည်း အမည် အရှည်ကြီး')),
                  moneyCap(MoneyText(987654321, label: 'MMK'), 150),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  for (final size in sizes) {
    for (final scale in [1.0, 1.3]) {
      testWidgets('no overflow at $size textScale $scale', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(harness(size, scale));
        await tester.pump();
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final size in sizes) {
    for (final scale in [1.0, 1.3]) {
      testWidgets('nav layouts no overflow at $size scale $scale',
          (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);
        final desktop = size.width >= 1024;
        final tablet = size.width >= 600 && !desktop;
        await tester.pumpWidget(MaterialApp(
          theme: ThemeData(useMaterial3: true),
          darkTheme: ThemeData.dark(useMaterial3: true),
          home: MediaQuery(
            data: MediaQueryData(
                size: size, textScaler: TextScaler.linear(scale)),
            child: Scaffold(
              body: Row(children: [
                if (desktop)
                  SizedBox(
                    width: 264,
                    child: ListView(children: [
                      for (final label in ['ပင်မ', 'အရောင်း', 'ကုန်ပစ္စည်း', 'လက်ကျန် / အဝင်', 'ဖောက်သည်', 'အစီရင်ခံစာ', 'ဆက်တင်'])
                        ListTile(
                          leading: const Icon(Icons.storefront_outlined),
                          title: Text(label,
                              maxLines: 1, overflow: TextOverflow.ellipsis),
                        ),
                    ]),
                  ),
                if (tablet)
                  const NavigationRail(
                    selectedIndex: 0,
                    labelType: NavigationRailLabelType.all,
                    destinations: [
                      NavigationRailDestination(
                          icon: Icon(Icons.dashboard_outlined),
                          label: Text('ပင်မ')),
                      NavigationRailDestination(
                          icon: Icon(Icons.shopping_cart_outlined),
                          label: Text('အရောင်း')),
                      NavigationRailDestination(
                          icon: Icon(Icons.inventory_2_outlined),
                          label: Text('ကုန်ပစ္စည်း')),
                    ],
                  ),
                Expanded(
                  child: GridView.builder(
                    padding: const EdgeInsets.all(16),
                    gridDelegate:
                        SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: size.width >= 900
                          ? 4
                          : size.width >= 560
                              ? 3
                              : 2,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                      mainAxisExtent: 118 + 44 * (scale - 1),
                    ),
                    itemCount: 8,
                    itemBuilder: (_, i) => Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.inventory_2_outlined, size: 26),
                            const SizedBox(height: 10),
                            Text('ကုန်စည် သက်တမ်းများ $i',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ]),
              bottomNavigationBar: (desktop || tablet)
                  ? null
                  : NavigationBar(
                      selectedIndex: 0,
                      destinations: const [
                        NavigationDestination(
                            icon: Icon(Icons.dashboard_outlined),
                            label: 'ပင်မ'),
                        NavigationDestination(
                            icon: Icon(Icons.shopping_cart_outlined),
                            label: 'အရောင်း'),
                        NavigationDestination(
                            icon: Icon(Icons.inventory_2_outlined),
                            label: 'ကုန်ပစ္စည်း'),
                        NavigationDestination(
                            icon: Icon(Icons.bar_chart_outlined),
                            label: 'စာရင်း'),
                        NavigationDestination(
                            icon: Icon(Icons.grid_view_outlined),
                            label: 'နောက်ထပ်'),
                      ],
                    ),
            ),
          ),
        ));
        await tester.pump();
        expect(tester.takeException(), isNull);
      });
    }
  }
}
