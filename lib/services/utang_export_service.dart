import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:sqflite/sqflite.dart';

import '../core/formatters/number_format.dart';
import 'app_refresh_controller.dart';

enum UtangExportKind { summary, detailed, individual }

class UtangExportSnapshot {
  const UtangExportSnapshot(
    this.store,
    this.at,
    this.customers,
    this.ledger,
    this.items,
    this.fingerprint,
  );
  final String store, fingerprint;
  final DateTime at;
  final List<Map<String, Object?>> customers, ledger, items;
  int get outstanding =>
      customers.fold(0, (sum, c) => sum + (c['balance'] as int));
  int get owing => customers.where((c) => (c['balance'] as int) > 0).length;
}

/// Export reads never alter financial records. Only export metadata is written.
class UtangExportService {
  const UtangExportService(this.db, {required this.actorRole});
  final Database db;
  final String? actorRole;
  void authorize() {
    if (actorRole != 'OWNER') throw StateError('Owner permission required.');
  }

  Future<UtangExportSnapshot> snapshot() async {
    authorize();
    return db.transaction((tx) async {
      final customers = await tx.rawQuery(
        '''SELECT c.id,c.full_name,c.is_archived,
        COALESCE(SUM(l.amount_change_centavos),0) balance FROM customers c
        LEFT JOIN customer_ledger_entries l ON l.customer_id=c.id
        GROUP BY c.id ORDER BY c.full_name COLLATE NOCASE,c.id''',
      );
      final ledger = await tx.rawQuery('''SELECT l.*,u.is_existing_balance,
        COALESCE(p.payment_method_display,p.payment_method) payment_method,
        u.status utang_status,p.status payment_status,u.notes utang_note,
        (SELECT reason FROM transaction_corrections tc
          WHERE tc.entity_type=CASE WHEN l.payment_id IS NULL THEN 'UTANG' ELSE 'PAYMENT' END
          AND COALESCE(l.payment_id,l.utang_transaction_id) IN
            (tc.original_entity_id,tc.replacement_entity_id)) correction_reason,
        (SELECT CASE WHEN tc.original_entity_id=COALESCE(l.payment_id,l.utang_transaction_id)
          THEN 'original' ELSE 'replacement' END FROM transaction_corrections tc
          WHERE tc.entity_type=CASE WHEN l.payment_id IS NULL THEN 'UTANG' ELSE 'PAYMENT' END
          AND COALESCE(l.payment_id,l.utang_transaction_id) IN
            (tc.original_entity_id,tc.replacement_entity_id)) correction_role
        FROM customer_ledger_entries l
        LEFT JOIN utang_transactions u ON u.id=l.utang_transaction_id
        LEFT JOIN utang_payments p ON p.id=l.payment_id
        ORDER BY l.occurred_at,l.id''');
      final items = await tx.query(
        'all_utang_transaction_items',
        orderBy: 'id',
      );
      final settings = await tx.query(
        'app_settings',
        where: 'key=?',
        whereArgs: ['store_name'],
      );
      final store = settings.isEmpty
          ? 'My Tindahan'
          : settings.single['value'] as String;
      final fingerprint = sha256
          .convert(utf8.encode(jsonEncode([store, customers, ledger, items])))
          .toString();
      return UtangExportSnapshot(
        store,
        DateTime.now().toUtc(),
        customers,
        ledger,
        items,
        fingerprint,
      );
    });
  }

  Future<Map<String, dynamic>?> lastExport() async {
    authorize();
    final rows = await db.query(
      'app_settings',
      where: 'key=?',
      whereArgs: ['utang_pdf_last_export'],
    );
    if (rows.isEmpty) return null;
    try {
      return jsonDecode(rows.single['value'] as String) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  Future<void> recordExport(
    UtangExportSnapshot snapshot,
    UtangExportKind kind,
    bool allCustomers,
    String method,
  ) async {
    authorize();
    if (kind == UtangExportKind.individual) return;
    await db.insert('app_settings', {
      'key': 'utang_pdf_last_export',
      'value': jsonEncode({
        'at': DateTime.now().toUtc().toIso8601String(),
        'snapshotAt': snapshot.at.toIso8601String(),
        'fingerprint': snapshot.fingerprint,
        'kind': kind.name,
        'allCustomers': allCustomers,
        'method': method,
      }),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    AppRefreshController.instance.dataChanged();
  }

  Future<UtangPdf> generate(
    UtangExportSnapshot snapshot,
    UtangExportKind kind, {
    bool allCustomers = false,
    int? customerId,
  }) async {
    authorize();
    final font = await rootBundle.load(
      'assets/fonts/Inter-VariableFont_opsz,wght.ttf',
    );
    return compute(_renderUtangPdf, (
      snapshot: snapshot,
      kind: kind,
      allCustomers: allCustomers,
      customerId: customerId,
      font: font.buffer.asUint8List(font.offsetInBytes, font.lengthInBytes),
    ));
  }
}

String exportDate(DateTime date, {String separator = ' · '}) {
  final d = date.toLocal();
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  final hour = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '${months[d.month - 1]} ${d.day}, ${d.year}$separator'
      '$hour:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'AM' : 'PM'}';
}

typedef _PdfRequest = ({
  UtangExportSnapshot snapshot,
  UtangExportKind kind,
  bool allCustomers,
  int? customerId,
  Uint8List font,
});

typedef UtangPdf = ({Uint8List bytes, int pageCount});

Future<UtangPdf> _renderUtangPdf(_PdfRequest request) async {
  final s = request.snapshot;
  final selected = s.customers
      .where(
        (c) => request.kind == UtangExportKind.individual
            ? c['id'] == request.customerId
            : request.kind == UtangExportKind.detailed &&
                      request.allCustomers ||
                  (c['balance'] as int) > 0,
      )
      .toList();
  final title = switch (request.kind) {
    UtangExportKind.summary => 'Outstanding UTANG Summary',
    UtangExportKind.detailed => 'Detailed UTANG Report',
    UtangExportKind.individual => 'Individual UTANG Statement',
  };
  final font = pw.Font.ttf(ByteData.sublistView(request.font));
  final document = pw.Document(
    title: title,
    author: s.store,
    theme: pw.ThemeData.withFont(base: font, bold: font),
  );
  pw.Widget text(String value, {double size = 10}) =>
      pw.Text(value, style: pw.TextStyle(fontSize: size));
  String name(Map<String, Object?> c) =>
      '${c['full_name']}${c['is_archived'] == 1 ? ' (Archived)' : ''}';
  // Bound individual row height while preserving every character of long names.
  List<List<String>> splitRows(List<List<String>> rows) {
    final result = <List<String>>[];
    for (final row in rows) {
      final cells = row.map((cell) {
        final runes = cell.runes.toList();
        return [
          for (var start = 0; start < runes.length; start += 100)
            String.fromCharCodes(
              runes.sublist(start, (start + 100).clamp(0, runes.length)),
            ),
        ];
      }).toList();
      final count = cells.fold<int>(
        1,
        (n, cell) => cell.length > n ? cell.length : n,
      );
      for (var line = 0; line < count; line++) {
        result.add([
          for (final cell in cells) line < cell.length ? cell[line] : '',
        ]);
      }
    }
    return result;
  }

  pw.Widget table(List<String> headers, List<List<String>> rows) =>
      pw.TableHelper.fromTextArray(
        headers: headers,
        data: splitRows(rows),
        headerStyle: pw.TextStyle(font: font, fontSize: 10),
        cellStyle: pw.TextStyle(font: font, fontSize: 10),
        cellPadding: const pw.EdgeInsets.all(5),
        headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
      );
  final body = <pw.Widget>[
    text(title, size: 18),
    pw.SizedBox(height: 8),
    text(
      request.kind == UtangExportKind.individual
          ? 'Complete recorded account history'
          : request.kind == UtangExportKind.detailed && request.allCustomers
          ? 'All customers, including settled and archived accounts'
          : 'Customers with outstanding balances, including archived accounts',
    ),
    pw.SizedBox(height: 12),
  ];
  if (request.kind == UtangExportKind.summary) {
    body.add(
      table(
        ['Customer', 'Outstanding balance'],
        selected
            .map((c) => [name(c), standardMoney(c['balance'] as int)])
            .toList(),
      ),
    );
  } else {
    final entries = <int, List<Map<String, Object?>>>{};
    final items = <int, List<Map<String, Object?>>>{};
    for (final row in s.ledger) {
      entries.putIfAbsent(row['customer_id'] as int, () => []).add(row);
    }
    for (final row in s.items) {
      items.putIfAbsent(row['utang_transaction_id'] as int, () => []).add(row);
    }
    for (final c in selected) {
      body.addAll([pw.SizedBox(height: 14), text(name(c), size: 14)]);
      var balance = 0;
      final rows = <List<String>>[];
      for (final e in entries[c['id']] ?? <Map<String, Object?>>[]) {
        final amount = e['amount_change_centavos'] as int;
        balance += amount;
        final type = e['entry_type'];
        var label = switch (type) {
          'UTANG' =>
            e['is_existing_balance'] == 1 ? 'Existing UTANG' : 'UTANG purchase',
          'PAYMENT' =>
            '${switch (e['payment_method']) {
              'GCASH' => 'GCash',
              'MAYA' => 'Maya',
              _ => 'Cash',
            }} payment',
          'UTANG_REVERSAL' => 'UTANG reversal',
          'PAYMENT_REVERSAL' => 'Payment reversal',
          _ => '$type',
        };
        final productDescriptions = <String>[];
        if (type == 'UTANG') {
          for (final item
              in items[e['utang_transaction_id']] ?? <Map<String, Object?>>[]) {
            final quantity =
                (item['selling_quantity_value'] as int?) ??
                item['quantity'] as int;
            final scale = (item['selling_quantity_scale'] as int?) ?? 1;
            final price =
                (item['selling_unit_price_centavos'] as int?) ??
                item['unit_price_centavos'] as int;
            productDescriptions.add(
              '${item['product_name_snapshot']}\n${standardNumber(quantity / scale)} ${item['selling_option_name_snapshot'] ?? 'Piece'} × ${standardMoney(price)}',
            );
          }
        }
        if (productDescriptions.isNotEmpty) {
          label = productDescriptions.join('\n\n');
        }
        final note = (e['utang_note'] as String?)?.trim();
        if (note != null && note.isNotEmpty) label += '\nNote: $note';
        final correctionReason = (e['correction_reason'] as String?)?.trim();
        if (correctionReason != null && correctionReason.isNotEmpty) {
          final role = e['correction_role'] == 'original'
              ? 'Original entry'
              : 'Replacement entry';
          label += '\n$role in a correction\nReason: $correctionReason';
        }
        if ((type == 'UTANG' && e['utang_status'] == 'REVERSED') ||
            (type == 'PAYMENT' && e['payment_status'] == 'REVERSED')) {
          label += '\nLater reversed';
        }
        rows.add([
          exportDate(
            DateTime.parse(e['occurred_at'] as String),
            separator: '\n',
          ),
          label,
          standardMoney(amount),
          standardMoney(balance),
        ]);
      }
      if (balance != c['balance']) {
        throw StateError('Account balance mismatch.');
      }
      body.add(
        table(['Date', 'Transaction / item', 'Amount', 'Balance'], rows),
      );
      body.add(text('Current outstanding balance: ${standardMoney(balance)}'));
    }
  }
  final total = selected.fold<int>(0, (sum, c) => sum + (c['balance'] as int));
  body.addAll([
    pw.SizedBox(height: 16),
    if (selected.isEmpty) text('No accounts match this report.'),
    text(
      'Customers with outstanding balances: ${selected.where((c) => (c['balance'] as int) > 0).length}',
    ),
    text('Total outstanding UTANG: ${standardMoney(total)}', size: 13),
    pw.SizedBox(height: 10),
    text(
      'Confidential customer financial information. Keep a copy outside your device. PDF statements cannot restore the application database.',
      size: 9,
    ),
  ]);
  document.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(32),
      // Scale the debug pagination guard with content, without a fixed report limit.
      maxPages:
          (s.ledger.length + s.items.length + s.customers.length + 1) * 20,
      header: (_) => pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 12),
        child: text(
          '${s.store}\nGenerated on ${exportDate(s.at, separator: ' at ')}',
          size: 9,
        ),
      ),
      footer: (context) => pw.Align(
        alignment: pw.Alignment.centerRight,
        child: text(
          'Page ${context.pageNumber} of ${context.pagesCount}',
          size: 9,
        ),
      ),
      build: (_) => body,
    ),
  );
  final bytes = await document.save();
  return (bytes: bytes, pageCount: document.document.pdfPageList.pages.length);
}
