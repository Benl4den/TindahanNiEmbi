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
    final n = planned[p.id];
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
        final content = AlertDialog(
          title: tabletRestock
              ? Row(
                  children: [
                    CircleAvatar(
                      backgroundColor: Theme.of(dialog)
                          .colorScheme
                          .primaryContainer,
                      foregroundColor: Theme.of(dialog)
                          .colorScheme
                          .onPrimaryContainer,
                      child: const Icon(Icons.move_to_inbox_outlined),
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: Text('Stock In')),
                  ],
                )
              : Text('Stock In — ${product.name}'),
          content: SizedBox(
            width: 500,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (tabletRestock) ...[
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(product.name),
                      subtitle: Text(
                        'On hand: ${_friendly(product.currentQuantity, product)}',
                      ),
                    ),
                    const Divider(height: 20),
                  ],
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
                                selected = x;
                                cost.text = initialCost(x);
                              });
                            }
                          },
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: count,
                    enabled: !submitting,
                    inputFormatters: [GuidedInput.whole],
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: shortName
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
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    inputFormatters: [GuidedInput.money],
                    controller: cost,
                    enabled: !submitting,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: shortName
                          ? 'Purchase cost per $packageName'
                          : 'Purchase cost per package',
                      prefixText: '₱ ',
                      border: const OutlineInputBorder(),
                      errorText: submitted && costCentavos == null
                          ? cost.text.trim().isEmpty
                                ? 'Enter the purchase cost.'
                                : 'Use pesos with up to two decimal places.'
                          : null,
                      helperText: planned[selected.id] != null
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
                  ),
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
                  if (tabletRestock)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Theme.of(dialog).colorScheme.surfaceContainer,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Stock after receiving',
                            style: Theme.of(dialog).textTheme.labelLarge,
                          ),
                          Text(
                            packagesCount > 0
                                ? _friendly(
                                    product.currentQuantity + total,
                                    product,
                                  )
                                : '—',
                            style: Theme.of(dialog).textTheme.titleLarge,
                          ),
                          if (packagesCount > 0)
                            Text(
                              '$packagesCount × ${selected.name} • ${_friendly(total, product)} added',
                            ),
                        ],
                      ),
                    )
                  else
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
              child: const Text('Stock In'),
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
