import 'dart:io';

import 'package:tindahan_ni_embi/services/data_integrity_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tindahan_ni_embi/database/app_database.dart';
import 'package:tindahan_ni_embi/database/migrations/migration_v1.dart';
import 'package:tindahan_ni_embi/database/migrations/migration_v2.dart';
import 'package:tindahan_ni_embi/database/migrations/migration_v3.dart';
import 'package:tindahan_ni_embi/database/migrations/migration_v4.dart';
import 'package:tindahan_ni_embi/database/migrations/migration_v5.dart';
import 'package:tindahan_ni_embi/database/migrations/migration_v6.dart';
import 'package:tindahan_ni_embi/database/migrations/migration_v7.dart';
import 'package:tindahan_ni_embi/database/migrations/migration_v8.dart';
import 'package:tindahan_ni_embi/database/migrations/migration_v9.dart';
import 'package:tindahan_ni_embi/database/migrations/migration_v10.dart';
import 'package:tindahan_ni_embi/database/migrations/migration_v11.dart';
import 'package:tindahan_ni_embi/database/migrations/migration_v12.dart';
import 'package:tindahan_ni_embi/database/migrations/migration_v13.dart';
import 'package:tindahan_ni_embi/database/migrations/migration_v14.dart';
import 'package:tindahan_ni_embi/database/migrations/migration_v15.dart';
import 'package:tindahan_ni_embi/database/migrations/migration_v16.dart';
import 'package:tindahan_ni_embi/database/migrations/migration_v17.dart';
import 'package:tindahan_ni_embi/database/migrations/migration_v18.dart';
import 'package:tindahan_ni_embi/database/migrations/migration_v19.dart';
import 'package:tindahan_ni_embi/database/migrations/migration_v20.dart';
import 'package:tindahan_ni_embi/database/migrations/migration_v21.dart';
import 'package:tindahan_ni_embi/database/migrations/migration_v22.dart';
import 'package:tindahan_ni_embi/database/migrations/migration_v23.dart';
import 'package:tindahan_ni_embi/database/migrations/migration_v24.dart';
import 'package:tindahan_ni_embi/database/migrations/migration_v25.dart';
import 'package:tindahan_ni_embi/database/migrations/migration_v26.dart';
import 'package:tindahan_ni_embi/database/migrations/migration_v27.dart';
import 'package:tindahan_ni_embi/database/migrations/migration_v28.dart';
import 'package:tindahan_ni_embi/features/transactions/product_selection_controller.dart';
import 'package:tindahan_ni_embi/models/product.dart';
import 'package:tindahan_ni_embi/models/utang_draft.dart';
import 'package:tindahan_ni_embi/models/payment_method.dart';
import 'package:tindahan_ni_embi/repositories/cash_sale_repository.dart';
import 'package:tindahan_ni_embi/repositories/daily_sales.dart';
import 'package:tindahan_ni_embi/repositories/category_repository.dart';
import 'package:tindahan_ni_embi/repositories/product_repository.dart';
import 'package:tindahan_ni_embi/repositories/payment_repository.dart';
import 'package:tindahan_ni_embi/repositories/reversal_repository.dart';
import 'package:tindahan_ni_embi/repositories/utang_repository.dart';
import 'package:tindahan_ni_embi/repositories/sale_draft_repository.dart';
import 'package:tindahan_ni_embi/repositories/dashboard_repository.dart';
import 'package:tindahan_ni_embi/repositories/operations_repository.dart';

void main() {
  sqfliteFfiInit();
  const banana = UtangItemDraft(
    productId: -1,
    quickName: 'Banana',
    quickCost: 600,
    unitPriceCentavos: 1000,
    quantity: 3,
  );
  test('v28 upgrade preserves a populated store; mixed sales and Quick Item UTANG reverse independently', () async {
    final dir = await Directory.systemTemp.createTemp('quick_test');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}/store.db';
    final old = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 28,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys=ON'),
        onCreate: (db, _) async {
          await MigrationV1().migrate(db);
          await MigrationV2().migrate(db);
          await MigrationV3().migrate(db);
          await MigrationV4().migrate(db);
          await MigrationV5().migrate(db);
          await MigrationV6().migrate(db);
          await MigrationV7().migrate(db);
          await MigrationV8().migrate(db);
          await MigrationV9().migrate(db);
          await MigrationV10().migrate(db);
          await MigrationV11().migrate(db);
          await MigrationV12().migrate(db);
          await MigrationV13().migrate(db);
          await MigrationV14().migrate(db);
          await MigrationV15().migrate(db);
          await MigrationV16().migrate(db);
          await MigrationV17().migrate(db);
          await MigrationV18().migrate(db);
          await MigrationV19().migrate(db);
          await MigrationV20().migrate(db);
          await MigrationV21().migrate(db);
          await MigrationV22().migrate(db);
          await MigrationV23().migrate(db);
          await MigrationV24().migrate(db);
          await MigrationV25().migrate(db);
          await MigrationV26().migrate(db);
          await MigrationV27().migrate(db);
          await MigrationV28().migrate(db);
        },
      ),
    );
    final category = await SqliteCategoryRepository(old).create('Test');
    final product = await SqliteProductRepository(old).create(
      ProductDraft(
        name: 'Tea',
        categoryId: category.id,
        photoPath: '/test',
        purchasePriceCentavos: 500,
        sellingPriceCentavos: 1000,
        startingQuantity: 20,
        minimumStockLevel: 1,
      ),
    );
    final regular = UtangItemDraft(productId: product.id, quantity: 1);
    final now = DateTime.now().toUtc().toIso8601String();
    final customerId = await old.insert('customers', {
      'full_name': 'Test Customer',
      'created_at': now,
      'updated_at': now,
    });
    await CashSaleRepository(old).save([regular]);
    await UtangRepository(old)
        .save(UtangDraft(customerId: customerId, items: [regular]));
    await PaymentRepository(old)
        .record(customerId: customerId, amountCentavos: 300);
    final before = {
      for (final table in [
        'products',
        'customers',
        'cash_sales',
        'cash_sale_items',
        'utang_transactions',
        'utang_transaction_items',
        'utang_payments',
        'customer_ledger_entries',
        'inventory_movements',
      ])
        table: await old.query(table),
    };
    await old.close();
    final app = AppDatabase(factory: databaseFactoryFfi, databasePath: path);
    addTearDown(app.close);
    final db = await app.database;
    for (final entry in before.entries) {
      expect(await db.query(entry.key), entry.value);
    }
    expect(await db.getVersion(), 29);
    final staff = CashSaleRepository(db, actorRole: 'STAFF');
    final owner = CashSaleRepository(db, actorRole: 'OWNER');
    final id = await staff.save(
      [regular, banana],
      paymentMethod: PaymentMethod.gcash,
      gcashReference: 'GC-1',
    );
    final receipt = await owner.details(id);
    expect(receipt.sale.totalCentavos, 4000);
    expect(receipt.items, hasLength(2));
    expect(
      (await owner.soldOn(DateTime.now()))
          .singleWhere((l) => l.name.contains('Banana'))
          .profit,
      1200,
    );
    expect(
      (await staff.soldOn(DateTime.now())).every((l) => l.profit == null),
      isTrue,
    );
    final credit = await UtangRepository(
      db,
      actorRole: 'STAFF',
    ).save(UtangDraft(customerId: customerId, items: [banana]));
    expect(await PaymentRepository(db).balanceFor(customerId), 3700);
    expect(await dashboardCostOfSales(db, '2000', '2100', 9000), 5100);
    final closing = await OperationsRepository(db).daily(DateTime.now());
    expect(closing.totalSales, 5000);
    expect(closing.newUtang, 4000);
    expect((await DataIntegrityService(db).check()).problems, isEmpty);
    expect((await db.query('products')).single['current_quantity'], 17);
    final reversals = ReversalRepository(db);
    await reversals.reverseUtang(
      credit,
      'Test reversal',
      ownerPinAuthorized: true,
    );
    await reversals.reverseCashSale(
      id,
      'Test reversal',
      ownerPinAuthorized: true,
    );
    expect(await PaymentRepository(db).balanceFor(customerId), 700);
    expect((await db.query('products')).single['current_quantity'], 18);
    expect(await db.query('inventory_movements'), hasLength(5));
    expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
    expect(
      (await db.rawQuery('PRAGMA integrity_check')).single.values.single,
      'ok',
    );
  });
  test(
    'draft and missing vs zero cost, no catalog or inventory entries',
    () async {
      final app = AppDatabase(
        factory: databaseFactoryFfi,
        databasePath: inMemoryDatabasePath,
      );
      addTearDown(app.close);
      final db = await app.database;
      final drafts = SaleDraftRepository(db);
      final cart = ProductSelectionController([]);
      for (final n in [1, 2]) {
        final item = QuickItem(
          id: -n,
          itemName: 'Fruit $n',
          cost: n == 1 ? null : 0,
          price: 1000,
        );
        cart.add(item, item.option);
      }
      await drafts.save(cart.lines);
      cart.restore(await drafts.load([]));
      expect(cart.drafts.map((i) => i.quickCost), [null, 0]);
      final sales = CashSaleRepository(db, actorRole: 'OWNER');
      await sales.save(
        cart.drafts,
        paymentMethod: PaymentMethod.maya,
        gcashReference: 'M-1',
      );
      expect(await drafts.load([]), isEmpty);
      final lines = await sales.soldOn(DateTime.now());
      expect(lines.map((l) => l.profit), unorderedEquals([null, 1000]));
      expect(await dashboardCostOfSales(db, '2000', '2100', 2000), isNull);
      expect(await db.query('products'), isEmpty);
      expect(await db.query('inventory_transactions'), isEmpty);
      expect(await db.query('inventory_movements'), isEmpty);
    },
  );
}
