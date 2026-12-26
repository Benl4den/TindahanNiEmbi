import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:tindahan_ni_embi/features/utang/presentation/utang_export_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tindahan_ni_embi/services/utang_export_service.dart';

UtangExportSnapshot sampleLedger() {
  final at = DateTime.utc(2026, 12, 26);
  return UtangExportSnapshot(
    'Test Store',
    at,
    [
      for (int i = 1; i <= 30; i++)
        {
          'id': i,
          'full_name': 'Sample Customer $i',
          'is_archived': 0,
          'balance': 12000,
        },
    ],
    [
      for (int i = 0; i < 360; i++)
        {
          'customer_id': i ~/ 12 + 1,
          'amount_change_centavos': 1000,
          'entry_type': 'UTANG',
          'occurred_at': at.toIso8601String(),
          'utang_transaction_id': i,
        },
    ],
    [
      for (int i = 0; i < 360; i++)
        {
          'utang_transaction_id': i,
          'product_name_snapshot': 'Sample product',
          'quantity': 1,
          'unit_price_centavos': 1000,
        },
    ],
    'test',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  testWidgets('preview limits Android to one bounded page per request', (
    tester,
  ) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    const channel = MethodChannel('net.nfet.printing');
    final requests = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      requests.add(call);
      // Simulate native rendering failure. Retry must still request one page.
      await messenger.handlePlatformMessage(
        channel.name,
        channel.codec.encodeMethodCall(
          MethodCall('onPageRasterEnd', {
            'job': call.arguments['job'],
            'error': 'Test error',
          }),
        ),
        (_) {},
      );
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UtangPagePreview(pdf: (bytes: Uint8List(8), pageCount: 80)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(requests.single.arguments['pages'], [0]);
    expect(requests.single.arguments['scale'], 1.5);
    await tester.tap(find.byTooltip('Next page'));
    await tester.pumpAndSettle();
    expect(requests.last.arguments['pages'], [1]);
    expect(find.text('Page 2 of 80'), findsOneWidget);
    await tester.tap(find.textContaining('Preview unavailable'));
    await tester.pumpAndSettle();
    expect(requests.length, 3);
    expect(requests.last.arguments['pages'], [1]);
  });
  test('UTANG preview page count matches every page in the full PDF', () async {
    final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    addTearDown(db.close);
    final service = UtangExportService(db, actorRole: 'OWNER');
    for (final kind in UtangExportKind.values) {
      final pdf = await service.generate(
        sampleLedger(),
        kind,
        customerId: 1,
        allCustomers: true,
      );
      final source = latin1.decode(pdf.bytes);
      expect(source, startsWith('%PDF-'));
      expect(pdf.pageCount, greaterThan(0));
      expect(
        pdf.pageCount,
        RegExp(r'/Type\s*/Page\b').allMatches(source).length,
      );
      if (kind == UtangExportKind.detailed) {
        expect(pdf.pageCount, greaterThan(10));
      }
    }
    await expectLater(
      UtangExportService(
        db,
        actorRole: 'STAFF',
      ).generate(sampleLedger(), UtangExportKind.summary),
      throwsStateError,
    );
  });
}
