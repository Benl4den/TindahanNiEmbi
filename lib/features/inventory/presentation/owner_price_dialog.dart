import 'package:flutter/material.dart';

import '../../../repositories/owner_prices.dart';
import '../../../core/formatters/number_format.dart';
import '../../../widgets/input_guidance.dart';

Future<bool> showOwnerPrices(
  BuildContext context,
  OwnerPrices repo,
  int id,
  bool history,
) async {
  try {
    if (history) {
      final rows = await repo.history(id);
      if (!context.mounted) return false;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Price History'),
          content: SizedBox(
            width: 480,
            child: rows.isEmpty
                ? const Text('No price changes recorded yet.')
                : ListView.separated(
                    shrinkWrap: true,
                    itemCount: rows.length,
                    separatorBuilder: (_, _) => const Divider(),
                    itemBuilder: (_, i) {
                      final row = rows[i],
                          date = DateTime.parse(row['created_at'] as String)
                              .toLocal();
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          'Owner · ${MaterialLocalizations.of(ctx).formatMediumDate(date)} · ${TimeOfDay.fromDateTime(date).format(ctx)}',
                        ),
                        subtitle: Text(row['description'] as String),
                      );
                    },
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Done'),
            ),
          ],
        ),
      );
      return false;
    }
    final sheet = await repo.read(id);
    if (!context.mounted) return false;
    return await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (_) => _Editor(repo, sheet),
        ) ??
        false;
  } catch (_) {
    if (context.mounted) {
      await guideInput(
        context,
        'Prices unavailable',
        'Refresh inventory and reopen the product.',
        action: 'Close',
      );
    }
    return false;
  }
}

class _Editor extends StatefulWidget {
  const _Editor(this.repo, this.sheet);
  final OwnerPrices repo;
  final PriceSheet sheet;
  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  PriceSheet get sheet => widget.sheet;
  late final inputs = [sheet.cost, ...sheet.options.map((o) => o.priceCentavos)]
      .map((n) => TextEditingController(text: (n / 100).toStringAsFixed(2)))
      .toList();
  final reason = TextEditingController();
  bool saving = false;
  String? error;
  @override
  void dispose() {
    for (final c in [...inputs, reason]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    if (saving) return;
    final values = inputs.map((c) => parseMoneyCentavos(c.text) ?? -1).toList();
    for (final (i, n) in values.indexed) {
      if (n < 0 || i > 0 && n == 0) {
        await guideInput(
          context,
          'Check price',
          i == 0
              ? 'Enter a cost of zero or more.'
              : 'Enter a selling price greater than zero.',
          controller: inputs[i],
        );
        return;
      }
    }
    final prices = values.sublist(1), cost = values.first;
    final changes = sheet.changes(cost, prices);
    if (changes.isEmpty) {
      setState(() => error = 'Change at least one price.');
      return;
    }
    final why = reason.text.trim();
    if (why.isEmpty) {
      await guideInput(
        context,
        'Reason required',
        'Explain why the price changed, for example a supplier increase.',
        controller: reason,
      );
      return;
    }
    for (final (i, o) in sheet.options.indexed) {
      int profit(int sale, int buy) =>
          sale - (buy * o.baseQuantity / sheet.size).round();
      final next = profit(prices[i], cost);
      changes.add(
        'Estimated profit / ${o.name} on new stock: ${standardMoney(profit(o.priceCentavos, sheet.cost))} → ${standardMoney(next)}${next < 0 ? ' (below cost)' : ''}',
      );
    }
    if (!await guideInput(
          context,
          'Review prices',
          [
            sheet.name,
            ...changes,
            'Reason: $why',
            'Existing receipts and UTANG keep their original prices.',
          ].join('\n\n'),
          action: 'Edit',
          suggestion: 'Confirm prices',
        ) ||
        !mounted ||
        saving) {
      return;
    }
    setState(() => saving = true);
    try {
      await widget.repo.save(sheet, cost, prices, why);
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) {
        setState(() {
          saving = false;
          error =
              'Could not save. Reopen the product to check its latest prices.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !saving,
    child: AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      scrollable: true,
      title: Text('Edit Price · ${sheet.name}'),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Purchase cost applies to future Stock In only. Selling prices apply to new sales.',
            ),
            for (final (i, c) in inputs.indexed) ...[
              const SizedBox(height: 16),
              Text(
                i == 0
                    ? 'Next purchase / ${sheet.unit}'
                    : 'Sell / ${sheet.options[i - 1].name}',
              ),
              TextField(
                controller: c,
                enabled: !saving,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [GuidedInput.money],
                decoration: const InputDecoration(prefixText: '₱ '),
              ),
            ],
            const SizedBox(height: 14),
            TextField(
              controller: reason,
              enabled: !saving,
              maxLength: 200,
              decoration: const InputDecoration(labelText: 'Reason for change'),
            ),
            if (error != null)
              Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: saving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: saving ? null : save,
          child: Text(saving ? 'Saving…' : 'Review prices'),
        ),
      ],
    ),
  );
}
