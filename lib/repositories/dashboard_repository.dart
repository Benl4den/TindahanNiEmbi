import 'package:sqflite/sqflite.dart';

import 'inventory_repository.dart';

typedef DashboardBalances = ({int gcash, int maya, int supplier});

// Match Product Insights: prefer recorded costs, then estimate from the
// most recent priced purchase at the sale date. Undo cost on reversal day.
Future<int?> dashboardCostOfSales(
  DatabaseExecutor db,
  String start,
  String end,
  int expectedSales,
) async {
  var total = 0;
  var itemSales = 0;
  for (final (sales, items, parent, item) in const [
    ('cash_sales', 'all_cash_sale_items', 'cash_sale_id', 'cash_sale_item_id'),
    (
      'utang_transactions',
      'all_utang_transaction_items',
      'utang_transaction_id',
      'utang_item_id',
    ),
  ]) {
    final rows = await db.rawQuery(
      '''
      WITH movements AS (
        SELECT s.id, s.occurred_at, 1 sign FROM $sales s
        WHERE s.status IN ('POSTED','REVERSED')
          AND s.occurred_at>=? AND s.occurred_at<?
        UNION ALL
        SELECT s.id, s.occurred_at, -1 FROM transaction_reversals r
        JOIN $sales s ON s.id=r.$parent
        WHERE r.occurred_at>=? AND r.occurred_at<?
      ), sold AS (
        SELECT i.id, i.product_id, i.quick_cost, COALESCE(i.total_base_quantity,i.quantity) qty,
          i.line_total_centavos, m.occurred_at, SUM(m.sign) sign
        FROM movements m JOIN $items i ON i.$parent=m.id
        GROUP BY i.id HAVING SUM(m.sign)<>0
      )
      SELECT s.sign, s.qty, s.line_total_centavos, COALESCE(s.quick_cost*s.qty,
        (SELECT SUM(COALESCE(a.actual_payable_centavos,a.payable_centavos))
         FROM consignment_allocations a WHERE a.$item=s.id),
        (SELECT b.cost_centavos FROM brand_sale_attributions b
         WHERE b.$item=s.id ORDER BY b.id LIMIT 1)
      ) saved_cost, p.unit_cost_centavos cost, p.quantity_change base,
        COALESCE(p.entered_quantity,p.quantity_change) entered
      FROM sold s LEFT JOIN inventory_movements p ON p.id=(
        SELECT v.id FROM inventory_movements v
        JOIN inventory_transactions t ON t.id=v.inventory_transaction_id
        WHERE v.product_id=s.product_id AND v.quantity_change>0
          AND t.type IN ('INITIAL_STOCK','STOCK_IN')
          AND v.unit_cost_centavos IS NOT NULL AND t.occurred_at<=s.occurred_at
        ORDER BY t.occurred_at DESC,v.id DESC LIMIT 1)
    ''',
      [start, end, start, end],
    );
    for (final row in rows) {
      var cost = row['saved_cost'] as int?;
      if (cost == null) {
        final unit = row['cost'] as int?;
        if (unit == null) return null;
        final base = row['base']! as int;
        final quantity = row['qty']! as int;
        final entered = row['entered']! as int;
        cost = (quantity * unit * entered + base ~/ 2) ~/ base;
      }
      final sign = row['sign']! as int;
      itemSales += sign * (row['line_total_centavos']! as int);
      total += sign * cost;
    }
  }
  // Incomplete historical line items cannot establish a reliable margin.
  return itemSales == expectedSales ? total : null;
}

class DashboardSummary {
  const DashboardSummary({
    required this.products,
    required this.lowStock,
    required this.outOfStock,
    required this.outstandingCentavos,
    required this.stockOutToday,
    required this.inventoryValueCentavos,
    this.supplierPayableCentavos = 0,
    this.selectaLowStock = 0,
  });
  final int products,
      lowStock,
      outOfStock,
      outstandingCentavos,
      stockOutToday,
      inventoryValueCentavos;
  final int supplierPayableCentavos, selectaLowStock;
}

class DashboardRepository {
  const DashboardRepository(this.db);
  final Database db;

  static const _supplierBalance = '''
    COALESCE((SELECT SUM(amount_change_centavos) FROM consignor_ledger_entries),0)
    + COALESCE((SELECT SUM(payable_change_centavos) FROM consignment_allocation_reversals),0)
  ''';

  Future<DashboardBalances> currentBalances() async {
    final row = (await db.rawQuery('''
      SELECT COALESCE((SELECT SUM(amount_change_centavos) FROM gcash_ledger_entries),0) gcash,
        COALESCE((SELECT SUM(amount_change_centavos) FROM maya_ledger_entries),0) maya,
        $_supplierBalance supplier
    ''')).single;
    return (
      gcash: row['gcash']! as int,
      maya: row['maya']! as int,
      supplier: row['supplier']! as int,
    );
  }

  Future<DashboardSummary> summary({DateTime? now}) async {
    final date = (now ?? DateTime.now()).toLocal(),
        start = DateTime(
          date.year,
          date.month,
          date.day,
        ).toUtc().toIso8601String(),
        end = DateTime(
          date.year,
          date.month,
          date.day + 1,
        ).toUtc().toIso8601String();
    final p = (await db.rawQuery(
      '''SELECT COUNT(*) products,SUM(CASE WHEN current_quantity>0 AND current_quantity<=minimum_stock_level THEN 1 ELSE 0 END) low_stock,SUM(CASE WHEN current_quantity=0 THEN 1 ELSE 0 END) out_stock FROM products WHERE is_archived=0''',
    )).single;
    final debt =
        (await db.rawQuery(
              'SELECT COALESCE(SUM(amount_change_centavos),0) value FROM customer_ledger_entries',
            )).single['value']!
            as int;
    final out =
        (await db.rawQuery(
              "SELECT COALESCE(SUM(-m.quantity_change),0) value FROM inventory_movements m JOIN inventory_transactions t ON t.id=m.inventory_transaction_id WHERE m.quantity_change<0 AND t.type IN('UTANG','CASH_SALE') AND t.occurred_at>=? AND t.occurred_at<?",
              [start, end],
            )).single['value']!
            as int;
    final supplier =
        (await db.rawQuery('SELECT $_supplierBalance value')).single['value']!
            as int;
    final selectaLow =
        Sqflite.firstIntValue(
          await db.rawQuery(
            '''SELECT COUNT(*) FROM products p JOIN product_inventory_groups m ON m.product_id=p.id JOIN inventory_groups g ON g.id=m.inventory_group_id WHERE g.code='SELECTA' AND m.archived_at IS NULL AND p.is_archived=0 AND p.current_quantity<=p.minimum_stock_level''',
          ),
        ) ??
        0;
    return DashboardSummary(
      products: p['products']! as int,
      lowStock: (p['low_stock'] as int?) ?? 0,
      outOfStock: (p['out_stock'] as int?) ?? 0,
      outstandingCentavos: debt,
      stockOutToday: out,
      inventoryValueCentavos: await InventoryRepository(db)
          .inventoryValueCentavos(),
      supplierPayableCentavos: supplier,
      selectaLowStock: selectaLow,
    );
  }
}
