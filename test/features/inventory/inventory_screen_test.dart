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
    expect(find.text('Inventory Health'), findsOneWidget);
    expect(find.text('Current Inventory Cost'), findsOneWidget);
    expect(find.text('Cost: ₱3.00 / Piece'), findsOneWidget);
    expect(find.text('Sell: ₱5.00 / Piece'), findsOneWidget);
    expect(find.text('Search inventory'), findsOneWidget);

    expect(find.text('PRO'), findsNothing);
    expect(find.text('Current Inventory Cost'), findsOneWidget);
    expect(find.text('₱30.00'), findsWidgets);
    expect(find.text('₱50.00'), findsWidgets);
    expect(find.text('₱20.00'), findsWidgets);
    expect(tester.takeException(), isNull);

    expect(
      (await tester.runAsync(() => InventoryRepository(db).current()))!
          .single
          .currentQuantity,
      product!.currentQuantity,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('staff inventory menu omits Correct Stock', (tester) async {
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
    expect(find.text('Stock In'), findsWidgets);
    expect(find.text('Movement History'), findsOneWidget);
    expect(find.text('Correct Stock'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
