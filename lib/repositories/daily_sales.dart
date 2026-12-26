import 'cash_sale_repository.dart';

class SoldLine {
  SoldLine(
    this.sale,
    this.id,
    this.name,
    this.amount,
    this.qty,
    this.unit,
    this.profit,
  );
  final SalesHistoryEntry sale;
  final int id, amount, qty;
  final String name, unit;
  final int? profit;
  String get method => sale.isUtang ? 'UTANG' : sale.paymentMethod.label;
}

class SalesGroup {
  final lines = <SoldLine>[];
  int total = 0;
  int? profit = 0;
  final quantities = <String, int>{};
  void add(SoldLine line) {
    lines.add(line);
    total += line.amount;
    profit = profit == null || line.profit == null
        ? null
        : profit! + line.profit!;
    quantities.update(line.unit, (n) => n + line.qty, ifAbsent: () => line.qty);
  }

  String get quantity =>
      quantities.entries.map((e) => '${e.value} ${e.key}').join(' + ');
  String get name => lines.first.name;
  SalesHistoryEntry get sale => lines.first.sale;
}

extension DailySales on CashSaleRepository {
  Future<List<SoldLine>> soldOn(DateTime day, {DateTime? through}) async {
    final last = through ?? day;
    final start = DateTime(
      day.year,
      day.month,
      day.day,
    ).toUtc().toIso8601String();
    final end = DateTime(
      last.year,
      last.month,
      last.day + 1,
    ).toUtc().toIso8601String();
    String query(bool credit) {
      final parent = credit ? 'utang_transaction_id' : 'cash_sale_id';
      final item = credit ? 'utang_item_id' : 'cash_sale_item_id';
      final owner = actorRole == 'OWNER';
      // Match dashboard cost estimates. Never use today's product price.
      final cost = owner
          ? '''COALESCE(i.quick_cost*i.quantity,
       (SELECT SUM(COALESCE(a.actual_payable_centavos,a.payable_centavos)) FROM consignment_allocations a WHERE a.$item=i.id),
       (SELECT b.cost_centavos FROM brand_sale_attributions b WHERE b.$item=i.id ORDER BY b.id LIMIT 1),
       (SELECT (COALESCE(i.total_base_quantity,i.quantity)*v.unit_cost_centavos*COALESCE(v.entered_quantity,v.quantity_change)+v.quantity_change/2)/v.quantity_change
        FROM inventory_movements v JOIN inventory_transactions t ON t.id=v.inventory_transaction_id
        WHERE v.product_id=i.product_id AND v.quantity_change>0 AND t.type IN ('INITIAL_STOCK','STOCK_IN')
        AND v.unit_cost_centavos IS NOT NULL AND t.occurred_at<=s.occurred_at
        ORDER BY t.occurred_at DESC,v.id DESC LIMIT 1))'''
          : 'NULL';
      return '''SELECT s.id AS id,s.reference,s.occurred_at AS occurred_at,s.status,s.total_centavos,
       '${credit ? 'UTANG' : 'CASH'}' sale_type,
       ${credit ? 'c.full_name' : 'NULL'} customer_name,
       ${credit ? 'NULL' : "COALESCE(sp.payment_method_display,sp.payment_method,'CASH')"} payment_method,
       i.product_id,i.product_name_snapshot,i.line_total_centavos,i.quantity,
       COALESCE(i.total_base_quantity,i.quantity) qty,COALESCE(i.base_unit_snapshot,'piece') unit,
       $cost cost
       FROM ${credit ? 'utang_transactions' : 'cash_sales'} s
       JOIN ${credit ? 'all_utang_transaction_items' : 'all_cash_sale_items'} i ON i.$parent=s.id
       ${credit ? 'JOIN customers c ON c.id=s.customer_id' : 'LEFT JOIN sale_payments sp ON sp.cash_sale_id=s.id'}
       WHERE s.occurred_at>=? AND s.occurred_at<? ${credit ? 'AND COALESCE(s.is_existing_balance,0)=0' : ''}''';
    }

    final rows = await db.rawQuery(
      '${query(false)} UNION ALL ${query(true)} ORDER BY occurred_at DESC,id DESC',
      [start, end, start, end],
    );
    final counts = <(Object?, Object?), int>{};
    for (final r in rows) {
      final key = (r['sale_type'], r['id']);
      counts[key] = (counts[key] ?? 0) + (r['quantity'] as int);
    }
    return rows.map((r) {
      final amount = r['line_total_centavos'] as int, cost = r['cost'] as int?;
      return SoldLine(
        SalesHistoryEntry.fromMap({
          ...r,
          'item_count': counts[(r['sale_type'], r['id'])],
        }),
        r['product_id'] as int,
        r['product_name_snapshot'] as String,
        amount,
        r['qty'] as int,
        r['unit'] as String,
        cost == null ? null : amount - cost,
      );
    }).toList();
  }
}
