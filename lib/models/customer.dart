class Customer {
  const Customer({
    required this.id,
    required this.fullName,
    this.nickname,
    this.mobileNumber,
    this.address,
    this.notes,
    required this.isArchived,
    required this.createdAt,
    required this.updatedAt,
    this.balanceCentavos = 0,
    this.lastUtangAt,
    this.lastPaymentAt,
    this.transactionCount = 0,
  });
  final int id;
  final String fullName;
  final String? nickname;
  final String? mobileNumber;
  final String? address;
  final String? notes;
  final bool isArchived;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int balanceCentavos;
  final DateTime? lastUtangAt, lastPaymentAt;
  final int transactionCount;

  factory Customer.fromMap(Map<String, Object?> map) => Customer(
    id: map['id']! as int,
    fullName: map['full_name']! as String,
    nickname: map['nickname'] as String?,
    mobileNumber: map['mobile_number'] as String?,
    address: map['address'] as String?,
    notes: map['notes'] as String?,
    isArchived: map['is_archived'] == 1,
    createdAt: DateTime.parse(map['created_at']! as String),
    updatedAt: DateTime.parse(map['updated_at']! as String),
    balanceCentavos: (map['balance_centavos'] as int?) ?? 0,
    lastUtangAt: map['last_utang_at'] == null
        ? null
        : DateTime.parse(map['last_utang_at']! as String),
    lastPaymentAt: map['last_payment_at'] == null
        ? null
        : DateTime.parse(map['last_payment_at']! as String),
    transactionCount: (map['transaction_count'] as int?) ?? 0,
  );
}

class CustomerDraft {
  const CustomerDraft({
    required this.fullName,
    this.nickname,
    this.mobileNumber,
    this.address,
    this.notes,
  });
  final String fullName;
  final String? nickname;
  final String? mobileNumber;
  final String? address;
  final String? notes;
}

class CustomerLedgerEntry {
  const CustomerLedgerEntry({
    required this.id,
    required this.type,
    required this.amountCentavos,
    required this.occurredAt,
    this.description,
    this.utangTransactionId,
    this.paymentId,
    this.itemCount,
    this.firstProductName,
    this.isExistingBalance = false,
    this.originalDebtDate,
    this.utangNote,
    this.paymentMethod,
    this.paymentReference,
    this.paymentStatus,
  });
  final int id;
  final String type;
  final int amountCentavos;
  final DateTime occurredAt;
  final String? description;
  final int? utangTransactionId, paymentId, itemCount;
  final String? firstProductName;
  final bool isExistingBalance;
  final DateTime? originalDebtDate;
  final String? utangNote;
  final String? paymentMethod, paymentReference, paymentStatus;
  factory CustomerLedgerEntry.fromMap(Map<String, Object?> map) =>
      CustomerLedgerEntry(
        id: map['id']! as int,
        type: map['entry_type']! as String,
        amountCentavos: map['amount_change_centavos']! as int,
        occurredAt: DateTime.parse(map['occurred_at']! as String),
        description: map['description'] as String?,
        utangTransactionId: map['utang_transaction_id'] as int?,
        paymentId: map['payment_id'] as int?,
        itemCount: map['item_count'] as int?,
        firstProductName: map['first_product_name'] as String?,
        isExistingBalance: map['is_existing_balance'] == 1,
        originalDebtDate: DateTime.tryParse(
          map['original_debt_date'] as String? ?? '',
        ),
        utangNote: map['utang_note'] as String?,
        paymentMethod: map['payment_method'] as String?,
        paymentReference: map['payment_reference'] as String?,
        paymentStatus: map['payment_status'] as String?,
      );
}

class UtangProductHistory {
  const UtangProductHistory({
    required this.transactionId,
    required this.name,
    required this.quantity,
    required this.option,
    required this.lineTotalCentavos,
    required this.occurredAt,
  });
  final int transactionId, lineTotalCentavos;
  final String name, quantity, option;
  final DateTime occurredAt;
}

class CustomerDetails {
  const CustomerDetails({
    required this.customer,
    required this.ledger,
    this.products = const [],
  });
  final Customer customer;
  final List<CustomerLedgerEntry> ledger;
  final List<UtangProductHistory> products;
  Iterable<CustomerLedgerEntry> get utangHistory =>
      ledger.where((e) => e.type == 'UTANG' || e.type == 'UTANG_REVERSAL');
  Iterable<CustomerLedgerEntry> get paymentHistory =>
      ledger.where((e) => e.type == 'PAYMENT' || e.type == 'PAYMENT_REVERSAL');
}

/// Filter the current screen snapshot without recalculating ledger balances.
extension CustomerSearch on Future<List<Customer>> {
  Future<List<Customer>> matching(String text) {
    final q = text.trim().toLowerCase();
    if (q.isEmpty) return this;
    return then(
      (rows) => rows
          .where(
            (c) =>
                c.fullName.toLowerCase().contains(q) ||
                (c.nickname?.toLowerCase().contains(q) ?? false),
          )
          .toList(growable: false),
    );
  }
}
