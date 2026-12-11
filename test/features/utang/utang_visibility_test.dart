import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tindahan_ni_embi/database/app_database.dart';
import 'package:tindahan_ni_embi/models/product.dart';
import 'package:tindahan_ni_embi/repositories/utang_repository.dart';
import 'package:tindahan_ni_embi/features/utang/presentation/utang_customer_card.dart';
import 'package:tindahan_ni_embi/features/utang/presentation/utang_flow.dart';
import 'package:tindahan_ni_embi/models/customer.dart';
import 'package:tindahan_ni_embi/repositories/customer_repository.dart';

void main() {
  Customer customer(int balance) => Customer(
    id: 1,
    fullName: 'Erwin Cruz',
    isArchived: false,
    createdAt: DateTime.utc(2026),
    updatedAt: DateTime.utc(2026),
    balanceCentavos: balance,
    transactionCount: 1,
  );
  testWidgets('UTANG product selection reflows and retains quantities', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(280, 640);
    addTearDown(tester.view.reset);
    sqfliteFfiInit();
    final app = AppDatabase(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    addTearDown(app.close);
    final db = (await tester.runAsync(() => app.database))!;
    final now = DateTime.utc(2026);
    final products = [
      for (final id in [1, 2])
        Product(
          id: id,
          categoryId: 1,
          name: 'Item $id',
          photoPath: '/missing',
          purchasePriceCentavos: 500,
          sellingPriceCentavos: 1000,
          currentQuantity: 10,
          minimumStockLevel: 1,
          isArchived: false,
          createdAt: now,
          updatedAt: now,
        ),
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: UtangProductsScreen(
          customer: customer(0),
          products: products,
          customers: _Customers(),
          utang: UtangRepository(db),
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.add).first);
    await tester.pump();
    expect(find.text('Total: ₱10.00'), findsOneWidget);
    for (final size in const [
      Size(390, 844),
      Size(844, 390),
      Size(1200, 800),
    ]) {
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();
      expect(find.text('Total: ₱10.00'), findsOneWidget);
      if (size.width >= 800) {
        expect(
          tester.getTopLeft(find.text('Item 1')).dy,
          tester.getTopLeft(find.text('Item 2')).dy,
        );
      }
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('customer cards expose outstanding and zero balance states', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              UtangCustomerCard(customer: customer(30000), onTap: () {}),
              UtangCustomerCard(
                customer: Customer(
                  id: 2,
                  fullName: 'Zero Customer',
                  isArchived: false,
                  createdAt: DateTime.utc(2026),
                  updatedAt: DateTime.utc(2026),
                ),
                onTap: () {},
              ),
            ],
          ),
        ),
      ),
    );
    expect(find.text('₱300.00'), findsOneWidget);
    expect(find.text('1 transaction'), findsOneWidget);
    expect(find.text('₱0.00'), findsOneWidget);
    expect(find.bySemanticsLabel('Outstanding UTANG'), findsOneWidget);
    expect(find.bySemanticsLabel('Zero UTANG Balance'), findsOneWidget);
  });

  testWidgets(
    'customer card fits a narrow Android phone with a large balance',
    (tester) async {
      tester.view.physicalSize = const Size(320, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListView(
              children: [
                UtangCustomerCard(
                  customer: Customer(
                    id: 2,
                    fullName: 'Juan Dela Cruz with a Long Customer Name',
                    isArchived: false,
                    createdAt: DateTime.utc(2026),
                    updatedAt: DateTime.utc(2026),
                    balanceCentavos: 50000000,
                  ),
                  onTap: () {},
                ),
              ],
            ),
          ),
        ),
      );
      for (final size in const [
        Size(280, 600),
        Size(320, 700),
        Size(390, 844),
        Size(800, 600),
      ]) {
        tester.view.physicalSize = size;
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets(
    'credit details modal uses historical snapshots and closes in place',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Column(
                children: [
                  for (final (label, id) in [
                    ('Open', 9),
                    ('Open Existing', 10),
                  ])
                    FilledButton(
                      onPressed: () => showDialog<void>(
                        context: context,
                        builder: (_) => UtangDetailsDialog(
                          repository: _Customers(),
                          transactionId: id,
                          previousCentavos: 0,
                          resultingCentavos: 30000,
                        ),
                      ),
                      child: Text(label),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
      for (final size in const [
        Size(280, 640),
        Size(320, 700),
        Size(1200, 800),
      ]) {
        tester.view.physicalSize = size;
        await tester.pumpAndSettle();
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        expect(find.text('UTANG Sale'), findsOneWidget);
        expect(find.textContaining('#000009'), findsNothing);        expect(find.text('Products on UTANG'), findsOneWidget);        expect(find.text('Balance after sale'), findsOneWidget);
        expect(find.text('Historical Coke'), findsOneWidget);
        expect(find.text('2 × ₱150.00'), findsOneWidget);
        expect(find.text('₱300.00'), findsWidgets);
        expect(find.textContaining('deducted'), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();
        expect(find.text('Open'), findsOneWidget);
        expect(find.text('UTANG Sale'), findsNothing);
        await tester.tap(find.text('Open Existing'));
        await tester.pumpAndSettle();
        expect(find.text('Existing UTANG'), findsOneWidget);
        expect(find.text('Erwin Cruz'), findsOneWidget);
        expect(find.textContaining('#000010'), findsNothing);
        expect(find.text('Amount added'), findsOneWidget);
        expect(find.text('Previous balance'), findsOneWidget);
        expect(find.text('Balance after entry'), findsOneWidget);
        expect(find.text('Note or reference'), findsOneWidget);
        expect(find.text('Opening balance from notebook'), findsOneWidget);
        expect(find.text('Products on UTANG'), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(find.text('Done'));
        await tester.tap(find.text('Done'));
        await tester.pumpAndSettle();
        expect(find.text('Amount added'), findsNothing);
      }
    },
  );
}

class _Customers implements CustomerRepository {
  @override
  Future<Map<String, Object?>> utangDetails(int id) async => {
    'id': id,
    'reference': id == 10 ? 'EXU-000010' : 'UTG-000009',
    'is_existing_balance': id == 10 ? 1 : 0,
    if (id == 10) 'notes': 'Opening balance from notebook',
    'full_name': 'Erwin Cruz',
    'occurred_at': '2026-09-02T04:30:00Z',
    'total_centavos': 30000,
    'items': <Map<String, Object?>>[
      if (id != 10)
        {
          'product_name_snapshot': 'Historical Coke',
          'unit_price_centavos': 15000,
          'quantity': 2,
          'line_total_centavos': 30000,
        },
    ],
  };
  @override
  Future<void> archive(int id) => throw UnimplementedError();
  @override
  Future<Customer> create(CustomerDraft draft) => throw UnimplementedError();
  @override
  Future<CustomerDetails> details(int id) => throw UnimplementedError();
  @override
  Future<List<Customer>> searchActive([String query = '']) =>
      throw UnimplementedError();
  @override
  Future<Customer> update(int id, CustomerDraft draft) =>
      throw UnimplementedError();
}
