import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tindahan_ni_embi/database/app_database.dart';
import 'package:tindahan_ni_embi/repositories/category_repository.dart';
import 'package:tindahan_ni_embi/models/category.dart';
import 'package:tindahan_ni_embi/models/product.dart';
import 'package:tindahan_ni_embi/repositories/product_repository.dart';

void main() {
  sqfliteFfiInit();

  late AppDatabase appDatabase;
  late Database database;
  late SqliteCategoryRepository repository;

  setUp(() async {
    appDatabase = AppDatabase(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    database = await appDatabase.database;
    repository = SqliteCategoryRepository(database);
  });

  tearDown(() => appDatabase.close());

  test(
    'rename survives startup and preset is independent of display name',
    () async {
      await repository.ensureDefaultCategories();
      final rice = (await repository.getActive()).singleWhere(
        (c) => c.name == 'Rice',
      );
      await repository.update(id: rice.id, name: 'Bigas');
      await repository.ensureDefaultCategories();
      expect(
        (await repository.getActive()).where((c) => c.name == 'Rice'),
        isEmpty,
      );
      expect((await repository.getById(rice.id))!.preset, CategoryPreset.rice);
      final custom = await repository.save(
        'Rice',
        preset: CategoryPreset.standard,
        icon: 'shop',
        color: 'blue',
      );
      expect(custom.preset, CategoryPreset.standard);
      expect(custom.icon, 'shop');
      expect(custom.color, 'blue');
    },
  );

  test(
    'transfer and merge preserve existing stock and supplier links',
    () async {
      final a = await repository.create('One'),
          b = await repository.create('Two');
      await repository.ensureDefaultCategories(onlyIfEmpty: true);
      expect(await repository.getActive(), hasLength(2));
      await SqliteProductRepository(database).create(
        ProductDraft(
          name: 'Soap',
          categoryId: a.id,
          photoPath: '/photo',
          purchasePriceCentavos: 100,
          sellingPriceCentavos: 200,
          startingQuantity: 8,
          minimumStockLevel: 1,
        ),
      );
      final now = DateTime.now().toIso8601String();
      await database.insert('consignors', {
        'name': 'Supplier',
        'default_category_id': a.id,
        'created_at': now,
        'updated_at': now,
      });
      final before = await database.query('product_selling_options');
      final movements = await database.query('inventory_movements');
      expect((await repository.getById(a.id))!.productCount, 1);
      await expectLater(
        repository.change(a.id, destination: a.id),
        throwsA(isA<CategoryNotFoundException>()),
      );
      await repository.change(a.id, destination: b.id);
      expect(await repository.products(b.id), ['Soap']);
      await expectLater(
        repository.archive(a.id),
        throwsA(isA<CategoryInUse>()),
      );
      await repository.change(b.id, destination: a.id);
      await repository.change(a.id, destination: b.id, archiveSource: true);
      expect(
        (await database.query('consignors')).single['default_category_id'],
        b.id,
      );
      expect((await repository.getById(a.id))!.isArchived, isTrue);
      await repository.restore(a.id);
      expect(await repository.products(b.id), ['Soap']);
      expect(await repository.getActive(), hasLength(2));
      expect((await database.query('products')).single['current_quantity'], 8);
      expect(await database.query('product_selling_options'), before);
      expect(await database.query('inventory_movements'), movements);
      expect(await database.rawQuery('PRAGMA foreign_key_check'), isEmpty);
    },
  );

  test('creates and reads active categories in alphabetical order', () async {
    final drinks = await repository.create('  Mga   Ilimnon  ');
    await repository.create('Biskwit');

    expect(drinks.name, 'Mga Ilimnon');
    final active = await repository.getActive();
    expect(active.map((category) => category.name), ['Biskwit', 'Mga Ilimnon']);
    expect(active.every((category) => !category.isArchived), isTrue);
  });

  test('edits an active category', () async {
    final category = await repository.create('Softdrinks');
    final updated = await repository.update(
      id: category.id,
      name: 'Mga Softdrinks',
    );

    expect(updated.id, category.id);
    expect(updated.name, 'Mga Softdrinks');
    expect((await repository.getActive()).single.name, 'Mga Softdrinks');
  });

  test('rejects duplicate category names ignoring case', () async {
    await repository.create('De Lata');

    await expectLater(
      repository.create('de lata'),
      throwsA(isA<DuplicateCategoryNameException>()),
    );

    final second = await repository.create('Inom');
    await expectLater(
      repository.update(id: second.id, name: 'DE LATA'),
      throwsA(isA<DuplicateCategoryNameException>()),
    );
  });

  test(
    'archives without deleting and excludes category from active reads',
    () async {
      final category = await repository.create('Kape');
      await repository.archive(category.id);

      expect(await repository.getActive(), isEmpty);
      final stored = (await database.query(
        'categories',
        where: 'id = ?',
        whereArgs: [category.id],
      )).single;
      expect(stored['is_archived'], 1);
      expect(stored['name'], 'Kape');
    },
  );

  test(
    'archived category keeps historical product foreign key valid',
    () async {
      final category = await repository.create('Tinapay');
      const now = '2026-09-02T00:00:00.000Z';
      final productId = await database.insert('products', {
        'category_id': category.id,
        'name': 'Pan de Sal',
        'purchase_price_centavos': 200,
        'selling_price_centavos': 300,
        'current_quantity': 0,
        'minimum_stock_level': 2,
        'created_at': now,
        'updated_at': now,
      });

      await expectLater(
        repository.archive(category.id),
        throwsA(isA<CategoryInUse>()),
      );
      await database.update(
        'products',
        {'is_archived': 1},
        where: 'id=?',
        whereArgs: [productId],
      );
      await repository.archive(category.id);
      final product = (await database.query(
        'products',
        where: 'id = ?',
        whereArgs: [productId],
      )).single;
      expect(product['category_id'], category.id);
    },
  );

  test('default category population is complete and idempotent', () async {
    await repository.ensureDefaultCategories();
    await repository.ensureDefaultCategories();
    final active = await repository.getActive();
    expect(
      active,
      hasLength(SqliteCategoryRepository.defaultPhilippineCategories.length),
    );
    expect(
      active.map((x) => x.name),
      containsAll([
        'Rice',
        'Cooking Oil',
        'Cooking Oil (Standard Measurements)',
        'Soft Drinks',
        'Cigarettes & Tobacco',
      ]),
    );
  });

  test(
    'defaults preserve existing normalized names and custom categories',
    () async {
      await repository.create('  Rice  ');
      await repository.create('Frozen Meat');
      await repository.ensureDefaultCategories();
      final rows = await database.query('categories');
      expect(
        rows.where((x) => (x['name']! as String).toLowerCase() == 'rice'),
        hasLength(1),
      );
      expect(rows.where((x) => x['name'] == 'Frozen Meat'), hasLength(1));
    },
  );
}
