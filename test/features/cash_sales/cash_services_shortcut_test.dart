import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tindahan_ni_embi/core/theme/app_theme.dart';
import 'package:tindahan_ni_embi/core/theme/phone_theme.dart';
import 'package:tindahan_ni_embi/database/app_database.dart';
import 'package:tindahan_ni_embi/features/cash_sales/presentation/cash_sale_screen.dart';
import 'package:tindahan_ni_embi/features/cash_sales/presentation/cash_services_shortcut.dart';
import 'package:tindahan_ni_embi/features/gcash/presentation/gcash_screen.dart';
import 'package:tindahan_ni_embi/models/payment_method.dart';
import 'package:tindahan_ni_embi/models/product.dart';
import 'package:tindahan_ni_embi/repositories/gcash_service_repository.dart';
import 'package:tindahan_ni_embi/repositories/payment_accounting_repository.dart';
import 'package:tindahan_ni_embi/services/auth_service.dart';

Product _coffee() {
  final now = DateTime.utc(2026);
  return Product(
    id: 1,
    categoryId: 1,
    name: 'Coffee',
    photoPath: '/missing',
    purchasePriceCentavos: 1000,
    sellingPriceCentavos: 1500,
    currentQuantity: 10,
    minimumStockLevel: 1,
    isArchived: false,
    createdAt: now,
    updatedAt: now,
  );
}

void _checkPhoneContrast(WidgetTester tester, ThemeData theme) {
  for (final key in [
    for (final wallet in ['GCASH', 'MAYA'])
      for (final type in ['CASH_IN', 'CASH_OUT']) 'cash-services-$wallet-$type',
    'cash-services-history',
  ]) {
    final button = find.byKey(ValueKey(key));
    final text = tester.element(
      find.descendant(of: button, matching: find.byType(Text)),
    );
    final icon = tester.element(
      find.descendant(of: button, matching: find.byType(Icon)),
    );
    final background = key == 'cash-services-history'
        ? theme.bottomSheetTheme.backgroundColor!
        : tester
              .widget<Material>(
                find.descendant(of: button, matching: find.byType(Material)),
              )
              .color!;
    for (final foreground in [
      DefaultTextStyle.of(text).style.color!,
      IconTheme.of(icon).color!,
    ]) {
      final levels = [
        background.computeLuminance(),
        foreground.computeLuminance(),
      ]..sort();
      expect(
        (levels.last + .05) / (levels.first + .05),
        greaterThanOrEqualTo(4.5),
        reason: key,
      );
    }
  }
}

void main() {
  sqfliteFfiInit();

  testWidgets(
    'phone catalog adapts, filters popular products and adjusts quantities',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final now = DateTime.utc(2026);
      final products = [
        _coffee(),
        Product(
          id: 2,
          categoryId: 1,
          name: 'Long product name for narrow screens',
          photoPath: '',
          purchasePriceCentavos: 200,
          sellingPriceCentavos: 300,
          currentQuantity: 1,
          minimumStockLevel: 2,
          isArchived: false,
          createdAt: now,
          updatedAt: now,
        ),
      ];
      for (final size in [
        const Size(280, 568),
        const Size(320, 640),
        const Size(360, 640),
        const Size(430, 932),
        const Size(844, 390),
      ]) {
        tester.view.physicalSize = size;
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: MediaQuery(
              data: MediaQueryData(
                size: size,
                textScaler: TextScaler.linear(size.width == 280 ? 1.5 : 1),
              ),
              child: Scaffold(
                body: CashSaleScreen(
                  embedded: true,
                  phoneShell: true,
                  products: products,
                  frequentProductIds: const [1],
                  saveSale: (_) async => 1,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        if (size.width == 360) {
          expect(
            tester.getTopLeft(find.byType(Card).first).dy,
            tester.getTopLeft(find.byType(Card).last).dy,
          );
          expect(
            tester.getSize(find.byType(Card).first).height,
            lessThanOrEqualTo(160),
          );
          expect(
            tester.getSize(find.byType(TextField)).height,
            lessThanOrEqualTo(48),
          );
          expect(
            tester.getSize(find.byTooltip('Add Coffee')).height,
            greaterThanOrEqualTo(48),
          );
          await tester.tap(find.text('Popular'));
          await tester.pumpAndSettle();
          expect(find.text(products.last.name), findsNothing);
          await tester.tap(find.byTooltip('Add Coffee'));
          await tester.pumpAndSettle();
          expect(find.text('View Cart'), findsOneWidget);
          await tester.tap(find.byTooltip('Add Coffee'));
          await tester.pumpAndSettle();
          expect(find.text('₱30.00'), findsOneWidget);
          for (var i = 0; i < 2; i++) {
            await tester.tap(find.byTooltip('Remove one Coffee'));
            await tester.pumpAndSettle();
          }
          expect(find.text('View Cart'), findsNothing);
          await tester.tap(find.text('All'));
          await tester.pumpAndSettle();
        }
      }
    },
  );

  testWidgets(
    'Cash Services shortcut reads both balances and preserves an active cart',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final app = AppDatabase(
        factory: databaseFactoryFfi,
        databasePath: inMemoryDatabasePath,
      );
      addTearDown(app.close);
      final db = (await tester.runAsync(() => app.database))!;
      final gcash = PaymentAccountingRepository(db, actorRole: 'OWNER');
      final maya = PaymentAccountingRepository(
        db,
        actorRole: 'OWNER',
        provider: PaymentMethod.maya,
      );
      await tester.runAsync(() async {
        await gcash.addManual(
          type: 'OPENING_BALANCE',
          amountCentavos: 350000,
          reason: 'Test opening balance',
          ownerPinAuthorized: true,
        );
        await maya.addManual(
          type: 'OPENING_BALANCE',
          amountCentavos: 185000,
          reason: 'Test opening balance',
          ownerPinAuthorized: true,
        );
      });
      final chosen = <(PaymentMethod, String)>[];
      var productSales = 0;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          builder: PhoneTheme.wrap,
          home: Scaffold(
            body: CashSaleScreen(
              embedded: true,
              phoneShell: true,
              products: [_coffee()],
              saveSale: (_) async => ++productSales,
              cashServicesLauncher: CashServicesShortcut(
                inline: true,
                gcash: gcash,
                maya: maya,
                onService: (provider, type) async {
                  chosen.add((provider, type));
                  if (chosen.length == 1) {
                    await GCashServiceRepository(db, actorRole: 'OWNER').record(
                      type: type,
                      principalCentavos: 1000,
                      feeCentavos: 0,
                      requestId: 'sales-shortcut-test',
                    );
                  }
                  return true;
                },
                onHistory: (_) async {},
              ),
            ),
            bottomNavigationBar: NavigationBar(
              destinations: const [
                NavigationDestination(icon: Icon(Icons.home), label: 'Home'),
                NavigationDestination(icon: Icon(Icons.sell), label: 'Sales'),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final launcher = find.byKey(const ValueKey('cash-services-launcher'));
      expect(launcher, findsOneWidget);
      expect(
        tester.getBottomLeft(launcher).dy,
        lessThan(tester.getTopLeft(find.byType(NavigationBar)).dy),
      );

      await tester.tap(find.text('Coffee').first);
      await tester.pump();
      expect(find.text('1 item'), findsOneWidget);
      expect(
        tester.getBottomLeft(launcher).dy,
        lessThan(
          tester
              .getTopLeft(find.byKey(const ValueKey('phone-current-sale-bar')))
              .dy,
        ),
      );
      await tester.tap(launcher);
      await tester.pumpAndSettle();
      await tester.runAsync(
        () async => Future<void>.delayed(const Duration(milliseconds: 120)),
      );
      await tester.pump();
      _checkPhoneContrast(tester, AppTheme.light);
      expect(find.text('Balance: ₱3,500.00'), findsOneWidget);
      expect(find.text('Balance: ₱1,850.00'), findsOneWidget);
      for (final provider in [PaymentMethod.gcash, PaymentMethod.maya]) {
        for (final type in ['CASH_IN', 'CASH_OUT']) {
          expect(
            find.byKey(ValueKey('cash-services-${provider.dbValue}-$type')),
            findsOneWidget,
          );
        }
      }
      await tester.tap(
        find.byKey(const ValueKey('cash-services-GCASH-CASH_IN')),
      );
      await tester.pumpAndSettle();
      await tester.runAsync(
        () async => Future<void>.delayed(const Duration(milliseconds: 150)),
      );
      await tester.pump();
      expect(chosen, [(PaymentMethod.gcash, 'CASH_IN')]);
      expect(find.text('1 item'), findsOneWidget);
      expect(find.text('₱15.00'), findsWidgets);
      expect(productSales, 0);
      final sales = await tester.runAsync(() => db.query('cash_sales'));
      expect(sales, isEmpty);

      await tester.tap(launcher);
      await tester.pumpAndSettle();
      await tester.runAsync(
        () async => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump();
      expect(find.text('Balance: ₱3,490.00'), findsOneWidget);
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();
      for (final choice in const [
        (PaymentMethod.gcash, 'CASH_OUT'),
        (PaymentMethod.maya, 'CASH_IN'),
        (PaymentMethod.maya, 'CASH_OUT'),
      ]) {
        await tester.tap(launcher);
        await tester.pumpAndSettle();
        await tester.runAsync(
          () async => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump();
        await tester.tap(
          find.byKey(
            ValueKey('cash-services-${choice.$1.dbValue}-${choice.$2}'),
          ),
        );
        await tester.pumpAndSettle();
      }
      expect(chosen.length, 4);
      expect(chosen.last, (PaymentMethod.maya, 'CASH_OUT'));
      expect(find.text('1 item'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('shortcut opens and fits narrow dark phones', (tester) async {
    tester.view.physicalSize = const Size(280, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final app = AppDatabase(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    addTearDown(app.close);
    final db = (await tester.runAsync(() => app.database))!;
    var actions = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        builder: PhoneTheme.wrap,
        home: Scaffold(
          body: CashSaleScreen(
            embedded: true,
            products: [_coffee()],
            saveSale: (_) async => 1,
            cashServicesLauncher: CashServicesShortcut(
              gcash: PaymentAccountingRepository(db),
              maya: PaymentAccountingRepository(
                db,
                provider: PaymentMethod.maya,
              ),
              onService: (_, _) async {
                actions++;
                return true;
              },
              onHistory: (_) async {},
            ),
          ),
          bottomNavigationBar: NavigationBar(
            destinations: const [
              NavigationDestination(icon: Icon(Icons.home), label: 'Home'),
              NavigationDestination(icon: Icon(Icons.sell), label: 'Sales'),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('cash-services-launcher')));
    await tester.pump();
    await tester.runAsync(
      () async => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump();
    expect(
      find.byKey(const ValueKey('cash-services-GCASH-CASH_IN')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('cash-services-MAYA-CASH_OUT')),
      findsOneWidget,
    );
    expect(actions, 0);
    expect(tester.takeException(), isNull);

    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    expect(find.text('PRO'), findsNothing);
    for (final width in [280.0, 320.0, 360.0, 390.0]) {
      tester.view.physicalSize = Size(width, 700);
      await tester.pump(const Duration(milliseconds: 350));
      await tester.tap(find.byKey(const ValueKey('cash-services-launcher')));
      await tester.pumpAndSettle();
      await tester.runAsync(
        () async => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump();
      expect(
        find.byKey(const ValueKey('cash-services-GCASH-CASH_IN')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('cash-services-MAYA-CASH_OUT')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      _checkPhoneContrast(tester, AppTheme.dark);
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();
    }
    tester.view.physicalSize = const Size(1280, 800);
    await tester.pump(const Duration(milliseconds: 350));
    await tester.runAsync(
      () async => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('cash-services-launcher')));
    await tester.pumpAndSettle();
    await tester.runAsync(
      () async => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump();
    expect(
      tester
          .getTopLeft(find.byKey(const ValueKey('cash-services-card-GCASH')))
          .dy,
      tester
          .getTopLeft(find.byKey(const ValueKey('cash-services-card-MAYA')))
          .dy,
    );
    expect(tester.takeException(), isNull);
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
  });

  testWidgets('quick wallet entry opens each existing service form', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final app = AppDatabase(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    addTearDown(app.close);
    final db = (await tester.runAsync(() => app.database))!;
    var provider = PaymentMethod.gcash;
    var type = 'CASH_IN';
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.push<bool>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => GCashScreen(
                      repository: PaymentAccountingRepository(
                        db,
                        actorRole: 'STAFF',
                        provider: provider,
                      ),
                      services: GCashServiceRepository(
                        db,
                        actorRole: 'STAFF',
                        provider: provider,
                      ),
                      auth: AuthService(db),
                      initialServiceType: type,
                    ),
                  ),
                ),
                child: const Text('Open quick service'),
              ),
            ),
          ),
        ),
      ),
    );
    for (final wallet in [PaymentMethod.gcash, PaymentMethod.maya]) {
      for (final serviceType in ['CASH_IN', 'CASH_OUT']) {
        provider = wallet;
        type = serviceType;
        await tester.tap(find.text('Open quick service'));
        await tester.pump(const Duration(milliseconds: 350));
        await tester.runAsync(
          () async => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump(const Duration(milliseconds: 350));
        expect(
          find.text(
            '${wallet == PaymentMethod.maya ? 'Maya' : 'GCash'} ${serviceType == 'CASH_IN' ? 'Cash-In' : 'Cash-Out'}',
          ),
          findsOneWidget,
        );
        await tester.tap(find.text('Cancel'));
        await tester.pump(const Duration(milliseconds: 350));
        await tester.runAsync(
          () async => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.text('Open quick service'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    }
    provider = PaymentMethod.gcash;
    type = 'CASH_OUT';
    await tester.tap(find.text('Open quick service'));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.runAsync(
      () async => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump(const Duration(milliseconds: 350));
    await tester.enterText(find.widgetWithText(TextField, 'Amount'), '100');
    await tester.tap(find.text('Review'));
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Review GCash Service'), findsOneWidget);
    await tester.tap(find.text('Confirm'));
    await tester.pump();
    for (
      var i = 0;
      i < 10 && find.text('Open quick service').evaluate().isEmpty;
      i++
    ) {
      await tester.runAsync(
        () async => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump(const Duration(milliseconds: 350));
    }
    expect(find.text('Open quick service'), findsOneWidget);
    final services = await tester.runAsync(
      () => db.query('gcash_service_transactions'),
    );
    expect(services, hasLength(1));
    expect(await tester.runAsync(() => db.query('cash_sales')), isEmpty);
    expect(tester.takeException(), isNull);
  });
}
