import 'dart:convert';

import 'package:sqflite/sqflite.dart';

class IntegrityResult {
  const IntegrityResult(this.sections);
  final List<IntegritySection> sections;
  List<String> get problems => sections.expand((x) => x.problems).toList();
  bool get healthy => problems.isEmpty;
}

class IntegritySection {
  const IntegritySection(this.name, this.problems);
  final String name;
  final List<String> problems;
  bool get healthy => problems.isEmpty;
}

String _affected(int count, String description) =>
    '$description ($count affected).';

class DataIntegrityService {
  const DataIntegrityService(this.db);
  final Database db;
  // Keep check metadata outside the store database.
  static final _completed = Expando<DateTime>();
  DateTime? get lastChecked => _completed[db];

  Future<IntegrityResult> check() async {
    final result = await db.transaction(_scan, exclusive: false);
    _completed[db] = DateTime.now();
    return result;
  }

  Future<IntegrityResult> _scan(DatabaseExecutor db) async {
    final database = <String>[],
        inventory = <String>[],
        utangIssues = <String>[],
        consignmentIssues = <String>[],
        transactions = <String>[];
    final expenseIssues = <String>[];
    final paymentIssues = <String>[];
    final mayaIssues = <String>[];
    final loanIssues = <String>[];
    final closingIssues = <String>[];
    final supplierIssues = <String>[];
    final brandIssues = <String>[];
    const requiredTables = [
      'customers',
      'consignor_remittances',
      'consignment_allocation_reversals',
      'products',
      'inventory_movements',
      'cash_sales',
      'cash_sale_items',
      'quick_sale_items',
      'quick_draft_items',
      'utang_transactions',
      'utang_transaction_items',
      'utang_payments',
      'customer_ledger_entries',
      'consignment_batches',
      'consignment_allocations',
      'consignor_ledger_entries',
      'transaction_reversals',
      'transaction_corrections',
      'expense_categories',
      'expenses',
      'expense_reversals',
      'expense_corrections',
      'sale_payments',
      'expense_payments',
      'gcash_ledger_entries',
      'gcash_service_transactions',
      'maya_ledger_entries',
      'maya_service_transactions',
      'loan_lenders',
      'loans',
      'loan_payments',
      'daily_closing_snapshots',
      'supplier_contacts',
      'inventory_groups',
      'product_inventory_groups',
      'brand_sale_attributions',
    ];
    final tables = (await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type='table'",
    )).map((x) => x['name']).toSet();
    final missing = requiredTables.where((x) => !tables.contains(x)).toList();
    if (missing.isNotEmpty) {
      database.add(
        'Some required store records are missing — ${missing.join(', ')}. Remaining checks skipped.',
      );
      return IntegrityResult([IntegritySection('Database', database)]);
    }
    final structure = await db.rawQuery('PRAGMA integrity_check');
    if (structure.length != 1 || structure.single.values.first != 'ok') {
      database.add(
        'SQLite reported a storage problem. Remaining checks skipped.',
      );
      return IntegrityResult([IntegritySection('Database', database)]);
    }
    final fk = await db.rawQuery('PRAGMA foreign_key_check');
    if (fk.isNotEmpty) {
      database.add(_affected(fk.length, 'Broken links between store records'));
    }
    final stock = await db.rawQuery(
      '''SELECT p.id, p.name FROM products p WHERE p.current_quantity<>COALESCE((SELECT SUM(quantity_change) FROM inventory_movements m WHERE m.product_id=p.id),0)''',
    );
    if (stock.isNotEmpty) {
      inventory.add(
        _affected(
          stock.length,
          'Products whose stock totals do not match their history — ${stock.take(5).map((r) => r['name']).join(', ')}',
        ),
      );
    }
    final cash = await db.rawQuery(
      '''SELECT s.id FROM cash_sales s WHERE s.total_centavos<>COALESCE((SELECT SUM(line_total_centavos) FROM all_cash_sale_items i WHERE i.cash_sale_id=s.id),0)''',
    );
    if (cash.isNotEmpty) {
      transactions.add(
        _affected(
          cash.length,
          'Cash sales whose totals do not match their items',
        ),
      );
    }
    final utang = await db.rawQuery(
      '''SELECT u.id FROM utang_transactions u WHERE COALESCE(u.is_existing_balance,0)=0 AND u.total_centavos<>COALESCE((SELECT SUM(line_total_centavos) FROM all_utang_transaction_items i WHERE i.utang_transaction_id=u.id),0)''',
    );
    if (utang.isNotEmpty) {
      transactions.add(
        _affected(
          utang.length,
          'UTANG sales whose totals do not match their items',
        ),
      );
    }
    // Check the signed amounts and owners independently for every source.
    // Existing balances have a customer ledger entry but no product lines.
    for (final (table, link, kind, amount, sign) in const [
      (
        'utang_transactions',
        'utang_transaction_id',
        'UTANG',
        'total_centavos',
        1,
      ),
      ('utang_payments', 'payment_id', 'PAYMENT', 'amount_centavos', -1),
    ]) {
      final invalid = await db.rawQuery('''SELECT t.id
        FROM $table t LEFT JOIN customer_ledger_entries l ON l.$link=t.id
        GROUP BY t.id HAVING
          COUNT(l.id) <> CASE WHEN t.status='REVERSED' THEN 2 ELSE 1 END
          OR SUM(CASE WHEN l.customer_id=t.customer_id AND l.entry_type='$kind'
             AND l.amount_change_centavos=$sign*t.$amount THEN 1 ELSE 0 END)<>1
          OR SUM(CASE WHEN l.customer_id=t.customer_id AND l.entry_type='${kind}_REVERSAL'
             AND l.amount_change_centavos=-($sign*t.$amount) THEN 1 ELSE 0 END)
             <> CASE WHEN t.status='REVERSED' THEN 1 ELSE 0 END''');
      if (invalid.isNotEmpty) {
        utangIssues.add(
          _affected(
            invalid.length,
            '$kind entries differ from the customer ledger — IDs ${invalid.take(5).map((r) => r['id']).join(', ')}',
          ),
        );
      }
    }
    final references = <String>[];
    const sources = [
      'cash_sales',
      'utang_transactions',
      'transaction_reversals',
      'transaction_corrections',
      'gcash_service_transactions',
      'maya_service_transactions',
      'gcash_ledger_entries',
      'maya_ledger_entries',
      'loans',
      'loan_payments',
    ];
    final union = sources
        .map(
          (table) =>
              "SELECT upper(trim(reference)) ref FROM $table WHERE trim(reference)<>''",
        )
        .join(' UNION ALL ');
    final duplicates = await db.rawQuery(
      'SELECT ref FROM ($union) GROUP BY ref HAVING COUNT(*)>1',
    );
    if (duplicates.isNotEmpty) {
      references.add(
        _affected(
          duplicates.length,
          "Repeated transaction references — ${duplicates.take(5).map((r) => r['ref']).join(', ')}",
        ),
      );
    }
    final negative = await db.rawQuery(
      '''SELECT customer_id FROM customer_ledger_entries GROUP BY customer_id HAVING SUM(amount_change_centavos)<0''',
    );
    if (negative.isNotEmpty) {
      utangIssues.add(
        _affected(negative.length, 'Customer balances below zero'),
      );
    }
    final badUtangLinks = await db.rawQuery(
      """SELECT id FROM customer_ledger_entries WHERE
      (entry_type IN('UTANG','UTANG_REVERSAL') AND utang_transaction_id IS NULL) OR
      (entry_type IN('PAYMENT','PAYMENT_REVERSAL') AND payment_id IS NULL)""",
    );
    if (badUtangLinks.isNotEmpty) {
      utangIssues.add(
        _affected(
          badUtangLinks.length,
          'Customer entries missing sale or payment details',
        ),
      );
    }
    final consignment = await db.rawQuery(
      '''SELECT b.id FROM consignment_batches b WHERE b.units_allocated<0 OR b.units_returned<0 OR b.units_allocated+b.units_returned>b.units_received''',
    );
    if (consignment.isNotEmpty) {
      consignmentIssues.add(
        _affected(
          consignment.length,
          'Supplier deliveries with stock totals that do not match',
        ),
      );
    }
    final missingSupplierLedger = await db.rawQuery(
      '''SELECT a.id FROM consignment_allocations a
      WHERE COALESCE(a.actual_payable_centavos,a.payable_centavos)>0 AND NOT EXISTS(SELECT 1 FROM consignor_ledger_entries l WHERE l.allocation_id=a.id)''',
    );
    if (missingSupplierLedger.isNotEmpty) {
      consignmentIssues.add(
        _affected(
          missingSupplierLedger.length,
          'Consignment sales missing supplier amount records',
        ),
      );
    }
    final incorrectSupplierLedger = await db.rawQuery(
      '''SELECT a.id FROM consignment_allocations a
      JOIN consignor_ledger_entries l ON l.allocation_id=a.id
      JOIN consignment_batches b ON b.id=a.batch_id
      WHERE l.consignor_id<>b.consignor_id OR l.amount_change_centavos<>COALESCE(a.actual_payable_centavos,a.payable_centavos)''',
    );
    if (incorrectSupplierLedger.isNotEmpty) {
      consignmentIssues.add(
        _affected(
          incorrectSupplierLedger.length,
          'Supplier amounts that do not match consignment sales',
        ),
      );
    }
    final invalidRemittance = await db.rawQuery('''SELECT consignor_id FROM (
        SELECT consignor_id,amount_change_centavos FROM consignor_ledger_entries
        UNION ALL SELECT consignor_id,payable_change_centavos FROM consignment_allocation_reversals
      ) GROUP BY consignor_id HAVING SUM(amount_change_centavos)<0''');
    if (invalidRemittance.isNotEmpty) {
      consignmentIssues.add(
        _affected(invalidRemittance.length, 'Supplier balances below zero'),
      );
    }
    final supplierErrors = await db.rawQuery('''
      SELECT p.id FROM consignor_remittances p LEFT JOIN consignor_ledger_entries l ON l.remittance_id=p.id
      WHERE l.id IS NULL OR l.consignor_id<>p.consignor_id OR l.amount_change_centavos<>-p.amount_centavos
      UNION ALL
      SELECT r.id FROM consignment_allocation_reversals r JOIN consignment_allocations a ON a.id=r.allocation_id
      JOIN consignment_batches b ON b.id=a.batch_id WHERE b.consignor_id<>r.consignor_id
        OR r.payable_change_centavos<>-COALESCE(a.actual_payable_centavos,a.payable_centavos)
    ''');
    if (supplierErrors.isNotEmpty) {
      consignmentIssues.add(
        _affected(
          supplierErrors.length,
          'Supplier payments or reversals with incorrect ledger amounts',
        ),
      );
    }
    if (tables.contains('expenses')) {
      final badExpenses = await db.rawQuery(
        '''SELECT e.id FROM expenses e
        LEFT JOIN expense_categories c ON c.id=e.category_id
        WHERE c.id IS NULL OR e.amount_centavos<=0 OR trim(e.category_name_snapshot)='' ''',
      );
      if (badExpenses.isNotEmpty) {
        expenseIssues.add(
          _affected(
            badExpenses.length,
            'Expenses with missing or invalid details',
          ),
        );
      }
      final badLinks = await db.rawQuery(
        '''SELECT e.id FROM expenses e WHERE
        (e.status='CORRECTED' AND NOT EXISTS(SELECT 1 FROM expense_corrections c WHERE c.original_expense_id=e.id)) OR
        (e.status='REVERSED' AND NOT EXISTS(SELECT 1 FROM expense_reversals r WHERE r.expense_id=e.id)) OR
        (e.status='POSTED' AND EXISTS(SELECT 1 FROM expense_reversals r WHERE r.expense_id=e.id))''',
      );
      if (badLinks.isNotEmpty) {
        expenseIssues.add(
          _affected(
            badLinks.length,
            'Expenses with inconsistent cancellation details',
          ),
        );
      }
    }
    if (tables.contains('sale_payments')) {
      final missingSalePayments = await db.rawQuery('''SELECT s.id FROM cash_sales s LEFT JOIN sale_payments p ON p.cash_sale_id=s.id
        WHERE p.id IS NULL OR p.amount_centavos<>s.total_centavos''');
      final missingExpensePayments = await db.rawQuery('''SELECT e.id FROM expenses e LEFT JOIN expense_payments p ON p.expense_id=e.id
        WHERE p.id IS NULL OR p.amount_centavos<>e.amount_centavos''');
      if (missingSalePayments.isNotEmpty || missingExpensePayments.isNotEmpty) {
        paymentIssues.add(
          _affected(
            missingSalePayments.length + missingExpensePayments.length,
            'Sales or expenses with missing or inconsistent payment details',
          ),
        );
      }
    }
    final gcashIssues = <String>[];
    for (final (wallet, issues, serviceLink, change) in [
      (
        'gcash',
        gcashIssues,
        'gcash_service_transaction_id',
        'gcash_change_centavos',
      ),
      (
        'maya',
        mayaIssues,
        'wallet_service_transaction_id',
        'wallet_change_centavos',
      ),
    ]) {
      final ledger = '${wallet}_ledger_entries';
      final label = wallet == 'maya' ? 'Maya' : 'GCash';
      // Only internal identifiers are interpolated. A reversal links back to
      // the original entry and must cancel its signed amount exactly once.
      final mismatches = await db.rawQuery(
        '''
        WITH sources(kind, source, method, amount, cancelled) AS (
          SELECT 'sale',p.cash_sale_id,COALESCE(p.payment_method_display,p.payment_method),p.amount_centavos,s.status='REVERSED'
          FROM sale_payments p JOIN cash_sales s ON s.id=p.cash_sale_id
          UNION ALL SELECT 'expense',p.expense_id,COALESCE(p.payment_method_display,p.payment_method),-p.amount_centavos,e.status IN ('REVERSED','CORRECTED')
          FROM expense_payments p JOIN expenses e ON e.id=p.expense_id
          UNION ALL SELECT 'payment',id,COALESCE(payment_method_display,payment_method),amount_centavos,status='REVERSED' FROM utang_payments
          UNION ALL SELECT 'remittance',id,COALESCE(payment_method_display,payment_method),-amount_centavos,0 FROM consignor_remittances
        ), entries AS (
          SELECT id, CASE WHEN cash_sale_id IS NOT NULL THEN 'sale'
            WHEN expense_id IS NOT NULL THEN 'expense'
            WHEN utang_payment_id IS NOT NULL THEN 'payment' ELSE 'remittance' END kind,
            COALESCE(cash_sale_id,expense_id,utang_payment_id,consignor_remittance_id) source,
            amount_change_centavos amount FROM $ledger
        )
        SELECT s.kind,s.source FROM sources s
        LEFT JOIN entries g ON g.kind=s.kind AND g.source=s.source
        LEFT JOIN $ledger r ON r.reversal_of_entry_id=g.id
        GROUP BY s.kind,s.source
        HAVING CASE WHEN s.method=? THEN COUNT(g.id)<>1 OR MAX(g.amount)<>s.amount
          OR COUNT(r.id)<>s.cancelled ELSE COUNT(g.id)<>0 END
      ''',
        [wallet.toUpperCase()],
      );
      if (mismatches.isNotEmpty) {
        issues.add(
          _affected(
            mismatches.length,
            "$label balance changes that do not match payments — ${mismatches.take(5).map((r) => "${r['kind']} #${r['source']}").join(', ')}",
          ),
        );
      }
      final reversed = await db.rawQuery('''SELECT r.id FROM $ledger r
        JOIN $ledger original ON original.id=r.reversal_of_entry_id
        WHERE r.amount_change_centavos<>-original.amount_change_centavos''');
      if (reversed.isNotEmpty) {
        issues.add(
          _affected(
            reversed.length,
            'Cancelled $label entries with incorrect balance changes',
          ),
        );
      }
      final services = await db.rawQuery(
        '''SELECT s.id FROM ${wallet}_service_transactions s
        WHERE 1<>(SELECT COUNT(*) FROM $ledger l
          WHERE l.$serviceLink=s.id
            AND l.amount_change_centavos=s.$change)
        OR s.customer_total_centavos<>s.principal_centavos+s.fee_centavos
        OR s.$change<>(CASE WHEN s.status='REVERSAL' THEN -1 ELSE 1 END)*
          (CASE WHEN s.service_type='CASH_IN'
            THEN -(s.principal_centavos-CASE WHEN s.fee_option='DEDUCTED' THEN s.fee_centavos ELSE 0 END)
            ELSE s.principal_centavos+CASE WHEN s.fee_option='ADDED' THEN s.fee_centavos ELSE 0 END END)
        OR s.physical_cash_change_centavos<>(CASE WHEN s.status='REVERSAL' THEN -1 ELSE 1 END)*
          (CASE WHEN s.service_type='CASH_IN'
            THEN s.principal_centavos+CASE WHEN s.fee_option='ADDED' THEN s.fee_centavos ELSE 0 END
            ELSE -(s.principal_centavos-CASE WHEN s.fee_option='DEDUCTED' THEN s.fee_centavos ELSE 0 END) END)
        OR (s.status='REVERSAL' AND NOT EXISTS(
          SELECT 1 FROM ${wallet}_service_transactions original
          WHERE original.id=s.reversal_of_service_id AND original.status='POSTED'
            AND original.service_type=s.service_type
            AND original.principal_centavos=s.principal_centavos
            AND original.fee_centavos=s.fee_centavos
            AND original.fee_option=s.fee_option))''',
      );
      if (services.isNotEmpty) {
        issues.add(
          _affected(
            services.length,
            '$label services with incomplete balance records',
          ),
        );
      }
    }
    if (tables.contains('loans') && tables.contains('loan_payments')) {
      final balances = await db.rawQuery(
        '''SELECT l.id FROM loans l
        LEFT JOIN loan_payments p ON p.loan_id=l.id AND p.status='POSTED'
        GROUP BY l.id
        HAVING SUM(COALESCE(p.amount_centavos,0))>l.agreed_repayment_centavos
          OR (l.status='COMPLETED' AND SUM(COALESCE(p.amount_centavos,0))<>l.agreed_repayment_centavos)
          OR (l.status='ACTIVE' AND SUM(COALESCE(p.amount_centavos,0))>=l.agreed_repayment_centavos)''',
      );
      if (balances.isNotEmpty) {
        loanIssues.add(
          _affected(
            balances.length,
            'Loans whose balance does not match their payments',
          ),
        );
      }
      final reversals = await db.rawQuery('''SELECT id FROM loan_payments
        WHERE (status='REVERSED' AND (reversed_at IS NULL OR length(trim(COALESCE(reversal_reason,'')))=0))
          OR (status='POSTED' AND reversed_at IS NOT NULL)''');
      if (reversals.isNotEmpty) {
        loanIssues.add(
          _affected(
            reversals.length,
            'Loan payments with inconsistent cancellation details',
          ),
        );
      }
    }
    if (tables.contains('daily_closing_snapshots')) {
      final rows = await db.query('daily_closing_snapshots');
      var invalid = 0;
      for (final row in rows) {
        try {
          final summary = jsonDecode(row['summary_json'] as String);
          if (summary is! Map<String, dynamic> ||
              summary['cashSales'] is! num ||
              summary['gcashSales'] is! num ||
              summary['topProducts'] is! List ||
              DateTime.tryParse(row['closing_date'] as String) == null ||
              DateTime.tryParse(row['closed_at'] as String) == null) {
            invalid++;
          }
        } catch (_) {
          invalid++;
        }
      }
      if (invalid > 0) {
        closingIssues.add(
          _affected(invalid, 'Saved daily closings that cannot be opened'),
        );
      }
    }
    if (tables.contains('supplier_contacts')) {
      final invalid = await db.rawQuery('''SELECT id FROM supplier_contacts
        WHERE (is_archived=1 AND archived_at IS NULL)
          OR (is_archived=0 AND archived_at IS NOT NULL)''');
      if (invalid.isNotEmpty) {
        supplierIssues.add(
          _affected(
            invalid.length,
            'Supplier records with inconsistent active status',
          ),
        );
      }
    }
    if (tables.contains('brand_sale_attributions') &&
        tables.contains('product_inventory_groups')) {
      final invalid = await db.rawQuery(
        '''SELECT a.id FROM brand_sale_attributions a
        LEFT JOIN cash_sale_items c ON c.id=a.cash_sale_item_id
        LEFT JOIN utang_transaction_items u ON u.id=a.utang_item_id
        LEFT JOIN product_inventory_groups m
          ON m.inventory_group_id=a.inventory_group_id
          AND m.product_id=COALESCE(c.product_id,u.product_id)
        WHERE m.id IS NULL''',
      );
      if (invalid.isNotEmpty) {
        brandIssues.add(
          _affected(
            invalid.length,
            'Sales linked to the wrong brand or product',
          ),
        );
      }
    }
    return IntegrityResult([
      IntegritySection('Database', database),
      IntegritySection('Inventory', inventory),
      IntegritySection('UTANG', utangIssues),
      IntegritySection('Consignment', consignmentIssues),
      IntegritySection('Transactions', transactions),
      IntegritySection('Transaction references', references),
      IntegritySection('Expenses', expenseIssues),
      IntegritySection('Payment Accounts', paymentIssues),
      IntegritySection('GCash', gcashIssues),
      IntegritySection('Maya', mayaIssues),
      IntegritySection('Loans', loanIssues),
      IntegritySection('Daily Closing', closingIssues),
      IntegritySection('Suppliers', supplierIssues),
      IntegritySection('Managed Brands', brandIssues),
    ]);
  }
}
