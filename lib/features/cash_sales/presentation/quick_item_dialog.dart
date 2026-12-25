import 'package:flutter/material.dart';

import '../../../core/formatters/number_format.dart';
import '../../../widgets/input_guidance.dart';
import '../../transactions/product_selection_controller.dart';

class QuickItemDialog extends StatefulWidget {
  const QuickItemDialog({super.key, required this.cart, required this.owner});
  final ProductSelectionController cart;
  final bool owner;
  @override
  State<QuickItemDialog> createState() => _QuickState();
}

class _QuickState extends State<QuickItemDialog> {
  final name = TextEditingController(),
      price = TextEditingController(),
      cost = TextEditingController(),
      qty = TextEditingController(text: '1');
  final form = GlobalKey<FormState>();
  int get units => int.tryParse(numericInput(qty.text)) ?? 0;
  int? money(TextEditingController c) => parseMoneyCentavos(c.text);
  @override
  void dispose() {
    for (final c in [name, price, cost, qty]) {
      c.dispose();
    }
    super.dispose();
  }

  void step(int by) =>
      setState(() => qty.text = (units + by).clamp(1, 999999).toString());
  Future<void> submit() async {
    if (!form.currentState!.validate()) return;
    final label = name.text.trim();
    if (widget.cart.products.any(
      (p) => p.name.trim().toLowerCase() == label.toLowerCase(),
    )) {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
          title: const Text('Product already listed'),
          content: Text(
            '$label is in Products. A Quick Item will not deduct stock.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d),
              child: const Text('Go back'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(d, true),
              child: const Text('Use Quick Item'),
            ),
          ],
        ),
      );
      if (proceed != true || !mounted) return;
    }
    var id = -1;
    for (final line in widget.cart.lines) {
      if (line.product.id <= id) id = line.product.id - 1;
    }
    final item = QuickItem(
      id: id,
      itemName: label,
      cost: money(cost),
      price: money(price)!,
    );
    Navigator.pop(
      context,
      SaleCartLine(
        product: item,
        option: item.option,
        quantityValue: units,
        quantityScale: 1,
      ),
    );
  }

  Widget amount(
    TextEditingController controller,
    String label, {
    bool optional = false,
  }) => TextFormField(
    controller: controller,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    inputFormatters: [GuidedInput.money],
    decoration: InputDecoration(
      labelText: label,
      prefixText: '₱ ',
      border: const OutlineInputBorder(),
      helperText: optional ? 'Optional' : ' ',
      errorMaxLines: 2,
    ),
    onChanged: (_) => setState(() {}),
    validator: (text) {
      if (optional && text!.trim().isEmpty) return null;
      final n = money(controller);
      if (n == null || n < (optional ? 0 : 1) || n > 999999999) {
        return 'Enter a valid ${optional ? "cost" : "positive price"}.';
      }
      return null;
    },
  );
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = money(price), k = money(cost);
    final valid =
        units > 0 && units <= 999999 && p != null && p > 0 && p <= 999999999;
    final total = valid ? p * units : 0;
    Widget summary(String label, int? value, {bool primary = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text(label)),
          Flexible(
            child: Text(
              value == null ? '—' : standardMoney(value),
              style: primary
                  ? theme.textTheme.titleLarge?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.bold,
                    )
                  : null,
            ),
          ),
        ],
      ),
    );
    final selling = amount(price, 'Selling price per item'),
        purchase = amount(cost, 'Purchase cost per item', optional: true);
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 550),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      backgroundColor: theme.colorScheme.primary,
                      foregroundColor: theme.colorScheme.onPrimary,
                      child: const Icon(Icons.add),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Quick Item',
                            style: theme.textTheme.headlineSmall,
                          ),
                          const Text('Sell an unlisted product'),
                        ],
                      ),
                    ),
                    CloseButton(),
                  ],
                ),
                const SizedBox(height: 22),
                TextFormField(
                  controller: name,
                  textCapitalization: TextCapitalization.words,
                  maxLength: 100,
                  decoration: const InputDecoration(
                    labelText: 'Product name',
                    counterText: '',
                    border: OutlineInputBorder(),
                  ),
                  validator: (s) =>
                      s!.trim().isEmpty ? 'Enter a product name.' : null,
                ),
                const SizedBox(height: 18),
                LayoutBuilder(
                  builder: (_, box) =>
                      box.maxWidth >=
                          MediaQuery.textScalerOf(context).scale(14) * 32
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: selling),
                            const SizedBox(width: 12),
                            Expanded(child: purchase),
                          ],
                        )
                      : Column(children: [selling, purchase]),
                ),
                const Text('Quantity'),
                const SizedBox(height: 8),
                Row(
                  children: [
                    IconButton.filledTonal(
                      tooltip: 'Decrease quantity',
                      onPressed: units <= 1 ? null : () => step(-1),
                      icon: const Icon(Icons.remove),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: qty,
                        textAlign: TextAlign.center,
                        keyboardType: TextInputType.number,
                        inputFormatters: [GuidedInput.whole],
                        decoration: const InputDecoration(
                          border: OutlineInputBorder(),
                        ),
                        onChanged: (_) => setState(() {}),
                        validator: (_) => units < 1 || units > 999999
                            ? 'Enter 1 to 999999.'
                            : null,
                      ),
                    ),
                    const SizedBox(width: 10),
                    IconButton.filled(
                      tooltip: 'Increase quantity',
                      onPressed: units >= 999999 ? null : () => step(1),
                      icon: const Icon(Icons.add),
                    ),
                  ],
                ),
                const Divider(height: 28),
                summary('Item total', valid ? total : null, primary: true),
                summary(
                  'New sale total',
                  valid ? widget.cart.totalCentavos + total : null,
                ),
                if (widget.owner)
                  summary(
                    'Estimated item profit',
                    valid && k != null && k <= 999999999
                        ? total - k * units
                        : null,
                  ),
                const SizedBox(height: 12),
                const Text('This item won’t affect inventory.'),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Cancel'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: FilledButton(
                        onPressed: submit,
                        child: const Text('Add to Sale'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
