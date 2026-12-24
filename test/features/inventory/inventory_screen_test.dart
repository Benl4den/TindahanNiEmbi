import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tindahan_ni_embi/database/app_database.dart';
import 'package:tindahan_ni_embi/features/inventory/presentation/inventory_screen.dart';
import 'package:tindahan_ni_embi/models/product.dart';
import 'package:tindahan_ni_embi/repositories/category_repository.dart';
import 'package:tindahan_ni_embi/repositories/inventory_repository.dart';
import 'package:tindahan_ni_embi/repositories/product_repository.dart';

void main() {
  sqfliteFfiInit();
  testWidgets('Inventory shows values without changing stock', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final app = AppDatabase(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    addTearDown(app.close);
    final db = (await tester.runAsync(() => app.database))!;
    final category = await tester.runAsync(
      () => SqliteCategoryRepository(db).create('Seasonings'),
    );
    final product = await tester.runAsync(
      () => SqliteProductRepository(db).create(
        ProductDraft(
          categoryId: category!.id,
          name: 'Ajinomoto Betsin',
          photoPath: '/missing.png',
          purchasePriceCentavos: 300,
          sellingPriceCentavos: 500,
          startingQuantity: 10,
          minimumStockLevel: 2,
        ),
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: InventoryScreen(repository: InventoryRepository(db)),
      ),
    );
    await tester.runAsync(
      () async => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();
    expect(find.text('No Recent Sales'), findsOneWidget);
    expect(find.text('Inventory Cost'), findsOneWidget);
    expect(find.text('₱3.00'), findsOneWidget);
    expect(find.text('₱5.00'), findsOneWidget);
    expect(find.text('Search inventory'), findsOneWidget);

    expect(find.text('Current Stock Cost'), findsNothing);
    await tester.tap(find.text('Ajinomoto Betsin'));
    await tester.pumpAndSettle();
    expect(find.text('Current Stock Cost'), findsOneWidget);
    await tester.tap(find.byTooltip('Hide amounts'));
    await tester.pumpAndSettle();
    expect(find.text('₱30.00'), findsNothing);
    expect(find.text('₱3.00'), findsNothing);
    await tester.tap(find.byTooltip('Show amounts'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Low Stock'));
    await tester.pumpAndSettle();
    expect(find.text('No products match these filters.'), findsOneWidget);
    await tester.tap(find.text('Low Stock'));
    await tester.pumpAndSettle();
    expect(find.text('Ajinomoto Betsin'), findsOneWidget);
    expect(find.text('PRO'), findsNothing);
    expect(find.text('₱30.00'), findsWidgets);
    expect(find.text('₱50.00'), findsWidgets);
    expect(find.text('₱20.00'), findsWidgets);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final size in const [Size(620, 800), Size(960, 600), Size(800, 1280)]) {
      tester.view.physicalSize = size;
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '$size');
    }
    expect(tester.takeException(), isNull);

    expect(
      (await tester.runAsync(() => InventoryRepository(db).current()))!
          .single
          .currentQuantity,
      product!.currentQuantity,
    );
    expect(tester.takeException(), isNull);
  });

  for (final size in [const Size(360, 640), const Size(960, 600)]) {
    testWidgets('owner price editor opens with keyboard at $size', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      final app = AppDatabase(
        factory: databaseFactoryFfi,
        databasePath: inMemoryDatabasePath,
      );
      addTearDown(app.close);
      final db = (await tester.runAsync(() => app.database))!;
      final category = await tester.runAsync(
        () => SqliteCategoryRepository(db).create('Seasonings'),
      );
      await tester.runAsync(
        () => SqliteProductRepository(db).create(
          ProductDraft(
            categoryId: category!.id,
            name: 'Ajinomoto Betsin',
            photoPath: '/missing.png',
            purchasePriceCentavos: 300,
            sellingPriceCentavos: 500,
            startingQuantity: 10,
            minimumStockLevel: 2,
          ),
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: InventoryScreen(
            repository: InventoryRepository(db, actorRole: 'OWNER'),
          ),
        ),
      );
      await tester.runAsync(
        () async => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();
      final menu = find.byTooltip('Inventory actions for Ajinomoto Betsin');
      await tester.scrollUntilVisible(
        menu,
        180,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(menu);
      await tester.pumpAndSettle();
      expect(find.text('Price History'), findsOneWidget);
      await tester.tap(find.text('Edit Price'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 150)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Review prices'), findsOneWidget);
      tester.view.viewInsets = const FakeViewPadding(bottom: 260);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('staff inventory menu omits Adjust Stock', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final app = AppDatabase(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    addTearDown(app.close);
    final db = (await tester.runAsync(() => app.database))!;
    final category = (await tester.runAsync(
      () => SqliteCategoryRepository(db).create('Test'),
    ))!;
    await tester.runAsync(
      () => SqliteProductRepository(db).create(
        ProductDraft(
          categoryId: category.id,
          name: 'Kape',
          photoPath: '/missing.png',
          purchasePriceCentavos: 100,
          sellingPriceCentavos: 200,
          startingQuantity: 5,
          minimumStockLevel: 1,
        ),
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: InventoryScreen(
          repository: InventoryRepository(db, actorRole: 'STAFF'),
        ),
      ),
    );
    await tester.runAsync(
      () async => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();
    final actions = find.byTooltip('Inventory actions for Kape');
    await tester.ensureVisible(actions);
    await tester.tap(actions);
    await tester.pumpAndSettle();
    expect(find.text('Stock In'), findsNothing);
    expect(find.text('Edit Price'), findsNothing);
    expect(find.text('Price History'), findsNothing);
    expect(find.text('Movement History'), findsOneWidget);
    expect(find.text('Adjust Stock'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
