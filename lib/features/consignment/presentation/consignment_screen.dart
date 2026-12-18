import 'package:tindahan_ni_embi/widgets/input_guidance.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/phone_theme.dart';

import 'package:flutter/services.dart';

import '../../../widgets/app_back_navigation.dart';

import '../../help/help_button.dart';
import '../../help/help_content.dart';

import '../../../core/formatters/record_date.dart';
import '../../../core/formatters/number_format.dart';

import '../../../models/consignment.dart';
import '../../../models/product_unit.dart';
import '../../../repositories/consignment_repository.dart';
import '../../../repositories/product_repository.dart';
import '../../../repositories/category_repository.dart';
import '../../../services/product_photo_service.dart';
import '../../../widgets/product_image.dart';
import '../../../widgets/summary_card.dart';
import '../../../widgets/module_overview_panel.dart';
import 'consignment_dialogs.dart';

class ConsignmentScreen extends StatefulWidget {
  const ConsignmentScreen({
    super.key,
    required this.repository,
    required this.products,
    required this.categories,
    required this.photoService,
    this.initialConsignorId,
    this.initialReceiveProductId,
  });
  final ConsignmentRepository repository;
  final ProductRepository products;
  final CategoryRepository categories;
  final ProductPhotoService photoService;
  final int? initialConsignorId;
  final int? initialReceiveProductId;
  @override
  State<ConsignmentScreen> createState() => _ConsignmentScreenState();
}

class _ConsignmentScreenState extends State<ConsignmentScreen> {
  int? selectedConsignorId;
  String _search = '';
  String _filter = 'All';
  String _sort = 'Name';
  int? _pendingReceiveProductId;
  int _companyTab = 0;
  Future<
    ({
      ConsignmentSummary overview,
      ConsignmentSummary? summary,
      List<Map<String, Object?>> cards,
      List<Map<String, Object?>> companies,
    })
  >?
  _data;

  @override
  void initState() {
    super.initState();
    selectedConsignorId = widget.initialConsignorId;
    _pendingReceiveProductId = widget.initialReceiveProductId;
    _scheduleInitialReceive();
  }

  @override
  void didUpdateWidget(covariant ConsignmentScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialConsignorId != oldWidget.initialConsignorId ||
        widget.initialReceiveProductId != oldWidget.initialReceiveProductId) {
      selectedConsignorId = widget.initialConsignorId ?? selectedConsignorId;
      _pendingReceiveProductId = widget.initialReceiveProductId;
      _reload();
      _scheduleInitialReceive();
    }
  }

  void _scheduleInitialReceive() {
    if (_pendingReceiveProductId == null || selectedConsignorId == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || _pendingReceiveProductId == null) return;
      final productId = _pendingReceiveProductId;
      _pendingReceiveProductId = null;
      await _receive(initialProductId: productId);
    });
  }

  void _reload() {
    _data = _load();
  }

  Future<
    ({
      ConsignmentSummary overview,
      ConsignmentSummary? summary,
      List<Map<String, Object?>> cards,
      List<Map<String, Object?>> companies,
    })
  >
  _load() async {
    final overview = await widget.repository.summary();
    final companies = await widget.repository.companyCards();
    final id = selectedConsignorId;
    if (id == null) {
      return (
        overview: overview,
        summary: null,
        cards: <Map<String, Object?>>[],
        companies: companies,
      );
    }
    return (
      overview: overview,
      summary: await widget.repository.summaryForConsignor(id),
      cards: await widget.repository.productCardsForConsignor(id),
      companies: companies,
    );
  }

  String money(int value) => standardMoney(value);
  Future<void> _addConsignor() async {
    final categories = await widget.categories.getActive();
    if (!mounted) return;
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AddConsignorDialog(
        repository: widget.repository,
        categories: categories,
      ),
    );
    if (saved == true && mounted) setState(_reload);
  }

  Future<void> _receive({
    bool addProduct = false,
    int? initialProductId,
  }) async {
    final companyId = selectedConsignorId;
    if (companyId == null) return;
    final parties = (await widget.repository.consignors())
        .where((p) => p.id == companyId)
        .toList();
    var products = await widget.products.searchActive();
    if (!addProduct) {
      final companyProducts = await widget.repository.productCardsForConsignor(
        companyId,
      );
      final ids = companyProducts.map((p) => p['product_id']).toSet();
      products = products.where((p) => ids.contains(p.id)).toList();
    }
    if (!mounted) return;
    if (parties.isEmpty) {
      _message('Add a supplier before receiving consignment stock.');
      return;
    }
    if (!addProduct && products.isEmpty) {
      _message(
        'Add a product inside this company before receiving another delivery.',
      );
      return;
    }
    final createNew = !addProduct
        ? false
        : await showDialog<bool>(
            context: context,
            barrierDismissible: false,
            builder: (c) => AlertDialog(
              title: const Text('Add Product to Company'),
              content: const Text(
                'Choose how to identify the delivered product.',
              ),
              actions: [
                OutlinedButton(
                  onPressed: () => Navigator.pop(c, false),
                  child: const Text('Select Existing Product'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(c, true),
                  child: const Text('Create New Product'),
                ),
              ],
            ),
          );
    if (createNew == null) return;
    if (!createNew && products.isEmpty) {
      _message('No products are available. Choose Create New Product.');
      return;
    }
    if (createNew) {
      final categories = await widget.categories.getActive();
      if (!mounted) return;
      final completed = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => Dialog(
          insetPadding: const EdgeInsets.all(16),
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820, maxHeight: 900),
            child: NewCompanyProductFlow(
              repository: widget.repository,
              products: widget.products,
              photoService: widget.photoService,
              categories: categories,
              consignor: parties.single,
              initialCategoryId: parties.single.defaultCategoryId,
            ),
          ),
        ),
      );
      if (completed == true && mounted) setState(_reload);
      return;
    }
    if (!mounted) return;
    final party = parties.single.id;
    var product =
        initialProductId != null &&
            products.any((p) => p.id == initialProductId)
        ? initialProductId
        : products.first.id;
    final configurations = <int, ProductUnitConfiguration>{};
    final previousCosts = <int, int?>{};
    try {
      for (final item in products) {
        configurations[item.id] = await widget.repository.deliveryConfiguration(
          item.id,
        );
        previousCosts[item.id] = await widget.repository.previousSupplierCost(
          item.id,
          party,
          configurations[item.id]!.sellingOptions
              .singleWhere((o) => o.isDefault)
              .baseQuantity,
        );
      }
    } catch (e) {
      if (mounted) _message(_friendly(e));
      return;
    }
    if (!mounted) return;
    ProductUnitConfiguration configuration() => configurations[product]!;
    SellingOptionDraft sellingOption() =>
        configuration().sellingOptions.singleWhere((o) => o.isDefault);
    String unitLabel() => configuration().baseUnit.label;
    String quantityLabel(int amount) => switch (configuration().baseUnit) {
      BaseUnit.gram => '${standardNumber(amount / 1000)} kg',
      BaseUnit.milliliter => '${standardNumber(amount / 1000)} L',
      _ => '${standardNumber(amount)} ${unitLabel()}${amount == 1 ? '' : 's'}',
    };
    final boxes = TextEditingController(),
        units = TextEditingController(),
        cost = TextEditingController(),
        sell = TextEditingController(),
        notes = TextEditingController();
    units.text = '1';
    sell.text = (sellingOption().priceCentavos / 100).toStringAsFixed(2);
    String? error;
    var saving = false;
    var submitted = false;
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (x) => StatefulBuilder(
        builder: (_, set) => PageBackGuard(
          controllers: [boxes, units, cost, sell, notes],
          changeToken: (product, party),
          busy: saving,
          child: AlertDialog(
            title: const Text('Receive Consignment'),
            content: SizedBox(
              width: 560,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        parties.single.name,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    if (!createNew)
                      DropdownButtonFormField<int>(
                        isExpanded: true,
                        initialValue: product,
                        decoration: const InputDecoration(
                          labelText: 'Existing Product',
                        ),
                        items: products
                            .map(
                              (v) => DropdownMenuItem(
                                value: v.id,
                                child: Text(v.name),
                              ),
                            )
                            .toList(),
                        onChanged: (v) => set(() {
                          product = v!;
                          units.text = '1';
                          sell.text = (sellingOption().priceCentavos / 100)
                              .toStringAsFixed(2);
                          cost.clear();
                          boxes.clear();
                        }),
                      ),
                    const SizedBox(height: 12),
                    ...[
                      (boxes, 'Quantity received (${unitLabel()})'),
                      (cost, 'Supplier cost per ${sellingOption().name}'),
                      (sell, 'Selling price per ${sellingOption().name}'),
                      (notes, 'Notes (optional)'),
                    ].map(
                      (f) => Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: TextField(
                          inputFormatters: [
                            if (f.$1 != notes)
                              f.$1 == boxes
                                  ? GuidedInput.whole
                                  : GuidedInput.money,
                          ],
                          controller: f.$1,
                          readOnly: f.$1 == units,
                          onChanged: (_) => set(() {}),
                          keyboardType: f.$1 == notes
                              ? TextInputType.text
                              : f.$1 == boxes
                              ? TextInputType.number
                              : const TextInputType.numberWithOptions(
                                  decimal: true,
                                ),
                          decoration: InputDecoration(
                            labelText: f.$2,
                            errorText: !submitted || f.$1 == notes
                                ? null
                                : f.$1 == boxes &&
                                      (int.tryParse(numericInput(boxes.text)) ??
                                              0) <=
                                          0
                                ? 'Enter a whole-number quantity greater than zero.'
                                : f.$1 == cost &&
                                      parseMoneyCentavos(cost.text) == null
                                ? 'Enter a cost (up to two decimals).'
                                : f.$1 == sell &&
                                      (parseMoneyCentavos(sell.text) == null ||
                                          parseMoneyCentavos(sell.text)! <= 0)
                                ? 'Enter a selling price greater than ₱0.'
                                : null,
                            helperText:
                                f.$1 == cost && previousCosts[product] == null
                                ? 'No previous cost recorded'
                                : null,
                            suffixIcon:
                                f.$1 == cost && previousCosts[product] != null
                                ? TextButton(
                                    onPressed: () => set(
                                      () => cost.text =
                                          (previousCosts[product]! / 100)
                                              .toStringAsFixed(2),
                                    ),
                                    child: Text(
                                      'Previous: ${standardMoney(previousCosts[product]!)}',
                                    ),
                                  )
                                : null,
                            border: const OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ),
                    Builder(
                      builder: (_) {
                        final boxCount =
                            int.tryParse(numericInput(boxes.text)) ?? 0;
                        final perBox = int.tryParse(units.text) ?? 0;
                        final unitCost = parseMoneyCentavos(cost.text) ?? 0;
                        final total = boxCount * perBox;
                        final costBasis = sellingOption().baseQuantity;
                        final totalCost = (total * unitCost / costBasis)
                            .round();
                        return Padding(
                          padding: const EdgeInsets.only(top: 16),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              '${quantityLabel(total)} received\nSupplier cost: ${standardMoney(unitCost)} per ${sellingOption().name}\nTotal Consigned Value: ${standardMoney(totalCost)}',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ),
                        );
                      },
                    ),
                    const Padding(
                      padding: EdgeInsets.only(top: 12),
                      child: Text(
                        'Selling price updates the current Sales price. Previous transactions keep their original prices.',
                      ),
                    ),
                    if (error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(
                          error!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: saving ? null : () => Navigator.maybePop(x),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: saving
                    ? null
                    : () async {
                        final receipt = ConsignmentReceiptDraft(
                          consignorId: party,
                          productId: product,
                          boxes: int.tryParse(numericInput(boxes.text)) ?? 0,
                          unitsPerBox: int.tryParse(units.text) ?? 0,
                          unitCostCentavos: parseMoneyCentavos(cost.text) ?? -1,
                          sellingPriceCentavos:
                              parseMoneyCentavos(sell.text) ?? -1,
                          supplierCostBasisQuantity:
                              sellingOption().baseQuantity,
                          packageName: 'Direct ${unitLabel()}',
                          baseUnitLabel: unitLabel(),
                          priceUnitName: sellingOption().name,
                          notes: notes.text,
                        );
                        if (receipt.boxes <= 0 ||
                            receipt.unitsPerBox <= 0 ||
                            receipt.unitCostCentavos < 0 ||
                            receipt.sellingPriceCentavos <= 0) {
                          set(() => submitted = true);
                          return;
                        }
                        set(() {
                          saving = true;
                          error = null;
                        });
                        try {
                          await widget.repository.receive(receipt);
                          if (x.mounted) Navigator.pop(x, true);
                        } catch (e) {
                          if (x.mounted) {
                            set(() {
                              saving = false;
                              error = _friendly(e);
                            });
                          }
                        }
                      },
                child: saving
                    ? const SizedBox.square(
                        dimension: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Receive'),
              ),
            ],
          ),
        ),
      ),
    );
    if (ok == true && mounted) setState(_reload);
  }

  String _friendly(Object error) => error is InvalidConsignmentOperation
      ? error.message
      : 'Could not save. Please check the details and try again.';
  void _message(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _remit() async {
    final companyId = selectedConsignorId;
    if (companyId == null) return;
    final parties = (await widget.repository.consignors())
        .where((p) => p.id == companyId)
        .toList();
    if (!mounted) return;
    if (parties.isEmpty) {
      _message('Add a supplier before recording a payment.');
      return;
    }
    final balances = await widget.repository.payableByConsignor();
    if (!mounted) return;
    if ((balances[companyId] ?? 0) <= 0) {
      _message('There is no outstanding supplier payable to remit.');
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => RemittanceDialog(
        repository: widget.repository,
        parties: parties,
        balances: balances,
      ),
    );
    if (ok == true && mounted) setState(_reload);
  }

  Future<void> _details(Map<String, Object?> product) async {
    final rows = await widget.repository.productHistory(
      product['product_id']! as int,
      consignorId: selectedConsignorId,
    );
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720, maxHeight: 720),
          child: Column(
            children: [
              ListTile(
                title: Text(
                  product['name']! as String,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                subtitle: Text('${product['consignor_name']} • Past activity'),
                trailing: IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: rows.length,
                  separatorBuilder: (_, _) => const Divider(),
                  itemBuilder: (_, i) {
                    final x = rows[i];
                    final payable = x['payable_centavos']! as int;
                    return ListTile(
                      title: Text(
                        '${x['event_type']} • ${_quantity((x['quantity']! as int).abs(), product['base_unit_label'] as String?)}',
                      ),
                      subtitle: Text(
                        '${displayRecordDate(context, x['occurred_at'])}\nCost ${money(x['unit_cost_centavos']! as int)} • Selling ${money(x['selling_price_centavos']! as int)}',
                      ),
                      trailing: payable == 0
                          ? null
                          : Text(
                              'Payable ${money(payable)}\nMargin ${money(x['margin_centavos']! as int)}',
                              textAlign: TextAlign.end,
                            ),
                    );
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          Navigator.pop(context);
                          await _returnStock(product);
                        },
                        icon: const Icon(Icons.undo),
                        label: const Text('Return Unsold Stock'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Close'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _archiveConsignor(String name) async {
    final id = selectedConsignorId;
    if (id == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Archive Supplier?'),
        content: Text(
          '$name will no longer appear in normal Consignment selections. Deliveries, products, supplier payments, amounts owed, and past records will remain unchanged.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Archive Supplier'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.repository.archiveConsignor(id);
      if (!mounted) return;
      setState(() {
        selectedConsignorId = null;
        _reload();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Supplier archived. Past records were kept.'),
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not archive the supplier. Please try again.'),
          ),
        );
      }
    }
  }

  Future<void> _editConsignor(Map<String, Object?> company) async {
    final categories = await widget.categories.getActive();
    if (!mounted) return;
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => EditConsignorDialog(
        repository: widget.repository,
        categories: categories,
        company: company,
      ),
    );
    if (saved == true && mounted) setState(_reload);
  }

  Future<void> _returnStock(Map<String, Object?> product) async {
    final batches = await widget.repository.returnableBatches(
      product['product_id']! as int,
      consignorId: selectedConsignorId,
    );
    if (!mounted || batches.isEmpty) return;
    var batchId = batches.first['id']! as int;
    final quantity = TextEditingController(), notes = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (_, set) => AlertDialog(
          title: const Text('Return Unsold Stock'),
          content: SizedBox(
            width: 480,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<int>(
                  isExpanded: true,
                  initialValue: batchId,
                  decoration: const InputDecoration(labelText: 'Delivery'),
                  items: batches
                      .map(
                        (b) => DropdownMenuItem(
                          value: b['id']! as int,
                          child: Text(
                            '${b['consignor_name']} • ${b['available']} available',
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (v) => set(() => batchId = v!),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: quantity,
                  inputFormatters: [GuidedInput.whole],
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Units to return',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: notes,
                  decoration: const InputDecoration(
                    labelText: 'Notes (optional)',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final available =
                    batches.firstWhere((b) => b['id'] == batchId)['available']!
                        as int;
                final entered = int.tryParse(quantity.text) ?? 0;
                if (entered > available) {
                  guideStock(context, quantity, available, 1, 'units', false);
                } else if (entered <= 0) {
                  guideInput(
                    context,
                    'Check return quantity',
                    'Enter a whole number from 1 to $available.',
                    controller: quantity,
                    action: 'Edit quantity',
                  );
                } else {
                  Navigator.pop(context, true);
                }
              },
              style: FilledButton.styleFrom(backgroundColor: Colors.red),
              child: const Text('Confirm Return'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) {
      await widget.repository.returnUnits(
        batchId: batchId,
        quantity: int.tryParse(quantity.text) ?? 0,
        notes: notes.text,
      );
      if (mounted) setState(_reload);
    }
  }

  @override
  Widget build(BuildContext context) => _buildConsignment(context);

  static const _headerTitle = Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('Consignment'),
      Text(
        'Track supplier-owned products separately from your inventory',
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.normal),
      ),
    ],
  );

  Widget _buildConsignment(BuildContext context) => SectionBackHandler(
    onBack: () async {
      if (selectedConsignorId == null) return false;
      setState(() {
        selectedConsignorId = null;
        _reload();
      });
      return true;
    },
    child: _buildContent(context),
  );

  Widget _phoneTotals(List<(String, String)> rows) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Column(
          children: [
            for (final (label, value) in rows)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(label, style: theme.textTheme.bodyMedium),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        value,
                        textAlign: TextAlign.end,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildContent(BuildContext context) => Scaffold(
    appBar: AppBar(
      leading: selectedConsignorId == null
          ? null
          : IconButton(
              tooltip: 'Company List',
              icon: const Icon(Icons.arrow_back),
              onPressed: () => setState(() {
                selectedConsignorId = null;
                _reload();
              }),
            ),
      title: PhoneTheme.isPhone(context)
          ? const Text('Consignment')
          : _headerTitle,
      actions: const [HelpButton(topic: HelpTopicId.consignment)],
    ),
    body: FutureBuilder(
      future: _data ??= _load(),
      builder: (_, s) {
        if (s.hasError) {
          return Center(
            child: TextButton(
              onPressed: () => setState(_reload),
              child: const Text('Could not load Consignment. Try again'),
            ),
          );
        }
        if (!s.hasData) return const Center(child: CircularProgressIndicator());
        final phone = PhoneTheme.isPhone(context);
        final overview = s.data!.overview,
            summary = s.data!.summary,
            cards = s.data!.cards,
            companies = s.data!.companies;
        if (selectedConsignorId == null) {
          final visibleCompanies = companies.where((company) {
            final name = (company['name']! as String).toLowerCase();
            return name.contains(_search) &&
                (_filter == 'All' || (company['payable_centavos']! as int) > 0);
          }).toList();
          visibleCompanies.sort(
            (a, b) => switch (_sort) {
              'Amount owed' => (b['payable_centavos']! as int).compareTo(
                a['payable_centavos']! as int,
              ),
              'Stock value' =>
                ((b['stock_value_centavos'] as int?) ?? 0).compareTo(
                  (a['stock_value_centavos'] as int?) ?? 0,
                ),
              _ => (a['name']! as String).toLowerCase().compareTo(
                (b['name']! as String).toLowerCase(),
              ),
            },
          );
          return ListView(
            key: const Key('consignor-company-list'),
            padding: EdgeInsets.all(phone ? 12 : 20),
            children: [
              if (phone)
                _phoneTotals([
                  ('Stock value', money(overview.inventoryValueCentavos)),
                  ('Owed to suppliers', money(overview.payableCentavos)),
                  ('Earnings', money(overview.marginCentavos)),
                ])
              else
                ModuleOverviewPanel(
                  title: 'Consignment Overview',
                  subtitle:
                      'Your consigned stock, supplier balances, and earnings.',
                  metrics: [
                    ModuleOverviewMetric(
                      'Consigned Stock Value',
                      money(overview.inventoryValueCentavos),
                      Icons.inventory_2_outlined,
                      Theme.of(context).colorScheme.primary,
                    ),
                    ModuleOverviewMetric(
                      'Amount Owed to Suppliers',
                      money(overview.payableCentavos),
                      Icons.request_quote_outlined,
                      Theme.of(context).colorScheme.error,
                    ),
                    ModuleOverviewMetric(
                      'Earnings',
                      money(overview.marginCentavos),
                      Icons.trending_up,
                      Theme.of(context).colorScheme.secondary,
                    ),
                  ],
                ),
              SizedBox(height: phone ? 8 : 16),
              LayoutBuilder(
                builder: (context, constraints) => Wrap(
                  spacing: 12,
                  runSpacing: phone ? 0 : 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(
                      width: phone || constraints.maxWidth < 340
                          ? constraints.maxWidth
                          : 340,
                      child: TextField(
                        decoration: const InputDecoration(
                          prefixIcon: Icon(Icons.search),
                          hintText: 'Search suppliers...',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        onChanged: (value) => setState(
                          () => _search = value.trim().toLowerCase(),
                        ),
                      ),
                    ),
                    if (phone) ...[
                      PopupMenuButton<String>(
                        initialValue: _filter,
                        tooltip: 'Filter suppliers',
                        onSelected: (v) => setState(() => _filter = v),
                        itemBuilder: (_) => [
                          for (final v in ['All', 'Amount owed'])
                            PopupMenuItem(value: v, child: Text(v)),
                        ],
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 48),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.filter_list, size: 18),
                              const SizedBox(width: 5),
                              Flexible(
                                child: Text(
                                  _filter == 'All'
                                      ? 'All suppliers'
                                      : 'Amount owed',
                                ),
                              ),
                              const Icon(Icons.arrow_drop_down),
                            ],
                          ),
                        ),
                      ),
                      PopupMenuButton<String>(
                        initialValue: _sort,
                        tooltip: 'Sort suppliers',
                        onSelected: (v) => setState(() => _sort = v),
                        itemBuilder: (_) => [
                          for (final v in [
                            'Name',
                            'Amount owed',
                            'Stock value',
                          ])
                            PopupMenuItem(value: v, child: Text(v)),
                        ],
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 48),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.sort, size: 18),
                              const SizedBox(width: 5),
                              Flexible(child: Text(_sort)),
                              const Icon(Icons.arrow_drop_down),
                            ],
                          ),
                        ),
                      ),
                    ] else ...[
                      DropdownButton<String>(
                        isExpanded: constraints.maxWidth < 600,
                        value: _filter,
                        items: const [
                          DropdownMenuItem(
                            value: 'All',
                            child: Text('Filter: All'),
                          ),
                          DropdownMenuItem(
                            value: 'Amount owed',
                            child: Text('Amount owed'),
                          ),
                        ],
                        onChanged: (value) =>
                            setState(() => _filter = value ?? 'All'),
                      ),
                      DropdownButton<String>(
                        isExpanded: constraints.maxWidth < 600,
                        value: _sort,
                        items: const [
                          DropdownMenuItem(
                            value: 'Name',
                            child: Text('Sort: Name'),
                          ),
                          DropdownMenuItem(
                            value: 'Amount owed',
                            child: Text('Sort: Amount owed'),
                          ),
                          DropdownMenuItem(
                            value: 'Stock value',
                            child: Text('Sort: Stock value'),
                          ),
                        ],
                        onChanged: (value) =>
                            setState(() => _sort = value ?? 'Name'),
                      ),
                    ],
                  ],
                ),
              ),
              SizedBox(height: phone ? 8 : 16),
              Builder(
                builder: (context) {
                  final restockCount = companies.fold<int>(
                    0,
                    (n, x) => n + ((x['restock_count'] as int?) ?? 0),
                  );
                  if (phone) {
                    return Text(
                      restockCount == 0
                          ? 'All products sufficiently stocked'
                          : '$restockCount need restocking',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: restockCount == 0
                            ? null
                            : Theme.of(context).colorScheme.error,
                      ),
                    );
                  }
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 11,
                    ),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primaryContainer
                          .withValues(alpha: .36),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          restockCount == 0
                              ? Icons.verified_outlined
                              : Icons.warning_amber_rounded,
                          color: restockCount == 0
                              ? Theme.of(context).colorScheme.primary
                              : Colors.orange,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            restockCount == 0
                                ? 'All consigned products are sufficiently stocked'
                                : '$restockCount consigned products need replenishment',
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
              SizedBox(height: phone ? 4 : 24),
              LayoutBuilder(
                builder: (context, constraints) {
                  final title = Text(
                    phone ? 'Suppliers' : 'Consignment Suppliers',
                    style: Theme.of(context).textTheme.headlineSmall,
                  );
                  final add = OutlinedButton.icon(
                    onPressed: _addConsignor,
                    icon: const Icon(Icons.business_outlined),
                    label: const Text('Add Supplier'),
                  );
                  if (phone
                      ? constraints.maxWidth <
                            MediaQuery.textScalerOf(context).scale(14) * 19
                      : constraints.maxWidth < 500) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [title, const SizedBox(height: 8), add],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(child: title),
                      add,
                    ],
                  );
                },
              ),
              const SizedBox(height: 12),
              if (visibleCompanies.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(40),
                  child: Center(
                    child: Text(
                      'No suppliers match. Add a supplier or change your search.',
                    ),
                  ),
                ),
              ...visibleCompanies.map(
                (x) => Card(
                  child: phone || MediaQuery.sizeOf(context).width < 600
                      ? InkWell(
                          onTap: () => setState(() {
                            selectedConsignorId = x['id']! as int;
                            _companyTab = 0;
                            _reload();
                          }),
                          child: Padding(
                            padding: EdgeInsets.all(phone ? 12 : 16),
                            child: phone
                                ? Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              x['name']! as String,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .titleMedium,
                                            ),
                                          ),
                                          const Icon(
                                            Icons.chevron_right,
                                            size: 20,
                                          ),
                                        ],
                                      ),
                                      Text(
                                        "${x['product_count']} ${x['product_count'] == 1 ? 'product' : 'products'} • Stock ${money((x['stock_value_centavos'] as int?) ?? 0)}",
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        "Amount owed  ${money(x['payable_centavos']! as int)}",
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelLarge,
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        "Last delivery: ${_shortDate(x['last_receipt_at'])} • Last payment: ${_shortDate(x['last_remittance_at'])}",
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall,
                                      ),
                                    ],
                                  )
                                : Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        x['name']! as String,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium,
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        '${x['product_count']} ${(x['product_count']! as int) == 1 ? 'product' : 'products'} • Active',
                                      ),
                                      Text(
                                        'Stock value: ${money((x['stock_value_centavos'] as int?) ?? 0)}',
                                      ),
                                      Text(
                                        'Last delivery: ${_shortDate(x['last_receipt_at'])}',
                                      ),
                                      Text(
                                        'Last supplier payment: ${_shortDate(x['last_remittance_at'])}',
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        'SUPPLIER PAYABLE',
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelSmall,
                                      ),
                                      Text(
                                        money(x['payable_centavos']! as int),
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium
                                            ?.copyWith(
                                              color: const Color(0xFFF39C4A),
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                    ],
                                  ),
                          ),
                        )
                      : ListTile(
                          contentPadding: const EdgeInsets.all(18),
                          leading: const CircleAvatar(
                            child: Icon(Icons.business),
                          ),
                          title: Text(
                            x['name']! as String,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          subtitle: Text(
                            '${x['product_count']} ${(x['product_count']! as int) == 1 ? 'product' : 'products'}'
                            '${x['default_category_name'] == null ? '' : ' • ${x['default_category_name']}'} • Active\n'
                            'Stock value: ${money((x['stock_value_centavos'] as int?) ?? 0)}\n'
                            'Last delivery: ${_shortDate(x['last_receipt_at'])} • Last supplier payment: ${_shortDate(x['last_remittance_at'])}',
                          ),
                          isThreeLine: true,
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    'SUPPLIER PAYABLE',
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall,
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    money(x['payable_centavos']! as int),
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(
                                          color: const Color(0xFFF39C4A),
                                          fontWeight: FontWeight.w700,
                                        ),
                                  ),
                                ],
                              ),
                              const SizedBox(width: 4),
                              const Icon(Icons.chevron_right),
                            ],
                          ),
                          onTap: () => setState(() {
                            selectedConsignorId = x['id']! as int;
                            _companyTab = 0;
                            _reload();
                          }),
                        ),
                ),
              ),
            ],
          );
        }
        if (summary == null) {
          return const Center(child: CircularProgressIndicator());
        }
        final company = companies.firstWhere(
          (x) => x['id'] == selectedConsignorId,
        );
        return ListView(
          key: const Key('consignor-detail-list'),
          padding: EdgeInsets.all(phone ? 12 : 20),
          children: [
            Text(
              company['name']! as String,
              style: phone
                  ? Theme.of(context).textTheme.headlineSmall
                  : Theme.of(context).textTheme.headlineMedium,
            ),
            if (company['contact_details'] != null)
              Text(company['contact_details']! as String),
            if (company['default_category_name'] != null)
              Text('Default category: ${company['default_category_name']}'),
            if (phone) ...[
              const SizedBox(height: 8),
              _phoneTotals([
                ('Amount owed', money(summary.payableCentavos)),
                (
                  'Products in stock',
                  "${cards.where((p) => (p['remaining']! as int) > 0).length}",
                ),
                ('Stock value', money(summary.inventoryValueCentavos)),
                ('Earnings', money(summary.marginCentavos)),
              ]),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  FilledButton.icon(
                    onPressed: () => _receive(addProduct: true),
                    icon: const Icon(Icons.add),
                    label: const Text('Add Product'),
                  ),
                  PopupMenuButton<VoidCallback>(
                    tooltip: 'Supplier actions',
                    onSelected: (action) => action(),
                    itemBuilder: (_) => [
                      PopupMenuItem(
                        value: () => _receive(),
                        child: const Text('Receive Delivery'),
                      ),
                      PopupMenuItem(
                        value: _remit,
                        child: const Text('Record Supplier Payment'),
                      ),
                      PopupMenuItem(
                        value: () => _editConsignor(company),
                        child: const Text('Edit Supplier'),
                      ),
                      PopupMenuItem(
                        value: () =>
                            _archiveConsignor(company['name']! as String),
                        child: const Text('Archive Supplier'),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 6),
            ] else ...[
              const SizedBox(height: 16),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => setState(() {
                      selectedConsignorId = null;
                      _reload();
                    }),
                    icon: const Icon(Icons.arrow_back),
                    label: const Text('Company List'),
                  ),
                  FilledButton.icon(
                    onPressed: () => _receive(addProduct: true),
                    icon: const Icon(Icons.add),
                    label: const Text('Add Product'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _receive(),
                    icon: const Icon(Icons.add_box),
                    label: const Text('Receive Delivery'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _remit,
                    icon: const Icon(Icons.payments),
                    label: const Text('Record Supplier Payment'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _editConsignor(company),
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text('Edit Supplier'),
                  ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.red.shade700,
                    ),
                    onPressed: () =>
                        _archiveConsignor(company['name']! as String),
                    icon: const Icon(Icons.archive_outlined),
                    label: const Text('Archive Supplier'),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Wrap(
                spacing: 14,
                runSpacing: 14,
                children: [
                  SummaryCard(
                    label: 'Amount Owed to Supplier',
                    value: money(summary.payableCentavos),
                  ),
                  SummaryCard(
                    label: 'Products with Remaining Stock',
                    value:
                        '${cards.where((p) => (p['remaining']! as int) > 0).length}',
                  ),
                  SummaryCard(
                    label: 'Consigned Inventory Value',
                    value: money(summary.inventoryValueCentavos),
                  ),
                  SummaryCard(
                    label: 'Consignment Earnings',
                    value: money(summary.marginCentavos),
                  ),
                ],
              ),
              const SizedBox(height: 24),
            ],
            if (phone || MediaQuery.sizeOf(context).width < 600)
              DropdownButtonFormField<int>(
                isExpanded: true,
                initialValue: _companyTab,
                decoration: const InputDecoration(
                  labelText: 'Supplier section',
                ),
                items: const [
                  DropdownMenuItem(value: 0, child: Text('Products')),
                  DropdownMenuItem(value: 1, child: Text('Deliveries')),
                  DropdownMenuItem(value: 2, child: Text('Supplier Payments')),
                  DropdownMenuItem(value: 3, child: Text('Returns')),
                  DropdownMenuItem(value: 4, child: Text('Archived')),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _companyTab = value);
                },
              )
            else
              SegmentedButton<int>(
                segments: const [
                  ButtonSegment(value: 0, label: Text('Products')),
                  ButtonSegment(value: 1, label: Text('Deliveries')),
                  ButtonSegment(value: 2, label: Text('Supplier Payments')),
                  ButtonSegment(value: 3, label: Text('Returns')),
                  ButtonSegment(value: 4, label: Text('Archived')),
                ],
                selected: {_companyTab},
                onSelectionChanged: (value) =>
                    setState(() => _companyTab = value.single),
              ),
            const SizedBox(height: 12),
            if (_companyTab == 0 && cards.isEmpty)
              const Padding(
                padding: EdgeInsets.all(40),
                child: Center(child: Text('No consignment receipts yet.')),
              ),
            if (_companyTab == 0)
              ...cards.map(
                (x) => Card(
                  child: InkWell(
                    onTap: () => _details(x),
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: SizedBox(
                                  width: 64,
                                  height: 64,
                                  child: ProductImage(
                                    path: (x['photo_path'] as String?) ?? '',
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      x['name']! as String,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleLarge,
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      '${x['consignor_name']} • ${_quantity(x['remaining']! as int, x['base_unit_label'] as String?)} remaining',
                                    ),
                                    Text(
                                      'Received: ${_quantity(x['received']! as int, x['base_unit_label'] as String?)}  •  Sold: ${_quantity(x['sold']! as int, x['base_unit_label'] as String?)}',
                                    ),
                                    Text(
                                      'Selling: ${money(x['selling_price_centavos']! as int)}  •  Cost of sold stock: ${money(x['payable_centavos']! as int)}',
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              FilledButton.icon(
                                onPressed: () => _receive(
                                  initialProductId: x['product_id']! as int,
                                ),
                                icon: const Icon(Icons.add_box_outlined),
                                label: const Text('Receive Again'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            if (_companyTab == 1) _deliveriesTab(selectedConsignorId!),
            if (_companyTab == 2)
              _payableTab(selectedConsignorId!, summary.payableCentavos),
            if (_companyTab == 3) _returnsTab(cards),
            if (_companyTab == 4) _archivedProductsTab(selectedConsignorId!),
          ],
        );
      },
    ),
  );

  Widget _deliveriesTab(
    int consignorId,
  ) => FutureBuilder<List<Map<String, Object?>>>(
    future: widget.repository.deliveriesForConsignor(consignorId),
    builder: (_, snapshot) {
      if (snapshot.hasError) {
        return const Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Could not load deliveries. Reopen this supplier to try again.',
          ),
        );
      }
      if (!snapshot.hasData) {
        return const Padding(
          padding: EdgeInsets.all(32),
          child: Center(child: CircularProgressIndicator()),
        );
      }
      final rows = snapshot.data!;
      if (rows.isEmpty) {
        return const Padding(
          padding: EdgeInsets.all(32),
          child: Center(child: Text('No deliveries yet.')),
        );
      }
      return Column(
        children: rows.map((row) {
          final package = row['package_name'] as String? ?? 'Package';
          final count = row['package_count'] ?? 1;
          final total = row['units_received']! as int;
          final unit = row['base_unit_label'] as String? ?? 'units';
          final direct = package.toLowerCase().startsWith('direct ');
          final totalLabel = _quantity(total, unit);
          return Card(
            child: ListTile(
              leading: const Icon(Icons.local_shipping_outlined),
              title: Text(row['name']! as String),
              subtitle: Text(
                '${direct ? 'Direct count: $totalLabel' : '$count × $package = $totalLabel'}\n${_shortDate(row['received_at'])}',
              ),
              isThreeLine: true,
              trailing: Text(
                'Cost ${money(row['supplier_cost_centavos']! as int)}\nper ${row['price_unit_name'] ?? unit}',
                textAlign: TextAlign.end,
              ),
            ),
          );
        }).toList(),
      );
    },
  );

  Widget _payableTab(
    int consignorId,
    int payable,
  ) => FutureBuilder<List<Map<String, Object?>>>(
    future: widget.repository.remittancesForConsignor(consignorId),
    builder: (_, snapshot) {
      if (snapshot.hasError) {
        return const Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Could not load supplier payments. Reopen this supplier to try again.',
          ),
        );
      }
      if (!snapshot.hasData) {
        return const Padding(
          padding: EdgeInsets.all(32),
          child: Center(child: CircularProgressIndicator()),
        );
      }
      final rows = snapshot.data!;
      final compact = MediaQuery.sizeOf(context).width < 420;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            child: compact
                ? Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Row(
                          children: [
                            Icon(Icons.account_balance_wallet_outlined),
                            SizedBox(width: 10),
                            Expanded(child: Text('Amount Owed to Supplier')),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Align(
                          alignment: Alignment.centerRight,
                          child: Text(
                            money(payable),
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                        ),
                      ],
                    ),
                  )
                : ListTile(
                    leading: const Icon(Icons.account_balance_wallet_outlined),
                    title: const Text('Amount Owed to Supplier'),
                    trailing: Text(
                      money(payable),
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
          ),
          const SizedBox(height: 8),
          Text(
            'Supplier Payment History',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          if (rows.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text('No supplier payments recorded.'),
            ),
          ...rows.map(
            (row) => ListTile(
              leading: const Icon(Icons.payments_outlined),
              title: Text(money(row['amount_centavos']! as int)),
              subtitle: Text(
                '${_shortDate(row['remitted_at'])}${(row['notes'] as String?)?.trim().isNotEmpty == true ? ' • ${row['notes']}' : ''}',
              ),
            ),
          ),
        ],
      );
    },
  );

  Widget _returnsTab(List<Map<String, Object?>> cards) {
    final returnable = cards
        .where((x) => (x['remaining']! as int) > 0)
        .toList();
    if (returnable.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(32),
        child: Center(child: Text('No stock is available to return.')),
      );
    }
    return Column(
      children: returnable
          .map(
            (x) => Card(
              child: ListTile(
                leading: const Icon(Icons.assignment_return_outlined),
                title: Text(x['name']! as String),
                subtitle: Text(
                  '${_quantity(x['remaining']! as int, x['base_unit_label'] as String?)} available to return',
                ),
                trailing: OutlinedButton(
                  onPressed: () => _details(x),
                  child: const Text('View / Return'),
                ),
              ),
            ),
          )
          .toList(),
    );
  }

  Widget _archivedProductsTab(
    int consignorId,
  ) => FutureBuilder<List<Map<String, Object?>>>(
    future: widget.repository.archivedProductCardsForConsignor(consignorId),
    builder: (_, snapshot) {
      if (snapshot.hasError) {
        return const Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Could not load archived products. Reopen this supplier to try again.',
          ),
        );
      }
      if (!snapshot.hasData) {
        return const Padding(
          padding: EdgeInsets.all(32),
          child: Center(child: CircularProgressIndicator()),
        );
      }
      final rows = snapshot.data!;
      if (rows.isEmpty) {
        return const Padding(
          padding: EdgeInsets.all(32),
          child: Center(child: Text('No archived consignment products.')),
        );
      }
      return Column(
        children: rows
            .map(
              (x) => Card(
                child: ListTile(
                  leading: const Icon(Icons.archive_outlined),
                  title: Text(x['name']! as String),
                  subtitle: Text(
                    'Archived product\nReceived: ${_quantity(x['received']! as int, x['base_unit_label'] as String?)}   Remaining: ${_quantity(x['remaining']! as int, x['base_unit_label'] as String?)}   Sold: ${_quantity(x['sold']! as int, x['base_unit_label'] as String?)}',
                  ),
                  trailing: OutlinedButton(
                    onPressed: () => _details(x),
                    child: const Text('View / Return'),
                  ),
                  onTap: () => _details(x),
                  isThreeLine: true,
                ),
              ),
            )
            .toList(),
      );
    },
  );

  String _shortDate(Object? value) => value == null
      ? 'None'
      : MaterialLocalizations.of(context)
            .formatShortDate(DateTime.parse(value as String).toLocal());

  String _quantity(int amount, String? unit) {
    if (unit == 'g') return '${standardNumber(amount / 1000)} kg';
    if (unit == 'mL') return '${standardNumber(amount / 1000)} L';
    final label = unit ?? 'unit';
    return '${standardNumber(amount)} $label${amount == 1 ? '' : 's'}';
  }
}
