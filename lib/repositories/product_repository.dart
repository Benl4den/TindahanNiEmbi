import 'owner_prices.dart';
import '../core/formatters/number_format.dart';

import 'package:sqflite/sqflite.dart';

import '../models/product.dart';
import '../models/product_unit.dart';
import 'product_insights_repository.dart';
import '../services/app_refresh_controller.dart';

class PriceReviewRequired implements Exception {
  const PriceReviewRequired(this.changes);
  final String changes;
}

class InvalidProductException implements Exception {
  const InvalidProductException(this.message);
  final String message;
}

class ProductPurchasingSummary {
  const ProductPurchasingSummary({
    required this.lifetimeQuantity,
    required this.lifetimePurchasedCostCentavos,
    required this.currentStockCostCentavos,
    required this.potentialSalesValueCentavos,
    required this.isOwned,
    this.unpricedPurchaseQuantity = 0,
  });
  final int lifetimeQuantity;
  final int lifetimePurchasedCostCentavos;
  final int currentStockCostCentavos;
  final int potentialSalesValueCentavos;
  final bool isOwned;
  final int unpricedPurchaseQuantity;
  bool get hasIncompletePurchaseHistory => unpricedPurchaseQuantity > 0;
  int get potentialGrossProfitCentavos =>
      potentialSalesValueCentavos - currentStockCostCentavos;
  int get averagePurchaseCostCentavos => lifetimeQuantity == 0
      ? 0
      : lifetimePurchasedCostCentavos ~/ lifetimeQuantity;
}

class ProductPurchaseRecord {
  const ProductPurchaseRecord({
    required this.quantity,
    required this.totalCostCentavos,
    required this.unit,
    required this.occurredAt,
  });
  final int quantity, totalCostCentavos;
  final String unit;
  final DateTime occurredAt;
}

class ProductStockMovementRecord {
  const ProductStockMovementRecord({
    required this.type,
    required this.quantityChange,
    required this.occurredAt,
  });
  final String type;
  final int quantityChange;
  final DateTime occurredAt;
}

abstract interface class ProductRepository {
  Future<List<Product>> searchActive([String query = '']);
  Future<Product> create(ProductDraft draft);
  Future<Product> update(Product product);
  Future<void> archive(int id);
}

class SqliteProductRepository implements ProductRepository {
  const SqliteProductRepository(this._database, {this.actorRole});
  final Database _database;
  final String? actorRole;

  ProductInsightsRepository get insights =>
      ProductInsightsRepository(_database);

  Future<({String name, int baseQuantity})> defaultSellingOption(
    Product product,
  ) async {
    final rows = await _database.rawQuery(
      '''SELECT name,base_quantity FROM product_selling_options
         WHERE product_id=? AND is_default=1 AND is_archived=0 LIMIT 1''',
      [product.id],
    );
    if (rows.isEmpty) {
      return (name: product.baseUnitLabel, baseQuantity: 1);
    }
    return (
      name: rows.single['name']! as String,
      baseQuantity: rows.single['base_quantity']! as int,
    );
  }

  @override
  Future<List<Product>> searchActive([String query = '']) async {
    return searchAll(query: query, archiveFilter: 'ACTIVE');
  }

  Future<List<Product>> searchAll({
    String query = '',
    String archiveFilter = 'ALL',
    int? categoryId,
    String? groupCode,
    String? ownership,
  }) async {
    final normalized = query.trim();
    final clauses = <String>[], args = <Object?>[];
    if (archiveFilter == 'ACTIVE') clauses.add('p.is_archived=0');
    if (archiveFilter == 'ARCHIVED') clauses.add('p.is_archived=1');
    if (normalized.isNotEmpty) {
      clauses.add("p.name LIKE ? ESCAPE '\\' COLLATE NOCASE");
      args.add('%${_escapeLike(normalized)}%');
    }
    if (categoryId != null) {
      clauses.add('p.category_id=?');
      args.add(categoryId);
    }
    if (groupCode != null) {
      clauses.add(
        'EXISTS(SELECT 1 FROM product_inventory_groups m JOIN inventory_groups g ON g.id=m.inventory_group_id WHERE m.product_id=p.id AND m.archived_at IS NULL AND g.code=?)',
      );
      args.add(groupCode);
    }
    if (ownership == 'OWNED') {
      clauses.add(
        "NOT EXISTS(SELECT 1 FROM product_inventory_groups m JOIN inventory_groups g ON g.id=m.inventory_group_id WHERE m.product_id=p.id AND m.archived_at IS NULL AND g.code='CONSIGNMENT')",
      );
    }
    final rows = await _database.rawQuery(
      '''SELECT p.*,
        (SELECT k.name FROM product_purchase_packages k WHERE k.product_id=p.id AND k.is_archived=0 AND k.is_default=1 LIMIT 1) default_purchase_package_name,
        (SELECT k.base_quantity FROM product_purchase_packages k WHERE k.product_id=p.id AND k.is_archived=0 AND k.is_default=1 LIMIT 1) default_purchase_base_quantity
        FROM products p${clauses.isEmpty ? '' : ' WHERE ${clauses.join(' AND ')}'} ORDER BY p.name COLLATE NOCASE''',
      args,
    );
    return rows.map(Product.fromMap).toList(growable: false);
  }

  Future<Map<int, List<String>>> inventoryGroups(
    Iterable<int> productIds,
  ) async {
    final ids = productIds.toList();
    if (ids.isEmpty) return {};
    final rows = await _database.rawQuery(
      '''SELECT m.product_id,g.name FROM product_inventory_groups m JOIN inventory_groups g ON g.id=m.inventory_group_id WHERE m.archived_at IS NULL AND m.product_id IN(${List.filled(ids.length, '?').join(',')})''',
      ids,
    );
    final result = <int, List<String>>{};
    for (final row in rows) {
      result
          .putIfAbsent(row['product_id']! as int, () => [])
          .add(row['name']! as String);
    }
    return result;
  }

  Future<ProductPurchasingSummary> purchasingSummary(Product product) async {
    final owned = await _database.rawQuery(
      '''SELECT 1 FROM product_inventory_groups m JOIN inventory_groups g ON g.id=m.inventory_group_id
         WHERE m.product_id=? AND m.archived_at IS NULL AND g.code='CONSIGNMENT' LIMIT 1''',
      [product.id],
    );
    if (owned.isNotEmpty) {
      return const ProductPurchasingSummary(
        lifetimeQuantity: 0,
        lifetimePurchasedCostCentavos: 0,
        currentStockCostCentavos: 0,
        potentialSalesValueCentavos: 0,
        isOwned: false,
      );
    }
    final row = (await _database.rawQuery(
      '''SELECT
      COALESCE(SUM(m.quantity_change),0) quantity,
      COALESCE(SUM(COALESCE(m.unit_cost_centavos,(
        SELECT recent.unit_cost_centavos FROM inventory_movements recent
        JOIN inventory_transactions recent_t ON recent_t.id=recent.inventory_transaction_id
        WHERE recent.product_id=m.product_id AND recent_t.type IN('INITIAL_STOCK','STOCK_IN')
          AND recent.quantity_change>0 AND recent.unit_cost_centavos IS NOT NULL
        ORDER BY recent_t.occurred_at DESC,recent.id DESC LIMIT 1
      )) * COALESCE(m.entered_quantity,m.quantity_change)),0) cost,
      COALESCE(SUM(CASE WHEN m.unit_cost_centavos IS NULL THEN m.quantity_change ELSE 0 END),0) unpriced_quantity
      FROM inventory_movements m JOIN inventory_transactions t ON t.id=m.inventory_transaction_id
      WHERE m.product_id=? AND t.type IN('INITIAL_STOCK','STOCK_IN')
        AND m.quantity_change>0''',
      [product.id],
    )).single;
    final quantity = row['quantity']! as int;
    final lifetimeCost = row['cost']! as int;
    final currentCost = quantity == 0
        ? 0
        : (product.currentQuantity * lifetimeCost) ~/ quantity;
    return ProductPurchasingSummary(
      lifetimeQuantity: quantity,
      lifetimePurchasedCostCentavos: lifetimeCost,
      currentStockCostCentavos: currentCost,
      potentialSalesValueCentavos:
          product.currentQuantity * product.sellingPriceCentavos,
      isOwned: true,
      unpricedPurchaseQuantity: row['unpriced_quantity']! as int,
    );
  }

  Future<List<ProductPurchaseRecord>> purchaseHistory(int productId) async {
    final rows = await _database.rawQuery(
      '''SELECT m.quantity_change,m.unit_cost_centavos,
      COALESCE(m.entered_quantity,m.quantity_change) entered_quantity,
      COALESCE(m.entered_unit_snapshot,'unit') entered_unit,t.occurred_at
      FROM inventory_movements m JOIN inventory_transactions t ON t.id=m.inventory_transaction_id
      WHERE m.product_id=? AND t.type IN('INITIAL_STOCK','STOCK_IN')
        AND m.quantity_change>0 AND m.unit_cost_centavos IS NOT NULL
      ORDER BY t.occurred_at DESC,m.id DESC''',
      [productId],
    );
    return rows
        .map(
          (row) => ProductPurchaseRecord(
            quantity: row['entered_quantity']! as int,
            totalCostCentavos:
                (row['entered_quantity']! as int) *
                (row['unit_cost_centavos']! as int),
            unit: row['entered_unit']! as String,
            occurredAt: DateTime.parse(row['occurred_at']! as String),
          ),
        )
        .toList(growable: false);
  }

  Future<List<ProductStockMovementRecord>> stockMovementHistory(
    int productId,
  ) async {
    final rows = await _database.rawQuery(
      '''SELECT t.type,m.quantity_change,t.occurred_at
      FROM inventory_movements m JOIN inventory_transactions t ON t.id=m.inventory_transaction_id
      WHERE m.product_id=? ORDER BY t.occurred_at DESC,m.id DESC''',
      [productId],
    );
    return rows
        .map(
          (row) => ProductStockMovementRecord(
            type: row['type']! as String,
            quantityChange: row['quantity_change']! as int,
            occurredAt: DateTime.parse(row['occurred_at']! as String),
          ),
        )
        .toList(growable: false);
  }

  @override
  Future<Product> create(ProductDraft draft) async {
    if (actorRole == 'STAFF') throw StateError('Owner permission required.');
    final name = _validate(draft);
    return AppRefreshController.instance.after(
      _database.transaction((txn) async {
        await _requireActiveCategory(txn, draft.categoryId);
        final now = DateTime.now().toUtc().toIso8601String();
        final units =
            draft.unitConfiguration ??
            ProductUnitPreset.forCategory('', draft.sellingPriceCentavos);
        _validateUnits(units);
        final authoritativePrice = units.sellingOptions
            .singleWhere((x) => x.isDefault)
            .priceCentavos;
        final productId = await txn.insert('products', {
          'category_id': draft.categoryId,
          'name': name,
          'photo_path': draft.photoPath.trim(),
          'purchase_price_centavos': draft.purchasePriceCentavos,
          'selling_price_centavos': authoritativePrice,
          'current_quantity': 0,
          'minimum_stock_level': draft.minimumStockLevel,
          'is_archived': 0,
          'created_at': now,
          'updated_at': now,
          'base_unit_code': units.baseUnit.code,
          'base_unit_label': units.baseUnit.label,
        });
        await _replaceUnits(txn, productId, units, now);
        if (draft.startingQuantity > 0) {
          final startingBaseQuantity =
              draft.startingQuantity *
              units.purchasePackages
                  .singleWhere((x) => x.isDefault)
                  .baseQuantity;
          final transactionId = await txn.insert('inventory_transactions', {
            'type': 'INITIAL_STOCK',
            'reference_number': 'PRODUCT-$productId',
            'notes': 'Starting stock',
            'occurred_at': now,
            'created_at': now,
          });
          await txn.insert('inventory_movements', {
            'inventory_transaction_id': transactionId,
            'product_id': productId,
            'quantity_change': startingBaseQuantity,
            'quantity_before': 0,
            'quantity_after': startingBaseQuantity,
            'unit_cost_centavos': draft.purchasePriceCentavos,
            'entered_quantity': draft.startingQuantity,
            'entered_unit_snapshot': units.purchasePackages
                .singleWhere((x) => x.isDefault)
                .name,
            'base_quantity_per_entered_unit': units.purchasePackages
                .singleWhere((x) => x.isDefault)
                .baseQuantity,
            'created_at': now,
          });
        }
        await txn.insert('activity_logs', {
          'event_type': 'PRODUCT_CREATED',
          'description': 'Product created — $name',
          'actor_role': actorRole,
          'related_entity_type': 'PRODUCT',
          'related_entity_id': productId,
          'created_at': now,
        });
        return Product.fromMap(
          (await txn.query(
            'products',
            where: 'id = ?',
            whereArgs: [productId],
            limit: 1,
          )).single,
        );
      }),
    );
  }

  @override
  Future<Product> update(
    Product product, {
    String? reason,
    String? reviewed,
  }) async {
    if (actorRole != 'OWNER') throw StateError('Owner permission required.');
    final name = _normalizeName(product.name);
    _nonnegative([
      product.purchasePriceCentavos,
      product.sellingPriceCentavos,
      product.minimumStockLevel,
    ]);
    if (product.photoPath.trim().isEmpty) {
      throw const InvalidProductException('Product photo is required.');
    }
    if (product.sellingPriceCentavos <= 0 &&
        product.unitConfiguration == null) {
      throw const InvalidProductException(
        'Selling price must be greater than zero.',
      );
    }
    return AppRefreshController.instance.after(
      _database.transaction((txn) async {
        final currentCategory = (await txn.query(
          'products',
          columns: [
            'category_id',
            'purchase_price_centavos',
            'current_quantity',
            'updated_at',
          ],
          where: 'id=?',
          whereArgs: [product.id],
          limit: 1,
        )).firstOrNull;
        if (currentCategory == null) {
          throw const InvalidProductException('Product not found.');
        }
        if (currentCategory['category_id'] != product.categoryId) {
          await _requireActiveCategory(txn, product.categoryId);
        }
        final now = DateTime.now().toUtc().toIso8601String();
        final units = product.unitConfiguration;
        if (units != null) {
          _validateUnits(units);
          final existing = (await txn.query(
            'products',
            columns: ['base_unit_code', 'current_quantity'],
            where: 'id=?',
            whereArgs: [product.id],
            limit: 1,
          )).single;
          if (existing['base_unit_code'] != units.baseUnit.code &&
              (existing['current_quantity']! as int) > 0) {
            final oldConversions = await txn.rawQuery(
              '''SELECT base_quantity FROM product_purchase_packages WHERE product_id=? AND is_archived=0
               UNION ALL SELECT base_quantity FROM product_selling_options WHERE product_id=? AND is_archived=0''',
              [product.id, product.id],
            );
            final remainsOneToOne =
                oldConversions.every((x) => x['base_quantity'] == 1) &&
                units.purchasePackages.every((x) => x.baseQuantity == 1) &&
                units.sellingOptions.every((x) => x.baseQuantity == 1);
            if (!remainsOneToOne) {
              throw const InvalidProductException(
                'Base unit cannot be changed while stock remains. Adjust stock to zero first.',
              );
            }
          }
        }
        final authoritativePrice =
            units?.sellingOptions
                .singleWhere((x) => x.isDefault)
                .priceCentavos ??
            product.sellingPriceCentavos;
        var cost = product.purchasePriceCentavos;
        {
          if (!DateTime.parse(currentCategory['updated_at'] as String)
              .isAtSameMomentAs(product.updatedAt)) {
            throw const InvalidProductException(
              'Product changed. Reopen it before editing.',
            );
          }
          final oldCost = currentCategory['purchase_price_centavos'] as int;
          final previous = await txn.query(
            'product_purchase_packages',
            where: 'product_id=? AND is_archived=0 AND is_default=1',
            whereArgs: [product.id],
          );
          final oldSize = previous.firstOrNull?['base_quantity'] as int? ?? 1;
          final size =
              units?.purchasePackages
                  .singleWhere((x) => x.isDefault)
                  .baseQuantity ??
              oldSize;
          if (size != oldSize && currentCategory['current_quantity'] != 0) {
            throw const InvalidProductException(
              'Keep the same purchase package size while stock remains.',
            );
          }
          final planned =
              await nextPurchase(txn, product.id, oldSize) ?? oldCost;
          final changes = <String>[];
          if (cost != planned || size != oldSize) {
            changes.add(
              'Next purchase ($oldSize → $size base units): ${standardMoney(planned)} → ${standardMoney(cost)}',
            );
            await setNextPurchase(txn, product.id, size, cost, now);
          }
          cost = oldCost;
          final oldOptions = (await txn.query(
            'product_selling_options',
            where: 'product_id=? AND is_archived=0',
            whereArgs: [product.id],
          )).map(SellingOption.fromMap).toList();
          final prices = {
            for (final option
                in units?.sellingOptions ?? <SellingOptionDraft>[])
              option.name.trim().toLowerCase(): option,
          };
          for (final old in oldOptions) {
            final next = prices.remove(old.name.toLowerCase());
            final price = units == null
                ? (old.isDefault ? authoritativePrice : old.priceCentavos)
                : next?.priceCentavos;
            if (price != old.priceCentavos ||
                (next != null && next.baseQuantity != old.baseQuantity)) {
              changes.add(
                'Sell / ${old.name}: ${standardMoney(old.priceCentavos)} for ${old.baseQuantity} → ${price == null ? "removed" : "${standardMoney(price)} for ${next?.baseQuantity ?? old.baseQuantity}"}',
              );
            }
          }
          for (final option in prices.values) {
            changes.add(
              'Sell / ${option.name}: added at ${standardMoney(option.priceCentavos)} for ${option.baseQuantity}',
            );
          }
          if (changes.isNotEmpty) {
            final summary = changes.join('\n');
            if (reason == null ||
                reason.trim().isEmpty ||
                reviewed != summary) {
              throw PriceReviewRequired(summary);
            }
            await logPrices(txn, product.id, name, changes, reason.trim(), now);
          }
        }
        final changed = await txn.update(
          'products',
          {
            'category_id': product.categoryId,
            'name': name,
            'photo_path': product.photoPath,
            'purchase_price_centavos': cost,
            'selling_price_centavos': authoritativePrice,
            'minimum_stock_level': product.minimumStockLevel,
            'updated_at': now,
            if (units != null) 'base_unit_code': units.baseUnit.code,
            if (units != null) 'base_unit_label': units.baseUnit.label,
          },
          where: 'id = ? AND is_archived = 0',
          whereArgs: [product.id],
        );
        if (changed == 0) {
          throw const InvalidProductException('Product not found.');
        }
        if (units != null) await _replaceUnits(txn, product.id, units, now);
        if (units == null) {
          await txn.update(
            'product_selling_options',
            {'price_centavos': authoritativePrice, 'updated_at': now},
            where: 'product_id=? AND is_default=1 AND is_archived=0',
            whereArgs: [product.id],
          );
        }
        await txn.insert('activity_logs', {
          'event_type': 'PRODUCT_EDITED',
          'description': 'Product edited — $name',
          'actor_role': actorRole,
          'related_entity_type': 'PRODUCT',
          'related_entity_id': product.id,
          'created_at': now,
        });
        return Product.fromMap(
          (await txn.query(
            'products',
            where: 'id = ?',
            whereArgs: [product.id],
          )).single,
        );
      }),
    );
  }

  @override
  Future<void> archive(int id) async {
    if (actorRole == 'STAFF') throw StateError('Owner permission required.');
    await _database.transaction((txn) async {
      final rows = await txn.query(
        'products',
        columns: ['name'],
        where: 'id=? AND is_archived=0',
        whereArgs: [id],
      );
      if (rows.isEmpty) {
        throw const InvalidProductException('Product not found.');
      }
      final now = DateTime.now().toUtc().toIso8601String();
      await txn.update(
        'products',
        {'is_archived': 1, 'updated_at': now},
        where: 'id=?',
        whereArgs: [id],
      );
      await txn.insert('activity_logs', {
        'event_type': 'PRODUCT_ARCHIVED',
        'description': 'Product archived — ${rows.single['name']}',
        'actor_role': actorRole,
        'related_entity_type': 'PRODUCT',
        'related_entity_id': id,
        'created_at': now,
      });
    });
    AppRefreshController.instance.dataChanged();
  }

  Future<void> restore(int id) async {
    if (actorRole == 'STAFF') throw StateError('Owner permission required.');
    await _database.transaction((txn) async {
      final rows = await txn.query(
        'products',
        columns: ['name'],
        where: 'id=? AND is_archived=1',
        whereArgs: [id],
      );
      if (rows.isEmpty) {
        throw const InvalidProductException('Archived product not found.');
      }
      final now = DateTime.now().toUtc().toIso8601String();
      await txn.update(
        'products',
        {'is_archived': 0, 'updated_at': now},
        where: 'id=?',
        whereArgs: [id],
      );
      await txn.insert('activity_logs', {
        'event_type': 'PRODUCT_RESTORED',
        'description': 'Product restored — ${rows.single['name']}',
        'actor_role': actorRole,
        'related_entity_type': 'PRODUCT',
        'related_entity_id': id,
        'created_at': now,
      });
    });
    AppRefreshController.instance.dataChanged();
  }

  String _validate(ProductDraft draft) {
    final name = _normalizeName(draft.name);
    if (draft.photoPath.trim().isEmpty) {
      throw const InvalidProductException('Product photo is required.');
    }
    _nonnegative([
      draft.purchasePriceCentavos,
      draft.sellingPriceCentavos,
      draft.startingQuantity,
      draft.minimumStockLevel,
    ]);
    return name;
  }

  String _normalizeName(String value) {
    final name = value.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (name.isEmpty) {
      throw const InvalidProductException('Product name is required.');
    }
    return name;
  }

  void _nonnegative(Iterable<int> values) {
    if (values.any((value) => value < 0)) {
      throw const InvalidProductException('Values cannot be negative.');
    }
  }

  Future<void> _requireActiveCategory(DatabaseExecutor db, int id) async {
    final rows = await db.query(
      'categories',
      columns: ['id'],
      where: 'id = ? AND is_archived = 0',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) {
      throw const InvalidProductException('Active category is required.');
    }
  }

  String _escapeLike(String value) => value
      .replaceAll(r'\', r'\\')
      .replaceAll('%', r'\%')
      .replaceAll('_', r'\_');

  /// Editing product details must never replace unit IDs or reprice stock.
  Future<Product> updateDetails(
    Product original, {
    ProductUnitConfiguration? packaging,
    required String name,
    required int categoryId,
    required String photoPath,
    required int minimum,
  }) async {
    if (actorRole != 'OWNER') throw StateError('Owner permission required.');
    final normalized = _normalizeName(name);
    _nonnegative([minimum]);
    if (photoPath.trim().isEmpty) {
      throw const InvalidProductException('Product photo is required.');
    }
    return AppRefreshController.instance.after(
      _database.transaction((tx) async {
        final row = (await tx.query(
          'products',
          where: 'id=? AND is_archived=0',
          whereArgs: [original.id],
        )).firstOrNull;
        if (row == null ||
            !DateTime.parse(row['updated_at'] as String)
                .isAtSameMomentAs(original.updatedAt)) {
          throw const InvalidProductException(
            'Product changed. Reopen it before editing.',
          );
        }
        if (categoryId != row['category_id']) {
          await _requireActiveCategory(tx, categoryId);
        }
        final now = DateTime.now().toUtc().toIso8601String();
        final changes = <String, Object?>{
          'name': normalized,
          'photo_path': photoPath,
          'category_id': categoryId,
          'minimum_stock_level': minimum,
          'updated_at': now,
        };
        if (packaging != null) {
          _validateUnits(packaging, allowPending: true);
          if (packaging.baseUnit.code != row['base_unit_code']) {
            throw const InvalidProductException('The stock unit is locked.');
          }
          final sheet = await PriceSheet.load(tx, original.id);
          final prices = {for (final o in sheet.options) o.id: o.priceCentavos};
          for (final option in packaging.sellingOptions) {
            final price = option.sourceId == null
                ? 0
                : prices.remove(option.sourceId);
            if (price != option.priceCentavos ||
                (option.isDefault && price == 0)) {
              throw const InvalidProductException(
                'Only Inventory can set selling prices. Choose a priced default.',
              );
            }
          }
          final size = packaging.purchasePackages
              .singleWhere((p) => p.isDefault)
              .baseQuantity;
          // Products store average cost per default package, in whole centavos.
          final scaled =
              BigInt.from(row['purchase_price_centavos'] as int) *
              BigInt.from(size);
          final divisor = BigInt.from(sheet.size);
          if (scaled % divisor != BigInt.zero ||
              !(scaled ~/ divisor).isValidInt) {
            throw const InvalidProductException(
              'This default size would change unit cost. Keep the original default and add another package.',
            );
          }
          changes['purchase_price_centavos'] = (scaled ~/ divisor).toInt();
          changes['selling_price_centavos'] = packaging.sellingOptions
              .singleWhere((o) => o.isDefault)
              .priceCentavos;
          await _replaceUnits(tx, original.id, packaging, now);
        }
        await tx.update(
          'products',
          changes,
          where: 'id=?',
          whereArgs: [original.id],
        );
        await tx.insert('activity_logs', {
          'event_type': 'PRODUCT_EDITED',
          'description': packaging == null
              ? 'Product details edited — $normalized'
              : 'Product details and packaging edited — $normalized',
          'actor_role': actorRole,
          'related_entity_type': 'PRODUCT',
          'related_entity_id': original.id,
          'created_at': now,
        });
        return Product.fromMap({...row, ...changes});
      }),
    );
  }

  Future<ProductUnitConfiguration> unitConfiguration(int productId) async {
    final product = (await _database.query(
      'products',
      where: 'id=?',
      whereArgs: [productId],
      limit: 1,
    )).single;
    final purchases = await _database.query(
      'product_purchase_packages',
      where: 'product_id=? AND is_archived=0',
      whereArgs: [productId],
      orderBy: 'is_default DESC,id',
    );
    final sales = await _database.query(
      'product_selling_options',
      where: 'product_id=? AND is_archived=0',
      whereArgs: [productId],
      orderBy: 'is_default DESC,id',
    );
    final base = BaseUnit.values.firstWhere(
      (x) => x.code == product['base_unit_code'],
      orElse: () => BaseUnit.piece,
    );
    return ProductUnitConfiguration(
      baseUnit: base,
      purchasePackages: purchases
          .map(
            (x) => PurchasePackageDraft(
              name: x['name']! as String,
              baseQuantity: x['base_quantity']! as int,
              isDefault: x['is_default'] == 1,
            ),
          )
          .toList(),
      sellingOptions: sales
          .map(
            (x) => SellingOptionDraft(
              sourceId: x['id'] as int,
              name: x['name']! as String,
              baseQuantity: x['base_quantity']! as int,
              priceCentavos: x['price_centavos']! as int,
              isDefault: x['is_default'] == 1,
            ),
          )
          .toList(),
    );
  }

  void _validateUnits(
    ProductUnitConfiguration units, {
    bool allowPending = false,
  }) {
    if (units.purchasePackages.isEmpty ||
        units.sellingOptions.isEmpty ||
        units.purchasePackages.where((x) => x.isDefault).length != 1 ||
        units.sellingOptions.where((x) => x.isDefault).length != 1 ||
        units.purchasePackages.any(
          (x) => x.name.trim().isEmpty || x.baseQuantity <= 0,
        ) ||
        units.sellingOptions.any(
          (x) =>
              x.name.trim().isEmpty ||
              x.baseQuantity <= 0 ||
              x.priceCentavos < (allowPending ? 0 : 1),
        )) {
      throw const InvalidProductException(
        'Enter valid units and select one default package and selling option.',
      );
    }
    final purchaseNames = units.purchasePackages
        .map((x) => x.name.trim().toLowerCase())
        .toSet();
    final sellingNames = units.sellingOptions
        .map((x) => x.name.trim().toLowerCase())
        .toSet();
    if (purchaseNames.length != units.purchasePackages.length ||
        sellingNames.length != units.sellingOptions.length) {
      throw const InvalidProductException(
        'Package and option names must be unique.',
      );
    }
  }

  Future<void> _replaceUnits(
    DatabaseExecutor tx,
    int productId,
    ProductUnitConfiguration units,
    String now,
  ) async {
    await tx.update(
      'product_purchase_packages',
      {'is_archived': 1, 'is_default': 0, 'updated_at': now},
      where: 'product_id=? AND is_archived=0',
      whereArgs: [productId],
    );
    await tx.update(
      'product_selling_options',
      {'is_archived': 1, 'is_default': 0, 'updated_at': now},
      where: 'product_id=? AND is_archived=0',
      whereArgs: [productId],
    );
    for (final p in units.purchasePackages) {
      await tx.insert('product_purchase_packages', {
        'product_id': productId,
        'name': p.name.trim(),
        'base_quantity': p.baseQuantity,
        'is_default': p.isDefault ? 1 : 0,
        'is_archived': 0,
        'created_at': now,
        'updated_at': now,
      });
    }
    for (final s in units.sellingOptions) {
      await tx.insert('product_selling_options', {
        'product_id': productId,
        'name': s.name.trim(),
        'base_quantity': s.baseQuantity,
        'price_centavos': s.priceCentavos,
        'is_default': s.isDefault ? 1 : 0,
        'is_archived': 0,
        'created_at': now,
        'updated_at': now,
      });
    }
  }
}
