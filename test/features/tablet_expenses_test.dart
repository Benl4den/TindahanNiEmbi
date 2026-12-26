import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tindahan_ni_embi/core/theme/app_theme.dart';
import 'package:tindahan_ni_embi/database/app_database.dart';
import 'package:tindahan_ni_embi/features/dashboard/presentation/dashboard_screen.dart';
import 'package:tindahan_ni_embi/features/expenses/presentation/expenses_screen.dart';
import 'package:tindahan_ni_embi/repositories/expense_repository.dart';
import 'package:tindahan_ni_embi/services/auth_service.dart';

void main() {
  sqfliteFfiInit();
  testWidgets(
    'tablet dashboard adds expenses in place and opens expense history',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(960, 600);
      addTearDown(t.view.reset);
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      final app = AppDatabase(
        factory: databaseFactoryFfi,
        databasePath: inMemoryDatabasePath,
      );
      addTearDown(app.close);
      final db = (await t.runAsync(() => app.database))!;
      Future<void> settle() async {
        await t.pump();
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 220)),
        );
        await t.pumpAndSettle();
      }

      Future<void> press(Finder f) async {
        await t.ensureVisible(f);
        await t.pumpAndSettle();
        await t.tap(f);
        await settle();
      }

      await t.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: DashboardScreen(
            database: db,
            navigate: (_) => fail('Unexpected shell navigation'),
          ),
        ),
      );
      await settle();
      await press(find.byKey(const ValueKey('phone-quick-expense')));
      expect(find.byType(ExpensesScreen), findsNothing);
      expect(find.text('Save Expense'), findsOneWidget);
      await press(find.text('Maya').last);
      expect(find.text('Maya Reference (optional)'), findsOneWidget);
      await press(find.text('Cash').last);
      Finder field(String label) => find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.labelText == label,
      );
      await t.enterText(field('Amount (₱)'), '800');
      await t.enterText(field('Description / Purpose'), 'Electricity bill');
      await press(find.text('Save Expense'));
      expect(find.byType(AlertDialog), findsNothing);
      final metric = find.byKey(const ValueKey('tablet-metric-Expenses'));
      await settle();
      expect(
        find.descendant(of: metric, matching: find.text('₱800.00')),
        findsOneWidget,
      );
      await press(metric);
      expect(find.byType(ExpensesScreen), findsOneWidget);
      expect(find.text('Store Reports'), findsNothing);
      await press(find.text('Electricity bill'));
      expect(find.text('Posted'), findsOneWidget);
      await press(find.text('Fix Expense Details'));
      expect(find.text('Owner PIN'), findsOneWidget);
      await press(find.text('Cancel'));
      await press(find.text('GCash'));
      expect(find.text('No matching expenses.'), findsOneWidget);
      await press(find.text('Cash'));
      await press(find.text('Categories'));
      expect(find.text('1 expense'), findsOneWidget);
      await press(find.text('Yesterday'));
      expect(find.text('Electricity bill'), findsNothing);
      await t.pageBack();
      await settle();
      expect(find.byType(DashboardScreen), findsOneWidget);
      await press(find.text('Yesterday').first);
      await press(metric);
      final screen = t.widget<ExpensesScreen>(find.byType(ExpensesScreen));
      expect(
        screen.initialDates!.start,
        DateUtils.addDaysToDate(DateTime.now(), -1),
      );
      expect(
        find.text('No expenses recorded for this period.'),
        findsOneWidget,
      );
      await t.pumpWidget(const SizedBox.shrink());
      t.view.physicalSize = const Size(640, 960);
      t.platformDispatcher.textScaleFactorTestValue = 1.3;
      await t.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: ExpensesScreen(
            repository: ExpenseRepository(db),
            auth: AuthService(db),
          ),
        ),
      );
      await settle();
      await press(find.text('Add Expense'));
      t.view.viewInsets = const FakeViewPadding(bottom: 280);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await press(find.text('Cancel'));
      await t.pumpWidget(const SizedBox.shrink());
    },
  );
}
