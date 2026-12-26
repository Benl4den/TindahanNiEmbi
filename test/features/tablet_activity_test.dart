import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tindahan_ni_embi/core/theme/app_theme.dart';
import 'package:tindahan_ni_embi/database/app_database.dart';
import 'package:tindahan_ni_embi/features/activity_logs/presentation/activity_logs_screen.dart';
import 'package:tindahan_ni_embi/repositories/activity_log_repository.dart';

void main() {
  sqfliteFfiInit();
  testWidgets('tablet activity groups, filters and inspects recorded actions', (
    t,
  ) async {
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
    final repo = ActivityLogRepository(db);
    final today = DateUtils.dateOnly(DateTime.now());
    final yesterday = DateUtils.addDaysToDate(today, -1);
    await t.runAsync(() async {
      await repo.add(
        eventType: 'BACKUP_CREATED',
        description: 'Backup completed',
        at: yesterday,
      );
      await repo.add(
        eventType: 'AUTH_LOGIN',
        description: 'Ana logged in',
        actorRole: 'STAFF',
        at: today,
      );
      await db.insert('activity_logs', {
        'event_type': 'SALES_CASH_SALE',
        'description': 'Cash sale CS-004 completed — ₱145.00',
        'actor_role': 'STAFF',
        'actor_name': 'Lina',
        'created_at': today
            .add(const Duration(minutes: 1))
            .toUtc()
            .toIso8601String(),
      });
      await repo.add(
        eventType: 'EXPENSE_ADDED',
        description: 'EXP-00012 added. Delivery — ₱25.00',
        actorRole: 'OWNER',
        at: today.add(const Duration(minutes: 2)),
      );
      expect(await repo.forDate(yesterday, through: today), hasLength(4));
    });
    Future<void> settle() async {
      await t.pump();
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await t.pumpAndSettle();
    }

    Future<void> press(String text) async {
      final option = find.widgetWithText(CheckedPopupMenuItem<String>, text);
      final f = option.evaluate().isEmpty ? find.text(text).first : option;
      await t.ensureVisible(f);
      await t.pumpAndSettle();
      await t.tap(f);
      await settle();
    }

    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: ActivityLogsScreen(repository: repo, storeName: 'PPachota'),
      ),
    );
    await settle();
    expect(find.text('3 activities'), findsOneWidget);
    expect(find.text('Ana · Staff'), findsOneWidget);
    expect(find.text('Lina · Staff'), findsOneWidget);
    expect(find.text('Cash sale · ₱145.00'), findsOneWidget);
    await press('Newest first');
    expect(
      t.getTopLeft(find.text('Signed in')).dy,
      lessThan(t.getTopLeft(find.text('Delivery — ₱25.00')).dy),
    );
    await press('Signed in');
    expect(find.text('Ana logged in'), findsOneWidget);
    await press('Close');
    await press('All roles');
    await press('Staff');
    expect(find.text('2 activities'), findsOneWidget);
    await press('All categories');
    await press('Sales');
    expect(find.text('1 activity'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'ana');
    await t.pump(const Duration(milliseconds: 300));
    await t.pumpAndSettle();
    expect(find.text('No matching activity.'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'lina');
    await t.pump(const Duration(milliseconds: 300));
    await t.pumpAndSettle();
    expect(find.text('1 activity'), findsOneWidget);
    await t.tap(find.byTooltip('Clear search'));
    await t.pumpAndSettle();
    await press('Sales');
    await press('All categories');
    await press('Staff');
    await press('System');
    await press('Yesterday');
    expect(find.text('Backup created'), findsOneWidget);
    await press('Custom Date');
    await press('Date range');
    expect(find.byType(DateRangePickerDialog), findsOneWidget);
    final strings = MaterialLocalizations.of(
      t.element(find.byType(DateRangePickerDialog)),
    );
    await t.tap(find.text(strings.saveButtonLabel));
    await settle();
    t.view.physicalSize = const Size(640, 960);
    t.platformDispatcher.textScaleFactorTestValue = 1.3;
    t.view.viewInsets = const FakeViewPadding(bottom: 280);
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: ActivityLogsScreen(repository: repo, storeName: 'PPachota'),
      ),
    );
    await settle();
    expect(t.takeException(), isNull);
  });
}
