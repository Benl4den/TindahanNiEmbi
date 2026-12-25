import 'package:sqflite/sqflite.dart';

import '../database_migration.dart';

/// Keep inventory-backed lines and their foreign keys intact. Read views
/// reserve negative IDs for unlisted lines, never for actual catalog entries.
class MigrationV29 implements DatabaseMigration {
  @override
  int get version => 29;
  @override
  Future<void> migrate(DatabaseExecutor db) async {
    const fields = """name TEXT NOT NULL CHECK(length(trim(name))>0),
 quantity INTEGER NOT NULL CHECK(quantity>0),
 price INTEGER NOT NULL CHECK(price>0),
 cost INTEGER CHECK(cost>=0)""";
    await db.execute('''CREATE TABLE quick_sale_items(
 id INTEGER PRIMARY KEY,
 cash_sale_id INTEGER REFERENCES cash_sales(id),
 utang_transaction_id INTEGER REFERENCES utang_transactions(id),
 $fields, created_at TEXT NOT NULL,
 CHECK((cash_sale_id IS NULL) != (utang_transaction_id IS NULL)))''');
    await db.execute('''CREATE TABLE quick_draft_items(
 id INTEGER PRIMARY KEY,draft_id INTEGER NOT NULL REFERENCES active_sale_draft(id) ON DELETE CASCADE,
 $fields)''');
    for (final (table, parent) in [
      ('cash_sale_items', 'cash_sale_id'),
      ('utang_transaction_items', 'utang_transaction_id'),
    ]) {
      await db.execute(
        'CREATE INDEX quick_$parent ON quick_sale_items($parent)',
      );
      await db.execute("""CREATE VIEW all_$table AS
 SELECT id,$parent,product_id,product_name_snapshot,unit_price_centavos,quantity,line_total_centavos,created_at,
 selling_option_id,selling_option_name_snapshot,base_quantity_per_unit,selling_quantity_value,selling_quantity_scale,base_unit_snapshot,total_base_quantity,selling_unit_price_centavos,NULL quick_cost,NULL quick_name
 FROM $table
 UNION ALL SELECT -id,$parent,-id,name||' (Quick Item)',price,quantity,price*quantity,created_at,
 NULL,'Piece',1,quantity,1,'piece',quantity,price,cost,name
 FROM quick_sale_items WHERE $parent IS NOT NULL""");
    }
    await db.insert('schema_migrations', {
      'version': version,
      'applied_at': DateTime.now().toUtc().toIso8601String(),
    });
  }
}
