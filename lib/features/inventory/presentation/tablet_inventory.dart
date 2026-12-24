part of 'inventory_screen.dart';

extension _TabletInventory on _InventoryScreenState {
  void _sortTabletRows(
    List<Product> rows,
    Map<int, OwnedInventoryProductValue> values,
    OwnedInventoryHealth health,
  ) {
    if (!const [
      'Highest Value',
      'Highest Margin',
      'No Recent Sales',
    ].contains(_sort))
      return;
    num score(Product p) {
      final v = values[p.id];
      if (_sort == 'No Recent Sales')
        return health.inactiveIds.contains(p.id) ? 1 : 0;
      if (v == null) return double.negativeInfinity;
      if (_sort == 'Highest Value') return v.currentStockCostCentavos;
      return v.potentialSalesValueCentavos > 0
          ? v.potentialGrossProfitCentavos / v.potentialSalesValueCentavos
          : double.negativeInfinity;
    }

    rows.sort((a, b) {
      final diff = score(b).compareTo(score(a));
      return diff != 0
          ? diff
          : a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
  }

  String _amount(int cents) => _masked ? '••••' : standardMoney(cents);

  Widget _tabletSummary(OwnedInventorySummary summary) {
    final sales = summary.potentialSalesValueCentavos;
    final profit = summary.potentialGrossProfitCentavos;
    Widget metric(String title, String value, String help) => Tooltip(
      message: help,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 5),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 23,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 14, 6, 2),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: const LinearGradient(
          colors: [Color(0xff086743), Color(0xff003f30)],
        ),
      ),
      child: Column(
        children: [
          _tiles([
            metric(
              'Inventory Cost',
              _amount(summary.inventoryCostCentavos),
              'Owned stock at current purchase costs.',
            ),
            metric(
              'Potential Sales',
              _amount(sales),
              'Estimated sales at default selling prices.',
            ),
            metric(
              'Potential Gross Profit',
              _amount(profit),
              'Potential sales less stock cost, before expenses.',
            ),
            metric(
              'Margin',
              _masked
                  ? '••••'
                  : sales > 0
                  ? '${(100 * profit / sales).toStringAsFixed(2)}%'
                  : '—',
              'Potential gross profit divided by potential sales.',
            ),
          ], 133),
          Row(
            children: [
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'Owned stock only · Consignment excluded',
                  style: TextStyle(color: Color(0xffd2f7e6), fontSize: 12),
                ),
              ),
              IconButton(
                tooltip: _masked ? 'Show amounts' : 'Hide amounts',
                onPressed: () => _updateTablet(() => _masked = !_masked),
                icon: Icon(
                  _masked
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  color: Colors.white,
                  size: 21,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  List<PopupMenuEntry<String>> _tabletActions(Product p, bool editable) {
    final colors = Theme.of(context).colorScheme;
    PopupMenuItem<String> action(String value, IconData icon, String title) =>
        PopupMenuItem(
          value: value,
          child: Row(
            children: [
              Icon(icon, color: colors.primary, size: 21),
              const SizedBox(width: 12),
              Flexible(child: Text(title)),
            ],
          ),
        );
    return [
      PopupMenuItem<String>(
        enabled: false,
        child: Row(
          children: [
            SizedBox.square(
              dimension: 36,
              child: ProductImage(path: p.photoPath, borderRadius: 8),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    p.name,
                    style: TextStyle(
                      color: colors.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    productQuantityText(p, p.currentQuantity),
                    style: TextStyle(
                      color: colors.onSurfaceVariant,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      const PopupMenuDivider(),
      if (editable) ...[
        action('price', Icons.edit_outlined, 'Edit Price'),
        action('stock', Icons.move_to_inbox_outlined, 'Stock In'),
        action('adjust', Icons.layers_outlined, 'Adjust Stock'),
        const PopupMenuDivider(),
      ],
      action('history', Icons.history, 'Movement History'),
      if (editable) action('prices', Icons.trending_up, 'Price History'),
    ];
  }

  Widget _tableLine(List<Widget> cells, Widget menu) => Row(
    children: [
      for (int i = 0; i < cells.length; i++)
        Expanded(
          flex: const [32, 13, 13, 14, 14, 16][i],
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: cells[i],
          ),
        ),
      SizedBox(width: 48, child: menu),
    ],
  );

  Widget _tabletProducts(
    List<Product> list,
    Map<int, OwnedInventoryProductValue> values,
    Set<int> owned,
  ) {
    final colors = Theme.of(context).colorScheme;
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    if (list.isEmpty)
      return const SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Center(child: Text('No products match these filters.')),
        ),
      );
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
      sliver: SliverLayoutBuilder(
        builder: (_, box) {
          final wide = box.crossAxisExtent >= 580 * scale;
          return SliverList.builder(
            itemCount: list.length + (wide ? 1 : 0),
            itemBuilder: (_, i) {
              if (wide && i == 0)
                return Container(
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  decoration: BoxDecoration(
                    color: colors.primary.withValues(alpha: .10),
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(12),
                    ),
                  ),
                  child: DefaultTextStyle.merge(
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                    child: _tableLine([
                      const Padding(
                        padding: EdgeInsets.only(left: 28),
                        child: Text('Product'),
                      ),
                      for (final label in [
                        'Cost',
                        'Selling',
                        'Profit/unit',
                        'Stock',
                        'Status',
                      ])
                        Text(label, textAlign: TextAlign.center),
                    ], const SizedBox.shrink()),
                  ),
                );
              final p = list[wide ? i - 1 : i];
              return _tabletRow(p, values[p.id], owned.contains(p.id), wide);
            },
          );
        },
      ),
    );
  }

  Widget _tabletRow(
    Product p,
    OwnedInventoryProductValue? value,
    bool owned,
    bool wide,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final open = _expanded.contains(p.id);
    final cost =
        (p.purchasePriceCentavos *
                (value?.saleSize ?? 1) /
                (p.defaultPurchaseBaseQuantity ?? 1))
            .round();
    final price = p.sellingPriceCentavos;
    final unit = value?.saleUnit ?? p.baseUnitLabel;
    final quantity = productQuantityText(p, p.currentQuantity);
    final (status, ink) = switch (p.stockStatus) {
      ProductStockStatus.outOfStock => ('Out of Stock', colors.error),
      ProductStockStatus.lowStock => (
        'Low Stock',
        theme.brightness == Brightness.dark
            ? Colors.orange.shade200
            : const Color(0xff954600),
      ),
      ProductStockStatus.inStock => ('In Stock', colors.primary),
    };
    final badge = Center(
      widthFactor: 1,
      child: Container(
        decoration: BoxDecoration(
          color: ink.withValues(alpha: .12),
          borderRadius: BorderRadius.circular(12),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Text(
          status,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: ink,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
    final identity = Row(
      children: [
        Icon(
          open ? Icons.expand_less : Icons.expand_more,
          color: colors.primary,
          size: 21,
        ),
        const SizedBox(width: 5),
        SizedBox.square(
          dimension: 36,
          child: ProductImage(path: p.photoPath, borderRadius: 8),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(p.name, style: const TextStyle(fontWeight: FontWeight.w600)),
              Text(
                owned ? 'Per $unit' : 'Consigned · $unit',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ],
    );
    Widget number(String text, [Color? color]) => FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        text,
        style: TextStyle(color: color, fontWeight: FontWeight.w500),
      ),
    );
    final menu = _productMenu(p, owned: owned);
    final profit = price - cost;
    final details = <String, String>{
      if (!wide && owned) 'Cost per $unit': _amount(cost),
      if (!wide && owned) 'Profit per $unit': _amount(profit),
      if (owned && value != null) ...{
        'Current Stock Cost': _amount(value.currentStockCostCentavos),
        'Potential Sales Value': _amount(value.potentialSalesValueCentavos),
        'Potential Gross Profit': _amount(value.potentialGrossProfitCentavos),
      },
      'Low Stock Alert': productQuantityText(p, p.minimumStockLevel),
    };
    return Material(
      key: ValueKey(p.id),
      color: open
          ? Color.alphaBlend(
              colors.primary.withValues(alpha: .04),
              colors.surface,
            )
          : colors.surface,
      child: Column(
        children: [
          InkWell(
            onTap: () => _updateTablet(() {
              if (!_expanded.add(p.id)) _expanded.remove(p.id);
            }),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: wide
                  ? _tableLine([
                      identity,
                      number(owned ? _amount(cost) : '—'),
                      number(_amount(price)),
                      number(
                        owned ? _amount(profit) : '—',
                        _masked
                            ? null
                            : profit < 0
                            ? colors.error
                            : colors.primary,
                      ),
                      Text(quantity, textAlign: TextAlign.center),
                      badge,
                    ], menu)
                  : Column(
                      children: [
                        Row(
                          children: [
                            Expanded(child: identity),
                            menu,
                          ],
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          child: Wrap(
                            spacing: 18,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text('Selling ${_amount(price)}'),
                              Text(quantity),
                              badge,
                            ],
                          ),
                        ),
                      ],
                    ),
            ),
          ),
          if (open)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (!owned)
                    const Text(
                      'Supplier-owned stock • excluded from owned inventory values',
                    ),
                  _tiles([
                    for (final entry in details.entries)
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(entry.key, style: theme.textTheme.bodySmall),
                          Text(
                            entry.value,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                  ], 125),
                ],
              ),
            ),
          const Divider(height: 1),
        ],
      ),
    );
  }
}
