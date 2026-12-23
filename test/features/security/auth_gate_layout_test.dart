import 'package:tindahan_ni_embi/core/theme/phone_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tindahan_ni_embi/core/theme/app_theme.dart';
import 'package:tindahan_ni_embi/database/app_database.dart';
import 'package:tindahan_ni_embi/features/security/presentation/auth_gate.dart';
import 'package:tindahan_ni_embi/features/security/presentation/security_screen.dart';
import 'package:tindahan_ni_embi/services/auth_service.dart';
import 'package:tindahan_ni_embi/services/settings_service.dart';

void main() {
  sqfliteFfiInit();

  testWidgets('login fits a landscape tablet without overflow', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final app = AppDatabase(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    addTearDown(app.close);
    final database = await tester.runAsync(() => app.database);
    final auth = _LayoutAuth(database!);

    await tester.pumpWidget(
      MaterialApp(
        builder: PhoneTheme.wrap,
        theme: AppTheme.light,
        home: AuthGate(auth: auth, builder: (_, _) => const SizedBox()),
      ),
    );
    await _flushSqlite(tester);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.textContaining('Welcome back,'), findsOneWidget);
    expect(find.text('Owner'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'login keeps the full PIN pad usable after rotating or resizing',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(top: 48, bottom: 24);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPadding);

      final app = AppDatabase(
        factory: databaseFactoryFfi,
        databasePath: inMemoryDatabasePath,
      );
      addTearDown(app.close);
      final database = await tester.runAsync(() => app.database);
      final auth = _LayoutAuth(database!);

      for (final theme in [AppTheme.light, AppTheme.dark]) {
        await tester.pumpWidget(
          MaterialApp(
            builder: PhoneTheme.wrap,
            theme: theme,
            home: AuthGate(auth: auth, builder: (_, _) => const SizedBox()),
          ),
        );
        await _flushSqlite(tester);
        await tester.pumpAndSettle();

        for (final size in const [
          Size(360, 640),
          Size(390, 844),
          Size(900, 1200),
          Size(1280, 800),
          Size(844, 390),
          Size(600, 340),
          Size(320, 640),
        ]) {
          tester.view.physicalSize = size;
          await tester.pumpAndSettle();
          expect(find.textContaining('Welcome back,'), findsOneWidget);
          expect(find.text('Unlock'), findsNothing);
          expect(find.text('Switch Account').hitTestable(), findsOneWidget);
          for (var digit = 0; digit <= 9; digit++) {
            expect(find.text('$digit').hitTestable(), findsOneWidget);
          }
          expect(
            find.byIcon(Icons.backspace_outlined).hitTestable(),
            findsOneWidget,
          );
          expect(
            tester.getTopLeft(find.text('TindaSari PH')).dy,
            greaterThanOrEqualTo(48),
          );
          expect(
            tester.getBottomLeft(find.text('Switch Account')).dy,
            lessThanOrEqualTo(size.height - 24),
          );
          expect(
            tester.getCenter(find.text('3')).dx -
                tester.getCenter(find.text('1')).dx,
            lessThanOrEqualTo(267),
          );
          expect(tester.takeException(), isNull);
        }
      }
      await tester.tap(find.text('1'));
      await tester.pump();
      expect(
        tester
            .widgetList<Semantics>(find.byType(Semantics))
            .any((widget) => widget.properties.label == '1 PIN digits entered'),
        isTrue,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'account switching clears digits, rejects incorrect PIN and signs in once',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 640);
      addTearDown(tester.view.reset);
      addTearDown(() => CurrentActor.staffName = null);
      final app = AppDatabase(
        factory: databaseFactoryFfi,
        databasePath: inMemoryDatabasePath,
      );
      addTearDown(app.close);
      final db = (await tester.runAsync(() => app.database))!;
      final auth = AuthService(db);
      await tester.runAsync(() async {
        await SettingsService(db).saveStoreProfile(
          const StoreProfile(storeName: 'Corner Shop', ownerName: 'Pachot'),
        );
        await auth.setPin(UserRole.owner, '2468');
        await auth.addStaff('Liza', '3759');
        final inactive = await auth.addStaff('Inactive', '9876');
        await auth.setStaffActive(inactive, false);
      });
      await tester.pumpWidget(
        MaterialApp(
          builder: PhoneTheme.wrap,
          theme: AppTheme.dark,
          home: AuthGate(
            auth: auth,
            builder: (role, lock) => TextButton(
              onPressed: lock,
              child: Text('Session ${role.name}'),
            ),
          ),
        ),
      );
      await _flushSqlite(tester);
      await tester.pumpAndSettle();
      expect(find.text('Welcome back, Pachot'), findsOneWidget);
      expect(find.text('P'), findsOneWidget);
      Future<void> enter(String digits) async {
        for (final digit in digits.split('')) {
          await tester.tap(find.text(digit));
          await tester.pump();
        }
      }

      Future<void> waitFor(String label) async {
        for (var i = 0; i < 80 && find.text(label).evaluate().isEmpty; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 60)),
          );
          await tester.pump();
        }
        expect(find.text(label), findsOneWidget);
      }

      await enter('12');
      await tester.tap(find.byIcon(Icons.backspace_outlined));
      await tester.pump();
      expect(find.bySemanticsLabel('1 PIN digits entered'), findsOneWidget);
      await tester.tap(find.text('Switch Account'));
      await tester.pumpAndSettle();
      expect(find.text('Inactive'), findsNothing);
      await tester.tap(find.text('Liza'));
      await tester.pumpAndSettle();
      expect(find.text('Welcome back, Liza'), findsOneWidget);
      expect(find.bySemanticsLabel('0 PIN digits entered'), findsOneWidget);
      await enter('2468');
      await tester.tap(find.text('5'));
      await waitFor('Incorrect PIN. Try again.');
      expect(find.bySemanticsLabel('4 PIN digits entered'), findsOneWidget);
      expect(await tester.runAsync(() => auth.remainingAttempts), 4);
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.bySemanticsLabel('0 PIN digits entered'), findsOneWidget);
      await enter('3759');
      await waitFor('Session staff');
      expect(CurrentActor.staffName, 'Liza');
      final logins = await tester.runAsync(
        () => db.query('activity_logs', where: "event_type='AUTH_LOGIN'"),
      );
      expect(logins, hasLength(1));
      await tester.tap(find.text('Session staff'));
      await tester.pump();
      await _flushSqlite(tester);
      expect(find.text('Welcome back, Pachot'), findsOneWidget);
      await enter('2468');
      await waitFor('Session owner');
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('long names and large text can scroll on a very short phone', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(280, 480);
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final app = AppDatabase(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    addTearDown(app.close);
    final db = (await tester.runAsync(() => app.database))!;
    const name = 'Élise Maria Dela Cruz Santos Rodriguez';
    await tester.runAsync(
      () => SettingsService(db).saveStoreProfile(
        const StoreProfile(storeName: 'Corner Shop', ownerName: name),
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        builder: PhoneTheme.wrap,
        theme: AppTheme.light,
        home: AuthGate(
          auth: _LayoutAuth(db),
          builder: (_, _) => const SizedBox(),
        ),
      ),
    );
    await _flushSqlite(tester);
    await tester.pumpAndSettle();
    expect(find.text('É'), findsOneWidget);
    expect(find.text('Welcome back, $name'), findsOneWidget);
    await tester.ensureVisible(find.text('Switch Account'));
    await tester.pumpAndSettle();
    expect(find.text('Switch Account').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('staff controls and staff form fit compact Android phones', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(280, 640);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);

    final app = AppDatabase(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    addTearDown(app.close);
    final database = (await tester.runAsync(() => app.database))!;
    await tester.pumpWidget(
      MaterialApp(home: SecurityScreen(auth: _SecurityLayoutAuth(database))),
    );
    await tester.runAsync(
      () async => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();

    for (final width in [280.0, 320.0, 390.0]) {
      tester.view.physicalSize = Size(width, 640);
      await tester.pumpAndSettle();
      expect(find.text('Phone Cashier'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'Security at ${width}dp');
    }

    tester.view.physicalSize = const Size(280, 640);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add Staff').first);
    await tester.pumpAndSettle();
    expect(find.text('Staff name'), findsOneWidget);
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('owner changes PIN in Security & Staff on phone and tablet', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final app = AppDatabase(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    addTearDown(app.close);
    final db = (await tester.runAsync(() => app.database))!;
    final auth = AuthService(db);
    await tester.runAsync(() => auth.setPin(UserRole.owner, '1234'));
    tester.view.physicalSize = const Size(320, 700);
    await tester.pumpWidget(MaterialApp(home: SecurityScreen(auth: auth)));
    await _flushSqlite(tester);
    await tester.pumpAndSettle();
    Finder field(String label) => find.widgetWithText(TextFormField, label);
    Future<void> submit() async {
      await tester.tap(find.text('Save PIN'));
      await tester.pump();
      for (
        var i = 0;
        i < 50 && find.text('Saving…').evaluate().isNotEmpty;
        i++
      ) {
        await _flushSqlite(tester);
      }
      await tester.pumpAndSettle();
    }

    Future<void> fill(String oldPin, String newPin, String confirm) async {
      await tester.enterText(field('Current Owner PIN'), oldPin);
      await tester.enterText(field('New 4-digit PIN'), newPin);
      await tester.enterText(field('Confirm new PIN'), confirm);
    }

    var previous = '1234';
    for (final (width, next) in [(320.0, '0056'), (1200.0, '7890')]) {
      tester.view.physicalSize = Size(width, 700);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Change Owner PIN'));
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: 240);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      await fill(previous, next, '9999');
      await submit();
      expect(find.text('PINs do not match.'), findsOneWidget);
      await tester.tap(find.text('Fix now'));await tester.pumpAndSettle();await fill('9999', next, next);
      await submit();
      expect(find.text('The current Owner PIN is incorrect.'), findsOneWidget);
      await fill(previous, next, next);
      await submit();
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Owner PIN changed.'), findsOneWidget);
      expect(await tester.runAsync(() => auth.verify(previous)), isNull);
      expect(await tester.runAsync(() => auth.verify(next)), UserRole.owner);
      previous = next;
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    }
  });

  testWidgets('first PIN setup locks back to login without app restart', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final app = AppDatabase(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    addTearDown(app.close);
    final database = await tester.runAsync(() => app.database);
    final auth = _FirstSetupAuth(database!);

    await tester.pumpWidget(
      MaterialApp(
        builder: PhoneTheme.wrap,
        theme: AppTheme.light,
        home: AuthGate(
          auth: auth,
          builder: (_, lock) =>
              FilledButton(onPressed: lock, child: const Text('Lock Test App')),
        ),
      ),
    );
    await _flushSqlite(tester);
    await tester.pumpAndSettle();
    await _completeFirstSetup(tester);
    await tester.tap(find.text('Lock Test App'));
    await _flushSqlite(tester);
    await tester.pumpAndSettle();

    expect(find.textContaining('Welcome back,'), findsOneWidget);
    expect(find.text('Set Owner PIN'), findsNothing);
  });

  testWidgets('locking from a pushed screen removes it above the PIN screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final app = AppDatabase(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    addTearDown(app.close);
    final database = await tester.runAsync(() => app.database);
    final auth = _FirstSetupAuth(database!);
    await tester.pumpWidget(
      MaterialApp(
        builder: PhoneTheme.wrap,
        home: AuthGate(
          auth: auth,
          builder: (_, lock) => Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.push<void>(
                context,
                MaterialPageRoute(
                  builder: (_) => Scaffold(
                    body: TextButton(
                      onPressed: lock,
                      child: const Text('Lock From Details'),
                    ),
                  ),
                ),
              ),
              child: const Text('Open Details'),
            ),
          ),
        ),
      ),
    );
    await _flushSqlite(tester);
    await tester.pumpAndSettle();
    await _completeFirstSetup(tester);
    await tester.tap(find.text('Open Details'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lock From Details'));
    await _flushSqlite(tester);
    await tester.pumpAndSettle();
    expect(find.textContaining('Welcome back,'), findsOneWidget);
    expect(find.text('Lock From Details'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

class _LayoutAuth extends AuthService {
  _LayoutAuth(super.db);

  @override
  Future<bool> get hasOwner async => true;

  @override
  Future<List<StaffAccount>> staffAccounts({bool activeOnly = false}) async =>
      const [];
}

class _FirstSetupAuth extends AuthService {
  _FirstSetupAuth(super.db);
  bool configured = false;

  @override
  Future<bool> get hasOwner async => configured;

  @override
  Future<void> setPin(UserRole role, String pin) async {
    await super.setPin(role, pin);
    configured = true;
  }

  @override
  Future<List<StaffAccount>> staffAccounts({bool activeOnly = false}) async =>
      const [];
}

Future<void> _completeFirstSetup(WidgetTester tester) async {
  await tester.ensureVisible(find.text('Get Started'));await tester.pumpAndSettle();await tester.tap(find.text('Get Started'));
  await tester.pumpAndSettle();
  await tester.enterText(
    find.byKey(const ValueKey('first-run-store-name')),
    "Embi's Store",
  );
  await tester.ensureVisible(find.text('Continue'));await tester.pumpAndSettle();await tester.tap(find.text('Continue'));
  await _flushSqlite(tester);
  await tester.pumpAndSettle();
  await tester.enterText(
    find.byKey(const ValueKey('first-run-owner-pin')),
    '1234',
  );
  await tester.enterText(
    find.byKey(const ValueKey('first-run-confirm-pin')),
    '1234',
  );
  await tester.pump();
  expect(
    tester
        .widget<TextField>(find.byKey(const ValueKey('first-run-owner-pin')))
        .controller!
        .text,
    '1234',
  );
  expect(
    tester
        .widget<TextField>(find.byKey(const ValueKey('first-run-confirm-pin')))
        .controller!
        .text,
    '1234',
  );
  expect(
    tester
        .widget<FilledButton>(find.widgetWithText(FilledButton, 'Create PIN'))
        .onPressed,
    isNotNull,
  );
  await tester.ensureVisible(find.text('Create PIN'));await tester.pumpAndSettle();await tester.tap(find.text('Create PIN'));
  await _flushSqlite(tester);
  await tester.pumpAndSettle();
  expect(
    find.text('All Set!'),
    findsOneWidget,
    reason: tester
        .widgetList<Text>(find.byType(Text))
        .map((widget) => widget.data)
        .join(' | '),
  );
  await tester.ensureVisible(find.text('Go to Dashboard'));await tester.pumpAndSettle();await tester.tap(find.text('Go to Dashboard'));
  await _flushSqlite(tester);
  await tester.pumpAndSettle();
}

Future<void> _flushSqlite(WidgetTester tester) async {
  for (var attempt = 0; attempt < 50; attempt++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump();
    if (find.byType(CircularProgressIndicator).evaluate().isEmpty) return;
  }
}

class _SecurityLayoutAuth extends AuthService {
  _SecurityLayoutAuth(super.db);

  @override
  Future<List<StaffAccount>> staffAccounts({
    bool activeOnly = false,
  }) async => const [
    StaffAccount(id: 1, name: 'Phone Cashier', active: true, lastLoginAt: null),
  ];
}
