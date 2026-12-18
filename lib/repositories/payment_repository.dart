import 'package:sqflite/sqflite.dart';

import '../core/formatters/number_format.dart';
import '../models/payment_method.dart';
import '../services/auth_service.dart';
import 'payment_accounting_repository.dart';

import '../services/app_refresh_controller.dart';

class PaymentRepository {
  const PaymentRepository(this._database, {this.actorRole});
  final Database _database;
  Database get db => _database;
  final String? actorRole;

  Future<int> record({
    required int customerId,
    required int amountCentavos,
    String? notes,
    DateTime? paidAt,
    PaymentMethod paymentMethod = PaymentMethod.cash,
    String? gcashReference,
  }) async {
    return AppRefreshController.instance.after(
      _database.transaction(
        (txn) => recordWithExecutor(
          txn,
          customerId: customerId,
          amountCentavos: amountCentavos,
          notes: notes,
          paidAt: paidAt,
          paymentMethod: paymentMethod,
          gcashReference: gcashReference,
        ),
      ),
    );
  }

  Future<int> recordWithExecutor(
    DatabaseExecutor txn, {
    required int customerId,
    required int amountCentavos,
    String? notes,
    DateTime? paidAt,
    PaymentMethod paymentMethod = PaymentMethod.cash,
    String? gcashReference,
  }) async {
    if (amountCentavos <= 0) throw ArgumentError.value(amountCentavos);
    final now = (paidAt ?? DateTime.now()).toUtc().toIso8601String();
    final customer = await txn.query(
      'customers',
      columns: ['full_name'],
      where: 'id=?',
      whereArgs: [customerId],
      limit: 1,
    );
    if (customer.isEmpty) throw StateError('Customer not found.');
    final balance =
        (await txn.rawQuery(
              'SELECT COALESCE(SUM(amount_change_centavos),0) balance FROM customer_ledger_entries WHERE customer_id=?',
              [customerId],
            )).single['balance']
            as int;
    if (amountCentavos > balance)
      throw StateError('Payment exceeds the current UTANG balance.');
    final paymentId = await txn.insert('utang_payments', {
      'customer_id': customerId,
      'amount_centavos': amountCentavos,
      'status': 'POSTED',
      'notes': notes,
      'paid_at': now,
      'created_at': now,
      'payment_method': paymentMethod.legacyStorageValue,
      'payment_method_display': paymentMethod == PaymentMethod.maya
          ? paymentMethod.dbValue
          : null,
      'gcash_reference': paymentMethod == PaymentMethod.gcash
          ? PaymentAccountingRepository.normalizeReference(gcashReference)
          : null,
      'payment_reference': paymentMethod == PaymentMethod.maya
          ? PaymentAccountingRepository.normalizeReference(gcashReference)
          : null,
    });
    await PaymentAccountingRepository.postUtangPayment(
      txn,
      paymentId: paymentId,
      amountCentavos: amountCentavos,
      method: paymentMethod,
      gcashReference: gcashReference,
      actorRole: actorRole,
      occurredAt: now,
    );
    await txn.insert('customer_ledger_entries', {
      'customer_id': customerId,
      'entry_type': 'PAYMENT',
      'amount_change_centavos': -amountCentavos,
      'payment_id': paymentId,
      'description': 'Payment #$paymentId',
      'occurred_at': now,
      'created_at': now,
    });
    await txn.insert('activity_logs', {
      'event_type': 'UTANG_PAYMENT',
      'description':
          '${paymentMethod.label} payment received from ${customer.single['full_name']} — ${standardMoney(amountCentavos)}',
      'actor_role': actorRole,
      'actor_name': CurrentActor.labelFor(actorRole),
      'related_entity_type': 'PAYMENT',
      'related_entity_id': paymentId,
      'created_at': now,
    });
    return paymentId;
  }

  Future<int> balanceFor(int customerId) async {
    final rows = await _database.rawQuery(
      'SELECT COALESCE(SUM(amount_change_centavos), 0) AS balance '
      'FROM customer_ledger_entries WHERE customer_id = ?',
      [customerId],
    );
    return rows.single['balance']! as int;
  }
}
