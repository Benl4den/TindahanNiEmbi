import '../../models/product.dart';
import '../../models/product_unit.dart';
import '../../models/utang_draft.dart';

/// Cart-only identity. Never insert this into products.
class QuickItem extends Product {
  QuickItem({
    required super.id,
    required this.itemName,
    required this.cost,
    required int price,
  }) : super(
         categoryId: 0,
         name: '$itemName (Quick Item)',
         photoPath: '',
         purchasePriceCentavos: cost ?? 0,
         sellingPriceCentavos: price,
         currentQuantity: 999999,
         minimumStockLevel: 0,
         isArchived: false,
         createdAt: DateTime.utc(1970),
         updatedAt: DateTime.utc(1970),
       );
  final String itemName;
  final int? cost;
  SellingOption get option => SellingOption(
    id: id,
    productId: id,
    name: 'Piece',
    baseQuantity: 1,
    priceCentavos: sellingPriceCentavos,
    isDefault: true,
  );
}

class SaleCartLine {
  const SaleCartLine({
    required this.product,
    required this.option,
    required this.quantityValue,
    required this.quantityScale,
  });
  final Product product;
  final SellingOption option;
  final int quantityValue, quantityScale;
  String get key => '${product.id}:${option.id}';
  int get baseQuantity => quantityValue * option.baseQuantity ~/ quantityScale;
  int get lineTotalCentavos =>
      (option.priceCentavos * quantityValue + quantityScale ~/ 2) ~/
      quantityScale;
  String get quantityText => quantityScale == 1
      ? '$quantityValue'
      : _decimal(quantityValue, quantityScale);
  String get displayUnit =>
      option.name.replaceFirst(RegExp(r'^1\s+', caseSensitive: false), '');
  String get displayQuantity => '$quantityText $displayUnit';
  UtangItemDraft toDraft() => UtangItemDraft(
    productId: product.id,
    quickName: product is QuickItem ? (product as QuickItem).itemName : null,
    quickCost: product is QuickItem ? (product as QuickItem).cost : null,
    quantity: quantityScale == 1 ? quantityValue : 1,
    sellingOptionId: option.id > 0 ? option.id : null,
    sellingOptionName: option.name,
    quantityValue: quantityValue,
    quantityScale: quantityScale,
    baseQuantityPerUnit: option.baseQuantity,
    baseUnitLabel: product.baseUnitLabel,
    unitPriceCentavos: option.priceCentavos,
  );
  SaleCartLine copyWithQuantity(int value) => SaleCartLine(
    product: product,
    option: option,
    quantityValue: value,
    quantityScale: quantityScale,
  );
  static String _decimal(int value, int scale) {
    final whole = value ~/ scale, remainder = value % scale;
    if (remainder == 0) return '$whole';
    var power = 10;
    for (var places = 1; places <= 9; places++, power *= 10) {
      if (power % scale == 0) {
        final fraction = (remainder * (power ~/ scale))
            .toString()
            .padLeft(places, '0')
            .replaceFirst(RegExp(r'0+$'), '');
        return '$whole.$fraction';
      }
    }
    return '$value/$scale';
  }
}

class ProductSelectionController {
  ProductSelectionController(List<Product> products)
    : products = List.unmodifiable(products);
  final List<Product> products;
  final Map<String, SaleCartLine> _lines = {};
  List<SaleCartLine> get lines => List.unmodifiable(_lines.values);
  int quantityFor(Product p) => lines
      .where((x) => x.product.id == p.id)
      .fold(0, (n, x) => n + (x.quantityScale == 1 ? x.quantityValue : 1));
  void add(
    Product product,
    SellingOption option, {
    int quantityValue = 1,
    int quantityScale = 1,
  }) {
    if (quantityValue <= 0 ||
        quantityScale <= 0 ||
        quantityValue * option.baseQuantity % quantityScale != 0) {
      throw ArgumentError('Invalid quantity.');
    }
    final line = SaleCartLine(
      product: product,
      option: option,
      quantityValue: quantityValue,
      quantityScale: quantityScale,
    );
    final previous = _lines[line.key];
    final scale = previous == null
        ? quantityScale
        : previous.quantityScale *
              quantityScale ~/
              previous.quantityScale.gcd(quantityScale);
    final next =
        (previous == null
            ? 0
            : previous.quantityValue * (scale ~/ previous.quantityScale)) +
        quantityValue * (scale ~/ quantityScale);
    final reserved = lines
        .where((x) => x.product.id == product.id && x.key != line.key)
        .fold<int>(0, (sum, x) => sum + x.baseQuantity);
    if (reserved + next * option.baseQuantity ~/ scale >
        product.currentQuantity) {
      throw StateError('Not enough stock.');
    }
    _lines[line.key] = SaleCartLine(
      product: product,
      option: option,
      quantityValue: next,
      quantityScale: scale,
    );
  }

  void increase(Product p) {
    if (quantityFor(p) >= p.currentQuantity) return;
    add(
      p,
      SellingOption(
        id: -p.id,
        productId: p.id,
        name: 'Piece',
        baseQuantity: 1,
        priceCentavos: p.sellingPriceCentavos,
        isDefault: true,
      ),
    );
  }

  void increaseLine(SaleCartLine line) => add(
    line.product,
    line.option,
    quantityValue: line.quantityScale,
    quantityScale: line.quantityScale,
  );
  void adjustLine(SaleCartLine line, int direction) {
    if (direction != 1 && direction != -1) {
      throw ArgumentError('Direction must be 1 or -1.');
    }
    final stepScale =
        (line.product.baseUnitCode == 'GRAM' ||
                line.product.baseUnitCode == 'MILLILITER') &&
            line.option.baseQuantity == 1000
        ? 4
        : 1;
    final scale =
        line.quantityScale * stepScale ~/ line.quantityScale.gcd(stepScale);
    final value =
        line.quantityValue * (scale ~/ line.quantityScale) +
        direction * (scale ~/ stepScale);
    if (value <= 0) {
      _lines.remove(line.key);
      return;
    }
    if (value * line.option.baseQuantity % scale != 0) {
      throw StateError('Quantity cannot be converted exactly.');
    }
    final reserved = lines
        .where((x) => x.product.id == line.product.id && x.key != line.key)
        .fold<int>(0, (sum, x) => sum + x.baseQuantity);
    if (reserved + value * line.option.baseQuantity ~/ scale >
        line.product.currentQuantity) {
      throw StateError('Not enough stock.');
    }
    _lines[line.key] = SaleCartLine(
      product: line.product,
      option: line.option,
      quantityValue: value,
      quantityScale: scale,
    );
  }

  void decrease(Product p) {
    final found = lines.where((x) => x.product.id == p.id).firstOrNull;
    if (found != null) decreaseLine(found);
  }

  void decreaseLine(SaleCartLine line) {
    final next = line.quantityValue - line.quantityScale;
    if (next <= 0) {
      _lines.remove(line.key);
    } else {
      _lines[line.key] = line.copyWithQuantity(next);
    }
  }

  void remove(Product p) => _lines.removeWhere((_, x) => x.product.id == p.id);
  void removeLine(SaleCartLine line) => _lines.remove(line.key);
  int get totalCentavos => lines.fold(0, (n, x) => n + x.lineTotalCentavos);
  List<Product> get selectedProducts =>
      lines.map((x) => x.product).toList(growable: false);
  List<UtangItemDraft> get drafts =>
      lines.map((x) => x.toDraft()).toList(growable: false);
  void restore(Iterable<SaleCartLine> lines) {
    _lines.clear();
    for (final line in lines) {
      try {
        add(
          line.product,
          line.option,
          quantityValue: line.quantityValue,
          quantityScale: line.quantityScale,
        );
      } on StateError {
        /* A restored cart cannot reserve unavailable stock. */
      }
    }
  }

  void clear() => _lines.clear();
}

({int value, int scale}) parseSaleQuantity(
  String input, {
  required bool measured,
}) {
  final text = input.trim();
  if (!measured) {
    final value = RegExp(r'^[0-9]{1,12}$').hasMatch(text)
        ? int.tryParse(text)
        : null;
    if (value == null || value <= 0) {
      throw const FormatException('Enter a whole quantity greater than zero.');
    }
    return (value: value, scale: 1);
  }
  if (!RegExp(r'^\d{1,12}(\.\d{1,3})?$').hasMatch(text)) {
    throw const FormatException('Enter up to three decimal places.');
  }
  final parts = text.split('.'), fraction = parts.length == 1 ? '' : parts[1];
  final scale = fraction.isEmpty
      ? 1
      : switch (fraction.length) {
          1 => 10,
          2 => 100,
          _ => 1000,
        };
  final value =
      int.parse(parts[0]) * scale +
      (fraction.isEmpty ? 0 : int.parse(fraction));
  if (value <= 0) {
    throw const FormatException('Quantity must be greater than zero.');
  }
  return (value: value, scale: scale);
}
