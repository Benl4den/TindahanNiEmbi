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
              'is_archived=0 AND id IN (${List.filled(chunk.length, "?").join(",")})',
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
