import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tindahan_ni_embi/database/app_database.dart';
import 'package:tindahan_ni_embi/features/cash_sales/presentation/daily_sales_screen.dart';
import 'package:tindahan_ni_embi/models/product.dart';
import 'package:tindahan_ni_embi/models/utang_draft.dart';
import 'package:tindahan_ni_embi/repositories/cash_sale_repository.dart';
import 'package:tindahan_ni_embi/repositories/category_repository.dart';
import 'package:tindahan_ni_embi/repositories/product_repository.dart';

void main() {
  sqfliteFfiInit();
  for (final owner in [true, false]) {
    testWidgets('daily sales for ${owner ? "owner" : "staff"}', (tester) async {
      tester.view.physicalSize = owner
          ? const Size(960, 600)
          : const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final app = AppDatabase(
        factory: databaseFactoryFfi,
        databasePath: inMemoryDatabasePath,
      );
      addTearDown(app.close);
      late CashSaleRepository repo;
      await tester.runAsync(() async {
        final db = await app.database;
        repo = CashSaleRepository(db, actorRole: owner ? 'OWNER' : 'STAFF');
        final category = await SqliteCategoryRepository(db).create('Coffee');
        final p = await SqliteProductRepository(db).create(
          ProductDraft(
            categoryId: category.id,
            name: 'Kape',
            photoPath: '/k',
            purchasePriceCentavos: 500,
            sellingPriceCentavos: 900,
            startingQuantity: 5,
            minimumStockLevel: 1,
          ),
        );
        await repo.save([UtangItemDraft(productId: p.id, quantity: 2)]);
      });
      await tester.pumpWidget(
        MaterialApp(
          home: DailySalesScreen(repo: repo, receipt: (_) async {}),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 150)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Kape'), findsOneWidget);
      expect(
        find.byTooltip('Share PDF'),
        owner ? findsOneWidget : findsNothing,
      );
      expect(
        find.textContaining('Est. gross profit'),
        owner ? findsOneWidget : findsNothing,
      );
      await tester.tap(find.text('Transactions'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Cash'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  }
}
