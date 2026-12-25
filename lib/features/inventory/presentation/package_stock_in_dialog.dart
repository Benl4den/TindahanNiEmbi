import '../../../widgets/product_image.dart';
import '../../../repositories/owner_prices.dart';

import 'package:tindahan_ni_embi/widgets/input_guidance.dart';
import 'package:flutter/material.dart';

import '../../../widgets/app_back_navigation.dart';

import '../../../models/product.dart';
import '../../../core/formatters/number_format.dart';
import '../../../models/product_unit.dart';
import '../../../repositories/product_unit_repository.dart';

Future<bool> showPackageStockInDialog({
  required BuildContext context,
  required Product product,
  required ProductUnitRepository repository,
  int suggestedBaseQuantity = 0,
  bool tabletRestock = false,
  String category = '',
}) async {
  if (repository.actorRole != "OWNER") return false;
  final packages = await repository.purchasePackages(product.id);
  if (!context.mounted) return false;
  if (packages.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Set how you buy this product in Edit Product first.'),
      ),
    );
    return false;
  }
  final planned = <int, int?>{};
  final previousCosts = <int, int?>{};
  for (final package in packages) {
    planned[package.id] = await nextPurchase(
      repository.db,
      product.id,
      package.baseQuantity,
    );
    previousCosts[package.id] = await repository.latestPackageCost(
      product.id,
      package.name,
      baseQuantity: tabletRestock ? package.baseQuantity : null,
    );
  }
  if (!context.mounted) return false;
  var selected =
      packages.where((x) => x.isDefault).firstOrNull ?? packages.first;
  final suggested = suggestedBaseQuantity <= 0
      ? 1
      : (suggestedBaseQuantity / selected.baseQuantity).ceil().clamp(
          1,
          1 << 31,
        );
  final count = TextEditingController(text: '$suggested');
  String initialCost(PurchasePackage p) {
    final n =
        planned[p.id] ??
        (tabletRestock && p.isDefault && product.purchasePriceCentavos > 0
            ? product.purchasePriceCentavos
            : null);
    return n == null ? '' : (n / 100).toStringAsFixed(2);
  }

  final cost = TextEditingController(text: initialCost(selected));
  final notes = TextEditingController();
  String? error;
  var submitting = false, submitted = false;
  final saved = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (dialog) => StatefulBuilder(
      builder: (_, set) {
        final packagesCount = int.tryParse(numericInput(count.text)) ?? 0;
        final costCentavos = parseMoneyCentavos(cost.text);
        final total = packagesCount * selected.baseQuantity;
        final packageName = selected.name.trim();
        final shortName = packageName.length <= 16;
        Widget step(int delta) => IconButton.filledTonal(
          tooltip: delta < 0 ? 'Decrease quantity' : 'Increase quantity',
          onPressed: submitting || packagesCount + delta < 1
              ? null
              : () => set(() {
                  count.text = '${packagesCount + delta}';
                  error = null;
                }),
          icon: Icon(delta < 0 ? Icons.remove : Icons.add),
        );
        final quantityField = TextField(
          controller: count,
          enabled: !submitting,
          textAlign: tabletRestock ? TextAlign.center : TextAlign.start,
          inputFormatters: [GuidedInput.whole],
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            prefixIcon: tabletRestock ? step(-1) : null,
            suffixIcon: tabletRestock ? step(1) : null,
            labelText: tabletRestock
                ? '${_pluralPackage(packageName)} received'
                : shortName
                ? 'Number of ${_pluralPackage(packageName)}'
                : 'Packages received',
            helperText: shortName ? null : 'Count of $packageName',
            helperMaxLines: 2,
            border: const OutlineInputBorder(),
            errorText: submitted && packagesCount <= 0
                ? count.text.trim().isEmpty
                      ? 'Enter the package count.'
                      : 'Count must be greater than zero.'
                : null,
          ),
          onChanged: (_) => set(() => error = null),
          onTap: () => count.selection = TextSelection(
            baseOffset: 0,
            extentOffset: count.text.length,
          ),
        );
        final costField = TextField(
          inputFormatters: [GuidedInput.money],
          controller: cost,
          enabled: !submitting,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: tabletRestock
                ? 'Cost per $packageName'
                : shortName
                ? 'Purchase cost per $packageName'
                : 'Purchase cost per package',
            prefixText: '₱ ',
            border: const OutlineInputBorder(),
            errorText: submitted && costCentavos == null
                ? cost.text.trim().isEmpty
                      ? 'Enter the purchase cost.'
                      : 'Use pesos with up to two decimal places.'
                : null,
            helperText: tabletRestock && previousCosts[selected.id] != null
                ? 'Previous cost: ${standardMoney(previousCosts[selected.id]!)}'
                : tabletRestock &&
                      selected.isDefault &&
                      planned[selected.id] == null &&
                      product.purchasePriceCentavos > 0
                ? 'Estimated from stock cost. Enter the actual cost paid.'
                : planned[selected.id] != null
                ? 'Suggested cost. Enter the actual amount paid per package.'
                : previousCosts[selected.id] == null
                ? 'No previous purchase cost recorded for this package.'
                : 'Previous cost: ${standardMoney(previousCosts[selected.id]!)} per ${selected.name}',
            helperMaxLines: 2,
            suffixIcon: previousCosts[selected.id] == null
                ? null
                : IconButton(
                    tooltip: 'Use previous cost',
                    icon: const Icon(Icons.history),
                    onPressed: () {
                      cost.text = (previousCosts[selected.id]! / 100)
                          .toStringAsFixed(2);
                      set(() => error = null);
                    },
                  ),
          ),
          onChanged: (_) => set(() => error = null),
        );
        Widget metric(String label, int? value) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              value == null ? '—' : _friendly(value, product),
              style: Theme.of(dialog).textTheme.titleMedium?.copyWith(
                color: label == 'After stock in'
                    ? Theme.of(dialog).colorScheme.primary
                    : null,
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(label),
          ],
        );
        final content = AlertDialog(
          scrollable: tabletRestock,
          title: tabletRestock
              ? Row(
                  children: [
                    SizedBox.square(
                      dimension: 52,
                      child: ProductImage(
                        path: product.photoPath,
                        borderRadius: 8,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Stock In'),
                          Text(
                            '${product.name} · $category',
                            style: Theme.of(dialog).textTheme.bodyMedium,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: submitting
                          ? null
                          : () => Navigator.maybePop(dialog),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                )
              : Text('Stock In — ${product.name}'),
          content: SizedBox(
            width: 500,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<PurchasePackage>(
                    isExpanded: true,
                    initialValue: selected,
                    decoration: InputDecoration(
                      labelText: 'Purchase package',
                      border: OutlineInputBorder(),
                      helperText:
                          'Each $packageName adds ${_friendly(selected.baseQuantity, product)}.',
                      helperMaxLines: 2,
                    ),
                    items: packages
                        .map(
                          (x) =>
                              DropdownMenuItem(value: x, child: Text(x.name)),
                        )
                        .toList(),
                    onChanged: submitting
                        ? null
                        : (x) {
                            if (x != null) {
                              set(() {
                                if (tabletRestock && selected.id != x.id) {
                                  count.text = suggestedBaseQuantity < 1
                                      ? '1'
                                      : '${1 + (suggestedBaseQuantity - 1) ~/ x.baseQuantity}';
                                  error = null;
                                  submitted = false;
                                }
                                selected = x;
                                cost.text = initialCost(x);
                              });
                            }
                          },
                  ),
                  const SizedBox(height: 14),
                  if (tabletRestock &&
                      MediaQuery.textScalerOf(dialog).scale(14) <= 16 &&
                      MediaQuery.sizeOf(dialog).width >= 620)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: quantityField),
                        const SizedBox(width: 16),
                        Expanded(child: costField),
                      ],
                    )
                  else ...[
                    quantityField,
                    const SizedBox(height: 14),
                    costField,
                  ],
                  const SizedBox(height: 14),
                  TextField(
                    controller: notes,
                    enabled: !submitting,
                    decoration: const InputDecoration(
                      labelText: 'Notes (optional)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (tabletRestock) ...[
                    Card(
                      margin: EdgeInsets.zero,
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'Stock preview',
                              style: Theme.of(dialog).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 12),
                            Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              runSpacing: 10,
                              children: [
                                metric('Current', product.currentQuantity),
                                const Icon(Icons.add),
                                metric(
                                  'Receiving',
                                  packagesCount > 0 ? total : null,
                                ),
                                const Icon(Icons.arrow_forward),
                                metric(
                                  'After stock in',
                                  packagesCount > 0
                                      ? product.currentQuantity + total
                                      : null,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    const Divider(height: 26),
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        const Text('Total purchase cost'),
                        Text(
                          costCentavos == null || packagesCount <= 0
                              ? '—'
                              : standardMoney(packagesCount * costCentavos),
                          style: Theme.of(dialog).textTheme.titleLarge,
                        ),
                      ],
                    ),
                  ] else
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        packagesCount > 0
                            ? '$packagesCount × ${selected.name} = ${_friendly(total, product)} added'
                            : 'Enter how many packages were received.',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  if (error != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: submitting ? null : () => Navigator.maybePop(dialog),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: submitting
                  ? null
                  : () async {
                      final packageCount = int.tryParse(
                        numericInput(count.text),
                      );
                      final costValue = parseMoneyCentavos(cost.text);
                      if (packageCount == null ||
                          packageCount <= 0 ||
                          costValue == null) {
                        set(() => submitted = true);
                        final invalidCount =
                            packageCount == null || packageCount <= 0;
                        await guideInput(
                          dialog,
                          'Check stock received',
                          invalidCount
                              ? 'Enter a whole package count greater than zero, like 1 or 5.'
                              : 'Enter the cost of one package, like 125.50.',
                          controller: invalidCount ? count : cost,
                          action: invalidCount ? 'Edit count' : 'Edit cost',
                        );
                        return;
                      }
                      set(() {
                        submitting = true;
                        error = null;
                      });
                      try {
                        await repository.receive(
                          productId: product.id,
                          packageId: selected.id,
                          packageCount: packageCount,
                          packageCostCentavos: costValue,
                          notes: notes.text,
                        );
                        if (dialog.mounted) {
                          Navigator.pop(dialog, true);
                        }
                      } on InvalidProductUnit catch (e) {
                        if (dialog.mounted) {
                          set(() {
                            error = e.message;
                            submitting = false;
                          });
                        }
                      } catch (_) {
                        if (dialog.mounted) {
                          set(() {
                            error = 'Could not record Stock In.';
                            submitting = false;
                          });
                        }
                      }
                    },
              child: Text(tabletRestock ? 'Confirm Stock In' : 'Stock In'),
            ),
          ],
        );
        return PageBackGuard(
          controllers: [count, cost, notes],
          changeToken: selected.id,
          busy: submitting,
          child: content,
        );
      },
    ),
  );
  return saved == true;
}

String _friendly(int quantity, Product product) {
  return productQuantityText(product, quantity);
}

String _pluralPackage(String name) {
  if (name.toLowerCase() == 'piece') return 'Pieces';
  if (name.toLowerCase().endsWith('ch')) return '${name}es';
  if (name.toLowerCase().endsWith('x')) return '${name}es';
  if (name.endsWith('s')) return name;
  return '${name}s';
}
