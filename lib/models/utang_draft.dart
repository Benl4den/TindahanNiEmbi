class UtangItemDraft {
  const UtangItemDraft({
    required this.productId,
    required this.quantity,
    this.sellingOptionId,
    this.sellingOptionName,
    this.quantityValue,
    this.quantityScale = 1,
    this.baseQuantityPerUnit = 1,
    this.baseUnitLabel = 'piece',
    this.unitPriceCentavos,
    this.quickName,
    this.quickCost,
  });
  final String? quickName;
  final int? quickCost;
  bool get isQuick => quickName != null;

  int get quickTotal {
    final price = unitPriceCentavos ?? 0;
    if (!isQuick ||
        quickName!.trim().isEmpty ||
        productId >= 0 ||
        quantity <= 0 ||
        quantity != effectiveQuantityValue ||
        quantityScale != 1 ||
        baseQuantityPerUnit != 1 ||
        sellingOptionId != null ||
        price <= 0 ||
        (quickCost ?? 0) < 0 ||
        price > 0x7fffffffffffffff ~/ quantity ||
        (quickCost ?? 0) > 0x7fffffffffffffff ~/ quantity) {
      throw ArgumentError('Invalid Quick Item.');
    }
    return price * quantity;
  }

  final int productId;
  final int quantity;
  final int? sellingOptionId;
  final String? sellingOptionName;
  final int? quantityValue;
  final int quantityScale;
  final int baseQuantityPerUnit;
  final String baseUnitLabel;
  final int? unitPriceCentavos;

  int get effectiveQuantityValue => quantityValue ?? quantity;
  int get totalBaseQuantity {
    final multiplied = effectiveQuantityValue * baseQuantityPerUnit;
    if (quantityScale <= 0 || multiplied % quantityScale != 0) {
      throw ArgumentError('Quantity cannot be represented in the base unit.');
    }
    return multiplied ~/ quantityScale;
  }

  int lineTotalCentavos(int fallbackPrice) {
    final price = unitPriceCentavos ?? fallbackPrice;
    final numerator = price * effectiveQuantityValue;
    return (numerator + quantityScale ~/ 2) ~/ quantityScale;
  }
}

class UtangDraft {
  const UtangDraft({
    required this.customerId,
    required this.items,
    this.notes,
    this.occurredAt,
  });
  final int customerId;
  final List<UtangItemDraft> items;
  final String? notes;
  final DateTime? occurredAt;
}

/// Original rows use negative keys so different units of one product stay
/// independent. Positive keys are newly added products at today's default price.
class CorrectionLines {
  CorrectionLines(
    List<Map<String, Object?>> items,
    List<Map<String, Object?>> products,
  ) {
    for (final p in products) {
      final id = p['id']! as int;
      rows[id] = p;
      names[id] =
          "${p['name']} (${p['selling_option_name_snapshot'] ?? p['base_unit_snapshot'] ?? 'piece'})";
    }
    for (var i = 0; i < items.length; i++) {
      final key = -1 - i;
      final row = items[i];
      rows[key] = row;
      final scale = row['selling_quantity_scale'] as int? ?? 1;
      final value = (row['selling_quantity_value'] ?? row['quantity']) as int;
      quantities[key] = scale == 1 ? value : 1;
      final portion = scale == 1 ? '' : '${value / scale} ';
      names[key] =
          "${row['product_name_snapshot']} ($portion${row['selling_option_name_snapshot'] ?? 'piece'})";
    }
  }

  final rows = <int, Map<String, Object?>>{};
  final quantities = <int, int>{};
  final names = <int, String>{};

  UtangItemDraft draft(MapEntry<int, int> entry) {
    final row = rows[entry.key]!;
    final scale = row['selling_quantity_scale'] as int? ?? 1;
    final value = scale == 1
        ? entry.value
        : entry.value * (row['selling_quantity_value']! as int);
    return UtangItemDraft(
      productId: row['product_id']! as int,
      quickName: row['quick_name'] as String?,
      quickCost: row['quick_cost'] as int?,
      quantity: entry.value,
      quantityValue: value,
      quantityScale: scale,
      sellingOptionId: row['selling_option_id'] as int?,
      sellingOptionName: row['selling_option_name_snapshot'] as String?,
      baseQuantityPerUnit: row['base_quantity_per_unit'] as int? ?? 1,
      baseUnitLabel: row['base_unit_snapshot'] as String? ?? 'piece',
      unitPriceCentavos:
          (row['selling_unit_price_centavos'] ?? row['unit_price_centavos'])
              as int,
    );
  }

  static const productsSql = '''
    SELECT p.id,p.id product_id,p.name,p.base_unit_label base_unit_snapshot,
      o.id selling_option_id,o.name selling_option_name_snapshot,
      o.base_quantity base_quantity_per_unit,
      COALESCE(o.price_centavos,p.selling_price_centavos) unit_price_centavos
    FROM products p LEFT JOIN product_selling_options o
      ON o.product_id=p.id AND o.is_default=1 AND o.is_archived=0
    WHERE p.is_archived=0 ORDER BY p.name COLLATE NOCASE''';
}
