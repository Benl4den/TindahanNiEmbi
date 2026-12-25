import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../models/product.dart';
import '../../../models/product_unit.dart';
import '../../../widgets/product_image.dart';
import '../../../widgets/app_back_navigation.dart';

typedef _Entry = ({String name, int size, int? id, int? price});

class TabletPackaging extends StatefulWidget {
  const TabletPackaging({
    super.key,
    required this.product,
    required this.initial,
  });
  final Product product;
  final ProductUnitConfiguration initial;
  @override
  State<TabletPackaging> createState() => _TabletPackagingState();
}

class _TabletPackagingState extends State<TabletPackaging> {
  late final List<_Entry> buys = [
    for (final p in widget.initial.purchasePackages)
      (name: p.name, size: p.baseQuantity, id: null, price: null),
  ];
  late final List<_Entry> sales = [
    for (final s in widget.initial.sellingOptions)
      (
        name: s.name,
        size: s.baseQuantity,
        id: s.sourceId,
        price: s.priceCentavos,
      ),
  ];
  bool changed = false;
  String count(int n) {
    final unit = widget.product.baseUnitLabel;
    return '$n $unit${n == 1 || ['g', 'mL', 'ml'].contains(unit) ? '' : 's'}';
  }

  ProductUnitConfiguration result() => ProductUnitConfiguration(
    baseUnit: widget.initial.baseUnit,
    purchasePackages: [
      for (final (i, p) in buys.indexed)
        PurchasePackageDraft(
          name: p.name,
          baseQuantity: p.size,
          isDefault: i == 0,
        ),
    ],
    sellingOptions: [
      for (final (i, s) in sales.indexed)
        SellingOptionDraft(
          name: s.name,
          baseQuantity: s.size,
          sourceId: s.id,
          priceCentavos: s.price!,
          isDefault: i == 0,
        ),
    ],
  );

  Future<void> edit(bool sale, [int? index]) async {
    final list = sale ? sales : buys;
    final old = index == null ? null : list[index];
    var name = old?.name ?? '';
    var size = old?.size ?? 1;
    var primary = index == 0;
    final pending = sale && (old?.price ?? 0) == 0;
    final form = GlobalKey<FormState>();
    final type = sale ? 'selling option' : 'purchase package';
    final action = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) => SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            24,
            0,
            24,
            24 + MediaQuery.viewInsetsOf(ctx).bottom,
          ),
          child: SafeArea(
            top: false,
            child: Form(
              key: form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '${old == null ? "Add" : "Edit"} $type',
                    style: Theme.of(ctx).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 20),
                  TextFormField(
                    initialValue: name,
                    decoration: InputDecoration(
                      labelText: sale ? 'Option name' : 'Package name',
                    ),
                    onChanged: (v) => refresh(() => name = v.trim()),
                    validator: (_) => name.isEmpty
                        ? 'Enter a name.'
                        : list.indexed.any(
                            (e) =>
                                e.$1 != index &&
                                e.$2.name.toLowerCase() == name.toLowerCase(),
                          )
                        ? 'That name is already used.'
                        : null,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    initialValue: '$size',
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: InputDecoration(
                      labelText: sale
                          ? 'Units deducted per sale'
                          : 'Units per package',
                      suffixText: widget.product.baseUnitLabel,
                    ),
                    onChanged: (v) =>
                        refresh(() => size = int.tryParse(v) ?? 0),
                    validator: (_) => size < 1 || size > 999999999
                        ? 'Enter a quantity from 1 to 999999999.'
                        : null,
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: Text('Default $type'),
                    value: primary,
                    onChanged: index == 0 || pending
                        ? null
                        : (v) => refresh(() => primary = v!),
                  ),
                  if (size > 0 && name.isNotEmpty)
                    Card(
                      color: Theme.of(ctx).colorScheme.secondaryContainer,
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          '1 $name = ${count(size)}',
                          style: Theme.of(ctx).textTheme.titleMedium,
                        ),
                      ),
                    ),
                  Text(
                    pending
                        ? 'Set a price in Inventory before selling this option.'
                        : sale
                        ? 'The selling price stays the same.'
                        : 'Current stock stays the same.',
                  ),
                  const SizedBox(height: 16),
                  OverflowBar(
                    children: [
                      if (index != null && index > 0)
                        TextButton(
                          onPressed: () async {
                            final remove = await showDialog<bool>(
                              context: ctx,
                              builder: (d) => AlertDialog(
                                title: Text('Remove ${old!.name}?'),
                                content: const Text(
                                  'Past transactions will be kept.',
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(d),
                                    child: const Text('Cancel'),
                                  ),
                                  FilledButton(
                                    onPressed: () => Navigator.pop(d, true),
                                    child: const Text('Remove'),
                                  ),
                                ],
                              ),
                            );
                            if (remove == true && ctx.mounted) {
                              Navigator.pop(ctx, 'remove');
                            }
                          },
                          child: const Text('Remove'),
                        ),
                      TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('Cancel'),
                      ),
                      FilledButton(
                        onPressed: () {
                          if (form.currentState!.validate()) {
                            Navigator.pop(ctx, 'save');
                          }
                        },
                        child: const Text('Save'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (action == null || !mounted) return;
    setState(() {
      changed = true;
      if (index != null) list.removeAt(index);
      if (action == 'save') {
        list.insert(primary ? 0 : index ?? list.length, (
          name: name,
          size: size,
          id: old?.id,
          price: sale ? old?.price ?? 0 : null,
        ));
      }
    });
  }

  Widget section(bool sale) {
    final list = sale ? sales : buys;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          sale ? 'Selling options' : 'Purchase packages',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 10),
        Card(
          margin: EdgeInsets.zero,
          child: Column(
            children: [
              for (final (i, item) in list.indexed) ...[
                if (i > 0) const Divider(height: 1),
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 6,
                  ),
                  title: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      Text(
                        item.name,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      if (i == 0 || item.price == 0)
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: item.price == 0
                                ? Colors.amber.shade100
                                : Colors.teal.shade100,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            child: Text(
                              item.price == 0 ? 'Price not set' : 'Default',
                              style: const TextStyle(
                                color: Colors.black87,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  subtitle: Text(
                    sale
                        ? 'Deducts ${count(item.size)}'
                        : '1 ${item.name} = ${count(item.size)}',
                  ),
                  trailing: const Icon(Icons.edit_outlined),
                  onTap: () => edit(sale, i),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () => edit(sale),
          icon: const Icon(Icons.add),
          label: Text(sale ? 'Add selling option' : 'Add purchase package'),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => PageBackGuard(
    hasUnsavedChanges: changed,
    child: Scaffold(
      appBar: AppBar(title: const Text('Units & Packaging')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1080),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: SizedBox.square(
                      dimension: 56,
                      child: ProductImage(
                        path: widget.product.photoPath,
                        borderRadius: 10,
                      ),
                    ),
                    title: Text(
                      widget.product.name,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    subtitle: Row(
                      children: [
                        const Icon(Icons.lock_outline, size: 16),
                        Text(' Stock unit · ${widget.product.baseUnitLabel}'),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  LayoutBuilder(
                    builder: (_, box) => box.maxWidth >= 760
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: section(false)),
                              const SizedBox(width: 24),
                              Expanded(child: section(true)),
                            ],
                          )
                        : Column(
                            children: [
                              section(false),
                              const SizedBox(height: 24),
                              section(true),
                            ],
                          ),
                  ),
                  const SizedBox(height: 24),
                  const Text(
                    'Manage prices and stock in Inventory. Save the product to apply packaging changes.',
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: changed
                        ? () => Navigator.pop(context, result())
                        : null,
                    child: const Text('Apply packaging'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
