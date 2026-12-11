/// Gives stored record codes a name people can recognize in the app.
/// The stored reference stays unchanged for matching and backup records.
String displayRecordReference(String reference) {
  final match = RegExp(r'^(SALE|UTG|EXU|PAY|EXP|L56|L5P)-\d+$')
      .firstMatch(reference);
  if (match == null) return reference;
  return switch (match.group(1)) {
    'SALE' => 'Sale',
    'UTG' => 'UTANG Sale',
    'EXU' => 'Existing UTANG',
    'PAY' => 'Payment',
    'EXP' => 'Expense',
    'L56' => 'Loan',
    'L5P' => 'Loan payment',
    _ => 'Record',
  };
}
