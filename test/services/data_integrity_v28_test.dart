import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tindahan_ni_embi/database/app_database.dart';
import 'package:tindahan_ni_embi/services/data_integrity_service.dart';

void main() {
  sqfliteFfiInit();
  const timestamp = '2026-11-16T09:00:00Z';

  test(
    'schema v28 checks Maya, loans, closing, suppliers, and brands',
    () async {
      final app = AppDatabase(
        factory: databaseFactoryFfi,
        databasePath: inMemoryDatabasePath,
      );
      addTearDown(app.close);
      final db = await app.database;
      final service = DataIntegrityService(db);
      expect((await service.check()).healthy, isTrue);

      await db.insert('maya_service_transactions', {
        'reference': 'MYS-UNMATCHED',
        'service_type': 'CASH_IN',
        'status': 'POSTED',
        'principal_centavos': 1000,
        'fee_centavos': 50,
        'fee_option': 'ADDED',
        'customer_total_centavos': 1050,
        'physical_cash_change_centavos': 1050,
        'wallet_change_centavos': -1000,
        'created_at': timestamp,
      });
      final lenderId = await db.insert('loan_lenders', {
        'name': 'Lender',
        'created_at': timestamp,
        'updated_at': timestamp,
      });
      await db.insert('loans', {
        'lender_id': lenderId,
        'source_kind': 'EXISTING',
        'borrowed_amount_centavos': 1000,
        'agreed_repayment_centavos': 1200,
        'start_date': '2026-11-16',
        'collection_frequency': 'DAILY',
        'status': 'COMPLETED',
        'created_at': timestamp,
      });
      await db.insert('daily_closing_snapshots', {
        'closing_date': '2026-11-16',
        'summary_json': '{broken json',
        'closed_at': timestamp,
      });
      await db.insert('supplier_contacts', {
        'name': 'Supplier',
        'is_archived': 1,
        'created_at': timestamp,
        'updated_at': timestamp,
      });
      final groupId = await db.insert('inventory_groups', {
        'code': 'INTEGRITY-TEST',
        'name': 'Integrity Test Brand',
        'created_at': timestamp,
      });
      await db.execute('PRAGMA foreign_keys=OFF');
      await db.insert('brand_sale_attributions', {
        'inventory_group_id': groupId,
        'cash_sale_item_id': 999999,
        'cost_centavos': 100,
      });
      await db.execute('PRAGMA foreign_keys=ON');

      final result = await service.check();
      expect(result.healthy, isFalse);
      for (final section in [
        'Maya',
        'Loans',
        'Daily Closing',
        'Suppliers',
        'Managed Brands',
      ]) {
        expect(
          result.sections.firstWhere((item) => item.name == section).healthy,
          isFalse,
          reason: section,
        );
      }
    },
  );

  test('missing newer table is reported without querying it', () async {
    final app = AppDatabase(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    addTearDown(app.close);
    final db = await app.database;
    await db.execute('DROP TABLE supplier_contacts');

    final result = await DataIntegrityService(db).check();
    expect(result.healthy, isFalse);
    expect(
      result.problems.join(' '),
      contains('required store records are missing'),
    );
  });
}
