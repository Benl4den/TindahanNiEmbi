import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tindahan_ni_embi/database/app_database.dart';
import 'package:tindahan_ni_embi/features/operations/presentation/restock_screen.dart';
import 'package:tindahan_ni_embi/models/product.dart';
import 'package:tindahan_ni_embi/models/product_unit.dart';
import 'package:tindahan_ni_embi/repositories/operations_repository.dart';
import 'package:tindahan_ni_embi/repositories/inventory_repository.dart';
import 'package:tindahan_ni_embi/repositories/category_repository.dart';
import 'package:tindahan_ni_embi/repositories/product_repository.dart';

void main() {
  sqfliteFfiInit();
  testWidgets('tablet restock filters, recalculates and posts one receipt', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(960, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    final app = AppDatabase(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    addTearDown(app.close);
    late Database db;
    await tester.runAsync(() async {
      db = await app.database;
      final cat = await SqliteCategoryRepository(db).create('Drinks');
      await SqliteProductRepository(db).create(
        ProductDraft(
          categoryId: cat.id,
          name: 'Tea',
          photoPath: '/missing',
          purchasePriceCentavos: 12000,
          sellingPriceCentavos: 1500,
          startingQuantity: 1,
          minimumStockLevel: 24,
          unitConfiguration: const ProductUnitConfiguration(
            baseUnit: BaseUnit.bottle,
            purchasePackages: [
              PurchasePackageDraft(
                name: 'Case',
                baseQuantity: 12,
                isDefault: true,
              ),
              PurchasePackageDraft(name: 'Pack', baseQuantity: 6),
            ],
            sellingOptions: [
              SellingOptionDraft(
                name: 'Bottle',
                baseQuantity: 1,
                priceCentavos: 1500,
                isDefault: true,
              ),
            ],
          ),
        ),
      );
    });
    Future<void> settle() async {
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 180));
      });
      await tester.pumpAndSettle();
    }

    Future<void> tap(Finder target) async {
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await settle();
    }

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: RestockScreen(
          operations: OperationsRepository(db),
          inventory: InventoryRepository(db, actorRole: 'OWNER'),
          openConsignment: (_, _) {},
        ),
      ),
    );
    await settle();
    expect(find.text('₱240.00'), findsOneWidget);
    await tap(find.text('Out of Stock').first);
    expect(find.text('Tea'), findsNothing);
    await tap(find.text('Needs Restock').first);
    await tap(find.text('Stock In'));
    expect(find.text('Stock preview'), findsOneWidget);
    await tap(find.text('Case').last);
    await tap(find.text('Pack').last);
    final fields = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextField),
    );
    expect(tester.widget<TextField>(fields.first).controller!.text, '3');
    await tap(find.byTooltip('Increase quantity'));
    await tester.enterText(fields.at(1), '60');
    tester.view.viewInsets = const FakeViewPadding(bottom: 260);
    await tester.pumpAndSettle();
    expect(find.text('₱240.00'), findsWidgets);
    tester.view.resetViewInsets();
    tester.view.physicalSize = const Size(640, 960);
    await tester.pumpAndSettle();
    await tap(find.text('Confirm Stock In'));
    final rows = await tester.runAsync(() => db.query('products'));
    expect(rows!.single['current_quantity'], 36);
    await settle();
    expect(find.text('Tea'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
