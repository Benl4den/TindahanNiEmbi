import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tindahan_ni_embi/core/formatters/number_format.dart';
import 'package:tindahan_ni_embi/core/theme/app_theme.dart';
import 'package:tindahan_ni_embi/core/theme/phone_theme.dart';
import 'package:tindahan_ni_embi/features/dashboard/presentation/sales_trend_chart.dart';
import 'package:tindahan_ni_embi/database/app_database.dart';
import 'package:tindahan_ni_embi/features/dashboard/presentation/dashboard_screen.dart';
import 'package:tindahan_ni_embi/features/shell/app_destination.dart';
import 'package:tindahan_ni_embi/models/product.dart';
import 'package:tindahan_ni_embi/models/customer.dart';
import 'package:tindahan_ni_embi/models/utang_draft.dart';
import 'package:tindahan_ni_embi/repositories/cash_sale_repository.dart';
import 'package:tindahan_ni_embi/repositories/category_repository.dart';
import 'package:tindahan_ni_embi/repositories/customer_repository.dart';
import 'package:tindahan_ni_embi/repositories/payment_repository.dart';
import 'package:tindahan_ni_embi/repositories/reversal_repository.dart';
import 'package:tindahan_ni_embi/repositories/utang_repository.dart';
import 'package:tindahan_ni_embi/repositories/inventory_repository.dart';
import 'package:tindahan_ni_embi/repositories/operations_repository.dart';
import 'package:tindahan_ni_embi/repositories/product_repository.dart';
import 'package:tindahan_ni_embi/services/settings_service.dart';

void main() {
  sqfliteFfiInit();

  testWidgets('phone dashboard header stays below Android status bar', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 32, bottom: 24);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPadding);

    final app = AppDatabase(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    addTearDown(app.close);
    final db = (await tester.runAsync(() => app.database))!;
    await tester.pumpWidget(
      MaterialApp(
        home: DashboardScreen(database: db, navigate: (_) {}),
      ),
    );
    await tester.runAsync(
      () async => Future<void>.delayed(const Duration(milliseconds: 150)),
    );
    await tester.pumpAndSettle();

    expect(
      tester.getTopLeft(find.text('Good day, My Tindahan!')).dy,
      greaterThanOrEqualTo(32),
    );
    expect(tester.takeException(), isNull);
    tester.view.physicalSize = const Size(280, 640);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Receive Stock'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      tester.getSize(find.byKey(const ValueKey('phone-quick-stock'))).width,
      greaterThan(80),
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('phone grid uses live totals and navigates at compact widths', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final app = AppDatabase(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    addTearDown(app.close);
    final db = (await tester.runAsync(() => app.database))!;
    await tester.runAsync(() async {
      await SettingsService(
        db,
      ).setStoreName('A very long but valid neighborhood sari-sari store name');
      final category = await SqliteCategoryRepository(db).create('Drinks');
      final first = await SqliteProductRepository(db).create(
        ProductDraft(
          categoryId: category.id,
          name: 'Drink',
          photoPath: '/drink',
          purchasePriceCentavos: 500,
          sellingPriceCentavos: 1000,
          startingQuantity: 2,
          minimumStockLevel: 2,
        ),
      );
      await SqliteProductRepository(db).create(
        ProductDraft(
          categoryId: category.id,
          name: 'Empty',
          photoPath: '/empty',
          purchasePriceCentavos: 100,
          sellingPriceCentavos: 200,
          startingQuantity: 0,
          minimumStockLevel: 1,
        ),
      );
      await CashSaleRepository(db)
          .save([UtangItemDraft(productId: first.id, quantity: 1)]);
      final customer = await SqliteCustomerRepository(db)
          .create(const CustomerDraft(fullName: 'Test customer'));
      final utang = UtangRepository(db);
      await utang.addExistingBalance(
        customerId: customer.id,
        amountCentavos: 80000,
      );
      final duplicate = await utang.addExistingBalance(
        customerId: customer.id,
        amountCentavos: 10000,
      );
      await ReversalRepository(db)
          .reverseUtang(duplicate, 'Duplicate entry', ownerPinAuthorized: true);
      await PaymentRepository(db)
          .record(customerId: customer.id, amountCentavos: 20000);
    });
    final daily = await tester.runAsync(
      () => OperationsRepository(db).daily(DateTime.now()),
    );
    final stock = await tester.runAsync(
      () => InventoryRepository(db).ownedHealth(),
    );
    AppDestination? destination;
    Future<void> waitForSummary() async {
      for (
        var attempt = 0;
        attempt < 50 && find.text('Total Sales').evaluate().isEmpty;
        attempt++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 40)),
        );
        await tester.pump();
      }
      expect(find.text('Total Sales'), findsOneWidget);
      await tester.pumpAndSettle();
    }

    for (final theme in [AppTheme.light, AppTheme.dark]) {
      for (final width in [280.0, 320.0, 360.0, 390.0]) {
        tester.view.physicalSize = Size(width, 760);
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: DashboardScreen(
              key: ValueKey('dashboard-$width-${theme.brightness}'),
              database: db,
              navigate: (target) => destination = target,
            ),
          ),
        );
        await waitForSummary();
        expect(
          find.text(
            'Good day, A very long but valid neighborhood sari-sari store name!',
          ),
          findsOneWidget,
        );
        expect(find.text('Outstanding now'), findsOneWidget);
        expect(find.text('₱600.00'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('phone-metric-sales')),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('phone-metric-sales')),
            matching: find.text(
              standardMoney(daily!.totalSales + daily.newUtang),
            ),
          ),
          findsOneWidget,
        );
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('phone-stock-active')),
          160,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('phone-stock-active')),
            matching: find.text('${stock!.activeProducts}'),
          ),
          findsOneWidget,
        );
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('phone-quick-sale')),
          -140,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('phone-quick-sale')));
        expect(destination, AppDestination.sales);
        expect(
          tester.takeException(),
          isNull,
          reason: '$width ${theme.brightness}',
        );
      }
    }
    await tester.pumpWidget(const SizedBox.shrink());
    // Credit sales increase sales but do not increase collections.
    await tester.runAsync(() async {
      final product = (await SqliteProductRepository(db).searchActive('Drink'))
          .single;
      final customer = (await SqliteCustomerRepository(
        db,
      ).searchActive()).single;
      await UtangRepository(db).save(
        UtangDraft(
          customerId: customer.id,
          items: [UtangItemDraft(productId: product.id, quantity: 1)],
        ),
      );
    });
    tester.view.physicalSize = const Size(1024, 768);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: DashboardScreen(database: db, navigate: (_) {}),
      ),
    );
    await waitForSummary();
    expect(find.text('Total Sales'), findsOneWidget);
    expect(find.byKey(const ValueKey('phone-metric-sales')), findsOneWidget);
    expect(find.text('₱610.00'), findsOneWidget);
    expect(find.text('₱20.00'), findsOneWidget);
    expect(find.text('New UTANG Sales'), findsOneWidget);
    expect(find.text('₱10.00'), findsAtLeastNWidgets(2));
    for (final (label, value) in [
      ('UTANG Payments Received', '₱200.00'),
      ('Total Money Collected', '₱210.00'),
    ]) {
      expect(
        find.descendant(
          of: find.byKey(ValueKey('tablet-metric-$label')),
          matching: find.text(value),
        ),
        findsOneWidget,
      );
    }
    expect(find.byType(SalesTrendChart), findsOneWidget);
    await tester.tap(find.byTooltip('Hide amounts'));
    await tester.pumpAndSettle();
    expect(find.text('₱210.00'), findsNothing);
    expect(find.text('₱610.00'), findsNothing);
    expect(find.byType(SalesTrendChart), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'phone periods, chart, persisted privacy and shortcuts adapt to resizing',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 640);
      tester.view.padding = const FakeViewPadding(top: 24, bottom: 16);
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final app = AppDatabase(
        factory: databaseFactoryFfi,
        databasePath: inMemoryDatabasePath,
      );
      addTearDown(app.close);
      final db = (await tester.runAsync(() async {
        final db = await app.database;
        final stamp = DateTime.now().toUtc().toIso8601String();
        await db.insert('cash_sales', {
          'reference': 'large',
          'total_centavos': 12345678901,
          'status': 'POSTED',
          'occurred_at': stamp,
          'created_at': stamp,
        });
        return db;
      }))!;
      AppDestination? destination;
      final screen = MaterialApp(
        theme: AppTheme.dark,
        builder: PhoneTheme.wrap,
        home: DashboardScreen(
          phoneShell: true,
          database: db,
          navigate: (target) => destination = target,
        ),
      );
      Future<void> settle() async {
        await tester.pump();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 120)),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      await tester.pumpWidget(screen);
      await settle();
      await tester.tap(find.byTooltip('Stock alerts'));
      expect(destination, AppDestination.restock);
      final value = find.text(standardMoney(12345678901));
      final amount = find.descendant(
        of: find.byKey(const ValueKey('phone-metric-sales')),
        matching: value,
      );
      final chart = find.byType(SalesTrendChart);
      for (final period in ['Today', 'This Week', 'This Month']) {
        await tester.tap(find.text(period));
        await settle();
        expect(amount, findsOneWidget);
        expect(tester.widget<SalesTrendChart>(chart).hourly, period == 'Today');
      }
      await tester.tapAt(tester.getBottomRight(chart) - const Offset(6, 8));
      await tester.pump();
      expect(find.descendant(of: chart, matching: value), findsOneWidget);
      await tester.tap(find.byTooltip('Hide amounts'));
      await settle();
      expect(chart, findsNothing);
      expect(amount, findsNothing);
      expect(value, findsNothing);
      expect(find.text('₱••••••'), findsAtLeastNWidgets(4));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(screen);
      await settle();
      expect(chart, findsNothing);
      expect(value, findsNothing);
      expect(find.text('₱••••••'), findsAtLeastNWidgets(4));
      await tester.tap(find.byTooltip('Show amounts'));
      await settle();
      expect(amount, findsOneWidget);
      for (final size in const [
        Size(430, 932),
        Size(640, 360),
        Size(280, 568),
      ]) {
        tester.view.physicalSize = size;
        tester.platformDispatcher.textScaleFactorTestValue = size.width == 280
            ? 1.5
            : 1;
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        for (final (label, route) in [
          ('Start Sale', AppDestination.sales),
          ('Add Expense', AppDestination.expenses),
          ('Receive Stock', AppDestination.restock),

          ('Current Inventory', AppDestination.inventory),
        ]) {
          final item = find.text(label);
          await tester.ensureVisible(item);
          await tester.pumpAndSettle();
          await tester.tap(item);
          expect(destination, route);
        }
      }
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
