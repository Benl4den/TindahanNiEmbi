// Shared by Reports, Dashboard and Daily Closing so reversals stay in their actual posting period.
const paidSalesMovements = '''
      SELECT s.total_centavos amount,COALESCE(sp.payment_method_display,sp.payment_method,'CASH') method,s.occurred_at stamp
      FROM cash_sales s LEFT JOIN sale_payments sp ON sp.cash_sale_id=s.id
      WHERE s.status IN ('POSTED','REVERSED')
      UNION ALL
      SELECT -s.total_centavos,COALESCE(sp.payment_method_display,sp.payment_method,'CASH'),r.occurred_at
      FROM transaction_reversals r JOIN cash_sales s ON s.id=r.cash_sale_id
      LEFT JOIN sale_payments sp ON sp.cash_sale_id=s.id
    ''';
