import 'package:tindahan_ni_embi/widgets/input_guidance.dart';
import 'package:flutter/material.dart';

import '../../../models/product_unit.dart';
import '../../../core/formatters/number_format.dart';
import 'units_packaging_editor.dart';

class SmartPackagingEditor extends StatefulWidget {
  const SmartPackagingEditor({
    super.key,
    required this.categoryName,
    required this.purchasePriceCentavos,
    required this.sellingPriceCentavos,
    required this.onChanged,
    required this.onPricesChanged,
    this.initial,
    this.startingPackageCount,
  });

  final String categoryName;
  final int purchasePriceCentavos;
  final int sellingPriceCentavos;
  final ProductUnitConfiguration? initial;
  final TextEditingController? startingPackageCount;
  final ValueChanged<ProductUnitConfiguration> onChanged;
  final void Function(int purchase, int selling) onPricesChanged;

  @override
  State<SmartPackagingEditor> createState() => _SmartPackagingEditorState();
}

class _SmartPackagingEditorState extends State<SmartPackagingEditor> {
  late final String kind;
  late final TextEditingController size, purchase, largePrice, smallPrice;
  TextEditingController? secondSmallPrice;
  ProductUnitConfiguration? cigaretteUnits;
  bool changing = false;

  @override
  void initState() {
    super.initState();
    kind = _kind(widget.categoryName);
    final preset =
        widget.initial ??
        ProductUnitPreset.forCategory(
          widget.categoryName,
          widget.sellingPriceCentavos,
        );
    final package = preset.purchasePackages.first;
    final small = preset.sellingOptions.first;
    final large = preset.sellingOptions.length > 1
        ? preset.sellingOptions.last
        : null;
    if (kind == 'cigarettes') {
      final quantity = package.baseQuantity;
      cigaretteUnits = ProductUnitConfiguration(
        baseUnit: preset.baseUnit == BaseUnit.piece
            ? BaseUnit.piece
            : BaseUnit.stick,
        purchasePackages: [
          PurchasePackageDraft(
            name: 'Pack',
            baseQuantity: quantity,
            isDefault: true,
          ),
          ...preset.purchasePackages.skip(1),
        ],
        sellingOptions: [
          SellingOptionDraft(
            name: 'Stick',
            baseQuantity: 1,
            priceCentavos: small.priceCentavos,
            isDefault: true,
          ),
          SellingOptionDraft(
            name: 'Pack',
            baseQuantity: quantity,
            priceCentavos: small.priceCentavos * quantity,
          ),
          ...preset.sellingOptions.skip(
            preset.sellingOptions.length > 1 ? 2 : 1,
          ),
        ],
      );
    }
    size = TextEditingController(text: _displaySize(package.baseQuantity));
    purchase = TextEditingController(
      text: _money(widget.purchasePriceCentavos),
    );
    smallPrice = TextEditingController(text: _money(small.priceCentavos));
    largePrice = TextEditingController(
      text: _money(
        kind == 'cigarettes'
            ? small.priceCentavos * package.baseQuantity
            : large?.priceCentavos ??
                  _suggestLarge(small.priceCentavos, package.baseQuantity),
      ),
    );
    if (kind == 'oil') {
      final half = preset.sellingOptions
          .where((x) => x.baseQuantity == 125)
          .firstOrNull;
      final lapad = preset.sellingOptions
          .where((x) => x.baseQuantity == 250)
          .firstOrNull;
      smallPrice.text = _money(lapad?.priceCentavos ?? 0);
      secondSmallPrice = TextEditingController(
        text: _money(half?.priceCentavos ?? 0),
      );
    }
    if (kind != 'other') {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _emit();
      });
    }
  }

  @override
  void dispose() {
    size.dispose();
    purchase.dispose();
    largePrice.dispose();
    smallPrice.dispose();
    secondSmallPrice?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (kind == 'other') {
      return UnitsPackagingEditor(
        categoryName: widget.categoryName,
        defaultSellingPriceCentavos: widget.sellingPriceCentavos,
        initial: widget.initial,
        initiallyExpanded: false,
        onChanged: widget.onChanged,
      );
    }
    final labels = switch (kind) {
      'rice' => (
        'Weight per Sack',
        'kg',
        'Purchase Price per Sack',
        'Selling Price per Sack',
        'Selling Price per kg',
      ),
      'oil' => (
        'Volume per Gallon',
        'L',
        'Purchase Price per Gallon',
        'Selling Price per Gallon',
        'Selling Price per Lapad',
      ),
      _ => (
        'Sticks per Pack',
        'sticks',
        'Purchase Price per Pack',
        'Selling Price per Stick',
        'Selling Price per Pack',
      ),
    };
    final startingLabel = switch (kind) {
      'rice' => 'Number of Sacks Purchased',
      'oil' => 'Number of Gallons Purchased',
      _ => 'Number of Packs Purchased',
    };
    final pricing = Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Stock, Package & Pricing',
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            const Text(
              'Enter familiar store quantities. Internal unit conversions are handled automatically.',
            ),
            const SizedBox(height: 18),
            if (widget.startingPackageCount != null) ...[
              _field(
                widget.startingPackageCount!,
                startingLabel,
                money: false,
                onChanged: (_) {},
              ),
              const SizedBox(height: 14),
            ],
            if (kind != 'cigarettes')
              _field(
                size,
                labels.$1,
                suffix: labels.$2,
                money: false,
                onChanged: (_) => _sizeChanged(),
              ),
            const SizedBox(height: 14),
            _field(purchase, labels.$3, onChanged: (_) => _emit()),
            const SizedBox(height: 14),
            if (kind == 'cigarettes') ...[
              _field(smallPrice, labels.$4, onChanged: (_) => _smallChanged()),
              const SizedBox(height: 14),
              TextFormField(
                controller: largePrice,
                readOnly: true,
                decoration: const InputDecoration(
                  labelText: 'Selling Price per Pack',
                  prefixText: '₱ ',
                  helperText: 'Calculated from stick price × sticks per pack.',
                  border: OutlineInputBorder(),
                ),
              ),
            ] else ...[
              _field(largePrice, labels.$4, onChanged: (_) => _largeChanged()),
              const SizedBox(height: 14),
              _field(smallPrice, labels.$5, onChanged: (_) => _smallChanged()),
            ],
            if (kind == 'oil') ...[
              const SizedBox(height: 14),
              _field(
                secondSmallPrice!,
                'Selling Price per Half Lapad',
                onChanged: (_) => _emit(),
              ),
              const SizedBox(height: 6),
              const Text(
                'Lapad prices are suggestions. You may set practical retail prices.',
              ),
            ],
            if (kind != 'cigarettes') ...[
              const SizedBox(height: 8),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: const Text('Advanced Units & Packaging'),
                subtitle: const Text('For unusual or additional package sizes'),
                children: [
                  UnitsPackagingEditor(
                    categoryName: widget.categoryName,
                    defaultSellingPriceCentavos: _cents(smallPrice.text) ?? 0,
                    initial: _configuration(),
                    onChanged: widget.onChanged,
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
    if (kind != 'cigarettes') return pricing;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        pricing,
        const SizedBox(height: 16),
        UnitsPackagingEditor(
          categoryName: widget.categoryName,
          defaultSellingPriceCentavos: _cents(smallPrice.text) ?? 0,
          initial: cigaretteUnits,
          initiallyExpanded: false,
          cigaretteMode: true,
          onChanged: (next) {
            cigaretteUnits = next;
            final quantity = next.purchasePackages.first.baseQuantity;
            size.text = '$quantity';
            largePrice.text = _money((_cents(smallPrice.text) ?? 0) * quantity);
            _emit();
          },
        ),
      ],
    );
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    String? suffix,
    bool money = true,
    bool whole = false,
    required ValueChanged<String> onChanged,
  }) => TextFormField(
    inputFormatters: [
      money
          ? GuidedInput.money
          : whole || controller == widget.startingPackageCount
          ? GuidedInput.whole
          : GuidedInput.measured,
    ],
    controller: controller,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    decoration: InputDecoration(
      labelText: label,
      prefixText: money ? '₱ ' : null,
      suffixText: suffix,
      border: const OutlineInputBorder(),
    ),
    onTap: () {
      if (controller.text == '0' || controller.text == '0.00') {
        controller.selection = TextSelection(
          baseOffset: 0,
          extentOffset: controller.text.length,
        );
      }
    },
    validator: (text) {
      if (controller == widget.startingPackageCount) {
        final count = int.tryParse(numericInput(text ?? ''));
        return count == null || count < 0
            ? 'Enter a valid whole number.'
            : null;
      }
      if (whole) {
        final count = int.tryParse(numericInput(text ?? ''));
        return count == null || count <= 0
            ? 'Enter a whole number of sticks.'
            : null;
      }
      final n = double.tryParse(numericInput(text ?? ''));
      return n == null || !n.isFinite || (money ? n < 0 : n <= 0)
          ? money
                ? 'Enter a valid non-negative price.'
                : 'Enter a number greater than 0.'
          : null;
    },
    onChanged: onChanged,
  );

  void _largeChanged() {
    if (changing) return;
    final large = _cents(largePrice.text), base = _baseQuantity();
    if (large != null && base > 0) {
      changing = true;
      if (kind == 'rice') {
        smallPrice.text = _money((large * 1000 / base).round());
      }
      if (kind == 'oil') {
        smallPrice.text = _money((large * 250 / base).round());
        secondSmallPrice!.text = _money((large * 125 / base).round());
      }
      changing = false;
    }
    _emit();
  }

  void _smallChanged() {
    if (!changing && kind == 'cigarettes') {
      final small = _cents(smallPrice.text), base = _baseQuantity();
      largePrice.text = small == null || base <= 0 ? '' : _money(small * base);
    }
    if (!changing && kind == 'rice') {
      final small = _cents(smallPrice.text), base = _baseQuantity();
      if (small != null && base > 0) {
        changing = true;
        largePrice.text = _money((small * base / 1000).round());
        changing = false;
      }
    }
    _emit();
    if (kind == 'cigarettes') setState(() {});
  }

  void _sizeChanged() {
    if (kind == 'cigarettes') {
      _smallChanged();
    } else {
      _largeChanged();
    }
  }

  void _emit() {
    final config = _configuration();
    widget.onChanged(config);
    widget.onPricesChanged(
      _cents(purchase.text) ?? 0,
      _cents(smallPrice.text) ?? 0,
    );
  }

  ProductUnitConfiguration _configuration() {
    final base = _baseQuantity().clamp(1, 1 << 31);
    final large = _cents(largePrice.text) ?? 0;
    final small = _cents(smallPrice.text) ?? 0;
    if (kind == 'rice') {
      return ProductUnitConfiguration(
        baseUnit: BaseUnit.gram,
        purchasePackages: [
          PurchasePackageDraft(
            name: '${_clean(size.text)} kg Sack',
            baseQuantity: base,
            isDefault: true,
          ),
        ],
        sellingOptions: [
          SellingOptionDraft(
            name: '1 kg',
            baseQuantity: 1000,
            priceCentavos: small,
            isDefault: true,
          ),
          SellingOptionDraft(
            name: '${_clean(size.text)} kg Sack',
            baseQuantity: base,
            priceCentavos: large,
          ),
        ],
      );
    }
    if (kind == 'oil') {
      return ProductUnitConfiguration(
        baseUnit: BaseUnit.milliliter,
        purchasePackages: [
          PurchasePackageDraft(
            name: 'Gallon',
            baseQuantity: base,
            isDefault: true,
          ),
        ],
        sellingOptions: [
          SellingOptionDraft(
            name: 'Lapad',
            baseQuantity: 250,
            priceCentavos: small,
            isDefault: true,
          ),
          SellingOptionDraft(
            name: 'Half Lapad',
            baseQuantity: 125,
            priceCentavos: _cents(secondSmallPrice!.text) ?? 0,
          ),
          SellingOptionDraft(
            name: 'Gallon',
            baseQuantity: base,
            priceCentavos: large,
          ),
        ],
      );
    }
    final current = cigaretteUnits!;
    return ProductUnitConfiguration(
      baseUnit: current.baseUnit,
      purchasePackages: current.purchasePackages,
      sellingOptions: [
        for (final option in current.sellingOptions)
          SellingOptionDraft(
            name: option.name,
            baseQuantity: option.baseQuantity,
            priceCentavos: small * option.baseQuantity,
            isDefault: option.isDefault,
          ),
      ],
    );
  }

  int _baseQuantity() {
    final n = double.tryParse(numericInput(size.text)) ?? 0;
    if (kind == 'cigarettes') {
      return int.tryParse(numericInput(size.text)) ?? 0;
    }
    return kind == 'rice' || kind == 'oil' ? (n * 1000).round() : n.round();
  }

  String _displaySize(int base) =>
      kind == 'rice' || kind == 'oil' ? _clean('${base / 1000}') : '$base';
  int _suggestLarge(int small, int base) =>
      kind == 'rice' ? (small * base / 1000).round() : small * base;
  int? _cents(String text) => parseMoneyCentavos(text);

  String _money(int cents) => standardMoney(cents).replaceFirst('₱', '');
  String _clean(String text) => text.replaceFirst(RegExp(r'\.0+$'), '');
  String _kind(String name) {
    final n = name.trim().toLowerCase().replaceAll(RegExp(r'[- ]+'), ' ');
    if (n == 'rice') return 'rice';
    if (n == 'cooking oil') return 'oil';
    if (ProductUnitPreset.isCigaretteCategory(name)) return 'cigarettes';
    return 'other';
  }
}
