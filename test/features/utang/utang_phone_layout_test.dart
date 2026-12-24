import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tindahan_ni_embi/core/theme/app_theme.dart';
import 'package:tindahan_ni_embi/database/app_database.dart';
import 'package:tindahan_ni_embi/features/payments/presentation/payment_screen.dart';
import 'package:tindahan_ni_embi/features/utang/presentation/utang_flow.dart';
import 'package:tindahan_ni_embi/models/customer.dart';
import 'package:tindahan_ni_embi/features/utang/presentation/utang_checkout.dart';
import 'package:tindahan_ni_embi/models/product.dart';
import 'package:tindahan_ni_embi/models/utang_draft.dart';
import 'package:tindahan_ni_embi/models/payment_method.dart';
import 'package:tindahan_ni_embi/repositories/customer_repository.dart';
import 'package:tindahan_ni_embi/repositories/payment_repository.dart';
import 'package:tindahan_ni_embi/repositories/product_repository.dart';
import 'package:tindahan_ni_embi/repositories/utang_repository.dart';

void main() {
  sqfliteFfiInit();

  testWidgets('tablet UTANG search keeps focus across keyboard resize', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(960, 720);
    addTearDown(tester.view.reset);
    final app = AppDatabase(factory: databaseFactoryFfi, databasePath: inMemoryDatabasePath);
    addTearDown(app.close);
    final db = (await tester.runAsync(() => app.database))!;
    final customers = SqliteCustomerRepository(db);
    await tester.runAsync(() async {
      final maria = await customers.create(const CustomerDraft(fullName: 'Maria'));
      final repo = UtangRepository(db);
      await repo.addExistingBalance(customerId: maria.id, amountCentavos: 50000,
          originalDebtDate: DateTime.now().subtract(const Duration(days: 40)));
      await repo.addExistingBalance(customerId: maria.id, amountCentavos: 10000,
          originalDebtDate: DateTime.now());
      await PaymentRepository(db).record(customerId: maria.id, amountCentavos: 20000);
      await customers.create(const CustomerDraft(fullName: 'Juan'));
    });
    await tester.pumpWidget(MaterialApp(home: UtangCustomerScreen(
      phoneShell: false,
      customers: customers,
      products: SqliteProductRepository(db),
      utang: UtangRepository(db),
      payments: PaymentRepository(db),
    )));
    Future<void> settle() async {
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pumpAndSettle();
    }
    await settle();
    expect(find.text('Juan'), findsOneWidget);
    expect(find.text('₱200.00'), findsOneWidget);
    expect(find.text('₱300.00'), findsOneWidget);
    expect(find.text('₱400.00'), findsNWidgets(2));
    await tester.tap(find.byTooltip('Hide amounts'));
    await tester.pumpAndSettle();
    expect(find.text('₱400.00'), findsNothing);
    await tester.tap(find.byTooltip('Show amounts'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('With balance'));
    await tester.pumpAndSettle();
    expect(find.text('Juan'), findsNothing);
    await tester.tap(find.text('All'));
    await tester.pumpAndSettle();
    expect(find.text('Juan'), findsOneWidget);
    await tester.tap(find.text('Sort'));
    await tester.pumpAndSettle();
    await tester.tapAt(tester.getCenter(find.text('Highest balance')));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Maria')).dy,
        lessThan(tester.getTopLeft(find.text('Juan')).dy));
    await tester.showKeyboard(find.byType(TextField));
    tester.view.viewInsets = const FakeViewPadding(bottom: 320);
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isTrue);
    tester.testTextInput.enterText('Mar');
    await settle();
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    expect(find.text('Mar'), findsOneWidget);
    expect(find.text('Maria'), findsOneWidget);
    expect(find.text('Juan'), findsNothing);
    for (final size in const [Size(620, 600), Size(480, 800), Size(1100, 640)]) {
      tester.view.physicalSize = size;
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
    'phone checkout gives search a full row and keeps customer actions reachable',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 640);
      addTearDown(tester.view.reset);
      final app = AppDatabase(
        factory: databaseFactoryFfi,
        databasePath: inMemoryDatabasePath,
      );
      addTearDown(app.close);
      final db = (await tester.runAsync(() => app.database))!;
      final customers = SqliteCustomerRepository(db);
      await tester.runAsync(
        () => customers.create(const CustomerDraft(fullName: 'Hazel')),
      );
      final now = DateTime.utc(2026);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Dialog(
            insetPadding: const EdgeInsets.all(16),
            child: UtangCheckoutPicker(
              customers: customers,
              utang: UtangRepository(db),
              products: [
                Product(
                  id: 1,
                  categoryId: 1,
                  name: 'Coffee',
                  photoPath: '',
                  purchasePriceCentavos: 500,
                  sellingPriceCentavos: 1200,
                  currentQuantity: 3,
                  minimumStockLevel: 1,
                  isArchived: false,
                  createdAt: now,
                  updatedAt: now,
                ),
              ],
              items: const [UtangItemDraft(productId: 1, quantity: 1)],
            ),
          ),
        ),
      );
      Future<void> settle() async {
        await tester.pump();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 120)),
        );
        await tester.pumpAndSettle();
      }

      await settle();
      final search = find.byType(TextField);
      for (final size in const [Size(360,640), Size(960,600), Size(800,640)]) {
        tester.view.physicalSize = size;
        await tester.pumpAndSettle();
        await tester.showKeyboard(search);
        tester.view.viewInsets = const FakeViewPadding(bottom: 280);
        await tester.pumpAndSettle();
        expect(tester.testTextInput.isVisible, isTrue, reason: '$size');
        tester.testTextInput.enterText('missing');
        await tester.pump(const Duration(milliseconds: 300));
        await settle();
        expect(find.text('No matching customers.'),findsOneWidget);
        tester.testTextInput.enterText('Haz');
        await tester.pump(const Duration(milliseconds: 300));
        await settle();
        expect(find.text('Hazel'), findsOneWidget);
        await tester.tap(find.byTooltip('Clear search'));
        await settle();
        expect(tester.testTextInput.isVisible,isTrue);
        tester.view.resetViewInsets();
        await tester.pumpAndSettle();
      }
      tester.view.physicalSize = const Size(360,640);
      await tester.pumpAndSettle();
      expect(tester.getSize(search).width, greaterThan(290));
      expect(
        tester.getBottomLeft(search).dy,
        lessThan(tester.getTopLeft(find.text('Add New Customer')).dy),
      );
      await tester.tap(find.text('Add New Customer'));
      await settle();
      expect(
        tester.getCenter(find.text('Cancel')).dy,
        tester.getCenter(find.text('Save')).dy,
      );
      await tester.enterText(
        find.byType(TextFormField).first,
        'Draft customer',
      );
      for (final size in [
        const Size(600, 960),
        const Size(960, 600),
        const Size(360, 640),
      ]) {
        tester.view.physicalSize = size;
        await tester.pumpAndSettle();
        expect(find.text('Draft customer'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
      await tester.enterText(find.byType(TextFormField).first, '');
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Save'));
      expect(tester.takeException(), isNull);
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hazel'));
      await settle();
      expect(find.text('Confirm UTANG Sale').hitTestable(), findsOneWidget);
      expect(find.text('₱12.00'), findsWidgets);
      for (final size in [
        const Size(280, 568),
        const Size(640, 320),
        const Size(1200, 800),
      ]) {
        tester.view.physicalSize = size;
        await settle();
        final confirm = find.text('Confirm UTANG Sale');
        await tester.scrollUntilVisible(
          confirm,
          100,
          scrollable: find
              .descendant(
                of: find.byType(UtangCheckoutReview),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        await tester.pumpAndSettle();
        expect(confirm.hitTestable(), findsOneWidget, reason: '$size');
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets('UTANG summary fits narrow Android widths without split words', (
    tester,
  ) async {
    // Check the heading and action with the actual app font metrics.
    await (FontLoader('Inter')..addFont(
          rootBundle.load('assets/fonts/Inter-VariableFont_opsz,wght.ttf'),
        ))
        .load();
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPadding);
    addTearDown(tester.view.resetViewInsets);

    final app = AppDatabase(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    addTearDown(app.close);
    final db = (await tester.runAsync(() => app.database))!;

    await tester.runAsync(
      () =>
          SqliteCustomerRepository(db)
              .create(const CustomerDraft(fullName: 'Erwin')),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light.copyWith(
          textTheme: AppTheme.light.textTheme.apply(fontFamily: 'Inter'),
        ),
        home: UtangCustomerScreen(
          customers: SqliteCustomerRepository(db),
          products: SqliteProductRepository(db),
          utang: UtangRepository(db),
          payments: PaymentRepository(db),
        ),
      ),
    );
    await tester.runAsync(
      () async => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();

    for (final size in const [
      Size(280, 600),
      Size(320, 700),
      Size(360, 640),
      Size(390, 844),
      Size(800, 600),
    ]) {
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();
      expect(find.text('Outstanding UTANG'), findsOneWidget);
      expect(
        find.text(size.width == 800 ? 'Add Customer' : 'Customers'),
        findsOneWidget,
      );
      if(find.text('Erwin').evaluate().isEmpty){await tester.scrollUntilVisible(find.text('Erwin'),100,scrollable:find.byType(Scrollable).first);await tester.pumpAndSettle();}expect(find.text('Erwin'), findsOneWidget);
      if (size.width == 360) {
        expect(find.text('Erwin').hitTestable(), findsOneWidget);
        expect(
          tester.getCenter(find.text('Customers')).dy,
          closeTo(tester.getCenter(find.text('Add Customer')).dy, 1),
        );
        expect(find.text('Add Customer'), findsOneWidget);
        expect(
          tester.getBottomLeft(find.text('Add Customer')).dy,
          lessThan(360),
        );
        expect(
          tester.getSize(find.byType(TextField).first).width,
          greaterThan(320),
        );
      }
      expect(find.text('Customers with balance'), findsOneWidget);
      expect(find.text(size.width == 800 ? 'Payments received today' : 'Paid in last 7 days'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }

    await tester.enterText(find.byType(TextField).first, 'nobody');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.runAsync(
      () async => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();
    expect(find.text('No customers found.'), findsOneWidget);
    expect(tester.takeException(), isNull);

    tester.view.physicalSize = const Size(320, 600);
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('failed UTANG summary does not show a misleading zero', (
    tester,
  ) async {
    final app = AppDatabase(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    addTearDown(app.close);
    final db = (await tester.runAsync(() => app.database))!;
    await tester.pumpWidget(
      MaterialApp(
        home: UtangCustomerScreen(
          customers: _FailingCustomers(db),
          products: SqliteProductRepository(db),
          utang: UtangRepository(db),
          payments: PaymentRepository(db),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Could not load summary. Retry'), findsOneWidget);
    expect(find.text('₱0.00'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('UTANG payment method and reference fit compact phones', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(280, 640);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);

    final app = AppDatabase(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    addTearDown(app.close);
    final db = (await tester.runAsync(() => app.database))!;
    await tester.pumpWidget(
      MaterialApp(
        home: PaymentScreen(
          customer: Customer(
            id: 1,
            fullName: 'Long Customer Name',
            isArchived: false,
            createdAt: DateTime.utc(2026),
            updatedAt: DateTime.utc(2026),
            balanceCentavos: 125000,
          ),
          repository: PaymentRepository(db),
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (final width in [280.0, 320.0, 390.0]) {
      tester.view.physicalSize = Size(width, 640);
      await tester.pumpAndSettle();
      expect(
        find.byType(DropdownButtonFormField<PaymentMethod>),
        findsOneWidget,
      );
      expect(
        tester.takeException(),
        isNull,
        reason: 'Payment form at ${width}dp',
      );
    }

    await tester.tap(find.byType(DropdownButtonFormField<PaymentMethod>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Maya').last);
    await tester.pumpAndSettle();
    expect(find.text('Maya Reference (optional)'), findsOneWidget);
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

class _FailingCustomers extends SqliteCustomerRepository {
  const _FailingCustomers(super.db);

  @override
  Future<List<Customer>> searchActive([String query = '']) async =>
      throw StateError('Simulated database error');
}
