import 'package:tindahan_ni_embi/core/theme/app_theme.dart';
import 'package:tindahan_ni_embi/core/theme/phone_theme.dart';
import 'package:tindahan_ni_embi/features/products/presentation/product_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tindahan_ni_embi/features/products/presentation/products_screen.dart';
import 'package:tindahan_ni_embi/models/category.dart';
import 'package:tindahan_ni_embi/models/product.dart';
import 'package:tindahan_ni_embi/repositories/category_repository.dart';
import 'package:tindahan_ni_embi/repositories/product_repository.dart';
import 'package:tindahan_ni_embi/services/product_photo_service.dart';

void main() {
  testWidgets('Products controls and cards fit compact phone widths', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    tester.view.physicalSize = const Size(280, 600);
    await tester.pumpWidget(
      MaterialApp(
        builder: PhoneTheme.wrap,
        theme: AppTheme.dark,
        home: Scaffold(
          bottomNavigationBar: const SafeArea(
            top: false,
            child: SizedBox(height: 62),
          ),
          body: ProductsScreen(
            repository: _Products(),
            categoryRepository: _Categories(),
            photoService: _Photos(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (final width in [280.0, 320.0, 360.0, 390.0, 600.0, 1200.0]) {
      tester.view.physicalSize = Size(width, 700);
      await tester.pumpAndSettle();
      final first = tester.getTopLeft(find.text('Alcohol'));
      final second = tester.getTopLeft(find.text('Corneto'));
      expect(first.dy, second.dy, reason: 'column count at $width');
      expect(find.text('Active'), findsOneWidget);
      expect(find.text('Archived'), findsOneWidget);
      expect(find.text('Filter & Sort'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'width $width');
    }
    tester.view.physicalSize = const Size(360, 640);
    tester.view.padding = const FakeViewPadding(top: 24, bottom: 16);
    addTearDown(tester.view.resetPadding);
    await tester.pumpAndSettle();
    final cards = find.byType(ProductCard);
    expect(
      tester.getTopLeft(cards.at(0)).dy,
      tester.getTopLeft(cards.at(2)).dy,
    );
    expect(
      tester.getTopLeft(cards.at(3)).dx,
      tester.getTopLeft(cards.at(0)).dx,
    );
    expect(tester.getBottomRight(cards.at(5)).dy, lessThanOrEqualTo(562));
    expect(
      tester.getTopLeft(find.text('Alcohol')).dy,
      tester.getTopLeft(find.text('Product 3 with a long name')).dy,
    );
    await tester.tap(find.byTooltip('Actions for Alcohol'));
    await tester.pumpAndSettle();
    expect(find.text('Edit'), findsOneWidget);
    Navigator.of(tester.element(find.text('Edit'))).pop();
    await tester.pumpAndSettle();
    tester.platformDispatcher.textScaleFactorTestValue = 1.4;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final size in const [Size(640, 360), Size(430, 932), Size(280, 600)]) {
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'scaled $size');
    }
    tester.platformDispatcher.clearTextScaleFactorTestValue();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Filter & Sort'));
    await tester.pumpAndSettle();
    expect(find.text('Product status'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Products search filters visible cards immediately', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ProductsScreen(
          repository: _Products(),
          categoryRepository: _Categories(),
          photoService: _Photos(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Alcohol'), findsOneWidget);
    expect(find.text('Corneto'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'corn');
    await tester.pump();
    expect(find.text('Corneto'), findsOneWidget);
    expect(find.text('Alcohol'), findsNothing);
  });
}

Product _product(int id, String name) => Product(
  id: id,
  categoryId: 1,
  name: name,
  photoPath: '/missing.jpg',
  purchasePriceCentavos: 1000,
  sellingPriceCentavos: 1500,
  currentQuantity: 10,
  minimumStockLevel: 1,
  isArchived: false,
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
);

class _Products implements ProductRepository {
  @override
  Future<List<Product>> searchActive([String query = '']) async => [
    _product(1, 'Alcohol'),
    _product(2, 'Corneto'),
    for (int id = 3; id <= 8; id++)
      _product(id, 'Product $id with a long name'),
  ];
  @override
  Future<void> archive(int id) async {}
  @override
  Future<Product> create(ProductDraft draft) => throw UnimplementedError();
  @override
  Future<Product> update(Product product) => throw UnimplementedError();
}

class _Categories implements CategoryRepository {
  final category = Category(
    id: 1,
    name: 'Other',
    isArchived: false,
    createdAt: DateTime(2026),
    updatedAt: DateTime(2026),
  );
  @override
  Future<List<Category>> getActive() async => [category];
  @override
  Future<void> archive(int id) async {}
  @override
  Future<Category> create(String name) async => category;
  @override
  Future<Category> update({required int id, required String name}) async =>
      category;
}

class _Photos implements ProductPhotoService {
  @override
  Future<String?> capture() async => null;
  @override
  Future<void> delete(String photoPath) async {}
}
