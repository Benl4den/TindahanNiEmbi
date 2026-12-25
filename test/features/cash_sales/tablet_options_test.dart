import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tindahan_ni_embi/database/app_database.dart';
import 'package:tindahan_ni_embi/features/cash_sales/presentation/cash_sale_screen.dart';
import 'package:tindahan_ni_embi/models/product.dart';
import 'package:tindahan_ni_embi/models/product_unit.dart';
import 'package:tindahan_ni_embi/repositories/cash_sale_repository.dart';
import 'package:tindahan_ni_embi/repositories/category_repository.dart';
import 'package:tindahan_ni_embi/repositories/product_repository.dart';

void main() {
  sqfliteFfiInit();
  for (final dark in [true, false]) {
    testWidgets('Tablet selling options and remaining stock, dark=$dark', (
      tester,
    ) async {
      tester.view.physicalSize = dark
          ? const Size(960, 600)
          : const Size(1200, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final app = AppDatabase(
        factory: databaseFactoryFfi,
        databasePath: inMemoryDatabasePath,
      );
      addTearDown(app.close);
      late CashSaleRepository sales;
      late Product item;
      await tester.runAsync(() async {
        final db = await app.database;
        sales = CashSaleRepository(db);
        final category = await SqliteCategoryRepository(db)
            .create('Cigarettes');
        item = await SqliteProductRepository(db).create(
          ProductDraft(
            categoryId: category.id,
            name: 'Winston',
            photoPath: '/missing',
            purchasePriceCentavos: 18000,
            sellingPriceCentavos: 1200,
            startingQuantity: 5,
            minimumStockLevel: 1,
            unitConfiguration: ProductUnitPreset.forCategory(
              'Cigarettes',
              1200,
            ),
          ),
        );
      });
      await tester.pumpWidget(
        MaterialApp(
          theme: dark ? ThemeData.dark() : ThemeData.light(),
          home: Scaffold(
            body: CashSaleScreen(
              embedded: true,
              products: [item],
              repository: sales,
            ),
          ),
        ),
      );
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      await tester.pumpAndSettle();
      Future<void> tap(Finder target) async {
        await tester.ensureVisible(target);
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      await tap(find.text('Winston').first);
      final dialog = find.byType(Dialog);
      expect(dialog, findsOneWidget);
      expect(find.text('Available stock: 100 sticks'), findsOneWidget);
      await tap(find.text('Pack'));
      await tap(find.descendant(of: dialog, matching: find.byIcon(Icons.add)));
      expect(find.text('₱480.00'), findsOneWidget);
      await tap(find.text('Add to Sale'));
      expect(dialog, findsNothing);
      await tap(find.text('Winston').first);
      expect(find.text('Available stock: 60 sticks'), findsOneWidget);
      await tap(find.text('Pack').last);
      await tester.enterText(
        find.descendant(of: dialog, matching: find.byType(TextField)),
        '4',
      );
      await tester.pumpAndSettle();
      await tap(find.text('Add to Sale'));
      expect(find.text('Insufficient stock'), findsOneWidget);
      await tap(find.text('Use 3'));
      expect(find.text('₱720.00'), findsOneWidget);
      await tap(find.byTooltip('Close').last);
      expect(tester.takeException(), isNull);
    });
  }
}
