import 'package:sqflite/sqflite.dart';

class UtangAge {
  const UtangAge(this.balance, this.recordedAt, this.isExisting);

  final int balance;
  final DateTime recordedAt;
  final bool isExisting;

  int? daysAt(DateTime now) {
    if (isExisting) return null;
    DateTime day(DateTime value) {
      final local = value.toLocal();
      return DateTime.utc(local.year, local.month, local.day);
    }

    final days = day(now).difference(day(recordedAt)).inDays;
    return days < 0 ? null : days;
  }
}

Future<Map<int, UtangAge>> loadUtangAges(Database db) async {
  // FIFO leaves the newest charges outstanding. Walk backwards until
  // their sum covers the ledger balance, including any partial charge.
  // The net ledger includes payment reversals. Only live charges can
  // remain unpaid, so a corrected sale contributes its replacement once.
  final rows = await db.rawQuery('''
    WITH balances AS (
      SELECT customer_id, SUM(amount_change_centavos) AS balance
      FROM customer_ledger_entries GROUP BY customer_id
      HAVING SUM(amount_change_centavos) > 0
    )
    SELECT l.customer_id, b.balance, l.amount_change_centavos,
           l.occurred_at, u.is_existing_balance
    FROM balances b
    JOIN customers c ON c.id=b.customer_id AND c.is_archived=0
    JOIN customer_ledger_entries l ON l.customer_id=b.customer_id
    JOIN utang_transactions u ON u.id=l.utang_transaction_id
    WHERE l.entry_type='UTANG' AND u.status='POSTED'
    ORDER BY l.customer_id, l.occurred_at DESC, l.id DESC
  ''');
  final result = <int, UtangAge>{};
  int? current;
  var remaining = 0;
  for (final row in rows) {
    final id = row['customer_id'] as int;
    final balance = row['balance'] as int;
    if (id != current) {
      current = id;
      remaining = balance;
    }
    if (remaining <= 0) continue;
    remaining -= row['amount_change_centavos'] as int;
    final existing = row['is_existing_balance'] == 1;
    // An unpaid opening balance may predate every known purchase.
    if (existing || remaining <= 0 && result[id] == null) {
      result[id] = UtangAge(
        balance, DateTime.parse(row['occurred_at'] as String), existing,
      );
    }
  }
  return result;
}
