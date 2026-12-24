import 'package:sqflite/sqflite.dart';

import '../core/formatters/number_format.dart';
import '../models/product_unit.dart';
import '../services/app_refresh_controller.dart';

String _key(int id, int size) => 'next_purchase_${id}_$size';

Future<int?> nextPurchase(DatabaseExecutor db, int id, int size) async {
  final rows = await db.query(
    'app_settings',
    columns: ['value'],
    where: 'key=?',
    whereArgs: [_key(id, size)],
  );
  return rows.isEmpty ? null : int.tryParse(rows.single['value'] as String);
}

Future<void> setNextPurchase(
  DatabaseExecutor tx,
  int id,
  int size,
  int cost,
  String now,
) async {
  await tx.insert('app_settings', {
    'key': _key(id, size),
    'value': '$cost',
    'updated_at': now,
  }, conflictAlgorithm: ConflictAlgorithm.replace);
}

Future<void> logPrices(
  DatabaseExecutor tx,
  int id,
  String name,
  List<String> changes,
  String reason,
  String now,
) async {
  if (changes.isEmpty) return;
  await tx.insert('activity_logs', {
    'event_type': 'PRODUCT_PRICE_CHANGED',
    'related_entity_type': 'PRODUCT',
    'related_entity_id': id,
    'actor_role': 'OWNER',
    'created_at': now,
    'description': [name, ...changes, 'Reason: $reason'].join('\n'),
  });
}

// Retain the cost of existing units. Only a posted receipt adds new cost.
Future<void> applyReceiptCost(
  DatabaseExecutor tx,
  int id,
  int before,
  int count,
  int size,
  int? cost,
  String now,
) async {
  if (cost == null) return;
  final p = (await tx.rawQuery(
    '''SELECT purchase_price_centavos AS cost, COALESCE(
    (SELECT base_quantity FROM product_purchase_packages WHERE product_id=p.id AND is_default=1 AND is_archived=0 LIMIT 1),1) AS size
    FROM products p WHERE id=?''',
    [id],
  )).single;
  final base = p['size'] as int;
  final total =
      BigInt.from(before) * BigInt.from(p['cost'] as int) +
      BigInt.from(count) * BigInt.from(cost) * BigInt.from(base);
  final quantity = BigInt.from(before) + BigInt.from(count) * BigInt.from(size);
  final average = (total + quantity ~/ BigInt.two) ~/ quantity;
  if (!average.isValidInt) throw StateError('Cost too large.');
  await tx.update(
    'products',
    {'purchase_price_centavos': average.toInt(), 'updated_at': now},
    where: 'id=?',
    whereArgs: [id],
  );
}

class PriceSheet {
  const PriceSheet(
    this.id,
    this.name,
    this.unit,
    this.size,
    this.cost,
    this.options,
    this.updated,
  );
  final int id, size, cost;
  final String name, unit, updated;
  final List<SellingOption> options;

  static Future<PriceSheet> load(DatabaseExecutor db, int id) async {
    final p = (await db.rawQuery(
      '''SELECT p.*, k.name AS package,k.base_quantity AS size
      FROM products p LEFT JOIN product_purchase_packages k ON k.product_id=p.id AND k.is_default=1 AND k.is_archived=0
      WHERE p.id=? AND p.is_archived=0 AND NOT EXISTS (
      SELECT 1 FROM product_inventory_groups m JOIN inventory_groups g ON g.id=m.inventory_group_id
      WHERE m.product_id=p.id AND m.archived_at IS NULL AND g.code='CONSIGNMENT')''',
      [id],
    )).single;
    final size = p['size'] as int? ?? 1;
    final options = (await db.query(
      'product_selling_options',
      where: 'product_id=? AND is_archived=0',
      whereArgs: [id],
      orderBy: 'is_default DESC,id',
    )).map(SellingOption.fromMap).toList();
    if (options.isEmpty) {
      options.add(
        SellingOption(
          id: 0,
          productId: id,
          name: p['base_unit_label'] as String,
          baseQuantity: 1,
          priceCentavos: p['selling_price_centavos'] as int,
          isDefault: true,
        ),
      );
    }
    return PriceSheet(
      id,
      p['name'] as String,
      (p['package'] ?? p['base_unit_label']) as String,
      size,
      await nextPurchase(db, id, size) ?? p['purchase_price_centavos'] as int,
      options,
      p['updated_at'] as String,
    );
  }

  List<String> changes(int purchase, List<int> prices) => [
    if (cost != purchase)
      'Next purchase / $unit: ${standardMoney(cost)} → ${standardMoney(purchase)}',
    for (final (i, o) in options.indexed)
      if (o.priceCentavos != prices[i])
        'Sell / ${o.name}: ${standardMoney(o.priceCentavos)} → ${standardMoney(prices[i])}',
  ];
}

class OwnerPrices {
  const OwnerPrices(this.db, this.role);
  final Database db;
  final String? role;
  void _guard() {
    if (role != 'OWNER') throw StateError('Owner permission required.');
  }

  Future<PriceSheet> read(int id) async {
    _guard();
    return PriceSheet.load(db, id);
  }

  Future<List<Map<String, Object?>>> history(int id) async {
    _guard();
    return db.query(
      'activity_logs',
      where: "related_entity_type='PRODUCT' AND related_entity_id=? AND event_type='PRODUCT_PRICE_CHANGED'",
      whereArgs: [id],
      orderBy: 'id DESC',
    );
  }

  Future<void> save(
    PriceSheet old,
    int purchase,
    List<int> prices,
    String reason,
  ) async {
    _guard();
    if (purchase < 0 ||
        prices.length != old.options.length ||
        prices.any((x) => x <= 0) ||
        reason.trim().isEmpty) {
      throw ArgumentError('Invalid prices or reason.');
    }
    await db.transaction((tx) async {
      final current = await PriceSheet.load(tx, old.id);
      if (current.updated != old.updated ||
          current.cost != old.cost ||
          current.size != old.size ||
          current.options.length != old.options.length ||
          current.options.indexed.any(
            (pair) =>
                pair.$2.id != old.options[pair.$1].id ||
                pair.$2.priceCentavos != old.options[pair.$1].priceCentavos,
          )) {
        throw StateError('Product changed. Reopen Edit Price.');
      }
      final now = DateTime.now().toUtc().toIso8601String();
      final changes = current.changes(purchase, prices);
      if (changes.isEmpty) return;
      if (purchase != old.cost) {
        await setNextPurchase(tx, old.id, current.size, purchase, now);
      }
      for (final (i, o) in current.options.indexed) {
        if (o.id != 0 && prices[i] != o.priceCentavos) {
          await tx.update(
            'product_selling_options',
            {'price_centavos': prices[i], 'updated_at': now},
            where: 'id=?',
            whereArgs: [o.id],
          );
        }
      }
      await tx.update(
        'products',
        {
          'selling_price_centavos':
              prices[current.options.indexWhere((o) => o.isDefault)],
          'updated_at': now,
        },
        where: 'id=?',
        whereArgs: [old.id],
      );
      await logPrices(tx, old.id, current.name, changes, reason.trim(), now);
    });
    AppRefreshController.instance.dataChanged();
  }
}
