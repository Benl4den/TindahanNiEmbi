import '../core/formatters/input_rules.dart';

import 'package:sqflite/sqflite.dart';

import '../models/customer.dart';
import '../services/app_refresh_controller.dart';

class InvalidCustomerException implements Exception {
  const InvalidCustomerException(this.message);
  final String message;
}

abstract interface class CustomerRepository {
  Future<List<Customer>> searchActive([String query = '']);
  Future<Customer> create(CustomerDraft draft);
  Future<Customer> update(int id, CustomerDraft draft);
  Future<void> archive(int id);
  Future<CustomerDetails> details(int id);
  Future<Map<String, Object?>> utangDetails(int id);
}

class SqliteCustomerRepository implements CustomerRepository {
  const SqliteCustomerRepository(this._database);
  final Database _database;

  @override
  Future<List<Customer>> searchActive([String query = '']) async {
    final q = query.trim();
    final args = q.isEmpty
        ? <Object?>[]
        : ['%${_escape(q)}%', '%${_escape(q)}%'];
    final rows = await _database.rawQuery('''
      SELECT c.*, COALESCE(SUM(l.amount_change_centavos), 0) balance_centavos,
        (SELECT MAX(u.occurred_at) FROM utang_transactions u WHERE u.customer_id=c.id AND u.status='POSTED') last_utang_at,
        (SELECT MAX(p.paid_at) FROM utang_payments p WHERE p.customer_id=c.id AND p.status='POSTED') last_payment_at,
        (SELECT COUNT(*) FROM customer_ledger_entries x WHERE x.customer_id=c.id AND x.entry_type IN('UTANG','PAYMENT')) transaction_count
      FROM customers c LEFT JOIN customer_ledger_entries l ON l.customer_id = c.id
      WHERE c.is_archived = 0 ${q.isEmpty ? '' : "AND (c.full_name LIKE ? ESCAPE '\\' COLLATE NOCASE OR c.nickname LIKE ? ESCAPE '\\' COLLATE NOCASE)"}
      GROUP BY c.id ORDER BY CASE WHEN COALESCE(SUM(l.amount_change_centavos),0)>0 THEN 0 ELSE 1 END, c.full_name COLLATE NOCASE
    ''', args);
    return rows.map(Customer.fromMap).toList(growable: false);
  }

  @override
  Future<Customer> create(CustomerDraft draft) async {
    final issue =
        customerNameIssue(draft.fullName) ?? mobileIssue(draft.mobileNumber);
    if (issue != null) throw InvalidCustomerException(issue);
    final values = _values(draft);
    final now = DateTime.now().toUtc().toIso8601String();
    final id = await _database.insert('customers', {
      ...values,
      'is_archived': 0,
      'created_at': now,
      'updated_at': now,
    });
    final customer = (await details(id)).customer;
    AppRefreshController.instance.dataChanged();
    return customer;
  }

  @override
  Future<Customer> update(int id, CustomerDraft draft) async {
    final prior = await _database.query(
      'customers',
      columns: ['full_name', 'mobile_number'],
      where: 'id=?',
      whereArgs: [id],
    );
    if (prior.isEmpty)
      throw const InvalidCustomerException('Customer not found.');
    final issue =
        (prior.single['full_name'] == draft.fullName
            ? null
            : customerNameIssue(draft.fullName)) ??
        (prior.single['mobile_number'] == draft.mobileNumber
            ? null
            : mobileIssue(draft.mobileNumber));
    if (issue != null) throw InvalidCustomerException(issue);
    final changed = await _database.update(
      'customers',
      {
        ..._values(draft),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      where: 'id = ? AND is_archived = 0',
      whereArgs: [id],
    );
    if (changed == 0) {
      throw const InvalidCustomerException('Customer not found.');
    }
    final customer = (await details(id)).customer;
    AppRefreshController.instance.dataChanged();
    return customer;
  }

  @override
  Future<void> archive(int id) async {
    final changed = await _database.update(
      'customers',
      {
        'is_archived': 1,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      where: 'id = ? AND is_archived = 0',
      whereArgs: [id],
    );
    if (changed == 0) {
      throw const InvalidCustomerException('Customer not found.');
    }
    AppRefreshController.instance.dataChanged();
  }

  @override
  Future<CustomerDetails> details(int id) async {
    final customers = await _database.rawQuery(
      '''SELECT c.*, COALESCE(SUM(l.amount_change_centavos), 0) balance_centavos FROM customers c LEFT JOIN customer_ledger_entries l ON l.customer_id=c.id WHERE c.id=? GROUP BY c.id''',
      [id],
    );
    if (customers.isEmpty) {
      throw const InvalidCustomerException('Customer not found.');
    }
    final ledger = await _database.rawQuery(
      '''SELECT l.*, CASE WHEN l.utang_transaction_id IS NULL THEN NULL ELSE (SELECT COUNT(*) FROM all_utang_transaction_items i WHERE i.utang_transaction_id=l.utang_transaction_id) END item_count,
      (SELECT i.product_name_snapshot FROM all_utang_transaction_items i WHERE i.utang_transaction_id=l.utang_transaction_id ORDER BY i.id LIMIT 1) first_product_name,
      COALESCE(p.payment_method_display,p.payment_method) payment_method,
      COALESCE(p.payment_reference,p.gcash_reference) payment_reference,
      p.status payment_status,
      COALESCE(u.is_existing_balance,0) is_existing_balance, u.notes utang_note,
      (SELECT value FROM app_settings WHERE key='utang_original_date_' || u.id) original_debt_date
      FROM customer_ledger_entries l LEFT JOIN utang_payments p ON p.id=l.payment_id
      LEFT JOIN utang_transactions u ON u.id=l.utang_transaction_id
      WHERE l.customer_id=? ORDER BY l.occurred_at DESC, l.id DESC''',
      [id],
    );
    final productRows = await _database.rawQuery(
      '''SELECT i.*,u.occurred_at
      FROM all_utang_transaction_items i JOIN utang_transactions u ON u.id=i.utang_transaction_id
      WHERE u.customer_id=? ORDER BY u.occurred_at DESC,i.id DESC''',
      [id],
    );
    return CustomerDetails(
      customer: Customer.fromMap(customers.single),
      ledger: ledger.map(CustomerLedgerEntry.fromMap).toList(growable: false),
      products: productRows
          .map((x) {
            final value =
                (x['selling_quantity_value'] as int?) ?? x['quantity']! as int;
            final scale = (x['selling_quantity_scale'] as int?) ?? 1;
            final quantity = scale == 1
                ? '$value'
                : (value / scale)
                      .toStringAsFixed(3)
                      .replaceFirst(RegExp(r'0+$'), '')
                      .replaceFirst(RegExp(r'\.$'), '');
            return UtangProductHistory(
              transactionId: x['utang_transaction_id']! as int,
              name: x['product_name_snapshot']! as String,
              quantity: quantity,
              option: (x['selling_option_name_snapshot'] as String?) ?? 'Piece',
              lineTotalCentavos: x['line_total_centavos']! as int,
              occurredAt: DateTime.parse(x['occurred_at']! as String),
            );
          })
          .toList(growable: false),
    );
  }

  @override
  Future<Map<String, Object?>> utangDetails(int id) async {
    final header = await _database.rawQuery(
      '''SELECT u.*, c.full_name FROM utang_transactions u JOIN customers c ON c.id=u.customer_id WHERE u.id=?''',
      [id],
    );
    if (header.isEmpty) throw StateError('UTANG transaction not found.');
    final items = await _database.query(
      'all_utang_transaction_items',
      where: 'utang_transaction_id=?',
      whereArgs: [id],
      orderBy: 'id',
    );
    return {...header.single, 'items': items};
  }

  Map<String, Object?> _values(CustomerDraft draft) {
    final name = draft.fullName.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (name.isEmpty) throw const InvalidCustomerException('Name is required.');
    String? optional(String? value) {
      final v = value?.trim();
      return v == null || v.isEmpty ? null : v;
    }

    return {
      'full_name': name,
      'nickname': optional(draft.nickname),
      'mobile_number': optional(draft.mobileNumber),
      'address': optional(draft.address),
      'notes': optional(draft.notes),
    };
  }

  String _escape(String value) => value
      .replaceAll(r'\', r'\\')
      .replaceAll('%', r'\%')
      .replaceAll('_', r'\_');
}
