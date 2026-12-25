import 'package:sqflite/sqflite.dart';

import '../models/utang_draft.dart';

/// Read each distinct product and selected option once inside the posting transaction.
class CheckoutProducts {
  final products = <int, Map<String, Object?>>{};
  final options = <int, int>{};
  static Future<CheckoutProducts> load(
    DatabaseExecutor db,
    List<UtangItemDraft> items,
  ) async {
    final result = CheckoutProducts();
    for (final sales in [false, true]) {
      final ids = items
          .map((i) => sales ? i.sellingOptionId : i.productId)
          .whereType<int>()
          .toSet()
          .toList();
      for (var offset = 0; offset < ids.length; offset += 500) {
        final chunk = ids.skip(offset).take(500).toList();
        final rows = await db.query(
          sales ? 'product_selling_options' : 'products',
          columns: sales ? ['id', 'product_id'] : null,
          where:
              '${sales ? "price_centavos>0 AND " : ""}is_archived=0 AND id IN (${List.filled(chunk.length, "?").join(",")})',
          whereArgs: chunk,
        );
        for (final row in rows) {
          final id = row['id'] as int;
          if (sales) {
            result.options[id] = row['product_id'] as int;
          } else {
            result.products[id] = row;
          }
        }
      }
    }
    return result;
  }
}

class QuickLines {
  QuickLines(List<UtangItemDraft> items)
    : lines = items.where((i) => i.isQuick).toList() {
    for (final i in lines) {
      final amount = i.quickTotal;
      if (amount > 0x7fffffffffffffff - total) {
        throw ArgumentError('Sale total too large.');
      }
      total += amount;
      count += i.quantity;
    }
  }
  final List<UtangItemDraft> lines;
  int total = 0, count = 0;
  Future<void> post(
    DatabaseExecutor tx,
    String now, {
    int? cash,
    int? credit,
  }) async {
    for (final i in lines) {
      await tx.insert('quick_sale_items', {
        'cash_sale_id': cash,
        'utang_transaction_id': credit,
        'name': i.quickName!.trim(),
        'price': i.unitPriceCentavos,
        'quantity': i.quantity,
        'cost': i.quickCost,
        'created_at': now,
      });
    }
  }
}
