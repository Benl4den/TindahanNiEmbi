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
        if (owner) {
          final id = await repo.save([
            UtangItemDraft(productId: p.id, quantity: 1),
          ]);
          final yesterday = DateUtils.addDaysToDate(DateTime.now(), -1);
          await db.update(
            'cash_sales',
            {'occurred_at': yesterday.toUtc().toIso8601String()},
            where: 'id=?',
            whereArgs: [id],
          );
        }
        await repo.save([UtangItemDraft(productId: p.id, quantity: 2)]);
      });
      SalesHistoryEntry? opened;
      await tester.pumpWidget(
        MaterialApp(
          home: DailySalesScreen(
            repo: repo,
            receipt: (sale) async {
              opened = sale;
            },
          ),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 150)),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Kape'), findsOneWidget);
      expect(find.text('Share PDF'), owner ? findsOneWidget : findsNothing);
      expect(
        find.textContaining('Est. gross profit'),
        owner ? findsOneWidget : findsNothing,
      );
      if (owner) {
        expect(find.text('Time'), findsOneWidget);
        await tester.tap(find.text('UTANG'));
        await tester.pumpAndSettle();
        expect(find.text('No matching sales.'), findsOneWidget);
        await tester.tap(find.text('Cash'));
        await tester.pumpAndSettle();
        await tester.tap(find.textContaining('Kape'));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 150)),
        );
        await tester.pumpAndSettle();
        expect(opened?.type, 'CASH');
        await tester.tap(find.text('Yesterday'));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 150)),
        );
        await tester.pumpAndSettle();
        expect(find.text('Kape'), findsOneWidget);
        await tester.tap(find.text('This Month'));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 150)),
        );
        await tester.pumpAndSettle();
        if (DateTime.now().day > 1) {
          expect(find.textContaining('Kape'), findsNWidgets(2));
          final local = MaterialLocalizations.of(
            tester.element(find.text('Time')),
          );
          expect(
            find.text(local.formatMediumDate(DateTime.now())),
            findsOneWidget,
          );
        }
        await tester.tap(find.text('Custom Date'));
        await tester.pumpAndSettle();
        expect(find.text('Single day'), findsOneWidget);
        expect(find.text('Date range'), findsOneWidget);
        await tester.tap(find.text('Date range'));
        await tester.pumpAndSettle();
        expect(find.byType(DateRangePickerDialog), findsOneWidget);
        final strings = MaterialLocalizations.of(
          tester.element(find.byType(DateRangePickerDialog)),
        );
        await tester.tap(find.text(strings.saveButtonLabel));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 150)),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Products Sold'));
        await tester.pumpAndSettle();
        expect(find.text('Quantity'), findsOneWidget);
      }
      await tester.tap(find.text('Transactions').last);
      await tester.pumpAndSettle();
      expect(find.textContaining('Cash'), findsWidgets);
      tester.view.physicalSize = const Size(640, 960);
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();
      expect(
        find.text('Est. gross profit'),
        owner ? findsOneWidget : findsNothing,
      );
      expect(tester.takeException(), isNull);
    });
  }
}
