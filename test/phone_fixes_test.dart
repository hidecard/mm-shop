import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../lib/app.dart';
import '../lib/data/shop_repository.dart';
import '../lib/db/app_database.dart';
import '../lib/domain/roles.dart';
import '../lib/models/models.dart';
import '../lib/screens/catalog_screens.dart';
import '../lib/screens/products_screen.dart';
import '../lib/screens/report_breakdown_screens.dart';
import '../lib/screens/settings_screen.dart';
import '../lib/services/label_service.dart';
import '../lib/state/app_state.dart';

class _FakeDb implements Database {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('no db in widget test');
}

AppState _state(StaffRole role) {
  final db = _FakeDb();
  final state = AppState(
    database: AppDatabase(db, ':memory:'),
    repo: ShopRepository(db, dbPath: ':memory:'),
    settings: const ShopSettings(),
  );
  state.currentStaff = Staff(name: 'Test', role: role);
  return state;
}

Widget _app(AppState state, Widget child, {Brightness? brightness}) {
  return AppScope(
    state: state,
    child: MaterialApp(
      theme: mmShopTheme(brightness ?? Brightness.light, 0xFF00796B),
      home: child,
    ),
  );
}

double _contrast(Color a, Color b) {
  double lum(Color c) {
    double f(double v) =>
        v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4) as double;
    return 0.2126 * f(c.r) + 0.7152 * f(c.g) + 0.0722 * f(c.b);
  }

  final la = lum(a), lb = lum(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

void main() {
  group('role permissions', () {
    test('cashier cannot see cost/profit/settings/etc', () {
      const p = Permissions(StaffRole.cashier);
      expect(p.isOwner, isFalse);
      expect(p.canSeeCost, isFalse);
      expect(p.canSeeProfit, isFalse);
      expect(p.canSeeStockValue, isFalse);
      expect(p.canSeePurchases, isFalse);
      expect(p.canManageSuppliers, isFalse);
      expect(p.canSeePayables, isFalse);
      expect(p.canSeeExpenses, isFalse);
      expect(p.canOpenSettings, isFalse);
      expect(p.canManageUsers, isFalse);
      expect(p.canManageLicence, isFalse);
      expect(p.canBackupRestore, isFalse);
      expect(p.canWipe, isFalse);
      expect(p.canVoidSale, isFalse);
      expect(p.canBulkPrice, isFalse);
      expect(p.canImportExport, isFalse);
      expect(p.canPurchaseIn, isFalse);
      expect(p.canAdjustStock, isFalse);
      expect(p.canDelete, isFalse);
    });

    test('owner can do everything; signed-out can do nothing', () {
      const owner = Permissions(StaffRole.owner);
      expect(owner.canSeeCost && owner.canVoidSale && owner.canWipe, isTrue);
      const none = Permissions(null);
      expect(none.isOwner, isFalse);
      expect(none.canOpenSettings, isFalse);
    });
  });

  group('single app bar + owner guard', () {
    testWidgets('categories has exactly one app bar/title', (tester) async {
      await tester.pumpWidget(
        _app(_state(StaffRole.owner), const CategoriesScreen()),
      );
      await tester.pump();
      expect(find.byType(AppBar), findsOneWidget);
      expect(find.text('အမျိုးအစားများ'), findsOneWidget);
    });

    testWidgets('sales report has exactly one app bar/title', (tester) async {
      await tester.pumpWidget(
        _app(_state(StaffRole.cashier), const SalesReportScreen()),
      );
      await tester.pump();
      expect(find.byType(AppBar), findsOneWidget);
      expect(find.text('အရောင်း အစီရင်ခံစာ'), findsOneWidget);
    });

    testWidgets('cashier opening settings gets owner-only page', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(_state(StaffRole.cashier), const SettingsScreen()),
      );
      await tester.pump();
      expect(find.byType(AppBar), findsOneWidget);
      expect(find.text('ဆိုင်ရှင်သာ လုပ်နိုင်သည်'), findsOneWidget);
    });

    test('no route wraps a screen that owns its AppBar (audit)', () {
      // Smith 2026-12-25: Settings showed TWO "ဆက်တင်" bars —
      // print_action pushed Scaffold+AppBar(body: SettingsScreen)
      // and SettingsScreen has its own AppBar. Audit every lib
      // file: no Scaffold body may be a *Screen widget (screens
      // own their Scaffold/AppBar; dashboard quick-action wrap of
      // Pos/Products is the exception — those have no AppBar and
      // are built via a local page() helper, not body:).
      final offenders = <String>[];
      for (final f in Directory('lib').listSync(recursive: true)) {
        if (f is! File || !f.path.endsWith('.dart')) continue;
        final src = f.readAsStringSync();
        for (final m in RegExp(
          r'body:\s*(?:const\s+)?\w*Screen\(',
        ).allMatches(src)) {
          offenders.add('${f.path}: ${m.group(0)}');
        }
      }
      expect(offenders, isEmpty, reason: offenders.join('\n'));
    });

    testWidgets('cashier opening profit report gets owner-only page', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(_state(StaffRole.cashier), const ProfitReportScreen()),
      );
      await tester.pump();
      expect(find.byType(AppBar), findsOneWidget);
      expect(find.text('ဆိုင်ရှင်သာ လုပ်နိုင်သည်'), findsOneWidget);
    });
  });

  group('chip contrast light + dark', () {
    for (final brightness in Brightness.values) {
      testWidgets('payment/category/quick chips readable $brightness', (
        tester,
      ) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: mmShopTheme(brightness, 0xFF00796B),
            home: Scaffold(
              body: Wrap(
                children: [
                  ChoiceChip(
                    label: const Text('KBZ Pay'),
                    selected: false,
                    onSelected: (_) {},
                  ),
                  ChoiceChip(
                    label: const Text('ငွေသား'),
                    selected: true,
                    onSelected: (_) {},
                  ),
                  ActionChip(label: const Text('+1,000 MMK'), onPressed: () {}),
                  FilterChip(
                    label: const Text('လက်ကား'),
                    selected: false,
                    onSelected: (_) {},
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pump();
        final theme = Theme.of(tester.element(find.byType(Scaffold)));
        final chip = theme.chipTheme;
        expect(chip.labelStyle?.color, isNotNull);
        expect(
          chip.labelStyle!.color,
          isNot(Colors.white),
          reason: 'white label was invisible in light mode',
        );
        expect(
          _contrast(chip.labelStyle!.color!, chip.backgroundColor!),
          greaterThan(3),
        );
        expect(
          _contrast(chip.secondaryLabelStyle!.color!, chip.selectedColor!),
          greaterThan(3),
        );
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('barcode label Myanmar', () {
    testWidgets('label text uses bundled font, no bold/tight height', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: LabelTextBlock(
              shop: 'Mm Shop',
              name: 'ကော်ဖီမစ်',
              price: '800 MMK / ထုပ်',
            ),
          ),
        ),
      );
      await tester.pump();
      final name = tester.widget<Text>(find.text('ကော်ဖီမစ်'));
      expect(name.style?.fontFamily, 'NotoSansMyanmar');
      expect(name.style?.fontWeight, isNot(FontWeight.bold));
      expect(
        name.style?.height,
        isNull,
        reason: 'forced height clipped stacked Myanmar glyphs',
      );
      // Rendered height must clear the tall Myanmar metrics.
      expect(tester.getSize(find.text('ကော်ဖီမစ်')).height, greaterThan(40));
      expect(tester.takeException(), isNull);
    });
  });

  group('product form barcode camera', () {
    testWidgets('scan button present; desktop tap shows Burmese message', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(
          _state(StaffRole.owner),
          const ProductFormScreen(product: null, categories: []),
        ),
      );
      await tester.pump();
      expect(find.byIcon(Icons.qr_code_scanner), findsOneWidget);
      // Test host is desktop Linux: no camera -> graceful message,
      // manual entry field remains.
      await tester.tap(find.byIcon(Icons.qr_code_scanner));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('ကင်မရာ စကင် မရပါ'), findsOneWidget);
    });
  });
}
