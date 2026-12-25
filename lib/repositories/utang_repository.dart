import 'checkout_products.dart';

import 'package:sqflite/sqflite.dart';

import '../core/formatters/number_format.dart';

import '../models/utang_draft.dart';
import '../services/auth_service.dart';
import 'consignment_allocation.dart';
import 'brand_analytics_repository.dart';
import '../services/app_refresh_controller.dart';

class UtangRepository {
  const UtangRepository(this._database, {this.actorRole});
  final Database _database;
  Database get db => _database;
  final String? actorRole;

  Future<int> save(UtangDraft draft) async {
    return AppRefreshController.instance.after(
      _database.transaction((txn) => saveWithExecutor(txn, draft)),
    );
  }

  Future<void> setOriginalDate(int id, DateTime? date) async {
    if (actorRole != 'OWNER') throw StateError('Owner required');
    await _database.transaction((tx) async {
      final rows = await tx.query(
        'utang_transactions',
        columns: ['occurred_at'],
        where: "id=? AND is_existing_balance=1 AND status='POSTED'",
        whereArgs: [id],
      );
      await _writeDate(tx, id, date, rows.single['occurred_at'] as String);
    });
    AppRefreshController.instance.dataChanged();
  }

  Future<void> _writeDate(
    Transaction tx,
    int id,
    DateTime? date,
    String recorded,
  ) async {
    final key = 'utang_original_date_$id';
    if (date == null) {
      await tx.delete('app_settings', where: 'key=?', whereArgs: [key]);
      return;
    }
    final day = DateTime(date.year, date.month, date.day);
    if (day.isAfter(DateTime.parse(recorded).toLocal()))
      throw ArgumentError.value(date);
    await tx.insert('app_settings', {
      'key': key,
      'value': day.toIso8601String().split('T').first,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  /// Records a pre-app customer balance without creating a sale or changing
  /// stock. It deliberately uses the same customer ledger as normal UTANG.
  Future<int> addExistingBalance({
    required int customerId,
    required int amountCentavos,
    String? note,
    DateTime? originalDebtDate,
    DateTime? occurredAt,
  }) async {
    if (amountCentavos <= 0) throw ArgumentError.value(amountCentavos);
    return AppRefreshController.instance.after(
      _database.transaction((tx) async {
        final customer = await tx.query(
          'customers',
          columns: ['full_name'],
          where: 'id=? AND is_archived=0',
          whereArgs: [customerId],
          limit: 1,
        );
        if (customer.isEmpty) throw StateError('Active customer not found.');
        final now = (occurredAt ?? DateTime.now()).toUtc().toIso8601String();
        final id = await tx.insert('utang_transactions', {
          'customer_id': customerId,
          'total_centavos': amountCentavos,
          'status': 'POSTED',
          'notes': note?.trim(),
          'occurred_at': now,
          'created_at': DateTime.now().toUtc().toIso8601String(),
          'is_existing_balance': 1,
        });
        if (originalDebtDate != null) {
          await _writeDate(tx, id, originalDebtDate, now);
        }
        final reference = 'EXU-${id.toString().padLeft(6, '0')}';
        await tx.insert('customer_ledger_entries', {
          'customer_id': customerId,
          'entry_type': 'UTANG',
          'amount_change_centavos': amountCentavos,
          'utang_transaction_id': id,
          'description':
              'Existing UTANG • $reference${note == null || note.trim().isEmpty ? '' : ' • ${note.trim()}'}',
          'occurred_at': now,
          'created_at': now,
        });
        await tx.insert('activity_logs', {
          'event_type': 'EXISTING_UTANG_ADDED',
          'description':
              'Existing UTANG added for ${customer.single['full_name']} — ${standardMoney(amountCentavos)}',
          'actor_role': actorRole,
          'actor_name': CurrentActor.labelFor(actorRole),
          'related_entity_type': 'UTANG',
          'related_entity_id': id,
          'created_at': now,
        });
        return id;
      }),
    );
  }

  Future<int> saveWithExecutor(DatabaseExecutor txn, UtangDraft draft) async {
    if (draft.items.isEmpty) throw ArgumentError('Utang must contain items.');
    if (draft.items.any((item) => item.effectiveQuantityValue <= 0)) {
      throw ArgumentError('Item quantities must be positive.');
    }

    final customer = await txn.query(
      'customers',
      columns: ['id', 'full_name'],
      where: 'id = ? AND is_archived = 0',
      whereArgs: [draft.customerId],
      limit: 1,
    );
    if (customer.isEmpty) throw StateError('Active customer not found.');

    final now = (draft.occurredAt ?? DateTime.now()).toUtc().toIso8601String();
    final productRows =
        <
          ({
            UtangItemDraft draft,
            Map<String, Object?> row,
            int price,
            int baseQuantity,
            int line,
          })
        >[];
    final requiredByProduct = <int, int>{};
    final quick = QuickLines(draft.items);
    var total = quick.total;
    final catalog = await CheckoutProducts.load(txn, draft.items);
    for (final item in draft.items) {
      if (item.isQuick) continue;
      final row = catalog.products[item.productId];
      if (row == null) throw StateError('Active product not found.');
      if (item.quantityScale <= 0 || item.baseQuantityPerUnit <= 0) {
        throw ArgumentError('Invalid selling quantity.');
      }
      if (item.sellingOptionId != null) {
        if (catalog.options[item.sellingOptionId] != item.productId) {
          throw StateError(
            'The selected selling option is no longer available.',
          );
        }
      }
      final base = item.totalBaseQuantity;
      final needed = (requiredByProduct[item.productId] ?? 0) + base;
      requiredByProduct[item.productId] = needed;
      if ((row['current_quantity']! as int) < needed) {
        throw StateError(
          'Not enough ${item.baseUnitLabel}. Required: $needed; available: ${row['current_quantity']}.',
        );
      }
      final price =
          item.unitPriceCentavos ?? row['selling_price_centavos']! as int;
      final line = item.lineTotalCentavos(price);
      if (line > 0x7fffffffffffffff - total) {
        throw ArgumentError('Sale total too large.');
      }
      total += line;
      productRows.add((
        draft: item,
        row: row,
        price: price,
        baseQuantity: base,
        line: line,
      ));
    }
    if (total <= 0) throw StateError('Utang total must be positive.');

    final utangId = await txn.insert('utang_transactions', {
      'customer_id': draft.customerId,
      'total_centavos': total,
      'status': 'POSTED',
      'notes': draft.notes,
      'occurred_at': now,
      'created_at': now,
    });
    final reference = 'UTG-${utangId.toString().padLeft(6, '0')}';
    await txn.update(
      'utang_transactions',
      {'reference': reference},
      where: 'id=?',
      whereArgs: [utangId],
    );
    final inventoryTransactionId = productRows.isEmpty
        ? null
        : await txn.insert('inventory_transactions', {
            'type': 'UTANG',
            'reference_number': reference,
            'notes': draft.notes,
            'occurred_at': now,
            'created_at': now,
          });

    await quick.post(txn, now, credit: utangId);
    var verifiedTotal = quick.total;
    final runningStock = <int, int>{};
    for (final entry in productRows) {
      final item = entry.draft;
      final row = entry.row;
      final productId = row['id']! as int;
      final price = entry.price;
      final before = runningStock[productId] ?? row['current_quantity']! as int;
      final lineTotal = entry.line;
      verifiedTotal += lineTotal;
      final itemId = await txn.insert('utang_transaction_items', {
        'utang_transaction_id': utangId,
        'product_id': productId,
        'product_name_snapshot': row['name']! as String,
        'unit_price_centavos': item.quantityScale == 1 ? price : lineTotal,
        'quantity': item.quantityScale == 1 ? item.effectiveQuantityValue : 1,
        'line_total_centavos': lineTotal,
        'selling_option_id': item.sellingOptionId,
        'selling_option_name_snapshot': item.sellingOptionName ?? 'Piece',
        'base_quantity_per_unit': item.baseQuantityPerUnit,
        'selling_quantity_value': item.effectiveQuantityValue,
        'selling_quantity_scale': item.quantityScale,
        'base_unit_snapshot': item.baseUnitLabel,
        'total_base_quantity': entry.baseQuantity,
        'selling_unit_price_centavos': price,
        'created_at': now,
      });
      await ConsignmentAllocation.postSale(
        txn,
        productId: productId,
        quantity: entry.baseQuantity,
        sellingPriceCentavos: entry.baseQuantity == 0
            ? 0
            : (lineTotal + entry.baseQuantity ~/ 2) ~/ entry.baseQuantity,
        totalSaleCentavos: lineTotal,
        utangItemId: itemId,
        occurredAt: now,
      );
      await BrandAnalyticsRepository.recordSaleItem(
        txn,
        productId: productId,
        baseQuantity: entry.baseQuantity,
        unitCostCentavos: row['purchase_price_centavos']! as int,
        utangItemId: itemId,
      );
      await txn.insert('inventory_movements', {
        'inventory_transaction_id': inventoryTransactionId,
        'product_id': productId,
        'quantity_change': -entry.baseQuantity,
        'quantity_before': before,
        'quantity_after': before - entry.baseQuantity,
        'utang_item_id': itemId,
        'created_at': now,
      });
      runningStock[productId] = before - entry.baseQuantity;
    }
    if (verifiedTotal != total) throw StateError('Utang total mismatch.');

    await txn.insert('customer_ledger_entries', {
      'customer_id': draft.customerId,
      'entry_type': 'UTANG',
      'amount_change_centavos': total,
      'utang_transaction_id': utangId,
      'description': '$reference UTANG',
      'occurred_at': now,
      'created_at': now,
    });
    await txn.insert('activity_logs', {
      'event_type': 'UTANG_CREATED',
      'description':
          'UTANG $reference created for ${customer.single['full_name']} — ${standardMoney(total)}${quick.count == 0 ? '' : ' · Quick Item × ${quick.count}'}',
      'actor_role': actorRole,
      'actor_name': CurrentActor.labelFor(actorRole),
      'related_entity_type': 'UTANG',
      'related_entity_id': utangId,
      'created_at': now,
    });
    return utangId;
  }
}
