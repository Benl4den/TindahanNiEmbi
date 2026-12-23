import 'package:tindahan_ni_embi/widgets/input_guidance.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/phone_theme.dart';

import 'package:flutter/services.dart';

import '../../../widgets/product_image.dart';

import '../../../core/constants/app_strings.dart';
import '../../../core/formatters/number_format.dart';
import '../../../models/inventory_movement.dart';
import '../../../core/formatters/display_labels.dart';
import '../../../models/product.dart';
import '../../../repositories/inventory_repository.dart';
import '../../help/help_button.dart';
import '../../help/help_content.dart';

class _CorrectStockDialog extends StatefulWidget {
  const _CorrectStockDialog({required this.product, required this.repository});
  final Product product;
  final InventoryRepository repository;

  @override
  State<_CorrectStockDialog> createState() => _CorrectStockDialogState();
}

class _CorrectStockDialogState extends State<_CorrectStockDialog> {
  final quantity = TextEditingController();
  final otherReason = TextEditingController();
  bool adding = false;
  bool saving = false;
  bool submitted = false;
  String? reason;
  String? error;

  String? get quantityError {
    if (!submitted) return null;
    if (quantity.text.trim().isEmpty) return 'Enter a quantity.';
    if (amount == null || amount! <= 0) {
      return 'Quantity must be greater than zero.';
    }
    if (newStock! < 0) return 'Cannot remove more than current stock.';
    return null;
  }

  String? get reasonError =>
      submitted && reason == null ? 'Choose a reason.' : null;
  String? get otherReasonError =>
      submitted && reason == 'Other' && otherReason.text.trim().isEmpty
      ? 'Describe the reason.'
      : null;

  List<String> get reasons => adding
      ? const ['Physical Count Correction', 'Previously Missed Stock', 'Other']
      : const [
          'Damaged',
          'Expired',
          'Missing / Lost',
          'Physical Count Correction',
          'Other',
        ];

  int? get amount => int.tryParse(quantity.text.trim());
  int? get newStock {
    final value = amount;
    if (value == null || value <= 0) return null;
    return widget.product.currentQuantity + (adding ? value : -value);
  }

  @override
  void dispose() {
    quantity.dispose();
    otherReason.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (saving) return;
    setState(() {
      submitted = true;
      error = null;
    });
    final value = amount;
    if (quantityError != null ||
        reasonError != null ||
        otherReasonError != null) {
      await guideInput(
        context,
        'Check the stock adjustment',
        quantityError ?? reasonError ?? otherReasonError!,
        controller: quantityError != null
            ? quantity
            : otherReasonError != null
            ? otherReason
            : null,
        action: quantityError != null ? 'Edit quantity' : 'Review reason',
      );
      return;
    }
    if (value != null &&
        value > 0 &&
        widget.product.currentQuantity > 0 &&
        value * 2 >= widget.product.currentQuantity) {
      final ok = await guideInput(
        context,
        'Review large stock adjustment',
        'This changes at least half of the current stock. ${productQuantityText(widget.product, widget.product.currentQuantity)} will become ${productQuantityText(widget.product, newStock!)}.',
        controller: quantity,
        action: 'Edit quantity',
        suggestion: 'Confirm adjustment',
      );
      if (!mounted || !ok || saving) return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await widget.repository.adjust(
        productId: widget.product.id,
        quantityChange: adding ? value! : -value!,
        reason: reason == 'Other'
            ? 'Other: ${otherReason.text.trim()}'
            : reason!,
        expectedCurrentQuantity: widget.product.currentQuantity,
      );
      if (mounted) {
        Navigator.pop(context, true);
      }
    } on InvalidInventoryOperation catch (e) {
      if (mounted) {
        setState(() {
          saving = false;
          error = e.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          saving = false;
          error = 'Could not correct stock. Please try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: const Text('Correct Stock'),
    content: SizedBox(
      width: 500,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.product.name,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          const Text(
            'Use this for physical count differences, damage, or missing stock. Purchases belong in Stock In.',
          ),
          const SizedBox(height: 16),
          if (MediaQuery.sizeOf(context).width < 420)
            DropdownButtonFormField<bool>(
              isExpanded: true,
              initialValue: adding,
              decoration: const InputDecoration(
                labelText: 'Stock correction',
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(value: false, child: Text('Remove stock')),
                DropdownMenuItem(value: true, child: Text('Add stock')),
              ],
              onChanged: saving
                  ? null
                  : (value) {
                      if (value == null) return;
                      setState(() {
                        adding = value;
                        reason = null;
                        error = null;
                      });
                    },
            )
          else
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(
                  value: false,
                  label: Text('Remove stock'),
                  icon: Icon(Icons.remove),
                ),
                ButtonSegment(
                  value: true,
                  label: Text('Add stock'),
                  icon: Icon(Icons.add),
                ),
              ],
              selected: {adding},
              onSelectionChanged: saving
                  ? null
                  : (selection) => setState(() {
                      adding = selection.first;
                      reason = null;
                      error = null;
                    }),
            ),
          const SizedBox(height: 16),
          TextField(
            controller: quantity,
            keyboardType: TextInputType.number,
            inputFormatters: [GuidedInput.whole],
            onChanged: (_) => setState(() => error = null),
            decoration: InputDecoration(
              labelText: 'Quantity (${widget.product.baseUnitLabel})',
              border: const OutlineInputBorder(),
              errorText: quantityError,
            ),
          ),
          const SizedBox(height: 14),
          DropdownButtonFormField<String>(
            isExpanded: true,
            key: ValueKey(adding),
            initialValue: reason,
            decoration: InputDecoration(
              labelText: 'Reason',
              border: const OutlineInputBorder(),
              errorText: reasonError,
            ),
            items: reasons
                .map((r) => DropdownMenuItem(value: r, child: Text(r)))
                .toList(),
            onChanged: saving
                ? null
                : (value) => setState(() {
                    reason = value;
                    error = null;
                  }),
          ),
          if (reason == 'Other') ...[
            const SizedBox(height: 14),
            TextField(
              controller: otherReason,
              maxLines: 2,
              onChanged: (_) => setState(() => error = null),
              decoration: InputDecoration(
                labelText: 'Describe the reason',
                border: const OutlineInputBorder(),
                errorText: otherReasonError,
              ),
            ),
          ],
          const SizedBox(height: 16),
          Text(
            'Current: ${productQuantityText(widget.product, widget.product.currentQuantity)}',
          ),
          Text(
            'Change: ${amount == null || amount == 0 ? '—' : '${adding ? '+' : '-'}${productQuantityText(widget.product, amount!)}'}',
          ),
          Text(
            'New stock: ${newStock == null || newStock! < 0 ? '—' : productQuantityText(widget.product, newStock!)}',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          if (error != null) ...[
            const SizedBox(height: 12),
            Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: saving ? null : () => Navigator.pop(context, false),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: saving ? null : save,
        child: Text(saving ? 'Saving…' : 'Confirm Correction'),
      ),
    ],
  );
}

class InventoryScreen extends StatefulWidget {
  const InventoryScreen({
    super.key,
    required this.repository,
    this.openStockIn = false,
  });
  final InventoryRepository repository;
  final bool openStockIn;
  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  late Future<List<Product>> _products;
  late Future<List<InventoryMovement>> _history;
  late Future<OwnedInventorySummary> _summary;
  late Future<Map<int, OwnedInventoryProductValue>> _productValues;
  late Future<OwnedInventoryHealth> _health;
  final _search = TextEditingController();
  ProductStockStatus? _status;
  final _toolbarKey = GlobalKey();
  String? _healthFilter;
  String _sort = 'Name';
  String _ownership = 'All products';
  @override
  void initState() {
    super.initState();
    _reload();
    if (widget.openStockIn) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _chooseAndPost());
    }
  }

  void _reload() {
    _products = widget.repository.current();
    _history = widget.repository.history();
    _loadProValues();
  }

  void _loadProValues() {
    _health = widget.repository.ownedHealth(includeRecentSales: true);
    _summary = widget.repository.ownedSummary();
    _productValues = widget.repository.ownedProductValues();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _chooseAndPost({int? initialProductId}) async {
    late final List<Product> products;
    try {
      final results = await Future.wait([
        widget.repository.current(),
        widget.repository.ownedHealth(),
      ]);
      final ownedIds = (results[1] as OwnedInventoryHealth).productIds;
      products = (results[0] as List<Product>)
          .where((product) => ownedIds.contains(product.id))
          .toList();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not load owned products. Please try again.'),
          ),
        );
      }
      return;
    }
    if (!mounted) return;
    if (products.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'No owned products available for Stock In. Use Consignment for supplier-owned stock.',
          ),
        ),
      );
      return;
    }
    var productId = products.any((p) => p.id == initialProductId)
        ? initialProductId!
        : products.first.id;
    final quantity = TextEditingController();
    final cost = TextEditingController();
    final notes = TextEditingController();
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          scrollable: true,
          title: const Text(AppStrings.stockIn),
          content: SizedBox(
            width: 520,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<int>(
                  isExpanded: true,
                  initialValue: productId,
                  decoration: const InputDecoration(
                    labelText: AppStrings.products,
                    border: OutlineInputBorder(),
                  ),
                  items: products
                      .map(
                        (p) => DropdownMenuItem(
                          value: p.id,
                          child: Text(
                            '${p.name} (${productQuantityText(p, p.currentQuantity)})',
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (v) => setDialogState(() => productId = v!),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: quantity,
                  keyboardType: TextInputType.number,
                  inputFormatters: [GuidedInput.whole],
                  decoration: const InputDecoration(
                    labelText: AppStrings.quantity,
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  inputFormatters: [GuidedInput.money],
                  controller: cost,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: AppStrings.unitCost,
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: notes,
                  decoration: const InputDecoration(
                    labelText: AppStrings.notes,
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
                if ((int.tryParse(quantity.text) ?? 0) <= 0) {
                  guideInput(
                    context,
                    'Check quantity',
                    'Enter a positive whole number like 1 or 5.',
                    controller: quantity,
                    action: 'Edit quantity',
                  );
                  return;
                }
                if (cost.text.isNotEmpty &&
                    parseMoneyCentavos(cost.text) == null) {
                  guideInput(
                    context,
                    'Check unit cost',
                    'Enter a peso amount like 12.50 or leave the optional cost blank.',
                    controller: cost,
                    action: 'Edit cost',
                  );
                  return;
                }
                Navigator.pop(context, true);
              },
              child: const Text(AppStrings.confirm),
            ),
          ],
        ),
      ),
    );
    if (saved != true) return;
    final amount = int.tryParse(quantity.text) ?? 0;
    try {
      final rawCost = cost.text.trim();
      if (rawCost.isNotEmpty &&
          !RegExp(r'^(?:[0-9]{1,12}(?:\.[0-9]{0,2})?|\.[0-9]{1,2})$')
              .hasMatch(rawCost)) {
        throw const InvalidInventoryOperation('Enter a unit cost like 12.50.');
      }
      final parts = rawCost.split('.');
      final centavos = rawCost.isEmpty
          ? null
          : int.parse('0${parts.first}') * 100 +
                (parts.length == 1
                    ? 0
                    : int.parse(parts.last.padRight(2, '0')));
      await widget.repository.stockIn(
        productId: productId,
        quantity: amount,
        unitCostCentavos: centavos,
        notes: notes.text,
      );
      if (mounted) {
        setState(_reload);
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text(AppStrings.stockSaved)));
      }
    } on InvalidInventoryOperation catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text(AppStrings.couldNotSave)));
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text(AppStrings.inventory),
      actions: [
        const HelpButton(topic: HelpTopicId.inventory),
        if (MediaQuery.sizeOf(context).width < 600)
          IconButton(
            tooltip: 'Inventory History',
            onPressed: _showHistory,
            icon: const Icon(Icons.history),
          )
        else
          TextButton.icon(
            onPressed: _showHistory,
            icon: const Icon(Icons.history),
            label: const Text('Inventory History'),
          ),
        const SizedBox(width: 8),
      ],
    ),
    body: SafeArea(child: _inventoryBody()),
  );

  Widget _inventoryBody() => FutureBuilder<List<Product>>(
    future: _products,
    builder: (_, products) {
      if (products.hasError) {
        return Center(
          child: TextButton(
            onPressed: () => setState(_reload),
            child: const Text('Could not load inventory. Try again'),
          ),
        );
      }
      if (!products.hasData) {
        return const Center(child: CircularProgressIndicator());
      }
      final visible = _filterAndSort(products.data!);
      return FutureBuilder<OwnedInventoryHealth>(
        future: _health,
        builder: (_, healthSnapshot) {
          if (healthSnapshot.hasError) {
            return const Text('Could not load inventory status. Try again.');
          }
          if (!healthSnapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final health = healthSnapshot.data!;
          return FutureBuilder<OwnedInventorySummary>(
            future: _summary,
            builder: (_, summarySnapshot) {
              if (summarySnapshot.hasError) {
                return const Text(
                  'Inventory values are temporarily unavailable.',
                );
              }
              if (!summarySnapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              return FutureBuilder<Map<int, OwnedInventoryProductValue>>(
                future: _productValues,
                builder: (_, values) {
                  if (values.hasError) {
                    return const Text(
                      'Could not load product values. Try again.',
                    );
                  }
                  if (!values.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final productValues = values.data!;
                  final pool = visible.where((product) {
                    final owned = health.productIds.contains(product.id);
                    return _ownership == 'All products' ||
                        (_ownership == 'Owned products' && owned) ||
                        (_ownership == 'Consigned products' && !owned);
                  }).toList();
                  final filtered = pool
                      .where(
                        (p) => switch (_healthFilter) {
                          'Active' => p.currentQuantity > 0,
                          'No Recent Sales' => health.inactiveIds.contains(
                            p.id,
                          ),
                          _ => _status == null || p.stockStatus == _status,
                        },
                      )
                      .toList();
                  int count(ProductStockStatus status) =>
                      pool.where((p) => p.stockStatus == status).length;
                  final phone = PhoneTheme.isPhone(context);
                  final pad = phone ? 12.0 : 16.0;
                  final toolbar = ColoredBox(
                    key: _toolbarKey,
                    color: Theme.of(context).scaffoldBackgroundColor,
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: pad,
                        vertical: 6,
                      ),
                      child: _inventoryToolbar(),
                    ),
                  );
                  return CustomScrollView(
                    slivers: [
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(pad, 8, pad, 4),
                          child: Column(
                            children: [
                              if (phone)
                                ExpansionTile(
                                  tilePadding: EdgeInsets.zero,
                                  title: const Text('Owned Inventory Summary'),
                                  children: [
                                    _summaryCards(summarySnapshot.data!),
                                  ],
                                )
                              else
                                _summaryCards(summarySnapshot.data!),
                              _inventoryHealth(health),
                            ],
                          ),
                        ),
                      ),
                      if (MediaQuery.sizeOf(context).height -
                                  MediaQuery.viewInsetsOf(context).bottom >
                              460 &&
                          MediaQuery.textScalerOf(context).scale(14) <= 20)
                        PinnedHeaderSliver(child: toolbar)
                      else
                        SliverToBoxAdapter(child: toolbar),
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(pad, 0, pad, 24),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                spacing: 6,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  _filterChip('All (${pool.length})', null),
                                  _filterChip(
                                    'Low Stock (${count(ProductStockStatus.lowStock)})',
                                    ProductStockStatus.lowStock,
                                  ),
                                  _filterChip(
                                    'Out of Stock (${count(ProductStockStatus.outOfStock)})',
                                    ProductStockStatus.outOfStock,
                                  ),
                                  if (_healthFilter != null)
                                    InputChip(
                                      label: Text(
                                        '$_healthFilter (${filtered.length})',
                                      ),
                                      onDeleted: () =>
                                          setState(() => _healthFilter = null),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              _productList(
                                filtered,
                                productValues,
                                health.productIds,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  );
                },
              );
            },
          );
        },
      );
    },
  );

  Widget _filterChip(String label, ProductStockStatus? value) => ChoiceChip(
    label: Text(label),
    selected: _healthFilter == null && _status == value,
    onSelected: (_) => setState(() {
      _healthFilter = null;
      _status = value;
    }),
  );

  Widget _inventoryToolbar() {
    final search = TextField(
      controller: _search,
      onChanged: (_) => setState(() {}),
      decoration: const InputDecoration(
        prefixIcon: Icon(Icons.search),
        labelText: 'Search inventory',
        hintText: 'Product name',
      ),
    );
    final filter = PopupMenuButton<String>(
      onSelected: (value) => setState(() {
        _healthFilter = null;
        _ownership = value;
      }),
      itemBuilder: (_) => const [
        PopupMenuItem(value: 'All products', child: Text('All products')),
        PopupMenuItem(value: 'Owned products', child: Text('Owned products')),
        PopupMenuItem(
          value: 'Consigned products',
          child: Text('Consigned products'),
        ),
      ],
      child: _toolbarButton(
        Icons.filter_alt_outlined,
        _ownership == 'All products' ? 'Filter' : _ownership,
      ),
    );
    final sort = PopupMenuButton<String>(
      onSelected: (value) => setState(() => _sort = value),
      itemBuilder: (_) => const [
        PopupMenuItem(value: 'Name', child: Text('Name')),
        PopupMenuItem(value: 'Lowest Stock', child: Text('Lowest Stock')),
        PopupMenuItem(value: 'Highest Stock', child: Text('Highest Stock')),
        PopupMenuItem(
          value: 'Recently Updated',
          child: Text('Recently Updated'),
        ),
      ],
      child: _toolbarButton(Icons.sort, 'Sort: $_sort'),
    );
    return LayoutBuilder(
      builder: (_, box) {
        if (box.maxWidth >=
            580 * MediaQuery.textScalerOf(context).scale(14) / 14) {
          return Row(
            children: [
              Expanded(child: search),
              const SizedBox(width: 12),
              Flexible(child: filter),
              const SizedBox(width: 12),
              Flexible(child: sort),
            ],
          );
        }
        return Column(
          children: [
            search,
            const SizedBox(height: 10),
            Wrap(spacing: 10, runSpacing: 8, children: [filter, sort]),
          ],
        );
      },
    );
  }

  Widget _toolbarButton(IconData icon, String label) => Container(
    constraints: const BoxConstraints(minHeight: 52),
    padding: const EdgeInsets.symmetric(horizontal: 16),
    decoration: BoxDecoration(
      border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 20),
        const SizedBox(width: 8),
        Flexible(
          child: Text(label, style: Theme.of(context).textTheme.labelLarge),
        ),
        const SizedBox(width: 6),
        const Icon(Icons.keyboard_arrow_down, size: 18),
      ],
    ),
  );

  List<Product> _filterAndSort(List<Product> source) {
    final query = _search.text.trim().toLowerCase();
    final products = source
        .where((p) => (query.isEmpty || p.name.toLowerCase().contains(query)))
        .toList();
    products.sort(
      (a, b) => switch (_sort) {
        'Lowest Stock' => a.currentQuantity.compareTo(b.currentQuantity),
        'Highest Stock' => b.currentQuantity.compareTo(a.currentQuantity),
        'Recently Updated' => b.updatedAt.compareTo(a.updatedAt),
        _ => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
      },
    );
    return products;
  }

  Widget _tiles(List<Widget> tiles, double minimum) => LayoutBuilder(
    builder: (_, box) {
      final unit = minimum * MediaQuery.textScalerOf(context).scale(14) / 14;
      final columns = box.maxWidth >= 4 * unit + 24
          ? 4
          : box.maxWidth >= 2 * unit + 8
          ? 2
          : 1;
      return Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final tile in tiles)
            SizedBox(
              width: (box.maxWidth - 8 * (columns - 1)) / columns,
              child: tile,
            ),
        ],
      );
    },
  );

  Widget _summaryCards(OwnedInventorySummary s) {
    final theme = Theme.of(context);
    final sales = s.potentialSalesValueCentavos;
    final profit = s.potentialGrossProfitCentavos;
    Widget metric(
      String title,
      String value,
      String help,
      MaterialColor color,
    ) => Material(
      color: color.withValues(alpha: .08),
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 8, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(title, style: theme.textTheme.labelLarge)),
                Tooltip(
                  message: help,
                  triggerMode: TooltipTriggerMode.tap,
                  child: const Padding(
                    padding: EdgeInsets.all(6),
                    child: Icon(Icons.info_outline, size: 18),
                  ),
                ),
              ],
            ),
            Text(
              value,
              style: theme.textTheme.titleLarge?.copyWith(
                color: theme.brightness == Brightness.dark
                    ? color.shade200
                    : color.shade900,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!PhoneTheme.isPhone(context))
          Text('Owned Inventory Summary', style: theme.textTheme.titleMedium),
        const Text('Consignment stock excluded'),
        const SizedBox(height: 6),
        _tiles([
          metric(
            'Current Inventory Cost',
            standardMoney(s.inventoryCostCentavos),
            'Owned stock at current purchase costs.',
            Colors.orange,
          ),
          metric(
            'Potential Sales',
            standardMoney(sales),
            'Estimated sales at default selling prices.',
            Colors.blue,
          ),
          metric(
            'Gross Profit',
            standardMoney(profit),
            'Potential sales less stock cost, before expenses.',
            profit < 0 ? Colors.red : Colors.green,
          ),
          metric(
            'Profit Margin',
            sales > 0 ? '${(100 * profit / sales).toStringAsFixed(2)}%' : '—',
            'Estimated gross profit divided by potential sales. Requires positive sales.',
            Colors.purple,
          ),
        ], 158),
      ],
    );
  }

  Widget _inventoryHealth(OwnedInventoryHealth health) {
    final theme = Theme.of(context);
    Widget tile(
      String label,
      int count,
      MaterialColor color, [
      ProductStockStatus? status,
    ]) => Material(
      color: color.withValues(alpha: .09),
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => setState(() {
          _search.clear();
          _ownership = 'Owned products';
          _status = status;
          _healthFilter = status == null ? label : null;
        }),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(
            children: [
              Text(
                '$count',
                style: theme.textTheme.titleLarge?.copyWith(
                  color: theme.brightness == Brightness.dark
                      ? color.shade200
                      : color.shade900,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(child: Text(label, style: theme.textTheme.labelMedium)),
            ],
          ),
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        Text('Inventory Health', style: theme.textTheme.titleMedium),
        const SizedBox(height: 2),
        Text('Owned stock', style: theme.textTheme.bodySmall),
        const SizedBox(height: 6),
        _tiles([
          tile('Active', health.activeProducts, Colors.green),
          tile(
            'Low Stock',
            health.lowStock,
            Colors.orange,
            ProductStockStatus.lowStock,
          ),
          tile(
            'Out of Stock',
            health.outOfStock,
            Colors.red,
            ProductStockStatus.outOfStock,
          ),
          Tooltip(
            message: 'In stock with no sales in the last 30 days',
            child: tile('No Recent Sales', health.noRecentSales, Colors.purple),
          ),
        ], 132),
      ],
    );
  }

  String _movementQuantity(InventoryMovement movement, int quantity) =>
      baseQuantityText(
        quantity,
        baseUnitCode: movement.baseUnitCode,
        baseUnitLabel: movement.baseUnitLabel,
      );

  Widget _productList(
    List<Product> products,
    Map<int, OwnedInventoryProductValue> values,
    Set<int> ownedIds,
  ) => products.isEmpty
      ? const Padding(
          padding: EdgeInsets.all(40),
          child: Center(child: Text('No products match these filters.')),
        )
      : Column(
          children: products.map((p) {
            final out = p.currentQuantity == 0;
            final low = !out && p.currentQuantity <= p.minimumStockLevel;
            final value = values[p.id];
            final statusLabel = out
                ? 'Out of Stock'
                : low
                ? 'Low Stock'
                : 'In Stock';
            return Card(
              elevation: 0,
              margin: const EdgeInsets.only(bottom: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
              ),
              child: LayoutBuilder(
                builder: (_, box) =>
                    PhoneTheme.isPhone(context) ||
                        box.maxWidth < 480 ||
                        MediaQuery.textScalerOf(context).scale(14) > 18
                    ? _phoneInventory(
                        product: p,
                        value: value,
                        owned: ownedIds.contains(p.id),
                        status: statusLabel,
                        out: out,
                        low: low,
                      )
                    : box.maxWidth >= 1050
                    ? _wideProductRow(
                        p,
                        value,
                        ownedIds.contains(p.id),
                        statusLabel,
                        out,
                        low,
                      )
                    : _compactProductCard(
                        p,
                        value,
                        ownedIds.contains(p.id),
                        statusLabel,
                        out,
                        low,
                      ),
              ),
            );
          }).toList(),
        );

  Widget _wideProductRow(
    Product product,
    OwnedInventoryProductValue? value,
    bool owned,
    String status,
    bool out,
    bool low,
  ) => Padding(
    padding: const EdgeInsets.all(14),
    child: Row(
      children: [
        Expanded(flex: 4, child: _productIdentity(product, owned, value)),
        const VerticalDivider(width: 24),
        if (value == null)
          const Expanded(
            flex: 3,
            child: Text(
              'Supplier-owned stock • excluded from owned inventory values',
            ),
          )
        else ...[
          Expanded(
            child: _valueCell(
              'Current Stock Cost',
              value.currentStockCostCentavos,
            ),
          ),
          Expanded(
            child: _valueCell(
              'Potential Sales Value',
              value.potentialSalesValueCentavos,
            ),
          ),
          Expanded(
            child: _valueCell(
              'Potential Gross Profit',
              value.potentialGrossProfitCentavos,
            ),
          ),
        ],
        const VerticalDivider(width: 24),
        SizedBox(width: 150, child: _stockCell(product, status, out, low)),
        _productMenu(product, owned: owned),
      ],
    ),
  );

  Widget _phoneInventory({
    required Product product,
    required OwnedInventoryProductValue? value,
    required bool owned,
    required String status,
    required bool out,
    required bool low,
  }) {
    final theme = Theme.of(context);
    final color = out
        ? theme.colorScheme.error
        : low
        ? (theme.brightness == Brightness.dark
              ? Colors.orange.shade200
              : Colors.orange.shade900)
        : theme.colorScheme.primary;
    Widget metric(String label, int amount, {bool strong = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(child: Text(label, style: theme.textTheme.bodySmall)),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              standardMoney(amount),
              textAlign: TextAlign.end,
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: strong ? FontWeight.bold : FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: _productIdentity(product, owned, value)),
              _productMenu(product, owned: owned),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: color.withValues(alpha: .10),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    productQuantityText(product, product.currentQuantity),
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Flexible(
                  child: Text(
                    status,
                    textAlign: TextAlign.end,
                    style: theme.textTheme.labelLarge?.copyWith(color: color),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          if (value == null)
            const Text(
              'Supplier-owned stock • excluded from owned inventory values',
            )
          else ...[
            metric('Current Stock Cost', value.currentStockCostCentavos),
            metric('Potential Sales Value', value.potentialSalesValueCentavos),
            metric(
              'Potential Gross Profit',
              value.potentialGrossProfitCentavos,
              strong: true,
            ),
          ],
        ],
      ),
    );
  }

  Widget _compactProductCard(
    Product product,
    OwnedInventoryProductValue? value,
    bool owned,
    String status,
    bool out,
    bool low,
  ) => Padding(
    padding: const EdgeInsets.all(16),
    child: Column(
      children: [
        Row(
          children: [
            Expanded(child: _productIdentity(product, owned, value)),
            SizedBox(width: 130, child: _stockCell(product, status, out, low)),
            _productMenu(product, owned: owned),
          ],
        ),
        const Divider(height: 18),
        if (value == null)
          const Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'Supplier-owned stock • excluded from owned inventory values',
            ),
          )
        else
          Wrap(
            spacing: 24,
            runSpacing: 12,
            children: [
              _valueCell('Current Stock Cost', value.currentStockCostCentavos),
              _valueCell(
                'Potential Sales Value',
                value.potentialSalesValueCentavos,
              ),
              _valueCell(
                'Potential Gross Profit',
                value.potentialGrossProfitCentavos,
              ),
            ],
          ),
      ],
    ),
  );

  Widget _productIdentity(
    Product product,
    bool owned,
    OwnedInventoryProductValue? value,
  ) {
    final packageSize = product.defaultPurchaseBaseQuantity ?? 1;
    final costPerUnit =
        (product.purchasePriceCentavos * (value?.saleSize ?? 1) / packageSize)
            .round();
    final rawUnit = value?.saleUnit ?? product.baseUnitLabel;
    final unit = rawUnit.toLowerCase() == 'pc' ? 'piece' : rawUnit;
    return Row(
      children: [
        Semantics(
          image: true,
          label: '${product.name} product image',
          child: SizedBox(
            width: PhoneTheme.isPhone(context) ? 48 : 72,
            height: PhoneTheme.isPhone(context) ? 48 : 72,
            child: ProductImage(path: product.photoPath, borderRadius: 12),
          ),
        ),
        SizedBox(width: PhoneTheme.isPhone(context) ? 10 : 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                product.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              Text(
                !owned
                    ? 'Supplier-owned inventory'
                    : 'Cost: ${standardMoney(costPerUnit)} / $unit',
              ),
              Text(
                owned
                    ? 'Sell: ${standardMoney(product.sellingPriceCentavos)} / $unit'
                    : 'Default selling price ${standardMoney(product.sellingPriceCentavos)}',
              ),
              if (owned)
                Text(
                  'Profit ${standardMoney(product.sellingPriceCentavos - costPerUnit)} / $unit',
                  style: TextStyle(
                    color: product.sellingPriceCentavos < costPerUnit
                        ? Theme.of(context).colorScheme.error
                        : Theme.of(context).colorScheme.primary,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _valueCell(String label, int amount) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 4),
        Text(
          standardMoney(amount),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.titleMedium,
        ),
      ],
    ),
  );

  Widget _stockCell(Product product, String status, bool out, bool low) {
    final quantityDisplay = productQuantityText(
      product,
      product.currentQuantity,
    );
    final split = quantityDisplay.indexOf(' ');
    final color = out
        ? Theme.of(context).colorScheme.error
        : low
        ? Colors.orange.shade700
        : Theme.of(context).colorScheme.primary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          split < 0 ? quantityDisplay : quantityDisplay.substring(0, split),
          style: Theme.of(context).textTheme.headlineMedium
              ?.copyWith(color: color, fontWeight: FontWeight.w700),
        ),
        Text(split < 0 ? '' : quantityDisplay.substring(split + 1)),
        const SizedBox(height: 4),
        Chip(
          label: Text(status),
          side: BorderSide.none,
          backgroundColor: color.withValues(alpha: .16),
          labelStyle: TextStyle(color: color, fontWeight: FontWeight.w700),
          visualDensity: VisualDensity.compact,
        ),
      ],
    );
  }

  Widget _productMenu(
    Product product, {
    required bool owned,
  }) => PopupMenuButton<String>(
    tooltip: 'Inventory actions for ${product.name}',
    onSelected: (action) {
      if (action == 'stock') {
        _chooseAndPost(initialProductId: product.id);
      } else if (action == 'adjust') {
        _correctStock(product);
      } else {
        _showHistory(productName: product.name);
      }
    },
    itemBuilder: (_) => [
      if (owned) const PopupMenuItem(value: 'stock', child: Text('Stock In')),
      if (owned && widget.repository.canAdjustStock)
        const PopupMenuItem(value: 'adjust', child: Text('Correct Stock')),
      const PopupMenuItem(value: 'history', child: Text('Movement History')),
    ],
    icon: const Icon(Icons.more_vert),
  );

  Future<void> _correctStock(Product product) async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) =>
          _CorrectStockDialog(product: product, repository: widget.repository),
    );
    if (saved == true && mounted) {
      setState(_reload);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${product.name} stock correction saved.')),
      );
    }
  }

  Future<void> _showHistory({String? productName}) async {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          productName == null
              ? 'Stock Movement History'
              : '$productName Movement History',
        ),
        content: SizedBox(
          width: 680,
          height: MediaQuery.sizeOf(context).width < 600
              ? (MediaQuery.sizeOf(context).height * .52)
                    .clamp(240.0, 480.0)
                    .toDouble()
              : 480,
          child: FutureBuilder<List<InventoryMovement>>(
            future: _history,
            builder: (_, s) => s.hasError
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'Could not load stock history. Close this window and try again.',
                      ),
                    ),
                  )
                : !s.hasData
                ? const Center(child: CircularProgressIndicator())
                : Builder(
                    builder: (_) {
                      final movements = productName == null
                          ? s.data!
                          : s.data!
                                .where((m) => m.productName == productName)
                                .toList();
                      if (movements.isEmpty) {
                        return const Center(
                          child: Text('No movement recorded yet.'),
                        );
                      }
                      return ListView.separated(
                        itemCount: movements.length,
                        separatorBuilder: (_, _) => const Divider(),
                        itemBuilder: (_, i) {
                          final m = movements[i];
                          final details =
                              '${DisplayLabels.movement(m.type)} • ${_movementQuantity(m, m.quantityBefore)} → ${_movementQuantity(m, m.quantityAfter)}';
                          final change =
                              '${m.quantityChange >= 0 ? '+' : '-'}${_movementQuantity(m, m.quantityChange.abs())}';
                          if (MediaQuery.sizeOf(context).width < 600) {
                            return Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    m.productName,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(details),
                                  if (m.notes?.trim().isNotEmpty == true)
                                    Text(m.notes!),
                                  Align(
                                    alignment: Alignment.centerRight,
                                    child: Text(
                                      change,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }
                          return ListTile(
                            title: Text(m.productName),
                            subtitle: Text(
                              '$details${m.notes == null || m.notes!.isEmpty ? '' : '\n${m.notes}'}',
                            ),
                            trailing: Text(change),
                          );
                        },
                      );
                    },
                  ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}
