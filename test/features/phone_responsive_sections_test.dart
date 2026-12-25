import 'package:flutter/material.dart';
import 'package:tindahan_ni_embi/core/theme/app_theme.dart';
import 'package:tindahan_ni_embi/core/theme/phone_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tindahan_ni_embi/database/app_database.dart';
import 'package:tindahan_ni_embi/features/expenses/presentation/expenses_screen.dart';
import 'package:tindahan_ni_embi/features/gcash/presentation/gcash_screen.dart';
import 'package:tindahan_ni_embi/features/activity_logs/presentation/activity_logs_screen.dart';
import 'package:tindahan_ni_embi/features/inventory/presentation/inventory_screen.dart';
import 'package:tindahan_ni_embi/features/operations/presentation/daily_closing_screen.dart';
import 'package:tindahan_ni_embi/features/operations/presentation/restock_screen.dart';
import 'package:tindahan_ni_embi/features/reports/presentation/reports_screen.dart';
import 'package:tindahan_ni_embi/features/suppliers/presentation/supplier_contacts_screen.dart';
import 'package:tindahan_ni_embi/repositories/expense_repository.dart';
import 'package:tindahan_ni_embi/repositories/activity_log_repository.dart';
import 'package:tindahan_ni_embi/repositories/gcash_service_repository.dart';
import 'package:tindahan_ni_embi/repositories/inventory_repository.dart';
import 'package:tindahan_ni_embi/repositories/operations_repository.dart';
import 'package:tindahan_ni_embi/repositories/category_repository.dart';
import 'package:tindahan_ni_embi/repositories/product_repository.dart';
import 'package:tindahan_ni_embi/repositories/payment_accounting_repository.dart';
import 'package:tindahan_ni_embi/repositories/reports_repository.dart';
import 'package:tindahan_ni_embi/repositories/supplier_contacts_repository.dart';
import 'package:tindahan_ni_embi/services/auth_service.dart';
import 'package:tindahan_ni_embi/models/payment_method.dart';
import 'package:tindahan_ni_embi/models/product.dart';

class _WalletLayoutRepository extends PaymentAccountingRepository {
  _WalletLayoutRepository(super.db, PaymentMethod provider)
    : super(provider: provider);
  @override
  Future<GCashSummary> summary([DateTime? selectedDay]) async =>
      const GCashSummary(balance: 1052400, todayIn: 2400, todayOut: 0);
  @override
  Future<List<GCashLedgerEntry>> history({int limit = 100}) async => [];
}

class _WalletLayoutServices extends GCashServiceRepository {
  _WalletLayoutServices(super.db, PaymentMethod provider)
    : super(provider: provider);
  @override
  Future<int> totalFeeIncome() async => 0;
  @override
  Future<List<GCashServiceTransaction>> recent({int limit = 50}) async => [];
  @override
  Future<int> availableGCashBalance() async => 1000000;
}

void main() {
  sqfliteFfiInit();

  testWidgets(
    'compact styles follow the window even with a narrow tablet workspace',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      for (final theme in [AppTheme.light, AppTheme.dark]) {
        for (final width in [360.0, 900.0]) {
          tester.view.physicalSize = Size(width, 640);
          await tester.pumpWidget(
            MaterialApp(
              theme: theme,
              themeAnimationDuration: Duration.zero,
              builder: PhoneTheme.wrap,
              home: const MediaQuery(
                data: MediaQueryData(size: Size(360, 640)),
                child: Scaffold(body: Text('Workspace')),
              ),
            ),
          );
          final context = tester.element(find.text('Workspace'));
          final current = Theme.of(context);
          expect(PhoneTheme.isPhone(context), width < 900);
          expect(current.brightness, theme.brightness);
          expect(current.appBarTheme.toolbarHeight, width < 900 ? 48 : 56);
          expect(
            current.textTheme.bodyMedium?.fontSize,
            width < 900 ? 13 : theme.textTheme.bodyMedium?.fontSize,
          );
        }
      }
    },
  );

  testWidgets(
    'store sections fit portrait and landscape phones and their compact controls',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(280, 640);
      addTearDown(tester.view.resetViewInsets);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      final app = AppDatabase(
        factory: databaseFactoryFfi,
        databasePath: inMemoryDatabasePath,
      );
      addTearDown(app.close);
      final db = (await tester.runAsync(() => app.database))!;
      final expenses = ExpenseRepository(db);
      final inventory = InventoryRepository(db);
      final operations = OperationsRepository(db);
      final activityLogs = ActivityLogRepository(db);
      await tester.runAsync(
        () => activityLogs.add(
          eventType: 'SALES_CORRECTED',
          description: 'Cash sale correction recorded for an unusually long product description.',
          actorRole: 'OWNER',
          entityType: 'CASH_SALE',
          at: DateTime.now(),
        ),
      );

      final screens = <String, Widget>{
        'Activity Log': ActivityLogsScreen(repository: activityLogs),
        'Inventory': InventoryScreen(repository: inventory),
        'Restock': RestockScreen(
          operations: operations,
          inventory: inventory,
          openConsignment: (_, _) {},
        ),
        'Expenses': ExpensesScreen(repository: expenses, auth: AuthService(db)),
        'Daily Closing': DailyClosingScreen(repository: operations),
        'Reports': ReportsScreen(repository: ReportsRepository(db)),
        'Suppliers': SupplierContactsScreen(
          repository: SupplierContactsRepository(db),
        ),
      };
      for (final entry in screens.entries) {
        for (final size in [
          const Size(280, 640),
          const Size(320, 640),
          const Size(360, 640),
          const Size(390, 640),
          const Size(430, 932),
          const Size(640, 360),
          if (entry.key == 'Restock') const Size(1200, 640),
        ]) {
          tester.view.physicalSize = size;
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.light,
              builder: PhoneTheme.wrap,
              home: Builder(
                builder: (context) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    textScaler: TextScaler.linear(size.width == 390 ? 1.4 : 1),
                  ),
                  child: entry.value,
                ),
              ),
            ),
          );
          await tester.runAsync(
            () async => Future<void>.delayed(const Duration(milliseconds: 100)),
          );
          await tester.pumpAndSettle();
          if (entry.key == 'Restock') {
            final all = find.widgetWithText(ChoiceChip, 'All');
            expect(tester.widget<ChoiceChip>(all).selected, isTrue);
            expect(
              find.widgetWithText(ChoiceChip, 'Needs Restock'),
              size.width == 1200 ? findsOneWidget : findsNothing,
            );
          }
          expect(
            tester.takeException(),
            isNull,
            reason: '${entry.key} at $size',
          );
        }
      }

      tester.view.physicalSize = const Size(280, 640);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          builder: PhoneTheme.wrap,
          home: SupplierContactsScreen(
            repository: SupplierContactsRepository(db),
          ),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Add Supplier'));
      await tester.pumpAndSettle();
      expect(find.text('Supplier name'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox.shrink());

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          builder: PhoneTheme.wrap,
          home: ExpensesScreen(repository: expenses, auth: AuthService(db)),
        ),
      );
      await tester.runAsync(
        () async => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();
      expect((await tester.runAsync(() => expenses.categories()))!, isNotEmpty);
      final expensesList = tester.widget<ListView>(find.byType(ListView).first);
      expect(
        (expensesList.padding as EdgeInsets).bottom,
        greaterThanOrEqualTo(96),
      );
      await tester.tap(find.text('Add Expense'));
      await tester.runAsync(
        () async => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text('Paid via'), findsOneWidget);
      tester.view.viewInsets = const FakeViewPadding(bottom: 220);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      tester.view.resetViewInsets();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('Inventory History opens on a 280dp phone', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(280, 640);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetViewInsets);
    final app = AppDatabase(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    addTearDown(app.close);
    final db = (await tester.runAsync(() => app.database))!;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        builder: PhoneTheme.wrap,
        home: InventoryScreen(repository: InventoryRepository(db)),
      ),
    );
    await tester.runAsync(
      () async => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Inventory History'));
    await tester.pumpAndSettle();
    expect(find.text('Stock Movement History'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Adjust Stock controls fit on a 280dp phone', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(280, 640);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetViewInsets);
    final app = AppDatabase(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    addTearDown(app.close);
    final db = (await tester.runAsync(() => app.database))!;
    final category = (await tester.runAsync(
      () => SqliteCategoryRepository(db).create('Test Category'),
    ))!;
    await tester.runAsync(
      () => SqliteProductRepository(db).create(
        ProductDraft(
          categoryId: category.id,
          name: 'Test Product',
          photoPath: '/test-product.png',
          purchasePriceCentavos: 100,
          sellingPriceCentavos: 200,
          startingQuantity: 5,
          minimumStockLevel: 1,
        ),
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        builder: PhoneTheme.wrap,
        home: InventoryScreen(
          repository: InventoryRepository(db, actorRole: 'OWNER'),
        ),
      ),
    );
    await tester.runAsync(
      () async => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();
    final actions = find.byTooltip('Inventory actions for Test Product');
    await tester.scrollUntilVisible(
      actions,
      180,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(actions);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Adjust Stock'));
    await tester.pumpAndSettle();
    expect(find.text('Stock correction'), findsOneWidget);
    expect(find.byType(DropdownButtonFormField<bool>), findsOneWidget);
    await tester.tap(find.byType(DropdownButtonFormField<bool>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add stock').last);
    await tester.pumpAndSettle();
    tester.view.viewInsets = const FakeViewPadding(bottom: 220);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '2');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('GCash and Maya dashboards fit compact widths', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(280, 640);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetViewInsets);
    final app = AppDatabase(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    addTearDown(app.close);
    final db = (await tester.runAsync(() => app.database))!;
    for (final provider in [PaymentMethod.gcash, PaymentMethod.maya]) {
      final wallet = provider == PaymentMethod.gcash ? 'GCash' : 'Maya';
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          builder: PhoneTheme.wrap,
          home: GCashScreen(
            repository: _WalletLayoutRepository(db, provider),
            services: _WalletLayoutServices(db, provider),
            auth: AuthService(db),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.runAsync(
        () async => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();
      expect(find.text('$wallet Services'), findsWidgets);
      for (final width in [280.0, 320.0, 390.0]) {
        tester.view.physicalSize = Size(width, 640);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$wallet at ${width}dp');
      }
      tester.view.physicalSize = const Size(280, 640);
      await tester.pumpAndSettle();
      final walletList = tester.widget<ListView>(find.byType(ListView).first);
      expect(
        (walletList.padding as EdgeInsets).bottom,
        greaterThanOrEqualTo(96),
      );
      await tester.scrollUntilVisible(
        find.text('Cash-In'),
        180,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('Cash-In'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cash-In'));
      await tester.runAsync(
        () async => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();
      expect(find.text('$wallet Cash-In'), findsOneWidget);
      tester.view.viewInsets = const FakeViewPadding(bottom: 220);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      tester.view.resetViewInsets();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      await tester.pumpAndSettle();
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
