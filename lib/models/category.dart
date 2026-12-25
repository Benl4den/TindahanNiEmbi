import 'product_unit.dart';

enum CategoryPreset {
  standard('Standard', ''),
  rice('Sack & kilogram', 'Rice'),
  oil('Gallon & lapad', 'Cooking Oil'),
  sticks('Pack & stick', 'Cigarettes');

  const CategoryPreset(this.label, this.template);
  final String label, template;
  static CategoryPreset legacy(String name) {
    if (ProductUnitPreset.isCigaretteCategory(name)) return sticks;
    return switch (name.trim().toLowerCase().replaceAll(
      RegExp(r'[- ]+'),
      ' ',
    )) {
      'rice' => rice,
      'cooking oil' => oil,
      _ => standard,
    };
  }
}

class Category {
  const Category({
    required this.id,
    required this.name,
    required this.isArchived,
    required this.createdAt,
    required this.updatedAt,
    this.productCount = 0,
    this.supplierCount = 0,
    this.icon = 'category',
    this.color = 'green',
    this.savedPreset,
  });
  final CategoryPreset? savedPreset;
  CategoryPreset get preset => savedPreset ?? CategoryPreset.legacy(name);
  final int productCount, supplierCount;
  final String icon, color;

  final int id;
  final String name;
  final bool isArchived;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory Category.fromMap(Map<String, Object?> map) => Category(
    id: map['id']! as int,
    productCount: map['product_count'] as int? ?? 0,
    supplierCount: map['supplier_count'] as int? ?? 0,
    savedPreset: CategoryPreset.values
        .where((p) => p.name == map['preset'])
        .firstOrNull,
    icon: map['icon'] as String? ?? 'category',
    color: map['color'] as String? ?? 'green',
    name: map['name']! as String,
    isArchived: map['is_archived'] == 1,
    createdAt: DateTime.parse(map['created_at']! as String),
    updatedAt: DateTime.parse(map['updated_at']! as String),
  );
}
