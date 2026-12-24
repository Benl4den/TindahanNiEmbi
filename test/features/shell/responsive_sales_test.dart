import 'package:tindahan_ni_embi/core/theme/phone_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tindahan_ni_embi/database/app_database.dart';
import 'package:tindahan_ni_embi/features/cash_sales/presentation/cash_sale_screen.dart';
import 'package:tindahan_ni_embi/features/shell/presentation/app_shell.dart';
import 'package:tindahan_ni_embi/models/product.dart';
import 'package:tindahan_ni_embi/repositories/category_repository.dart';
import 'package:tindahan_ni_embi/repositories/product_repository.dart';
import 'package:tindahan_ni_embi/services/auth_service.dart';

void main() {
  sqfliteFfiInit();

  testWidgets(
    'Sales preserves the active cart and search as the window changes',
    (tester) async {
      tester.view.devicePixelRatio = 2;
      tester.view.physicalSize = const Size(780, 1688);
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      final app = AppDatabase(
        factory: databaseFactoryFfi,
        databasePath: inMemoryDatabasePath,
      );
      addTearDown(app.close);
      final db = (await tester.runAsync(() async {
        final db = await app.database;
        final category = await SqliteCategoryRepository(db).create('Drinks');
        await SqliteProductRepository(db).create(
          ProductDraft(
            categoryId: category.id,
            name: 'Coffee',
            photoPath: '/missing',
            purchasePriceCentavos: 500,
            sellingPriceCentavos: 1000,
            startingQuantity: 10,
            minimumStockLevel: 1,
          ),
        );
        for (var i = 0; i < 20; i++) {
          await SqliteProductRepository(db).create(
            ProductDraft(
              categoryId: category.id,
              name: 'Tea $i',
              photoPath: '/missing',
              purchasePriceCentavos: 500,
              sellingPriceCentavos: 1000,
              startingQuantity: 10,
              minimumStockLevel: 1,
            ),
          );
        }
        return db;
      }))!;
      Future<void> settleDatabase() async {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 150)),
        );
        await tester.pumpAndSettle();
      }

      Future<void> resize(double width, double height) async {
        tester.view.physicalSize =
            Size(width, height) * tester.view.devicePixelRatio;
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '${width}x$height');
      }

      int columns() {
        final grid = tester.renderObject<RenderSliverGrid>(
          find.byType(SliverGrid),
        );
        return grid.gridDelegate
                .getLayout(grid.constraints)
                .getMaxChildIndexForScrollOffset(1) +
            1;
      }

      await tester.pumpWidget(
        MaterialApp(
          darkTheme: ThemeData.dark(),
          builder: PhoneTheme.wrap,
          home: AppShell(
            database: db,
            appDatabase: app,
            role: UserRole.owner,
            lock: () {},
            onThemePreferenceChanged: (_) async {},
            onDatabaseRestored: () {},
          ),
        ),
      );
      await settleDatabase();
      await tester.tap(find.widgetWithText(NavigationDestination, 'Sales'));
      await tester.pump();
      await settleDatabase();
      await settleDatabase();
      final originalPage = tester.state(find.byType(CashSaleScreen));
      expect(columns(), 2);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Drinks'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Coff');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Coffee'));
      await tester.pumpAndSettle();
      expect(find.text('1 item'), findsOneWidget);
      await resize(280, 568);
      expect(columns(), 1);
      await resize(320, 640);
      expect(columns(), 2);
      expect(find.byTooltip('Remove one Coffee'), findsOneWidget);
      await resize(844, 390);
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(columns(), greaterThan(2));
      tester.view.viewInsets = const FakeViewPadding(bottom: 440);
      await tester.pumpAndSettle();
      expect(find.byType(NavigationBar), findsNothing);
      expect(tester.takeException(), isNull);
      tester.view.resetViewInsets();
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      for (final scale in [1.0, 1.3, 1.5]) {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        tester.platformDispatcher.platformBrightnessTestValue = scale == 1.3
            ? Brightness.dark
            : Brightness.light;
        for (final size in const [
          Size(960, 600),
          Size(1024, 600),
          Size(1024, 768),
          Size(1280, 800),
          Size(1366, 1024),
          Size(1440, 900),
          Size(1600, 1000),
          Size(1920, 1200),
        ]) {
          for (final window in [size, size.flipped]) {
            await resize(window.width, window.height);
            expect(find.byType(NavigationBar), findsNothing);
            expect(
              tester.state(find.byType(CashSaleScreen)),
              same(originalPage),
            );
          }
        }
      }
      expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Drinks'))
            .selected,
        isTrue,
      );
      try {
        await resize(600, 960);
        await tester.tap(find.byTooltip('Expand navigation'));
        await tester.pumpAndSettle();
        expect(find.byType(Drawer), findsOneWidget);
        expect(
          find.byTooltip('Collapse navigation').hitTestable(),
          findsOneWidget,
        );
        await tester.tap(find.byTooltip('Collapse navigation'));
        await tester.pumpAndSettle();
        tester.view.viewInsets = const FakeViewPadding(bottom: 460);
        await resize(640, 450);
        expect(find.byType(NavigationBar), findsNothing);
        tester.view.resetViewInsets();
        await resize(480, 600);
        expect(find.byType(NavigationBar), findsOneWidget);
        tester.platformDispatcher.textScaleFactorTestValue = 1;
        await resize(800, 1280);
        await resize(900, 1000);
        await tester.tap(find.byTooltip('Expand navigation'));
        await tester.pumpAndSettle();
        expect(find.text('Popular'), findsOneWidget);
        expect(find.byType(NavigationBar), findsNothing);
        expect(find.byTooltip('Collapse navigation'), findsOneWidget);
        expect(find.text('1 product in cart'), findsOneWidget);
        await resize(900, 320);
        await resize(1200, 800);
        expect(find.text('1 product in cart'), findsOneWidget);
        final expandedColumns = columns();
        await tester.tap(find.byTooltip('Collapse navigation'));
        await tester.pumpAndSettle();
        expect(columns(), greaterThan(expandedColumns));
        await tester.enterText(find.byType(TextField), '');
        await tester.pumpAndSettle();
        final search = tester.getTopLeft(find.byType(TextField));
        final checkout = tester.getTopLeft(find.text('Review & Complete Sale'));
        final start = tester.getTopLeft(find.text('Tea 1'));
        await tester.drag(find.text('Tea 1'), const Offset(0, -220));
        await tester.pumpAndSettle();
        expect(tester.getTopLeft(find.byType(TextField)), search);
        expect(
          tester.getTopLeft(find.text('Review & Complete Sale')),
          checkout,
        );
        if (find.text('Tea 1').evaluate().isNotEmpty) {
          expect(tester.getTopLeft(find.text('Tea 1')).dy, lessThan(start.dy));
        }
        await tester.enterText(find.byType(TextField), 'Coff');
        await tester.pumpAndSettle();
        await resize(390, 844);
        expect(tester.state(find.byType(CashSaleScreen)), same(originalPage));
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller!.text,
          'Coff',
        );
        tester.platformDispatcher.textScaleFactorTestValue = 1.6;
        await resize(320, 640);
        expect(columns(), 1);
        await tester.tap(find.text('1 item'));
        await tester.pumpAndSettle();
        expect(find.text('₱10.00'), findsWidgets);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await settleDatabase();
      }
    },
  );
}
