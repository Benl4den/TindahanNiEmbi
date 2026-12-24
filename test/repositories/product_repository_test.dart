import 'package:tindahan_ni_embi/repositories/owner_prices.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tindahan_ni_embi/database/app_database.dart';
import 'package:tindahan_ni_embi/models/product.dart';
import 'package:tindahan_ni_embi/models/utang_draft.dart';
import 'package:tindahan_ni_embi/repositories/category_repository.dart';
import 'package:tindahan_ni_embi/repositories/product_repository.dart';
import 'package:tindahan_ni_embi/repositories/inventory_repository.dart';
import 'package:tindahan_ni_embi/repositories/utang_repository.dart';

void main() {
  sqfliteFfiInit();
  late AppDatabase appDatabase;
  late Database database;
  late SqliteProductRepository products;
  late SqliteCategoryRepository categories;
  late int categoryId;

  setUp(() async {
    appDatabase = AppDatabase(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    database = await appDatabase.database;
    products = SqliteProductRepository(database);
    categories = SqliteCategoryRepository(database);
    categoryId = (await categories.create('Mga Ilimnon')).id;
  });
  tearDown(() => appDatabase.close());

  ProductDraft draft({
    int stock = 0,
    int purchase = 500,
    int selling = 900,
    String name = 'Nescafe',
    String photo = '/local/nescafe.jpg',
  }) => ProductDraft(
    categoryId: categoryId,
    name: name,
    photoPath: photo,
    purchasePriceCentavos: purchase,
    sellingPriceCentavos: selling,
    startingQuantity: stock,
    minimumStockLevel: 3,
  );

  test(
    'owner detail changes preserve prices, movements and unit records',
    () async {
      final product = await products.create(draft(stock: 10));
      final category = await categories.create('Other');
      final tables = [
        'product_purchase_packages',
        'product_selling_options',
        'inventory_movements',
      ];
      final before = {for (final t in tables) t: await database.query(t)};
      final saved = await SqliteProductRepository(database, actorRole: 'OWNER')
          .updateDetails(
            product,
            name: 'Coffee',
            categoryId: category.id,
            photoPath: '/coffee.jpg',
            minimum: 6,
          );
      expect(
        [
          saved.name,
          saved.photoPath,
          saved.categoryId,
          saved.minimumStockLevel,
        ],
        ['Coffee', '/coffee.jpg', category.id, 6],
      );
      final row = (await database.query('products')).single;
      expect(
        [
          row['current_quantity'],
          row['purchase_price_centavos'],
          row['selling_price_centavos'],
        ],
        [10, 500, 900],
      );
      for (final t in tables) {
        expect(await database.query(t), before[t]);
      }
    },
  );

  test(
    'creates at zero then posts starting stock through INITIAL_STOCK',
    () async {
      final zero = await products.create(draft());
      expect(zero.currentQuantity, 0);
      expect(zero.sellingPriceCentavos, 900);
      expect(
        (await database.query(
          'product_selling_options',
          where: 'product_id=? AND is_default=1 AND is_archived=0',
          whereArgs: [zero.id],
        )).single['price_centavos'],
        900,
      );
      expect(
        await database.query(
          'inventory_movements',
          where: 'product_id = ?',
          whereArgs: [zero.id],
        ),
        isEmpty,
      );

      final stocked = await products.create(
        draft(stock: 12, name: 'Kape', photo: '/local/kape.jpg'),
      );
      expect(stocked.currentQuantity, 12);
      final movement = (await database.rawQuery(
        'SELECT m.*, t.type FROM inventory_movements m JOIN inventory_transactions t ON t.id = m.inventory_transaction_id WHERE m.product_id = ?',
        [stocked.id],
      )).single;
      expect(movement['type'], 'INITIAL_STOCK');
      expect(movement['quantity_before'], 0);
      expect(movement['quantity_after'], 12);
      expect(movement['quantity_change'], 12);
      expect(stocked.photoPath, '/local/kape.jpg');
    },
  );

  test('purchasing summary keeps lifetime cost after stock changes', () async {
    final product = await products.create(draft(stock: 10));
    await InventoryRepository(
      database,
      actorRole: 'OWNER',
    ).stockIn(productId: product.id, quantity: 10, unitCostCentavos: 700);
    await database.transaction((tx) async {
      final movement = await tx.insert('inventory_movements', {
        'inventory_transaction_id': await tx.insert('inventory_transactions', {
          'type': 'CASH_SALE',
          'occurred_at': DateTime.now().toUtc().toIso8601String(),
          'created_at': DateTime.now().toUtc().toIso8601String(),
        }),
        'product_id': product.id,
        'quantity_change': -5,
        'quantity_before': 20,
        'quantity_after': 15,
        'created_at': DateTime.now().toUtc().toIso8601String(),
      });
      expect(movement, greaterThan(0));
    });
    final reloaded = (await products.searchActive()).single;
    final summary = await products.purchasingSummary(reloaded);
    expect(summary.lifetimeQuantity, 20);
    expect(summary.lifetimePurchasedCostCentavos, 12000);
    expect(summary.currentStockCostCentavos, 9000);
    expect(summary.potentialSalesValueCentavos, 13500);
  });

  test('rejects all negative numeric values', () async {
    for (final invalid in [
      draft(stock: -1),
      draft(purchase: -1),
      draft(selling: -1),
      ProductDraft(
        categoryId: categoryId,
        name: 'X',
        photoPath: '/x.jpg',
        purchasePriceCentavos: 0,
        sellingPriceCentavos: 0,
        startingQuantity: 0,
        minimumStockLevel: -1,
      ),
    ]) {
      await expectLater(
        products.create(invalid),
        throwsA(isA<InvalidProductException>()),
      );
    }
    expect(await products.searchActive(), isEmpty);
  });

  test(
    'rejects archived category and archives product without deleting',
    () async {
      await categories.archive(categoryId);
      await expectLater(
        products.create(draft()),
        throwsA(isA<InvalidProductException>()),
      );

      categoryId = (await categories.create('Bag-o')).id;
      final product = await products.create(draft());
      await products.archive(product.id);
      expect(await products.searchActive(), isEmpty);
      expect(
        (await database.query(
          'products',
          where: 'id = ?',
          whereArgs: [product.id],
        )).single['is_archived'],
        1,
      );
    },
  );

  test(
    'search is case-insensitive, partial, and excludes archived products',
    () async {
      await products.create(draft(name: 'Nescafe Classic'));
      await products.create(draft(name: 'Sardinas', photo: '/s.jpg'));
      expect(
        (await products.searchActive('CAFE')).single.name,
        'Nescafe Classic',
      );
      expect(await products.searchActive('wala'), isEmpty);
    },
  );

  test(
    'price edit does not alter utang snapshot or historical reference',
    () async {
      final product = await products.create(draft(stock: 5));
      const now = '2026-09-02T00:00:00.000Z';
      final customerId = await database.insert('customers', {
        'full_name': 'Juan',
        'created_at': now,
        'updated_at': now,
      });
      final utangId = await UtangRepository(database).save(
        UtangDraft(
          customerId: customerId,
          items: [UtangItemDraft(productId: product.id, quantity: 1)],
        ),
      );
      final prices = OwnerPrices(database, 'OWNER');
      final sheet = await prices.read(product.id);
      await prices.save(sheet, sheet.cost, [1200], 'Supplier increase');
      expect(
        (await prices.read(product.id)).options.single.priceCentavos,
        1200,
      );
      await products.archive(product.id);
      final item = (await database.query(
        'utang_transaction_items',
        where: 'utang_transaction_id = ?',
        whereArgs: [utangId],
      )).single;
      expect(item['unit_price_centavos'], 900);
      expect(item['product_id'], product.id);
    },
  );

  test(
    'failure during initial movement rolls back product and transaction',
    () async {
      await database.execute(
        "CREATE TRIGGER test_fail_initial BEFORE INSERT ON inventory_movements BEGIN SELECT RAISE(ABORT, 'TEST_FAILURE'); END",
      );
      await expectLater(
        products.create(draft(stock: 5)),
        throwsA(isA<DatabaseException>()),
      );
      expect(await database.query('products'), isEmpty);
      expect(await database.query('inventory_transactions'), isEmpty);
    },
  );

  test('stock display status is derived correctly', () {
    Product product(int quantity, int minimum) => Product(
      id: 1,
      categoryId: 1,
      name: 'X',
      photoPath: '/x',
      purchasePriceCentavos: 0,
      sellingPriceCentavos: 0,
      currentQuantity: quantity,
      minimumStockLevel: minimum,
      isArchived: false,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );
    expect(product(0, 3).stockStatus, ProductStockStatus.outOfStock);
    expect(product(2, 3).stockStatus, ProductStockStatus.lowStock);
    expect(product(4, 3).stockStatus, ProductStockStatus.inStock);
  });
}
