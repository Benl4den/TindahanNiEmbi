import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tindahan_ni_embi/core/theme/app_theme.dart';
import 'package:tindahan_ni_embi/core/theme/phone_theme.dart';
import 'package:tindahan_ni_embi/features/cash_sales/presentation/cash_sale_screen.dart';
import 'package:tindahan_ni_embi/models/payment_method.dart';
import 'package:tindahan_ni_embi/models/product.dart';
import 'package:tindahan_ni_embi/models/utang_draft.dart';

void main() {
  testWidgets(
    'committed sale is not offered again when catalog refresh fails',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      final now = DateTime.now();
      final product = Product(
        id: 1,
        categoryId: 1,
        name: 'Coffee',
        photoPath: '/missing',
        purchasePriceCentavos: 100,
        sellingPriceCentavos: 500,
        currentQuantity: 10,
        minimumStockLevel: 1,
        isArchived: false,
        createdAt: now,
        updatedAt: now,
      );
      var saves = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: CashSaleScreen(
            products: [product],
            frequentProductIds: const [1],
            saveSale: (_) async => ++saves,
            loadProducts: () async => throw StateError('refresh failed'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Review & Complete Sale'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Complete Sale'));
      await tester.pumpAndSettle();
      expect(saves, 1);
      expect(find.text('Sale Saved'), findsOneWidget);
      expect(find.text('Could Not Complete Sale'), findsNothing);
      expect(
        find.text('Your cart is empty.\nSelect products to begin a sale.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'Sales workspace is usable in landscape and portrait tablet sizes',
    (tester) async {
      final now = DateTime.utc(2026);
      final products = [
        Product(
          id: 1,
          categoryId: 1,
          name: 'Coffee',
          photoPath: '/missing',
          purchasePriceCentavos: 500,
          sellingPriceCentavos: 1000,
          currentQuantity: 4,
          minimumStockLevel: 1,
          isArchived: false,
          createdAt: now,
          updatedAt: now,
        ),
        Product(
          id: 2,
          categoryId: 1,
          name: 'Milk',
          photoPath: '/missing',
          purchasePriceCentavos: 300,
          sellingPriceCentavos: 700,
          currentQuantity: 0,
          minimumStockLevel: 1,
          isArchived: false,
          createdAt: now,
          updatedAt: now,
        ),
      ];
      for (final size in [const Size(1280, 800), const Size(800, 1280)]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        await tester.pumpWidget(
          MaterialApp(
            home: CashSaleScreen(
              products: products,
              frequentProductIds: const [1, 2],
              saveSale: (_) async => 1,
            ),
          ),
        );
        await tester.pump();
        expect(find.text('Sales'), findsOneWidget);
        expect(
          tester
              .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'All'))
              .selected,
          isTrue,
        );
        expect(find.text('Coffee'), findsOneWidget);
        expect(find.text('Out of Stock'), findsWidgets);
        if (size.width >= 900) {
          expect(find.text('No sales recorded yet.'), findsOneWidget);
          await tester.tap(find.text('Add').first);
          await tester.pumpAndSettle();
          expect(find.text('Coffee added → 1 Piece'), findsOneWidget);
          expect(find.text('1 products in cart'), findsOneWidget);
          expect(
            tester
                .widget<Scrollbar>(find.byType(Scrollbar).first)
                .thumbVisibility,
            isTrue,
          );
          await tester.pump(const Duration(seconds: 3));
          expect(find.text('Coffee added → 1 Piece'), findsNothing);
          await tester.tap(find.text('Review & Complete Sale'));
          await tester.pumpAndSettle();
          final amount = find.widgetWithText(TextFormField, 'Amount received');
          await tester.enterText(amount, '5');
          await tester.pump();
          expect(
            tester
                .widget<FilledButton>(
                  find.widgetWithText(FilledButton, 'Complete Sale'),
                )
                .onPressed,
            isNull,
          );
          await tester.enterText(amount, '20');
          await tester.pump();
          expect(find.text('Change: ₱10.00'), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.tap(find.text('Cancel'));
          await tester.pumpAndSettle();
        }
        expect(tester.takeException(), isNull);
      }
      await tester.pumpWidget(const SizedBox.shrink());
      tester.view.resetPhysicalSize();
    },
  );

  testWidgets(
    'Sales credit checkout receives exact cart and only clears on success',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      final now = DateTime.utc(2026);
      final product = Product(
        id: 7,
        categoryId: 1,
        name: 'Coffee',
        photoPath: '/missing',
        purchasePriceCentavos: 500,
        sellingPriceCentavos: 1000,
        currentQuantity: 4,
        minimumStockLevel: 1,
        isArchived: false,
        createdAt: now,
        updatedAt: now,
      );
      var succeeds = false;
      List<UtangItemDraft>? received;
      await tester.pumpWidget(
        MaterialApp(
          home: CashSaleScreen(
            products: [product],
            frequentProductIds: const [7],
            saveSale: (_) async => 1,
            onUtang: (items) async {
              received = items;
              return succeeds;
            },
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('Add'));
      await tester.pump();
      await tester.tap(find.text('UTANG'));
      await tester.pump();
      expect(received!.single.productId, 7);
      expect(received!.single.quantity, 1);
      expect(find.text('1 Piece × ₱10.00/Piece'), findsOneWidget);
      succeeds = true;
      await tester.tap(find.text('UTANG'));
      await tester.pump();
      expect(
        find.text('Your cart is empty.\nSelect products to begin a sale.'),
        findsOneWidget,
      );
    },
  );

  testWidgets('Clear Sale confirmation protects the current cart', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    final now = DateTime.utc(2026);
    final product = Product(
      id: 1,
      categoryId: 1,
      name: 'Juice',
      photoPath: '/missing',
      purchasePriceCentavos: 100,
      sellingPriceCentavos: 500,
      currentQuantity: 3,
      minimumStockLevel: 1,
      isArchived: false,
      createdAt: now,
      updatedAt: now,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: CashSaleScreen(products: [product], saveSale: (_) async => 1),
      ),
    );
    await tester.pump();
    await tester.tap(find.widgetWithText(ChoiceChip, 'All'));
    await tester.pump();
    expect(
      tester
          .widget<OutlinedButton>(
            find.widgetWithText(OutlinedButton, 'Clear Sale'),
          )
          .onPressed,
      isNull,
    );
    await tester.tap(find.text('Add'));
    await tester.pump();
    await tester.tap(find.text('Clear Sale'));
    await tester.pump();
    expect(find.text('Clear current sale?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pump();
    expect(find.text('1 Piece × ₱5.00/Piece'), findsOneWidget);
    await tester.tap(find.text('Clear Sale'));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Clear Sale'));
    await tester.pump();
    expect(
      find.text('Your cart is empty.\nSelect products to begin a sale.'),
      findsOneWidget,
    );
  });

  testWidgets('phone cart scrolls independently above checkout', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(430, 932);
    tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final now = DateTime.utc(2026);
    final products = [
      for (int id = 1; id <= 8; id++)
        Product(
          id: id,
          categoryId: 1,
          name: 'Coffee $id',
          photoPath: '',
          purchasePriceCentavos: 500,
          sellingPriceCentavos: 1000,
          currentQuantity: 10,
          minimumStockLevel: 1,
          isArchived: false,
          createdAt: now,
          updatedAt: now,
        ),
    ];
    await tester.pumpWidget(
      MaterialApp(
        builder: PhoneTheme.wrap,
        theme: AppTheme.dark,
        home: Scaffold(
          body: CashSaleScreen(
            embedded: true,
            phoneShell: true,
            products: products,
            saveSale: (_) async => 1,
            onUtang: (_) async => false,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (final product in products) {
      await tester.ensureVisible(find.text(product.name));
      await tester.pumpAndSettle();
      await tester.tap(find.text(product.name));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('8 items'));
    await tester.pumpAndSettle();

    final clear = find.widgetWithText(OutlinedButton, 'Clear Sale');
    for (final size in const [Size(430, 932), Size(360, 640), Size(640, 360)]) {
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();
      final list = find.byType(ListView);
      await tester.drag(list, const Offset(0, 900));
      await tester.pumpAndSettle();
      final first = find.ancestor(
        of: find.text('Coffee 1'),
        matching: find.byType(Card),
      );
      expect(tester.getSize(first).height, lessThanOrEqualTo(110));
      final controls = [
        find.text('Add more products'),
        find.text('Total (8 items)'),
        find.text('Complete Sale'),
        find.text('UTANG'),
        clear,
      ];
      final positions = controls.map((f) => tester.getCenter(f)).toList();
      expect(
        tester.getBottomLeft(clear).dy,
        lessThanOrEqualTo(size.height - 24),
      );
      if (size.width < size.height) {
        expect(tester.getBottomLeft(clear).dy, greaterThan(size.height - 40));
      }
      await tester.drag(list, const Offset(0, -900));
      await tester.pumpAndSettle();
      expect(find.text('Coffee 1').hitTestable(), findsNothing);
      expect(find.text('Coffee 8').hitTestable(), findsOneWidget);
      for (final (i, control) in controls.indexed) {
        expect(control.hitTestable(), findsOneWidget, reason: '$size $control');
        expect(tester.getCenter(control), positions[i]);
      }
      expect(tester.takeException(), isNull);
    }
    tester.view.physicalSize = const Size(320, 568);
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    await tester.pumpAndSettle();
    await tester.ensureVisible(clear);
    await tester.pumpAndSettle();
    expect(clear.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'embedded phone Sales keeps one cart across grid and Current Sale',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final now = DateTime.utc(2026);
      final product = Product(
        id: 1,
        categoryId: 1,
        name: 'Coffee',
        photoPath: '/missing',
        purchasePriceCentavos: 500,
        sellingPriceCentavos: 1000,
        currentQuantity: 10,
        minimumStockLevel: 1,
        isArchived: false,
        createdAt: now,
        updatedAt: now,
      );
      final visibility = <bool>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: CashSaleScreen(
              embedded: true,
              phoneShell: true,
              onUtang: (_) async => false,
              products: [product],
              saveSale: (_) async => 1,
              onPhoneDetailVisibilityChanged: visibility.add,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('Coffee'));
      await tester.pump();
      expect(find.text('1 item'), findsOneWidget);
      await tester.tap(find.text('1 item'));
      await tester.pump();
      expect(visibility.last, isTrue);
      expect(find.text('Current Sale'), findsOneWidget);
      await tester.tap(find.byTooltip('Increase quantity'));
      await tester.pump();
      expect(find.text('₱20.00'), findsWidgets);
      await tester.tap(find.text('Add more products'));
      await tester.pump();
      expect(visibility.last, isFalse);
      expect(find.text('1 item'), findsOneWidget);
      await tester.tap(find.text('1 item'));
      await tester.pump();
      expect(find.text('₱20.00'), findsWidgets);
      tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
      addTearDown(tester.view.resetPadding);
      for (final width in [360.0, 320.0, 280.0]) {
        tester.view.physicalSize = Size(width, 640);
        await tester.pumpAndSettle();
        final primary = find.text('Complete Sale');
        final credit = find.text('UTANG');
        final clear = find.text('Clear Sale');
        for (final action in [primary, credit, clear]) {
          expect(action.hitTestable(), findsOneWidget, reason: 'width $width');
        }
        expect(
          tester.getCenter(credit).dy,
          closeTo(tester.getCenter(clear).dy, 1),
        );
        expect(
          tester.getCenter(credit).dx,
          lessThan(tester.getCenter(clear).dx),
        );
        expect(
          tester.getBottomLeft(primary).dy,
          lessThan(tester.getTopLeft(clear).dy),
        );
        expect(
          tester
              .getBottomLeft(find.widgetWithText(OutlinedButton, 'Clear Sale'))
              .dy,
          lessThan(640 - 24),
        );
        expect(tester.takeException(), isNull);
      }
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      tester.view.physicalSize = const Size(320, 700);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Clear Sale'));
      await tester.pumpAndSettle();
      expect(
        tester.getCenter(find.text('UTANG')).dy,
        lessThan(tester.getCenter(find.text('Clear Sale')).dy),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      tester.view.physicalSize = const Size(280, 700);
      await tester.pump();
      expect(
        find.byType(DropdownButtonFormField<PaymentMethod>),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
