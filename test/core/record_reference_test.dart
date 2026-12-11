import 'package:flutter_test/flutter_test.dart';
import 'package:tindahan_ni_embi/core/formatters/record_reference.dart';

void main() {
  test(
    'stored record codes display readable names and preserve external references',
    () {
      expect(displayRecordReference('UTG-000009'), 'UTANG Sale');
      expect(displayRecordReference('SALE-000123'), 'Sale');
      expect(displayRecordReference('PAY-000007'), 'Payment');
      expect(displayRecordReference('EXP-000004'), 'Expense');
      expect(displayRecordReference('EXU-000005'), 'Existing UTANG');
      expect(displayRecordReference('external-ref'), 'external-ref');
    },
  );
}
