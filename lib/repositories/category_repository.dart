import 'package:sqflite/sqflite.dart';

import '../models/category.dart';
import '../services/app_refresh_controller.dart';

class DuplicateCategoryNameException implements Exception {
  const DuplicateCategoryNameException();
}

class InvalidCategoryNameException implements Exception {
  const InvalidCategoryNameException();
}

class CategoryInUse implements Exception {}

class CategoryNotFoundException implements Exception {
  const CategoryNotFoundException();
}

abstract interface class CategoryRepository {
  Future<List<Category>> getActive();
  Future<Category> create(String name);
  Future<Category> update({required int id, required String name});
  Future<void> archive(int id);
}

class SqliteCategoryRepository implements CategoryRepository {
  const SqliteCategoryRepository(this._database);

  final Database _database;

  static const defaultPhilippineCategories = <String>[
    'Soft Drinks',
    'Water & Beverages',
    'Coffee & Powdered Drinks',
    'Rice',
    'Cooking Oil',
    'Cooking Oil (Standard Measurements)',
    'Canned Goods',
    'Instant Noodles',
    'Snacks & Chips',
    'Biscuits & Crackers',
    'Candy & Chocolates',
    'Bread & Bakery',
    'Eggs',
    'Condiments & Seasonings',
    'Sugar & Cooking Ingredients',
    'Milk & Creamer',
    'Cigarettes & Tobacco',
    'Beer & Alcoholic Drinks',
    'Frozen Foods',
    'Ice & Frozen Treats',
    'Shampoo & Hair Care',
    'Soap & Body Care',
    'Laundry Products',
    'Dishwashing & Cleaning',
    'Dental Care',
    'Personal Care',
    'Baby Products',
    'Household Supplies',
    'School & Office Supplies',
    'Medicine / OTC',
    'Mobile Load & Services',
    'Other',
  ];

  Future<void> ensureDefaultCategories({bool onlyIfEmpty = false}) async {
    await _database.transaction((tx) async {
      const marker = 'category_defaults_v1';
      if ((await tx.query(
        'app_settings',
        where: 'key=?',
        whereArgs: [marker],
      )).isNotEmpty) {
        return;
      }
      final existing = await tx.query('categories', columns: ['name']);
      // Older stores have no marker. Missing names may be deliberate renames.
      if (onlyIfEmpty && existing.isNotEmpty) return;
      final names = existing
          .map((r) => _comparisonKey(r['name'] as String))
          .toSet();
      final now = DateTime.now().toUtc().toIso8601String();
      for (final name in defaultPhilippineCategories) {
        if (names.add(_comparisonKey(name))) {
          await tx.insert('categories', {
            'name': name,
            'is_archived': 0,
            'created_at': now,
            'updated_at': now,
          });
        }
      }
      await tx.insert('app_settings', {
        'key': marker,
        'value': '1',
        'updated_at': now,
      });
    });
  }

  static const _select =
      """SELECT c.*, p.value preset,i.value icon,t.value color,
    (SELECT count(*) FROM products WHERE category_id=c.id AND is_archived=0) product_count,
    (SELECT count(*) FROM consignors WHERE default_category_id=c.id AND is_archived=0) supplier_count
    FROM categories c
    LEFT JOIN app_settings p ON p.key='category_preset_'||c.id
    LEFT JOIN app_settings i ON i.key='category_icon_'||c.id
    LEFT JOIN app_settings t ON t.key='category_color_'||c.id""";

  Future<List<Category>> list({
    bool archived = false,
  }) async => (await _database.rawQuery(
    '$_select ${archived ? "" : "WHERE c.is_archived=0"} ORDER BY c.name COLLATE NOCASE',
  )).map(Category.fromMap).toList();

  @override
  Future<List<Category>> getActive() => list();
  Future<Category?> getById(int id) => _read(_database, id);
  Future<Category?> _read(DatabaseExecutor db, int id) async =>
      (await db.rawQuery('$_select WHERE c.id=?', [
        id,
      ])).map(Category.fromMap).firstOrNull;

  Future<List<String>> products(int id) async => (await _database.query(
    'products',
    columns: ['name'],
    where: 'category_id=? AND is_archived=0',
    whereArgs: [id],
    orderBy: 'name COLLATE NOCASE',
  )).map((r) => r['name'] as String).toList();

  @override
  Future<Category> create(String name) => save(name);
  @override
  Future<Category> update({required int id, required String name}) =>
      save(name, id: id);

  Future<Category> save(
    String name, {
    int? id,
    CategoryPreset? preset,
    String? icon,
    String? color,
    DateTime? expected,
  }) async {
    final normalized = _normalize(name);
    final now = DateTime.now().toUtc().toIso8601String();
    try {
      return await AppRefreshController.instance.after(
        _database.transaction((tx) async {
          final old = id == null ? null : await _read(tx, id);
          if (id != null &&
              (old == null ||
                  old.isArchived ||
                  expected != null &&
                      !old.updatedAt.isAtSameMomentAs(expected))) {
            throw const CategoryNotFoundException();
          }
          final values = {'name': normalized, 'updated_at': now};
          final key =
              id ??
              await tx.insert('categories', {
                ...values,
                'created_at': now,
                'is_archived': 0,
              });
          if (id != null) {
            await tx.update(
              'categories',
              values,
              where: 'id=?',
              whereArgs: [id],
            );
          }
          final settings = {
            'preset':
                (preset ?? old?.preset ?? CategoryPreset.legacy(normalized))
                    .name,
            'icon': icon ?? old?.icon ?? 'category',
            'color': color ?? old?.color ?? 'green',
          };
          for (final entry in settings.entries) {
            await tx.insert('app_settings', {
              'key': 'category_${entry.key}_$key',
              'value': entry.value,
              'updated_at': now,
            }, conflictAlgorithm: ConflictAlgorithm.replace);
          }
          return (await _read(tx, key))!;
        }),
      );
    } on DatabaseException catch (e) {
      if (e.isUniqueConstraintError()) {
        throw const DuplicateCategoryNameException();
      }
      rethrow;
    }
  }

  @override
  Future<void> archive(int id) => change(id, archiveSource: true);
  Future<void> restore(int id) => change(id, restoreSource: true);

  Future<void> change(
    int id, {
    int? destination,
    bool archiveSource = false,
    bool restoreSource = false,
    Category? expected,
  }) async {
    await AppRefreshController.instance.after(
      _database.transaction((tx) async {
        final source = await _read(tx, id);
        if (source == null ||
            source.isArchived != restoreSource ||
            destination == id ||
            (restoreSource && (destination != null || archiveSource)) ||
            (expected != null &&
                (source.updatedAt != expected.updatedAt ||
                    source.productCount != expected.productCount ||
                    source.supplierCount != expected.supplierCount))) {
          throw const CategoryNotFoundException();
        }
        final now = DateTime.now().toUtc().toIso8601String();
        if (destination != null) {
          final target = await _read(tx, destination);
          if (target == null || target.isArchived) {
            throw const CategoryNotFoundException();
          }
          await tx.update(
            'products',
            {'category_id': destination, 'updated_at': now},
            where: 'category_id=? AND is_archived=0',
            whereArgs: [id],
          );
          if (archiveSource) {
            await tx.update(
              'consignors',
              {'default_category_id': destination, 'updated_at': now},
              where: 'default_category_id=? AND is_archived=0',
              whereArgs: [id],
            );
          }
        } else if (archiveSource &&
            (source.productCount > 0 || source.supplierCount > 0)) {
          throw CategoryInUse();
        }
        await tx.update(
          'categories',
          {'is_archived': archiveSource ? 1 : 0, 'updated_at': now},
          where: 'id=?',
          whereArgs: [id],
        );
      }),
    );
  }

  String _normalize(String name) {
    final normalized = name.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (normalized.isEmpty) throw const InvalidCategoryNameException();
    return normalized;
  }

  String _comparisonKey(String name) =>
      name.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
}
