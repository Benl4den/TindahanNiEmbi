import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tindahan_ni_embi/features/products/presentation/product_form_screen.dart';
import 'package:tindahan_ni_embi/features/products/presentation/smart_packaging_editor.dart';
import 'package:tindahan_ni_embi/models/category.dart';
import 'package:tindahan_ni_embi/models/product.dart';
import 'package:tindahan_ni_embi/models/product_unit.dart';
import 'package:tindahan_ni_embi/repositories/product_repository.dart';
import 'package:tindahan_ni_embi/services/product_photo_service.dart';

void main() {
  for (final size in [const Size(360, 640), const Size(960, 600)]) {
    testWidgets('Edit offers packaging only on tablet at $size', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final now = DateTime(2026);
      await tester.pumpWidget(
        MaterialApp(
          home: ProductFormScreen(
            repository: _PackagingProducts(),
            photoService: _FakePhotos(),
            categories: [
              Category(
                id: 1,
                name: 'Drinks',
                isArchived: false,
                createdAt: now,
                updatedAt: now,
              ),
            ],
            product: Product(
              id: 1,
              name: 'Tea',
              categoryId: 1,
              photoPath: '/tea.jpg',
              purchasePriceCentavos: 100,
              sellingPriceCentavos: 200,
              currentQuantity: 10,
              minimumStockLevel: 2,
              isArchived: false,
              createdAt: now,
              updatedAt: now,
            ),
          ),
        ),
      );
      expect(find.byType(TextFormField), findsNWidgets(2));
      expect(find.text('Product Name'), findsOneWidget);
      expect(find.text('Low Stock Alert At'), findsOneWidget);
      expect(find.byType(DropdownButtonFormField<int>), findsOneWidget);
      expect(find.byType(SmartPackagingEditor), findsNothing);
      expect(find.text('Selling Price'), findsNothing);
      expect(find.byType(Image), findsWidgets);
      final tile = find.text('Units & Packaging');
      if (size.width < 600) {
        expect(tile, findsNothing);
      } else {
        await tester.ensureVisible(tile);
        await tester.tap(tile);
        await tester.pumpAndSettle();
        expect(find.text('Purchase packages'), findsOneWidget);
        await tester.tap(find.text('Add selling option'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextFormField).first, 'Six Pack');
        await tester.enterText(find.byType(TextFormField).last, '6');
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        expect(find.text('Price not set'), findsOneWidget);
        expect(find.text('Deducts 6 pieces'), findsOneWidget);
        tester.view.physicalSize = const Size(600, 960);
        await tester.pumpAndSettle();
        final apply = find.text('Apply packaging');
        await tester.ensureVisible(apply);
        await tester.tap(apply);
        await tester.pumpAndSettle();
        expect(find.text('Packaging changed · Save to apply'), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'Add Product form fits Android phone dialogs and long categories',
    (tester) async {
      tester.view.physicalSize = const Size(320, 700);
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPadding);
      addTearDown(tester.view.resetViewInsets);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => FilledButton(
                onPressed: () => showDialog<bool>(
                  context: context,
                  builder: (_) => Dialog(
                    insetPadding: const EdgeInsets.all(16),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: 840,
                        maxHeight: 920,
                      ),
                      child: ProductFormScreen(
                        repository: _FakeProducts(),
                        photoService: _FakePhotos(),
                        categories: [
                          Category(
                            id: 1,
                            name: 'Very Long Laundry Supplies and Household Products Category',
                            isArchived: false,
                            createdAt: DateTime(2026),
                            updatedAt: DateTime(2026),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                child: const Text('Open Product Form'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open Product Form'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Take Photo'));
      await tester.pumpAndSettle();

      for (final size in const [
        Size(280, 600),
        Size(320, 700),
        Size(390, 844),
      ]) {
        tester.view.physicalSize = size;
        await tester.pumpAndSettle();
        expect(find.text('Product Name'), findsOneWidget);
        expect(find.text('Piece Purchase Price'), findsOneWidget);
        expect(find.text('Selling Price'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }

      tester.view.physicalSize = const Size(280, 600);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Category'));
      await tester.tap(find.text('Category'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(
        find
            .text('Very Long Laundry Supplies and Household Products Category')
            .last,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('Units & Packaging'));
      await tester.tap(find.text('Units & Packaging'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('Save'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      tester.view.physicalSize = const Size(320, 600);
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Save'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('new product requires camera step before details', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ProductFormScreen(
          repository: _FakeProducts(),
          photoService: _FakePhotos(),
          categories: [
            Category(
              id: 1,
              name: 'Inom',
              isArchived: false,
              createdAt: DateTime(2026),
              updatedAt: DateTime(2026),
            ),
          ],
        ),
      ),
    );
    expect(find.text('Take Photo'), findsOneWidget);
    expect(find.text('Product Name'), findsNothing);
    await tester.tap(find.text('Take Photo'));
    await tester.pumpAndSettle();
    expect(find.text('Product Name'), findsOneWidget);
    expect(find.text('Units & Packaging'), findsOneWidget);
    expect(find.text('How do you buy this product?'), findsNothing);
    expect(find.text('Save'), findsOneWidget);
  });

  testWidgets('cigarette pack price follows stick price and pack size', (
    tester,
  ) async {
    ProductUnitConfiguration? latest;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: SmartPackagingEditor(
              categoryName: 'Cigarettes & Tobacco',
              purchasePriceCentavos: 12000,
              sellingPriceCentavos: 800,
              onChanged: (value) => latest = value,
              onPricesChanged: (_, _) {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Units & Packaging'), findsOneWidget);
    expect(find.text('Sticks per Pack'), findsNothing);
    await tester.tap(find.text('Units & Packaging'));
    await tester.pumpAndSettle();
    expect(find.text('Sticks per Pack'), findsOneWidget);
    TextField field(String label) => tester.widget<TextField>(
      find.byWidgetPredicate(
        (widget) =>
            widget is TextField && widget.decoration?.labelText == label,
      ),
    );

    expect(field('Selling Price per Pack').readOnly, isTrue);
    expect(field('Selling Price per Pack').controller!.text, '160.00');
    await tester.enterText(
      find.byWidgetPredicate(
        (widget) =>
            widget is TextField &&
            widget.decoration?.labelText == 'Selling Price per Stick',
      ),
      '10',
    );
    await tester.pump();
    expect(field('Selling Price per Pack').controller!.text, '200.00');
    expect(latest!.sellingOptions.last.priceCentavos, 20000);
    await tester.enterText(
      find.byWidgetPredicate(
        (widget) =>
            widget is TextField &&
            widget.decoration?.labelText == 'Sticks per Pack',
      ),
      '25',
    );
    await tester.pump();
    expect(field('Selling Price per Pack').controller!.text, '250.00');
    expect(latest!.purchasePackages.first.baseQuantity, 25);
  });

  testWidgets('editing cigarettes keeps the Units & Packaging control', (
    tester,
  ) async {
    final existing = ProductUnitConfiguration(
      baseUnit: BaseUnit.stick,
      purchasePackages: const [
        PurchasePackageDraft(name: 'Pack', baseQuantity: 25, isDefault: true),
      ],
      sellingOptions: const [
        SellingOptionDraft(
          name: 'Stick',
          baseQuantity: 1,
          priceCentavos: 1000,
          isDefault: true,
        ),
        SellingOptionDraft(
          name: 'Pack',
          baseQuantity: 25,
          priceCentavos: 25000,
        ),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: SmartPackagingEditor(
              categoryName: 'Cigarettes & Tobacco',
              purchasePriceCentavos: 12000,
              sellingPriceCentavos: 1000,
              initial: existing,
              onChanged: (_) {},
              onPricesChanged: (_, _) {},
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Units & Packaging'));
    await tester.pumpAndSettle();
    final size = tester.widget<TextField>(
      find.byWidgetPredicate(
        (widget) =>
            widget is TextField &&
            widget.decoration?.labelText == 'Sticks per Pack',
      ),
    );
    expect(size.controller!.text, '25');
  });

  testWidgets(
    'legacy piece-stock cigarette category can edit pack size safely',
    (tester) async {
      ProductUnitConfiguration? updated;
      final legacy = ProductUnitConfiguration(
        baseUnit: BaseUnit.piece,
        purchasePackages: const [
          PurchasePackageDraft(name: 'Piece', baseQuantity: 1, isDefault: true),
        ],
        sellingOptions: const [
          SellingOptionDraft(
            name: 'Piece',
            baseQuantity: 1,
            priceCentavos: 1200,
            isDefault: true,
          ),
        ],
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: SmartPackagingEditor(
                categoryName: 'Cigarette / Tobacco',
                purchasePriceCentavos: 1000,
                sellingPriceCentavos: 1200,
                initial: legacy,
                onChanged: (value) => updated = value,
                onPricesChanged: (_, _) {},
              ),
            ),
          ),
        ),
      );
      expect(find.text('Units & Packaging'), findsOneWidget);
      await tester.tap(find.text('Units & Packaging'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byWidgetPredicate(
          (widget) =>
              widget is TextField &&
              widget.decoration?.labelText == 'Sticks per Pack',
        ),
        '20',
      );
      await tester.pump();
      expect(updated!.baseUnit, BaseUnit.piece);
      expect(updated!.purchasePackages.single.baseQuantity, 20);
      expect(updated!.sellingOptions.last.priceCentavos, 24000);
    },
  );

  testWidgets('cigarette packaging supports extra purchase and sale options', (
    tester,
  ) async {
    ProductUnitConfiguration? latest;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: SmartPackagingEditor(
              categoryName: 'Cigarettes & Tobacco',
              purchasePriceCentavos: 10000,
              sellingPriceCentavos: 1000,
              onChanged: (value) => latest = value,
              onPricesChanged: (_, _) {},
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Units & Packaging'));
    await tester.pumpAndSettle();
    expect(find.text('How do you buy this product?'), findsOneWidget);
    expect(find.text('How do you sell this product?'), findsOneWidget);
    await tester.ensureVisible(find.text('Add purchase package'));
    await tester.tap(find.text('Add purchase package'));
    await tester.pumpAndSettle();
    expect(latest!.purchasePackages.length, 2);
    await tester.ensureVisible(find.text('Add selling option'));
    await tester.tap(find.text('Add selling option'));
    await tester.pumpAndSettle();
    expect(latest!.sellingOptions.length, 3);
    expect(latest!.sellingOptions.last.priceCentavos, 1000);
  });

  testWidgets('new soft drink uses ordinary price fields', (tester) async {
    tester.view.physicalSize = const Size(280, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: ProductFormScreen(
          repository: _FakeProducts(),
          photoService: _FakePhotos(),
          categories: [
            Category(
              id: 1,
              name: 'Soft Drinks',
              isArchived: false,
              createdAt: DateTime(2026),
              updatedAt: DateTime(2026),
            ),
          ],
          initialCategoryId: 1,
        ),
      ),
    );
    await tester.tap(find.text('Take Photo'));
    await tester.pumpAndSettle();
    expect(find.text('Piece Purchase Price'), findsOneWidget);
    expect(find.text('Selling Price'), findsOneWidget);
    expect(find.text('Units & Packaging'), findsOneWidget);
    await tester.ensureVisible(find.text('Starting Stock'));
    expect(find.text('Low Stock Alert At'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

class _PackagingProducts implements SqliteProductRepository {
  @override
  Future<ProductUnitConfiguration> unitConfiguration(int productId) async =>
      ProductUnitPreset.forCategory('', 200);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakePhotos implements ProductPhotoService {
  @override
  Future<String?> capture() async => '/does/not/need/to/exist.jpg';
  @override
  Future<void> delete(String photoPath) async {}
}

class _FakeProducts implements ProductRepository {
  @override
  Future<void> archive(int id) async {}
  @override
  Future<Product> create(ProductDraft draft) => throw UnimplementedError();
  @override
  Future<List<Product>> searchActive([String query = '']) async => [];
  @override
  Future<Product> update(Product product) => throw UnimplementedError();
}
