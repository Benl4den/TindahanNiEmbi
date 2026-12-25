import 'package:tindahan_ni_embi/repositories/daily_sales.dart';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tindahan_ni_embi/database/app_database.dart';
import 'package:tindahan_ni_embi/database/migrations/migration_v1.dart';
import 'package:tindahan_ni_embi/models/product.dart';
import 'package:tindahan_ni_embi/models/utang_draft.dart';
import 'package:tindahan_ni_embi/models/customer.dart';
import 'package:tindahan_ni_embi/repositories/cash_sale_repository.dart';
import 'package:tindahan_ni_embi/repositories/category_repository.dart';
import 'package:tindahan_ni_embi/repositories/product_repository.dart';
import 'package:tindahan_ni_embi/repositories/customer_repository.dart';
import 'package:tindahan_ni_embi/repositories/utang_repository.dart';
import 'package:tindahan_ni_embi/repositories/transaction_history_repository.dart';
import 'package:tindahan_ni_embi/repositories/operations_repository.dart';
import 'package:tindahan_ni_embi/models/payment_method.dart';
import 'package:tindahan_ni_embi/repositories/payment_repository.dart';

void main() {
  sqfliteFfiInit();
  late AppDatabase app;
  late Database db;
  late Product p;
  setUp(() async {
    app = AppDatabase(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    db = await app.database;
    final c = (await SqliteCategoryRepository(db).create('C')).id;
    p = await SqliteProductRepository(db).create(
      ProductDraft(
        categoryId: c,
        name: 'Kape',
        photoPath: '/k',
        purchasePriceCentavos: 500,
        sellingPriceCentavos: 900,
        startingQuantity: 5,
        minimumStockLevel: 1,
      ),
    );
  });
  tearDown(() => app.close());
  test(
    'GCash and Maya remain available for sales and UTANG payments',
    () async {
      final sales = CashSaleRepository(db);
      await sales.save(
        [UtangItemDraft(productId: p.id, quantity: 1)],
        paymentMethod: PaymentMethod.gcash,
        gcashReference: 'GC-1',
      );
      await sales.save(
        [UtangItemDraft(productId: p.id, quantity: 1)],
        paymentMethod: PaymentMethod.maya,
        gcashReference: 'MY-1',
      );
      await sales.save([UtangItemDraft(productId: p.id, quantity: 1)]);
      final posted = await db.query('sale_payments', orderBy: 'id');
      expect(posted, hasLength(3));
      expect(posted[0]['payment_method'], PaymentMethod.gcash.dbValue);
      expect(posted[1]['payment_method_display'], PaymentMethod.maya.dbValue);
      expect(posted[2]['payment_method'], PaymentMethod.cash.dbValue);

      final customer = await SqliteCustomerRepository(db)
          .create(const CustomerDraft(fullName: 'Wallet customer'));
      await UtangRepository(db).save(
        UtangDraft(
          customerId: customer.id,
          items: [UtangItemDraft(productId: p.id, quantity: 2)],
        ),
      );
      final payments = PaymentRepository(db);
      await payments.record(
        customerId: customer.id,
        amountCentavos: 900,
        paymentMethod: PaymentMethod.gcash,
        gcashReference: 'GC-UTANG',
      );
      await payments.record(
        customerId: customer.id,
        amountCentavos: 900,
        paymentMethod: PaymentMethod.maya,
        gcashReference: 'MY-UTANG',
      );
      final utangPayments = await db.query('utang_payments', orderBy: 'id');
      expect(utangPayments, hasLength(2));
      expect(utangPayments[0]['payment_method'], PaymentMethod.gcash.dbValue);
      expect(
        utangPayments[1]['payment_method_display'],
        PaymentMethod.maya.dbValue,
      );
      expect(await payments.balanceFor(customer.id), 0);
      final closing = await OperationsRepository(db).daily(DateTime.now());
      expect(closing.cashSales, 900);
      expect(closing.gcashSales, 900);
      expect(closing.mayaSales, 900);
      expect(closing.gcashPayments, 900);
      expect(closing.mayaPayments, 900);
      expect(closing.payments, 1800);
      expect(closing.totalSales, 2700);
      final stamp = DateTime.now().toUtc().toIso8601String();
      await db.insert('gcash_service_transactions', {
        'reference': 'FREE-GCASH-SERVICE',
        'service_type': 'CASH_IN',
        'status': 'POSTED',
        'principal_centavos': 100,
        'fee_centavos': 0,
        'customer_total_centavos': 100,
        'physical_cash_change_centavos': 100,
        'gcash_change_centavos': -100,
        'created_at': stamp,
      });
      await db.insert('maya_service_transactions', {
        'reference': 'FREE-MAYA-SERVICE',
        'service_type': 'CASH_IN',
        'status': 'POSTED',
        'principal_centavos': 100,
        'fee_centavos': 0,
        'fee_option': 'ADDED',
        'customer_total_centavos': 100,
        'physical_cash_change_centavos': 100,
        'wallet_change_centavos': -100,
        'created_at': stamp,
      });
      final history = TransactionHistoryRepository(db);
      final entries = await history.recent();
      expect(entries.where((x) => x.type == 'CASH'), hasLength(3));
      expect(entries.where((x) => x.type == 'PAYMENT'), hasLength(2));
      expect(entries.any((x) => x.type == 'GCASH_SERVICE'), isTrue);
      expect(entries.any((x) => x.type == 'MAYA_SERVICE'), isTrue);
    },
  );
  test('completed sale clears draft in the same transaction', () async {
    final now = DateTime.now().toUtc().toIso8601String();
    await db.insert('active_sale_draft', {
      'id': 1,
      'created_at': now,
      'updated_at': now,
    });
    await CashSaleRepository(db)
        .save([UtangItemDraft(productId: p.id, quantity: 1)]);
    expect(await db.query('active_sale_draft'), isEmpty);
    expect(await db.query('cash_sales'), hasLength(1));
  });
  test('history supports older records and searches before limiting', () async {
    final now = DateTime.now().toUtc().toIso8601String();
    for (var i = 0; i < 501; i++) {
      await db.insert('cash_sales', {
        'total_centavos': 100,
        'status': 'POSTED',
        'occurred_at': now,
        'created_at': now,
      });
    }
    final history = TransactionHistoryRepository(db);
    expect(await history.recent(), hasLength(500));
    expect(await history.recent(limit: 1000), hasLength(501));
    expect(await history.recent(search: 'no match'), isEmpty);
    expect(await history.recent(search: 'Sale', limit: 1000), hasLength(501));
  });
  test(
    'history keeps one sale and its original actor after later audit logs',
    () async {
      await CashSaleRepository(
        db,
        actorRole: 'OWNER',
      ).save([UtangItemDraft(productId: p.id, quantity: 1)]);
      final saleId = (await db.query('cash_sales')).single['id']! as int;
      await db.insert('activity_logs', {
        'event_type': 'TRANSACTION_REVERSED',
        'description': 'Later audit event',
        'actor_role': 'STAFF',
        'actor_name': 'Later Staff',
        'related_entity_type': 'CASH_SALE',
        'related_entity_id': saleId,
        'created_at': DateTime.now().toUtc().toIso8601String(),
      });

      final entries = await TransactionHistoryRepository(db).recent();
      expect(entries, hasLength(1));
      expect(entries.single.actor, 'Owner');
    },
  );
  test(
    'today sales totals match sale history when a customer has existing UTANG',
    () async {
      final customer = await SqliteCustomerRepository(db)
          .create(const CustomerDraft(fullName: 'Test customer'));
      final utang = UtangRepository(db);
      await utang.addExistingBalance(
        customerId: customer.id,
        amountCentavos: 80000,
      );
      await utang.save(
        UtangDraft(
          customerId: customer.id,
          items: [UtangItemDraft(productId: p.id, quantity: 1)],
        ),
      );

      final sales = CashSaleRepository(db);
      final history = await sales.history();
      expect(history, hasLength(1));
      expect(history.single.isUtang, isTrue);
      expect(await sales.dailySummary(), (
        total: history.single.totalCentavos,
        count: 1,
      ));
    },
  );
  test(
    'daily summary includes more than 100 sales and excludes other days',
    () async {
      final now = DateTime.now().toUtc().toIso8601String();
      for (var i = 0; i < 105; i++) {
        await db.insert('cash_sales', {
          'total_centavos': 100,
          'status': 'POSTED',
          'occurred_at': now,
          'created_at': now,
        });
      }
      final summary = await CashSaleRepository(db).dailySummary();
      expect(summary.count, 105);
      expect(summary.total, 10500);
      expect(
        (await CashSaleRepository(db)
                .dailySummary(DateTime.now().subtract(const Duration(days: 1))))
            .count,
        0,
      );
    },
  );
  test(
    'staff cannot edit or archive a product through the repository',
    () async {
      final staff = SqliteProductRepository(db, actorRole: 'STAFF');
      await expectLater(staff.update(p), throwsStateError);
      await expectLater(staff.archive(p.id), throwsStateError);
    },
  );
  test('V2 installed and cash sale atomically snapshots and deducts', () async {
    expect(AppDatabase.schemaVersion, 29);
    expect(
      (await db.query(
        'schema_migrations',
        orderBy: 'version',
      )).map((x) => x['version']),
      [
        1,
        2,
        3,
        4,
        5,
        6,
        7,
        8,
        9,
        10,
        11,
        12,
        13,
        14,
        15,
        16,
        17,
        18,
        19,
        20,
        21,
        22,
        23,
        24,
        25,
        26,
        27,
        28,
        29,
      ],
    );
    final id = await CashSaleRepository(db)
        .save([UtangItemDraft(productId: p.id, quantity: 2)]);
    final sale = (await db.query(
          'cash_sales',
          where: 'id=?',
          whereArgs: [id],
        )).single,
        item = (await db.query('cash_sale_items')).single;
    expect(sale['total_centavos'], 1800);
    expect(item['product_name_snapshot'], 'Kape');
    expect(item['unit_price_centavos'], 900);
    expect(
      (await db.query(
        'products',
        where: 'id=?',
        whereArgs: [p.id],
      )).single['current_quantity'],
      3,
    );
    expect(
      (await db.rawQuery(
        "SELECT t.type FROM inventory_movements m JOIN inventory_transactions t ON t.id=m.inventory_transaction_id WHERE t.type='CASH_SALE'",
      )).single['type'],
      'CASH_SALE',
    );
    final log = (await db.query(
      'activity_logs',
      where: "event_type='SALES_CASH_SALE'",
    )).single;
    expect(log['event_type'], 'SALES_CASH_SALE');
    expect(log['related_entity_id'], id);
  });
  test('insufficient stock rolls back all sale rows', () async {
    await expectLater(
      CashSaleRepository(db)
          .save([UtangItemDraft(productId: p.id, quantity: 6)]),
      throwsA(isA<StateError>()),
    );
    expect(await db.query('cash_sales'), isEmpty);
    expect(
      await db.query('activity_logs', where: "event_type='SALES_CASH_SALE'"),
      isEmpty,
    );
    expect(
      (await db.query(
        'products',
        where: 'id=?',
        whereArgs: [p.id],
      )).single['current_quantity'],
      5,
    );
  });
  test('later product edit does not change snapshots', () async {
    await CashSaleRepository(db)
        .save([UtangItemDraft(productId: p.id, quantity: 1)]);
    final owner = SqliteProductRepository(db, actorRole: 'OWNER');
    final current = (await owner.searchActive()).firstWhere((item) => item.id == p.id);
    final edit = Product(
      id: p.id,
      categoryId: p.categoryId,
      name: 'Bag-o',
      photoPath: p.photoPath,
      purchasePriceCentavos: 500,
      sellingPriceCentavos: 1200,
      currentQuantity: current.currentQuantity,
      minimumStockLevel: 1,
      isArchived: false,
      createdAt: p.createdAt,
      updatedAt: current.updatedAt,
    );
    try {
      await owner.update(edit);
      fail('Expected owner price review');
    } on PriceReviewRequired catch (review) {
      await owner.update(edit, reason: 'Supplier change', reviewed: review.changes);
    }
    expect((await owner.searchActive('Bag-o')).single.sellingPriceCentavos, 1200);
    final item = (await db.query('cash_sale_items')).single;
    expect(item['product_name_snapshot'], 'Kape');
    expect(item['unit_price_centavos'], 900);
  });

  test(
    'Sales history combines cash and UTANG without duplicating data',
    () async {
      final cash = CashSaleRepository(db);
      await cash.save([UtangItemDraft(productId: p.id, quantity: 1)]);
      final customer = await SqliteCustomerRepository(db)
          .create(const CustomerDraft(fullName: 'Maria'));
      await UtangRepository(db).save(
        UtangDraft(
          customerId: customer.id,
          items: [UtangItemDraft(productId: p.id, quantity: 2)],
        ),
      );
      final day=DateTime.now();
      final ownerLines=await CashSaleRepository(db,actorRole:'OWNER').soldOn(day);
      final group=SalesGroup();
      for(final line in ownerLines){group.add(line);}
      expect(group.total,2700);
      expect(group.quantities.values.single,3);
      expect(group.profit,1200);
      expect((await cash.soldOn(day)).every((l)=>l.profit==null),isTrue);
      expect(await cash.soldOn(DateTime(day.year,day.month,day.day-1)),isEmpty);
      final all = await cash.history();
      expect(all, hasLength(2));
      expect(all.map((x) => x.type).toSet(), {'CASH', 'UTANG'});
      expect((await cash.history(type: 'UTANG')).single.customerName, 'Maria');
      expect(
        (await cash.utangItems(all.firstWhere((x) => x.isUtang).id))
            .single['product_name_snapshot'],
        'Kape',
      );
    },
  );

  test('existing V1 database upgrades safely to V2', () async {
    final directory = await Directory.systemTemp.createTemp(
      'tindahan_upgrade_',
    );
    final databasePath = '${directory.path}/upgrade.db';
    final v1 = await databaseFactoryFfi.openDatabase(
      databasePath,
      options: OpenDatabaseOptions(
        version: 1,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: (db, _) => MigrationV1().migrate(db),
      ),
    );
    await v1.close();
    final upgraded = AppDatabase(
      factory: databaseFactoryFfi,
      databasePath: databasePath,
    );
    final upgradedDb = await upgraded.database;
    expect(
      (await upgradedDb.query(
        'schema_migrations',
        orderBy: 'version',
      )).map((row) => row['version']),
      [
        1,
        2,
        3,
        4,
        5,
        6,
        7,
        8,
        9,
        10,
        11,
        12,
        13,
        14,
        15,
        16,
        17,
        18,
        19,
        20,
        21,
        22,
        23,
        24,
        25,
        26,
        27,
        28,
        29,
      ],
    );
    expect(
      await upgradedDb.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='table' AND name='cash_sales'",
      ),
      isNotEmpty,
    );
    await upgraded.close();
    await directory.delete(recursive: true);
  });
}
