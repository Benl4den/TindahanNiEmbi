import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tindahan_ni_embi/database/app_database.dart';
import 'package:tindahan_ni_embi/features/categories/presentation/categories_screen.dart';
import 'package:tindahan_ni_embi/models/category.dart';
import 'package:tindahan_ni_embi/repositories/category_repository.dart';

void main() {
  sqfliteFfiInit();
  testWidgets('tablet search, preset editing, archiving and restoring', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(960, 600);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetViewInsets);
    final app = AppDatabase(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    addTearDown(app.close);
    late SqliteCategoryRepository repo;
    await tester.runAsync(() async {
      repo = SqliteCategoryRepository(await app.database);
      await repo.create('Rice');
      await repo.create('Drinks');
    });
    Future<void> settle() async {
      await tester.pump(const Duration(milliseconds: 350));
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 120));
      });
      await tester.pumpAndSettle();
    }

    Future<void> tap(Finder target) async {
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await settle();
    }

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.3)),
          child: child!,
        ),
        home: CategoriesScreen(repository: repo),
      ),
    );
    await settle();
    await tester.enterText(find.byType(TextField), 'rice');
    await tester.pumpAndSettle();
    expect(find.text('Drinks'), findsNothing);
    await tap(find.byTooltip('Actions for Rice'));
    await tap(find.text('Edit'));
    tester.view.viewInsets = const FakeViewPadding(bottom: 240);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Bigas');
    tester.view.resetViewInsets();
    tester.view.physicalSize = const Size(640, 960);
    await tester.pumpAndSettle();
    await tap(find.text('Save'));
    await settle();
    expect(find.textContaining('Sack & kilogram'), findsOneWidget);
    await tap(find.byTooltip('Actions for Bigas'));
    await tap(find.text('Archive'));
    await tap(find.text('Archive'));
    await settle();
    await tap(find.textContaining('Archived'));
    await tap(find.byTooltip('Actions for Bigas'));
    await tap(find.text('Restore'));
    await tap(find.text('Restore'));
    await settle();
    expect((await tester.runAsync(repo.getActive))!, hasLength(2));
    expect(tester.takeException(), isNull);
  });
  testWidgets('category screen shows active categories and clear actions', (
    tester,
  ) async {
    final repository = _FakeCategoryRepository([
      Category(
        id: 1,
        name: 'Mga Ilimnon',
        isArchived: false,
        createdAt: DateTime.utc(2026, 9, 2),
        updatedAt: DateTime.utc(2026, 9, 2),
      ),
    ]);

    await tester.pumpWidget(
      MaterialApp(home: CategoriesScreen(repository: repository)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Categories'), findsOneWidget);
    expect(find.text('Mga Ilimnon'), findsOneWidget);
    expect(find.text('Add Category'), findsOneWidget);
    expect(find.text('Edit'), findsOneWidget);
    expect(find.text('Archive'), findsOneWidget);
    expect(find.byTooltip('Back'), findsOneWidget);
  });

  testWidgets('category creation form fits compact phone width', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(280, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpWidget(
      MaterialApp(
        home: CategoriesScreen(repository: _FakeCategoryRepository([])),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add Category').last);
    await tester.pumpAndSettle();
    expect(find.text('Category name'), findsOneWidget);
    tester.view.viewInsets = const FakeViewPadding(bottom: 240);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}

class _FakeCategoryRepository implements CategoryRepository {
  _FakeCategoryRepository(this.categories);
  final List<Category> categories;

  @override
  Future<List<Category>> getActive() async => categories;

  @override
  Future<void> archive(int id) async {}

  @override
  Future<Category> create(String name) => throw UnimplementedError();

  @override
  Future<Category> update({required int id, required String name}) =>
      throw UnimplementedError();
}
