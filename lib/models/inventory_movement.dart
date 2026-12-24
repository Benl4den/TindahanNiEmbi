class InventoryMovement {
  const InventoryMovement({
    required this.id,
    this.actorRole,
    required this.productName,
    required this.baseUnitCode,
    required this.baseUnitLabel,
    required this.type,
    required this.quantityChange,
    required this.quantityBefore,
    required this.quantityAfter,
    required this.notes,
    required this.occurredAt,
  });
  final int id;
  final String? actorRole;
  final String productName;
  final String baseUnitCode;
  final String baseUnitLabel;
  final String type;
  final int quantityChange;
  final int quantityBefore;
  final int quantityAfter;
  final String? notes;
  final DateTime occurredAt;

  factory InventoryMovement.fromMap(Map<String, Object?> map) =>
      InventoryMovement(
        actorRole: map['actor_role'] as String?,
        id: map['id']! as int,
        productName: map['product_name']! as String,
        baseUnitCode: map['base_unit_code'] as String? ?? 'PIECE',
        baseUnitLabel: map['base_unit_label'] as String? ?? 'piece',
        type: map['type']! as String,
        quantityChange: map['quantity_change']! as int,
        quantityBefore: map['quantity_before']! as int,
        quantityAfter: map['quantity_after']! as int,
        notes: map['notes'] as String?,
        occurredAt: DateTime.parse(map['occurred_at']! as String),
      );
}
