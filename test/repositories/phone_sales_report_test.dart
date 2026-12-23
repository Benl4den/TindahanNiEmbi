import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tindahan_ni_embi/database/app_database.dart';
import 'package:tindahan_ni_embi/models/customer.dart';
import 'package:tindahan_ni_embi/models/payment_method.dart';
import 'package:tindahan_ni_embi/models/product.dart';
import 'package:tindahan_ni_embi/models/utang_draft.dart';
import 'package:tindahan_ni_embi/repositories/cash_sale_repository.dart';
import 'package:tindahan_ni_embi/repositories/category_repository.dart';
import 'package:tindahan_ni_embi/repositories/correction_repository.dart';
import 'package:tindahan_ni_embi/repositories/customer_repository.dart';
import 'package:tindahan_ni_embi/repositories/operations_repository.dart';
import 'package:tindahan_ni_embi/repositories/payment_repository.dart';
import 'package:tindahan_ni_embi/repositories/product_repository.dart';
import 'package:tindahan_ni_embi/repositories/reversal_repository.dart';
import 'package:tindahan_ni_embi/repositories/utang_repository.dart';

void main() {
  sqfliteFfiInit();
  late AppDatabase app;
  late Database db;
  late OperationsRepository reports;
  setUp(() async {
    app = AppDatabase(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    db = await app.database;
    reports = OperationsRepository(db);
  });
  tearDown(() => app.close());

  Future<void> add(DateTime date, int cents) async {
    final stamp = date.toUtc().toIso8601String();
    await db.insert('cash_sales', {
      'reference': stamp,
      'total_centavos': cents,
      'status': 'POSTED',
      'occurred_at': stamp,
      'created_at': stamp,
    });
  }

  void check(PhoneSalesReport report, int total, int count) {
    expect(report.total, total);
    expect(report.salesCount, count);
    expect(report.points.fold<int>(0, (sum, p) => sum + p.cents), total);
  }

  test(
    'only elapsed local hours, including empty and single-sale buckets',
    () async {
      final midnight = DateTime(2024, 3, 1);
      final empty = await reports.phoneSales(SalesRange.today, now: midnight);
      check(empty, 0, 0);
      expect(empty.points.single.at, midnight);
      await add(midnight, 105);
      check(await reports.phoneSales(SalesRange.today, now: midnight), 105, 1);
      await add(DateTime(2024, 3, 1, 2, 5), 206);
      await add(DateTime(2024, 3, 1, 2, 59, 59, 999, 999), 307);
      await add(DateTime(2024, 3, 1, 4), 999);
      final report = await reports.phoneSales(
        SalesRange.today,
        now: DateTime(2024, 3, 1, 3),
      );
      check(report, 618, 3);
      expect(report.points.map((p) => p.cents), [105, 0, 513, 0]);
    },
  );

  test(
    'Monday to Friday spans February 29 but March starts at midnight',
    () async {
      await add(DateTime(2024, 2, 25, 23, 59), 900);
      await add(DateTime(2024, 2, 26), 100);
      await add(DateTime(2024, 2, 29, 23, 59, 59, 999, 999), 200);
      final friday = DateTime(2024, 3, 1);
      await add(friday, 300);
      await add(DateTime(2024, 3, 2), 800);
      final week = await reports.phoneSales(SalesRange.week, now: friday);
      check(week, 600, 3);
      expect(week.points.map((p) => p.cents), [100, 0, 0, 200, 300]);
      final march = await reports.phoneSales(SalesRange.month, now: friday);
      check(march, 300, 1);
      expect(march.points.single.at, friday);
      final feb = await reports.phoneSales(
        SalesRange.month,
        now: DateTime(2024, 2, 29, 23, 59, 59, 999, 999),
      );
      check(feb, 1200, 3);
      expect(feb.points, hasLength(29));
    },
  );

  test(
    'corrected sales, reversals, product UTANG and existing debt reconcile',
    () async {
      final category = await SqliteCategoryRepository(db).create('Drinks');
      final product = await SqliteProductRepository(db).create(
        ProductDraft(
          categoryId: category.id,
          name: 'Coffee',
          photoPath: '/p',
          purchasePriceCentavos: 100,
          sellingPriceCentavos: 205,
          startingQuantity: 20,
          minimumStockLevel: 1,
        ),
      );
      UtangItemDraft line(int n) =>
          UtangItemDraft(productId: product.id, quantity: n);
      final sales = CashSaleRepository(db);
      final original = await sales.save([line(5)]);
      await CorrectionRepository(db).correctCashSale(
        originalId: original,
        correctedItems: [line(2)],
        reason: 'Wrong quantity',
        ownerPinAuthorized: true,
      );
      final other = await sales.save([line(3)]);
      await ReversalRepository(db)
          .reverseCashSale(other, 'Duplicate', ownerPinAuthorized: true);
      await sales.save([line(1)], paymentMethod: PaymentMethod.gcash);
      await sales.save([line(1)], paymentMethod: PaymentMethod.maya);
      final customer = await SqliteCustomerRepository(db)
          .create(const CustomerDraft(fullName: 'Test'));
      final utang = UtangRepository(db);
      await utang.save(UtangDraft(customerId: customer.id, items: [line(2)]));
      await utang.addExistingBalance(
        customerId: customer.id,
        amountCentavos: 80000,
      );
      await PaymentRepository(db)
          .record(customerId: customer.id, amountCentavos: 20000);
      for (final range in SalesRange.values) {
        final report = await reports.phoneSales(range);
        if(range == SalesRange.yesterday){check(report,0,0);expect(report.utangAdded,0);continue;}
        check(report, 1230, 4);
        expect(report.utangCount, 2);
        expect(report.utangAdded, 80410);
      }
    },
  );
}
