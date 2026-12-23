import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tindahan_ni_embi/core/theme/app_theme.dart';
import 'package:tindahan_ni_embi/features/utang/presentation/customer_account_details_view.dart';
import 'package:tindahan_ni_embi/models/customer.dart';

void main() {
  CustomerDetails details({
    bool contact = true,
    int saleItemCount = 1,
    List<CustomerLedgerEntry> existingEntries = const [],
    List<UtangProductHistory> products = const [],
  }) => CustomerDetails(
    customer: Customer(
      id: 1,
      fullName: 'Paksiw Santos',
      mobileNumber: contact ? '0912 345 6789' : null,
      address: 'Brgy. San Isidro, Tanza, Cavite',
      isArchived: false,
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
      balanceCentavos: 82500,
    ),
    ledger: [
      ...existingEntries,
      CustomerLedgerEntry(
        id: 2,
        type: 'PAYMENT',
        amountCentavos: -20000,
        occurredAt: DateTime(2026, 9, 30, 4),
        paymentId: 7,
        paymentMethod: 'GCASH',
        paymentReference: 'GC-123',
      ),
      CustomerLedgerEntry(
        id: 1,
        type: 'UTANG',
        amountCentavos: 102500,
        occurredAt: DateTime(2026, 9, 29, 1, 50),
        utangTransactionId: 14,
        itemCount: saleItemCount,
        firstProductName: 'Kape',
      ),
    ],
    products: products,
  );

  testWidgets('Existing UTANG previews notes without record numbers', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const note = 'Opening balance from the notebook';
    final entries = [
      CustomerLedgerEntry(
        id: 4,
        type: 'UTANG',
        amountCentavos: 50000,
        occurredAt: DateTime(2026, 10, 1, 13),
        utangTransactionId: 101,
        isExistingBalance: true,
        utangNote: 'Opening balance\nfrom the notebook',
      ),
      CustomerLedgerEntry(
        id: 3,
        type: 'UTANG',
        amountCentavos: 50000,
        occurredAt: DateTime(2026, 10, 1, 12),
        utangTransactionId: 102,
        isExistingBalance: true,
      ),
    ];
    for (final size in [const Size(320, 900), const Size(1200, 900)]) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CustomerAccountDetailsView(
              details: details(existingEntries: entries),
              currentBalanceCentavos: 182500,
              outstandingCount: 3,
              filter: 'All',
              onFilterChanged: (_) {},
              onEditProfile: () {},
              onRecordPayment: () {},
              onNewUtang: () {},
              onAddExisting: () {},
              onViewEntry: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final preview = find.textContaining(note);
      await tester.scrollUntilVisible(preview, 160,scrollable:find.byType(Scrollable).first);
      expect(tester.widget<Text>(preview).maxLines, 1);
      expect(find.text('12:00 PM'), findsOneWidget);
      expect(find.textContaining('#00010'), findsNothing);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
    'landscape dark view shows profile, actions and ledger balances',
    (tester) async {
      tester.view.physicalSize = const Size(1600, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var edited = false, paid = false, newSale = false, existing = false;
      CustomerLedgerEntry? viewed;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: Scaffold(
            body: CustomerAccountDetailsView(
              details: details(saleItemCount: 2),
              currentBalanceCentavos: 82500,
              outstandingCount: 1,
              filter: 'All',
              onFilterChanged: (_) {},
              onEditProfile: () => edited = true,
              onRecordPayment: () => paid = true,
              onNewUtang: () => newSale = true,
              onAddExisting: () => existing = true,
              onViewEntry: (entry) => viewed = entry,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Paksiw Santos'), findsOneWidget);
      expect(find.text('0912 345 6789'), findsOneWidget);
      expect(find.text('Brgy. San Isidro, Tanza, Cavite'), findsOneWidget);
      expect(find.text('₱825.00'), findsWidgets);
      expect(find.text('1 transaction'), findsWidgets);
      expect(find.text('Kape + 1 more'), findsOneWidget);
      expect(find.text('Payment Received'), findsOneWidget);
      expect(find.text('+₱1,025.00'), findsOneWidget);
      expect(find.text('-₱200.00'), findsOneWidget);
      expect(find.text('₱1,025.00'), findsOneWidget);
      expect(find.textContaining('GCash'), findsWidgets);
      expect(find.textContaining('GC-123'), findsOneWidget);
      expect(find.text('Balance after'), findsNWidgets(2));
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Edit Profile'));
      await tester.tap(find.text('Record Payment'));
      await tester.tap(find.text('New UTANG Sale'));
      await tester.tap(find.text('Add Existing UTANG Amount'));
      expect([edited, paid, newSale, existing], everyElement(isTrue));
      await tester.ensureVisible(find.text('View Details').first);
      await tester.tap(find.text('View Details').first);
      expect(viewed, isNotNull);
      await tester.ensureVisible(find.text('Tue, Sep 29'));
      await tester.tap(find.text('Tue, Sep 29'));
      await tester.pumpAndSettle();
      expect(find.text('Kape + 1 more'), findsNothing);
      await tester.tap(find.text('Tue, Sep 29'));
      await tester.pumpAndSettle();
      expect(find.text('Kape + 1 more'), findsOneWidget);
    },
  );

  testWidgets('portrait light view wraps and shows missing-contact fallback', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(700, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var selected = 'All';
    Widget screen() => MaterialApp(
      theme: AppTheme.light,
      home: StatefulBuilder(
        builder: (context, set) => Scaffold(
          body: CustomerAccountDetailsView(
            details: details(contact: false),
            currentBalanceCentavos: 82500,
            outstandingCount: 1,
            filter: selected,
            onFilterChanged: (value) => set(() => selected = value),
            onEditProfile: () {},
            onRecordPayment: () {},
            onNewUtang: () {},
            onAddExisting: () {},
            onViewEntry: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpWidget(screen());
    await tester.pumpAndSettle();
    expect(find.text('No contact number'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Kape'), 150);
    expect(find.textContaining('#000014'), findsNothing);
    await tester.scrollUntilVisible(find.text('Payments').first, -150);
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('Payments').first);
    await tester.tap(find.text('Payments').first);
    await tester.pumpAndSettle();
    expect(selected, 'Payments');
    expect(find.text('Kape'), findsNothing);
    expect(find.text('Payment Received'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('Products on UTANG'));
    await tester.tap(find.text('Products on UTANG'));
    await tester.pumpAndSettle();
    expect(find.text('No products on UTANG yet.'), findsOneWidget);
  });

  testWidgets('phone product history stacks long details and large amounts', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(280, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final productName =
        'Extra Long Brand Product Name That Must Wrap Without Clipping';
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(
          body: CustomerAccountDetailsView(
            details: details(
              products: [
                UtangProductHistory(
                  transactionId: 1,
                  name: productName,
                  quantity: '12',
                  option: 'Carton',
                  lineTotalCentavos: 123456789,
                  occurredAt: DateTime(2026, 10, 6, 9),
                ),
              ],
            ),
            currentBalanceCentavos: 123456789012,
            outstandingCount: 12,
            filter: 'Products on UTANG',
            onFilterChanged: (_) {},
            onEditProfile: () {},
            onRecordPayment: () {},
            onNewUtang: () {},
            onViewEntry: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('₱1,234,567,890.12'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text(productName),
      160,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text(productName), findsOneWidget);
    expect(find.text('₱1,234,567.89'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
