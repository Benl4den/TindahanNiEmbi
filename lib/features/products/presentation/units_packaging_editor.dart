import 'package:tindahan_ni_embi/widgets/input_guidance.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/formatters/number_format.dart';
import '../../../models/product_unit.dart';

class UnitsPackagingEditor extends StatefulWidget {
  const UnitsPackagingEditor({
    super.key,
    required this.categoryName,
    required this.defaultSellingPriceCentavos,
    required this.onChanged,
    this.initial,
    this.initiallyExpanded = true,
    this.cigaretteMode = false,
  });
  final String categoryName;
  final int defaultSellingPriceCentavos;
  final ProductUnitConfiguration? initial;
  final ValueChanged<ProductUnitConfiguration> onChanged;
  final bool initiallyExpanded;
  final bool cigaretteMode;

  @override
  State<UnitsPackagingEditor> createState() => _UnitsPackagingEditorState();
}

class _UnitsPackagingEditorState extends State<UnitsPackagingEditor> {
  late ProductUnitConfiguration value;

  @override
  void initState() {
    super.initState();
    value =
        widget.initial ??
        ProductUnitPreset.forCategory(
          widget.categoryName,
          widget.defaultSellingPriceCentavos,
        );
    if (widget.cigaretteMode) value = _priced(value);
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => widget.onChanged(value),
    );
  }

  @override
  void didUpdateWidget(covariant UnitsPackagingEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.categoryName != widget.categoryName &&
        widget.categoryName.isNotEmpty) {
      value = ProductUnitPreset.forCategory(
        widget.categoryName,
        widget.defaultSellingPriceCentavos,
      );
      widget.onChanged(value);
    } else if (oldWidget.defaultSellingPriceCentavos !=
        widget.defaultSellingPriceCentavos) {
      value = ProductUnitConfiguration(
        baseUnit: value.baseUnit,
        purchasePackages: value.purchasePackages,
        sellingOptions: [
          for (final option in value.sellingOptions)
            widget.cigaretteMode || option.isDefault
                ? SellingOptionDraft(
                    name: option.name,
                    baseQuantity: option.baseQuantity,
                    priceCentavos: widget.cigaretteMode
                        ? widget.defaultSellingPriceCentavos *
                              option.baseQuantity
                        : widget.defaultSellingPriceCentavos,
                    isDefault: option.isDefault,
                  )
                : option,
        ],
      );
      widget.onChanged(value);
    }
  }

  void update(ProductUnitConfiguration next) {
    if (widget.cigaretteMode) next = _priced(next);
    setState(() => value = next);
    widget.onChanged(next);
  }

  ProductUnitConfiguration _priced(ProductUnitConfiguration config) =>
      ProductUnitConfiguration(
        baseUnit: config.baseUnit,
        purchasePackages: config.purchasePackages,
        sellingOptions: [
          for (final option in config.sellingOptions)
            SellingOptionDraft(
              name: option.name,
              baseQuantity: option.baseQuantity,
              priceCentavos:
                  widget.defaultSellingPriceCentavos * option.baseQuantity,
              isDefault: option.isDefault,
            ),
        ],
      );

  int? positive(String? text) {
    final number = int.tryParse(text?.trim() ?? '');
    return number != null && number > 0 ? null : 0;
  }

  String get _summary {
    final package = value.purchasePackages.firstOrNull?.name ?? 'package';
    final option = value.sellingOptions.firstOrNull?.name ?? 'unit';
    return '${value.baseUnit.label} stock • Buy by $package • Sell by $option';
  }

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    child: ExpansionTile(
      initiallyExpanded: widget.initiallyExpanded,
      tilePadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
      childrenPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      title: Text(
        'Units & Packaging',
        style: Theme.of(context).textTheme.titleLarge
            ?.copyWith(fontWeight: FontWeight.w700),
      ),
      subtitle: Text(_summary, maxLines: 1, overflow: TextOverflow.ellipsis),
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Set how you buy, store, and sell this product. The app converts package quantities automatically.',
            ),
            const SizedBox(height: 18),
            DropdownButtonFormField<BaseUnit>(
              isExpanded: true,
              initialValue: value.baseUnit,
              decoration: const InputDecoration(
                labelText: 'Stock Counting Unit',
                border: OutlineInputBorder(),
              ),
              items: BaseUnit.values
                  .map((x) => DropdownMenuItem(value: x, child: Text(x.label)))
                  .toList(),
              onChanged: widget.cigaretteMode
                  ? null
                  : (unit) {
                      if (unit != null) {
                        update(
                          ProductUnitConfiguration(
                            baseUnit: unit,
                            purchasePackages: value.purchasePackages,
                            sellingOptions: value.sellingOptions,
                          ),
                        );
                      }
                    },
            ),
            if (widget.cigaretteMode) ...[
              const SizedBox(height: 8),
              const Text(
                'Pack and other selling-option prices are calculated from the stick price above.',
              ),
            ],
            const SizedBox(height: 20),
            Text(
              'How do you buy this product?',
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            for (var i = 0; i < value.purchasePackages.length; i++)
              _purchaseRow(i),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () {
                  update(
                    ProductUnitConfiguration(
                      baseUnit: value.baseUnit,
                      purchasePackages: [
                        ...value.purchasePackages,
                        const PurchasePackageDraft(
                          name: 'Custom package',
                          baseQuantity: 1,
                        ),
                      ],
                      sellingOptions: value.sellingOptions,
                    ),
                  );
                },
                icon: const Icon(Icons.add),
                label: const Text('Add purchase package'),
              ),
            ),
            const Divider(height: 30),
            Text(
              'How do you sell this product?',
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            for (var i = 0; i < value.sellingOptions.length; i++)
              _sellingRow(i),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () {
                  update(
                    ProductUnitConfiguration(
                      baseUnit: value.baseUnit,
                      purchasePackages: value.purchasePackages,
                      sellingOptions: [
                        ...value.sellingOptions,
                        SellingOptionDraft(
                          name: 'Custom size',
                          baseQuantity: 1,
                          priceCentavos: widget.defaultSellingPriceCentavos,
                        ),
                      ],
                    ),
                  );
                },
                icon: const Icon(Icons.add),
                label: const Text('Add selling option'),
              ),
            ),
          ],
        ),
      ],
    ),
  );

  Widget _purchaseRow(int index) {
    final item = value.purchasePackages[index];
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final nameField = TextFormField(
            key: ValueKey('purchase-name-$index-${item.name}'),
            initialValue: item.name,
            decoration: InputDecoration(
              labelText: index == 0
                  ? widget.cigaretteMode
                        ? 'Default purchase package (pack)'
                        : 'Default purchase package'
                  : 'Package name',
            ),
            validator: _label,
            onChanged: (text) => _replacePurchase(index, name: text),
          );
          final quantityField = TextFormField(
            key: ValueKey('purchase-qty-$index-${item.baseQuantity}'),
            initialValue: '${item.baseQuantity}',
            inputFormatters: [GuidedInput.whole],
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: widget.cigaretteMode && index == 0
                  ? 'Sticks per Pack'
                  : '${value.baseUnit.label}s per package',
            ),
            validator: _positiveMessage,
            onChanged: (text) =>
                _replacePurchase(index, quantity: int.tryParse(text)),
          );
          final removeButton = IconButton(
            tooltip: 'Remove package',
            onPressed: () {
              final list = [...value.purchasePackages]..removeAt(index);
              update(
                ProductUnitConfiguration(
                  baseUnit: value.baseUnit,
                  purchasePackages: list,
                  sellingOptions: value.sellingOptions,
                ),
              );
            },
            icon: const Icon(Icons.close),
          );
          if (constraints.maxWidth < 480) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                nameField,
                const SizedBox(height: 10),
                quantityField,
                if (index > 0)
                  Align(alignment: Alignment.centerRight, child: removeButton),
              ],
            );
          }
          return Row(
            children: [
              Expanded(flex: 3, child: nameField),
              const SizedBox(width: 10),
              Expanded(flex: 2, child: quantityField),
              if (index > 0) removeButton,
            ],
          );
        },
      ),
    );
  }

  Widget _sellingRow(int index) {
    final item = value.sellingOptions[index];
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final nameField = TextFormField(
            key: ValueKey('sale-name-$index-${item.name}'),
            initialValue: item.name,
            decoration: InputDecoration(
              labelText: index == 0
                  ? widget.cigaretteMode
                        ? 'Default selling option (stick)'
                        : 'Default selling option'
                  : 'Option name',
            ),
            validator: _label,
            onChanged: (text) => _replaceSale(index, name: text),
          );
          final quantityField = TextFormField(
            key: ValueKey('sale-qty-$index-${item.baseQuantity}'),
            initialValue: '${item.baseQuantity}',
            inputFormatters: [GuidedInput.whole],
            keyboardType: TextInputType.number,
            readOnly: widget.cigaretteMode && index == 0,
            decoration: InputDecoration(
              labelText: '${value.baseUnit.label}s used',
            ),
            validator: _positiveMessage,
            onChanged: (text) =>
                _replaceSale(index, quantity: int.tryParse(text)),
          );
          final priceField = TextFormField(
            inputFormatters: [GuidedInput.money],
            key: ValueKey('sale-price-$index-${item.priceCentavos}'),
            initialValue: (item.priceCentavos / 100).toStringAsFixed(2),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            readOnly: widget.cigaretteMode,
            decoration: const InputDecoration(
              labelText: 'Selling price',
              prefixText: '₱ ',
            ),
            validator: _moneyMessage,
            onChanged: widget.cigaretteMode
                ? null
                : (text) => _replaceSale(index, price: _centavos(text)),
          );
          final removeButton = IconButton(
            tooltip: 'Remove selling option',
            onPressed: () {
              final list = [...value.sellingOptions]..removeAt(index);
              update(
                ProductUnitConfiguration(
                  baseUnit: value.baseUnit,
                  purchasePackages: value.purchasePackages,
                  sellingOptions: list,
                ),
              );
            },
            icon: const Icon(Icons.close),
          );
          if (constraints.maxWidth < 480) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                nameField,
                const SizedBox(height: 10),
                quantityField,
                const SizedBox(height: 10),
                priceField,
                if (index > 0)
                  Align(alignment: Alignment.centerRight, child: removeButton),
              ],
            );
          }
          return Row(
            children: [
              Expanded(flex: 3, child: nameField),
              const SizedBox(width: 10),
              Expanded(flex: 2, child: quantityField),
              const SizedBox(width: 10),
              Expanded(flex: 2, child: priceField),
              if (index > 0) removeButton,
            ],
          );
        },
      ),
    );
  }

  String? _label(String? x) =>
      x == null || x.trim().isEmpty ? 'Enter a name.' : null;
  String? _positiveMessage(String? x) =>
      positive(x) == null ? null : 'Quantity must be greater than 0.';
  String? _moneyMessage(String? x) =>
      _centavos(x ?? '') == null ? 'Enter a valid non-negative price.' : null;
  int? _centavos(String x) => parseMoneyCentavos(x);

  void _replacePurchase(int i, {String? name, int? quantity}) {
    final old = value.purchasePackages[i], list = [...value.purchasePackages];
    list[i] = PurchasePackageDraft(
      name: name ?? old.name,
      baseQuantity: quantity ?? old.baseQuantity,
      isDefault: i == 0,
    );
    final sales = [...value.sellingOptions];
    if (widget.cigaretteMode && i == 0 && quantity != null) {
      final packIndex = sales.length > 1 ? 1 : -1;
      if (packIndex >= 0) {
        final pack = sales[packIndex];
        sales[packIndex] = SellingOptionDraft(
          name: pack.name,
          baseQuantity: quantity,
          priceCentavos: widget.defaultSellingPriceCentavos * quantity,
        );
      }
    }
    final next = ProductUnitConfiguration(
      baseUnit: value.baseUnit,
      purchasePackages: list,
      sellingOptions: sales,
    );
    value = widget.cigaretteMode ? _priced(next) : next;
    widget.onChanged(value);
  }

  void _replaceSale(int i, {String? name, int? quantity, int? price}) {
    final old = value.sellingOptions[i], list = [...value.sellingOptions];
    list[i] = SellingOptionDraft(
      name: name ?? old.name,
      baseQuantity: quantity ?? old.baseQuantity,
      priceCentavos: price ?? old.priceCentavos,
      isDefault: i == 0,
    );
    final next = ProductUnitConfiguration(
      baseUnit: value.baseUnit,
      purchasePackages: value.purchasePackages,
      sellingOptions: list,
    );
    value = widget.cigaretteMode ? _priced(next) : next;
    widget.onChanged(value);
  }
}
