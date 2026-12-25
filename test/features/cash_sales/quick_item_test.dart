import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tindahan_ni_embi/features/cash_sales/presentation/cash_sale_screen.dart';
import 'package:tindahan_ni_embi/features/cash_sales/presentation/quick_item_dialog.dart';
import 'package:tindahan_ni_embi/features/transactions/product_selection_controller.dart';

void main() {
  for (final owner in [false, true]) {
    testWidgets('Quick Item tablet entry owner=$owner', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(960, 600);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpWidget(
        MaterialApp(
          theme: owner ? ThemeData.light() : ThemeData.dark(),
          home: owner
              ? Scaffold(
                  body: QuickItemDialog(
                    cart: ProductSelectionController([]),
                    owner: true,
                  ),
                )
              : Scaffold(
                  body: CashSaleScreen(
                    saveSale: (_) async => 1,
                    products: [],
                    embedded: true,
                  ),
                ),
        ),
      );
      await tester.pumpAndSettle();
      if (!owner) {
        await tester.tap(find.text('Quick Item'));
        await tester.pumpAndSettle();
      }
      final fields = find.descendant(
        of: find.byType(QuickItemDialog),
        matching: find.byType(TextFormField),
      );
      await tester.enterText(fields.at(0), 'Banana');
      await tester.enterText(fields.at(1), '10');
      await tester.enterText(fields.at(2), '6');
      await tester.enterText(fields.at(3), '3');
      tester.view.viewInsets = const FakeViewPadding(bottom: 260);
      await tester.pumpAndSettle();
      expect(find.text('₱30.00'), findsNWidgets(2));
      expect(find.text('₱12.00'), owner ? findsOneWidget : findsNothing);
      await tester.ensureVisible(find.text('Add to Sale'));
      await tester.pumpAndSettle();
      if (!owner) {
        await tester.tap(find.text('Add to Sale'));
        await tester.pumpAndSettle();
        expect(find.text('Banana (Quick Item)'), findsWidgets);
      }
      expect(tester.takeException(), isNull);
    });
  }
}
