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
  Future<IntegrityResult> check() async {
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
      'products',
      'inventory_movements',
      'cash_sales',
      'cash_sale_items',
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
      database.add('Some required store records are missing.');
    }
    final fk = await db.rawQuery('PRAGMA foreign_key_check');
    if (fk.isNotEmpty) {
      database.add(_affected(fk.length, 'Broken links between store records'));
    }
    final stock = await db.rawQuery(
      '''SELECT p.name FROM products p WHERE p.current_quantity<>COALESCE((SELECT SUM(quantity_change) FROM inventory_movements m WHERE m.product_id=p.id),0)''',
    );
    if (stock.isNotEmpty) {
      inventory.add(
        _affected(
          stock.length,
          'Products whose stock totals do not match their history',
        ),
      );
    }
    final cash = await db.rawQuery(
      '''SELECT s.id FROM cash_sales s WHERE s.total_centavos<>COALESCE((SELECT SUM(line_total_centavos) FROM cash_sale_items i WHERE i.cash_sale_id=s.id),0)''',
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
      '''SELECT u.id FROM utang_transactions u WHERE u.total_centavos<>COALESCE((SELECT SUM(line_total_centavos) FROM utang_transaction_items i WHERE i.utang_transaction_id=u.id),0)''',
    );
    if (utang.isNotEmpty) {
      transactions.add(
        _affected(
          utang.length,
          'UTANG sales whose totals do not match their items',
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
      WHERE NOT EXISTS(SELECT 1 FROM consignor_ledger_entries l WHERE l.allocation_id=a.id)''',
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
      WHERE l.amount_change_centavos<>COALESCE(a.actual_payable_centavos,a.payable_centavos)''',
    );
    if (incorrectSupplierLedger.isNotEmpty) {
      consignmentIssues.add(
        _affected(
          incorrectSupplierLedger.length,
          'Supplier amounts that do not match consignment sales',
        ),
      );
    }
    final invalidRemittance = await db.rawQuery(
      '''SELECT consignor_id FROM consignor_ledger_entries
      GROUP BY consignor_id HAVING SUM(amount_change_centavos)<0''',
    );
    if (invalidRemittance.isNotEmpty) {
      consignmentIssues.add(
        _affected(invalidRemittance.length, 'Supplier balances below zero'),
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
        WHERE p.id IS NULL''');
      final missingExpensePayments = await db.rawQuery('''SELECT e.id FROM expenses e LEFT JOIN expense_payments p ON p.expense_id=e.id
        WHERE p.id IS NULL''');
      final wrongGCashPostings = await db.rawQuery(
        '''SELECT p.id FROM sale_payments p WHERE p.payment_method='GCASH'
        AND NOT EXISTS(SELECT 1 FROM gcash_ledger_entries g WHERE g.cash_sale_id=p.cash_sale_id)
        UNION ALL SELECT p.id FROM expense_payments p WHERE p.payment_method='GCASH'
        AND NOT EXISTS(SELECT 1 FROM gcash_ledger_entries g WHERE g.expense_id=p.expense_id)
        UNION ALL SELECT p.id FROM utang_payments p WHERE p.payment_method='GCASH'
        AND NOT EXISTS(SELECT 1 FROM gcash_ledger_entries g WHERE g.utang_payment_id=p.id)''',
      );
      if (missingSalePayments.isNotEmpty || missingExpensePayments.isNotEmpty) {
        paymentIssues.add(
          _affected(
            missingSalePayments.length + missingExpensePayments.length,
            'Sales or expenses missing payment details',
          ),
        );
      }
      if (wrongGCashPostings.isNotEmpty) {
        paymentIssues.add(
          _affected(
            wrongGCashPostings.length,
            'GCash balance changes missing for payments',
          ),
        );
      }
      final mismatches = await db.rawQuery(
        '''SELECT 'sale' kind,p.cash_sale_id id FROM sale_payments p
        LEFT JOIN gcash_ledger_entries g ON g.cash_sale_id=p.cash_sale_id
        WHERE (p.payment_method='GCASH' AND (g.id IS NULL OR g.amount_change_centavos<>p.amount_centavos)) OR (p.payment_method='CASH' AND g.id IS NOT NULL)
        UNION ALL SELECT 'expense',p.expense_id FROM expense_payments p
        LEFT JOIN gcash_ledger_entries g ON g.expense_id=p.expense_id
        WHERE (p.payment_method='GCASH' AND (g.id IS NULL OR g.amount_change_centavos<>-p.amount_centavos)) OR (p.payment_method='CASH' AND g.id IS NOT NULL)
        UNION ALL SELECT 'payment',p.id FROM utang_payments p
        LEFT JOIN gcash_ledger_entries g ON g.utang_payment_id=p.id
        WHERE (p.payment_method='GCASH' AND (g.id IS NULL OR g.amount_change_centavos<>p.amount_centavos)) OR (p.payment_method='CASH' AND g.id IS NOT NULL)
        UNION ALL SELECT 'remittance',p.id FROM consignor_remittances p
        LEFT JOIN gcash_ledger_entries g ON g.consignor_remittance_id=p.id
        WHERE (p.payment_method='GCASH' AND (g.id IS NULL OR g.amount_change_centavos<>-p.amount_centavos)) OR (p.payment_method='CASH' AND g.id IS NOT NULL)
        UNION ALL SELECT 'reversal',g.id FROM gcash_ledger_entries g JOIN gcash_ledger_entries original ON original.id=g.reversal_of_entry_id
        WHERE g.amount_change_centavos<>-original.amount_change_centavos''',
      );
      if (mismatches.isNotEmpty) {
        paymentIssues.add(
          _affected(
            mismatches.length,
            'GCash balance changes that do not match payments',
          ),
        );
      }
    }
    if (tables.contains('gcash_service_transactions')) {
      final services = await db.rawQuery(
        '''SELECT s.id FROM gcash_service_transactions s
        WHERE NOT EXISTS(SELECT 1 FROM gcash_ledger_entries g WHERE g.gcash_service_transaction_id=s.id AND g.amount_change_centavos=s.gcash_change_centavos)
        OR s.customer_total_centavos<>s.principal_centavos+s.fee_centavos
        OR s.gcash_change_centavos<>(CASE WHEN s.status='REVERSAL' THEN -1 ELSE 1 END)*(CASE WHEN s.service_type='CASH_IN' THEN -s.principal_centavos ELSE s.principal_centavos END)
        OR s.physical_cash_change_centavos<>(CASE WHEN s.status='REVERSAL' THEN -1 ELSE 1 END)*(CASE WHEN s.service_type='CASH_IN' THEN s.principal_centavos+s.fee_centavos ELSE -s.principal_centavos+s.fee_centavos END)
        OR (s.status='REVERSAL' AND NOT EXISTS(SELECT 1 FROM gcash_service_transactions original WHERE original.id=s.reversal_of_service_id AND original.status='POSTED' AND original.service_type=s.service_type AND original.principal_centavos=s.principal_centavos AND original.fee_centavos=s.fee_centavos))''',
      );
      if (services.isNotEmpty) {
        paymentIssues.add(
          _affected(
            services.length,
            'GCash services with incomplete balance records',
          ),
        );
      }
    }
    if (tables.contains('maya_service_transactions') &&
        tables.contains('maya_ledger_entries')) {
      final services = await db.rawQuery(
        '''SELECT s.id FROM maya_service_transactions s
        WHERE NOT EXISTS(SELECT 1 FROM maya_ledger_entries l
          WHERE l.wallet_service_transaction_id=s.id
            AND l.amount_change_centavos=s.wallet_change_centavos)
        OR s.customer_total_centavos<>s.principal_centavos+s.fee_centavos
        OR s.wallet_change_centavos<>(CASE WHEN s.status='REVERSAL' THEN -1 ELSE 1 END)*
          (CASE WHEN s.service_type='CASH_IN'
            THEN -(s.principal_centavos-CASE WHEN s.fee_option='DEDUCTED' THEN s.fee_centavos ELSE 0 END)
            ELSE s.principal_centavos+CASE WHEN s.fee_option='ADDED' THEN s.fee_centavos ELSE 0 END END)
        OR s.physical_cash_change_centavos<>(CASE WHEN s.status='REVERSAL' THEN -1 ELSE 1 END)*
          (CASE WHEN s.service_type='CASH_IN'
            THEN s.principal_centavos+CASE WHEN s.fee_option='ADDED' THEN s.fee_centavos ELSE 0 END
            ELSE -(s.principal_centavos-CASE WHEN s.fee_option='DEDUCTED' THEN s.fee_centavos ELSE 0 END) END)
        OR (s.status='REVERSAL' AND NOT EXISTS(
          SELECT 1 FROM maya_service_transactions original
          WHERE original.id=s.reversal_of_service_id AND original.status='POSTED'
            AND original.service_type=s.service_type
            AND original.principal_centavos=s.principal_centavos
            AND original.fee_centavos=s.fee_centavos
            AND original.fee_option=s.fee_option))''',
      );
      if (services.isNotEmpty) {
        mayaIssues.add(
          _affected(
            services.length,
            'Maya services with balance records that do not match',
          ),
        );
      }
      final reversals = await db.rawQuery(
        '''SELECT r.id FROM maya_ledger_entries r
        JOIN maya_ledger_entries original ON original.id=r.reversal_of_entry_id
        WHERE r.amount_change_centavos<>-original.amount_change_centavos''',
      );
      if (reversals.isNotEmpty) {
        mayaIssues.add(
          _affected(
            reversals.length,
            'Cancelled Maya entries with incorrect balance changes',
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
      IntegritySection('Expenses', expenseIssues),
      IntegritySection('Payment Accounts', paymentIssues),
      IntegritySection('Maya', mayaIssues),
      IntegritySection('Loans', loanIssues),
      IntegritySection('Daily Closing', closingIssues),
      IntegritySection('Suppliers', supplierIssues),
      IntegritySection('Managed Brands', brandIssues),
    ]);
  }
}
