import 'package:sqflite/sqflite.dart';
import '../models/customer.dart';

enum DebtBand {
  recent('0–7 days'),
  follow('8–30 days'),
  late('31–60 days'),
  urgent('61+ days'),
  unknown('Date unknown'),
  settled('Fully paid');

  const DebtBand(this.label);
  final String label;

  static String duration(int days) => days == 1 ? '1 day' : '$days days';

  static DebtBand fromDays(int? days) => switch (days) {
    null => unknown,
    <= 7 => recent,
    <= 30 => follow,
    <= 60 => late,
    _ => urgent,
  };
}

class DebtBreakdown {
  final remaining = <int, int>{};
  final totals = <DebtBand, int>{};
  final now = DateTime.now();

  DebtBreakdown(CustomerDetails details) {
    final reversed = details.ledger
        .where((e) => e.type == 'UTANG_REVERSAL')
        .map((e) => e.utangTransactionId).whereType<int>().toSet();
    final charges = details.ledger.where((e) =>
        e.type == 'UTANG' && !reversed.contains(e.utangTransactionId)).toList()
      ..sort((a, b) {
        final order = (b.originalDebtDate ?? b.occurredAt)
            .compareTo(a.originalDebtDate ?? a.occurredAt);
        return order == 0 ? b.id.compareTo(a.id) : order;
      });
    var left = details.customer.balanceCentavos;
    for (final entry in charges) {
      final due = left.clamp(0, entry.amountCentavos).toInt();
      remaining[entry.id] = due;
      left -= due;
      if (due > 0) {
        final band = DebtBand.fromDays(days(entry));
        totals[band] = (totals[band] ?? 0) + due;
      }
    }
  }

  int? days(CustomerLedgerEntry entry) =>
      UtangAge(entry.amountCentavos, entry.originalDebtDate ?? entry.occurredAt,
          entry.isExistingBalance && entry.originalDebtDate == null).daysAt(now);
}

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

class AccountAges {
  AccountAges(this.balance);
  final int balance;
  final charges = <UtangAge>[];

  UtangAge? matching(DebtBand? filter, DateTime now) {
    UtangAge? oldest;
    var total = 0;
    for (final charge in charges) {
      if (filter != null && DebtBand.fromDays(charge.daysAt(now)) != filter) continue;
      total += charge.balance;
      if (oldest == null ||
          (charge.isExisting && !oldest.isExisting) ||
          (charge.isExisting == oldest.isExisting && charge.recordedAt.isBefore(oldest.recordedAt))) {
        oldest = charge;
      }
    }
    return oldest == null ? null : UtangAge(total, oldest.recordedAt, oldest.isExisting);
  }
}

Future<Map<int, AccountAges>> loadUtangAges(Database db) async {
  // FIFO leaves the newest charges outstanding. Walk backwards until
  // their sum covers the ledger balance, including any partial charge.
  // The net ledger includes payment reversals. Only live charges can
  // remain unpaid, so a corrected sale contributes its replacement once.
  final rows = (await db.rawQuery('''
    WITH balances AS (
      SELECT customer_id, SUM(amount_change_centavos) AS balance
      FROM customer_ledger_entries GROUP BY customer_id
      HAVING SUM(amount_change_centavos) > 0
    )
    SELECT l.id, l.customer_id, b.balance, l.amount_change_centavos,
           l.occurred_at, u.is_existing_balance,
           (SELECT value FROM app_settings WHERE key='utang_original_date_' || u.id) original_date
    FROM balances b
    JOIN customers c ON c.id=b.customer_id AND c.is_archived=0
    JOIN customer_ledger_entries l ON l.customer_id=b.customer_id
    JOIN utang_transactions u ON u.id=l.utang_transaction_id
    WHERE l.entry_type='UTANG' AND u.status='POSTED'
  ''')).map((row) {
    // Original dates are local calendar days. Ledger timestamps are UTC.
    final original = DateTime.tryParse(row['original_date'] as String? ?? '');
    return (
      id: row['customer_id'] as int,
      ledgerId: row['id'] as int,
      balance: row['balance'] as int,
      amount: row['amount_change_centavos'] as int,
      unknown: row['is_existing_balance'] == 1 && original == null,
      date: original ?? DateTime.parse(row['occurred_at'] as String),
    );
  }).toList()
    ..sort((a, b) {
      final customer = a.id.compareTo(b.id);
      if (customer != 0) return customer;
      final order = b.date.compareTo(a.date);
      return order == 0 ? b.ledgerId.compareTo(a.ledgerId) : order;
    });
  final result = <int, AccountAges>{};
  int? current;
  var remaining = 0;
  for (final row in rows) {
    if (row.id != current) {
      current = row.id;
      remaining = row.balance;
    }
    if (remaining <= 0) continue;
    final due = remaining.clamp(0, row.amount).toInt();
    remaining -= due;
    result.putIfAbsent(row.id, () => AccountAges(row.balance)).charges.add(
      UtangAge(due, row.date, row.unknown),
    );
  }
  return result;
}
