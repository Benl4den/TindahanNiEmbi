import 'package:tindahan_ni_embi/repositories/owner_prices.dart';
import 'package:tindahan_ni_embi/repositories/product_unit_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tindahan_ni_embi/database/app_database.dart';
import 'package:tindahan_ni_embi/models/product.dart';
import 'package:tindahan_ni_embi/repositories/category_repository.dart';
import 'package:tindahan_ni_embi/repositories/inventory_repository.dart';
import 'package:tindahan_ni_embi/repositories/product_repository.dart';

void main() {
  sqfliteFfiInit();
  late AppDatabase app;
  late Database db;
  late InventoryRepository inventory;
  late Product product;
  setUp(() async {
    app = AppDatabase(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    db = await app.database;
    final category = (await SqliteCategoryRepository(db).create('Test')).id;
    product = await SqliteProductRepository(db).create(
      ProductDraft(
        categoryId: category,
        name: 'Kape',
        photoPath: '/k.jpg',
        purchasePriceCentavos: 500,
        sellingPriceCentavos: 800,
        startingQuantity: 5,
        minimumStockLevel: 2,
      ),
    );
    inventory = InventoryRepository(db, actorRole: 'OWNER');
  });
  tearDown(() => app.close());

  test(
    'missing purchase costs are flagged but recorded zero costs are valid',
    () async {
      expect(
        (await inventory.ownedProductValues())[product.id]!
            .hasIncompletePurchaseHistory,
        isFalse,
      );
      await inventory.stockIn(
        productId: product.id,
        quantity: 1,
        unitCostCentavos: 0,
      );
      expect((await inventory.ownedSummary()).incompleteHistoryProductCount, 0);
      await inventory.stockIn(productId: product.id, quantity: 1);
      expect(
        (await inventory.ownedProductValues())[product.id]!
            .hasIncompletePurchaseHistory,
        isTrue,
      );
      expect((await inventory.ownedSummary()).incompleteHistoryProductCount, 1);
      final current = (await inventory.current()).single;
      final history = await SqliteProductRepository(db)
          .purchasingSummary(current);
      expect(history.hasIncompletePurchaseHistory, isTrue);
      expect(history.unpricedPurchaseQuantity, 1);
      // Five paid units and one free unit. The unpriced unit keeps the rounded average.
      expect(current.purchasePriceCentavos, (2500 / 6).round());
      expect((await inventory.ownedSummary()).inventoryCostCentavos, 7 * 417);
    },
  );

  test('stock-in and adjustments use ledger and cached stock', () async {
    await inventory.stockIn(
      productId: product.id,
      quantity: 4,
      unitCostCentavos: 600,
      notes: 'Delivery',
    );
    await inventory.adjust(
      productId: product.id,
      quantityChange: -2,
      reason: 'Nadaot',
    );
    final current = (await inventory.current()).single;
    expect(current.currentQuantity, 7);
    final history = await inventory.history();
    expect(
      history.map((m) => m.type),
      containsAll(['INITIAL_STOCK', 'STOCK_IN', 'ADJUSTMENT_OUT']),
    );
    expect(current.purchasePriceCentavos, ((5 * 500 + 4 * 600) / 9).round());
    expect(await inventory.inventoryValueCentavos(), 7 * 544);
    expect(history.first.actorRole, 'OWNER');
    expect(
      (await InventoryRepository(
        db,
        actorRole: 'STAFF',
      ).history()).any((m) => m.type == 'ADJUSTMENT_OUT'),
      isFalse,
    );
  });

  test('only an owner can change prices and receive new stock', () async {
    final prices = OwnerPrices(db, 'OWNER');
    final sheet = await prices.read(product.id);
    final units = ProductUnitRepository(db, actorRole: 'OWNER');
    final package = (await units.purchasePackages(product.id)).single;
    for (final role in ['STAFF', null]) {
      final denied = OwnerPrices(db, role);
      await expectLater(
        denied.save(sheet, 700, [900], 'supplier'),
        throwsStateError,
      );
      await expectLater(denied.history(product.id), throwsStateError);
      await expectLater(
        ProductUnitRepository(db, actorRole: role).receive(
          productId: product.id,
          packageId: package.id,
          packageCount: 5,
          packageCostCentavos: 700,
        ),
        throwsStateError,
      );
    }
    await prices.save(sheet, 700, [900], 'supplier');
    expect(
      (await prices.history(product.id)).single['description'],
      contains('supplier'),
    );
    expect((await prices.read(product.id)).cost, 700);
    expect((await inventory.current()).single.sellingPriceCentavos, 900);
    expect(await inventory.inventoryValueCentavos(), 2500);
    await expectLater(
      prices.save(sheet, 800, [1000], 'stale'),
      throwsStateError,
    );
    await units.receive(
      productId: product.id,
      packageId: package.id,
      packageCount: 5,
      packageCostCentavos: 700,
    );
    expect(await inventory.inventoryValueCentavos(), 6000);
  });

  test('staff and missing roles cannot correct stock', () async {
    for (final role in <String?>['STAFF', null]) {
      expect(
        () => InventoryRepository(db, actorRole: role).adjust(
          productId: product.id,
          quantityChange: -1,
          reason: 'Physical Count Correction',
        ),
        throwsA(isA<StateError>()),
      );
    }
    expect((await inventory.current()).single.currentQuantity, 5);
    expect((await inventory.history()).length, 1);
  });

  test(
    'owned health excludes consignment and counts recent posted sales only',
    () async {
      final second = await SqliteProductRepository(db).create(
        ProductDraft(
          categoryId: product.categoryId,
          name: 'Second',
          photoPath: '/second.jpg',
          purchasePriceCentavos: 100,
          sellingPriceCentavos: 200,
          startingQuantity: 0,
          minimumStockLevel: 2,
        ),
      );
      final health = await inventory.ownedHealth(includeRecentSales: true);
      expect(health.productIds, containsAll([product.id, second.id]));
      expect(health.activeProducts, 1);
      expect(health.outOfStock, 1);
      expect(health.noRecentSales, 1);
      final group = await db.query(
        'inventory_groups',
        columns: ['id'],
        where: 'code=?',
        whereArgs: ['CONSIGNMENT'],
        limit: 1,
      );
      await db.insert('product_inventory_groups', {
        'product_id': product.id,
        'inventory_group_id': group.single['id'],
        'assigned_at': DateTime.now().toUtc().toIso8601String(),
      });
      final after = await inventory.ownedHealth(includeRecentSales: true);
      expect(after.productIds, {second.id});
      expect(after.activeProducts, 0);
      expect(after.outOfStock, 1);
      expect(after.noRecentSales, 0);
    },
  );

  test('negative-result adjustment rolls back cleanly', () async {
    await expectLater(
      inventory.adjust(
        productId: product.id,
        quantityChange: -6,
        reason: 'Sayop',
      ),
      throwsA(isA<InvalidInventoryOperation>()),
    );
    expect((await inventory.current()).single.currentQuantity, 5);
    expect((await inventory.history()).length, 1);
  });

  test('stale stock preview is rejected without posting a movement', () async {
    await inventory.stockIn(productId: product.id, quantity: 1);
    await expectLater(
      inventory.adjust(
        productId: product.id,
        quantityChange: -1,
        reason: 'Physical Count Correction',
        expectedCurrentQuantity: 5,
      ),
      throwsA(isA<InvalidInventoryOperation>()),
    );
    expect((await inventory.current()).single.currentQuantity, 6);
    expect((await inventory.history()).length, 2);
  });

  test('consigned stock cannot be corrected through owned inventory', () async {
    final group = await db.query(
      'inventory_groups',
      columns: ['id'],
      where: 'code = ?',
      whereArgs: ['CONSIGNMENT'],
      limit: 1,
    );
    await db.insert('product_inventory_groups', {
      'product_id': product.id,
      'inventory_group_id': group.single['id'],
      'assigned_at': DateTime.now().toUtc().toIso8601String(),
    });
    await expectLater(
      inventory.adjust(
        productId: product.id,
        quantityChange: -1,
        reason: 'Damaged',
      ),
      throwsA(isA<InvalidInventoryOperation>()),
    );
    expect((await inventory.current()).single.currentQuantity, 5);
    expect((await inventory.history()).length, 1);
  });

  test(
    'requires adjustment reason and exposes low/out-of-stock lists',
    () async {
      expect(
        () => inventory.adjust(
          productId: product.id,
          quantityChange: -1,
          reason: ' ',
        ),
        throwsA(isA<InvalidInventoryOperation>()),
      );
      await inventory.adjust(
        productId: product.id,
        quantityChange: -3,
        reason: 'Count',
      );
      expect(
        (await inventory.current(status: ProductStockStatus.lowStock))
            .single
            .id,
        product.id,
      );
      await inventory.adjust(
        productId: product.id,
        quantityChange: -2,
        reason: 'Count',
      );
      expect(
        (await inventory.current(status: ProductStockStatus.outOfStock))
            .single
            .id,
        product.id,
      );
    },
  );
}
