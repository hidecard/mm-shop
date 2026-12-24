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
}
