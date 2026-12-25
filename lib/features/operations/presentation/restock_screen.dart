import 'package:tindahan_ni_embi/core/theme/phone_theme.dart';
import 'package:flutter/material.dart';

import '../../../repositories/inventory_repository.dart';
import '../../../core/formatters/number_format.dart';
import '../../../repositories/operations_repository.dart';
import '../../../repositories/product_unit_repository.dart';
import '../../inventory/presentation/package_stock_in_dialog.dart';
import '../../../widgets/app_state_view.dart';
import '../../../widgets/app_search_field.dart';
import '../../../widgets/product_image.dart';

class RestockScreen extends StatefulWidget {
  const RestockScreen({
    super.key,
    required this.operations,
    required this.inventory,
    required this.openConsignment,
  });
  final OperationsRepository operations;
  final InventoryRepository inventory;
  final void Function(int? consignorId, int? productId) openConsignment;
  @override
  State<RestockScreen> createState() => _State();
}

class _State extends State<RestockScreen> {
  String filter = 'ALL';
  String search = '';
  final _tabletSearch = TextEditingController();

  @override
  void dispose() {
    _tabletSearch.dispose();
    super.dispose();
  }

  late Future<List<RestockItem>> data;
  late Future<List<RestockItem>> allData;
  @override
  void initState() {
    super.initState();
    reload();
  }

  void reload() {
    data = widget.operations.restock(filter: filter);
    allData = filter == 'ALL' ? data : widget.operations.restock(filter: 'ALL');
  }

  Future<void> stock(RestockItem item) async {
    if (item.isConsignment) {
      widget.openConsignment(item.consignorId, item.product.id);
      return;
    }
    final saved = await showPackageStockInDialog(
      context: context,
      product: item.product,
      repository: ProductUnitRepository(
        widget.inventory.db,
        actorRole: widget.inventory.actorRole,
      ),
      suggestedBaseQuantity: PhoneTheme.isPhone(context)
          ? item.suggested
          : item.shortage,
      category: item.category,
      tabletRestock: !PhoneTheme.isPhone(context),
    );
    if (saved && mounted) {
      if (PhoneTheme.isPhone(context)) {
        setState(reload);
      } else {
        setState(() {
          allData = widget.operations.restock(filter: 'ALL');
          data = allData;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Restock')),
    body: PhoneTheme.isPhone(context) ? _compactBody() : _tabletBody(),
  );

  String? category;
  String sort = 'Most urgent';
  void choose(String key) => setState(() => filter = key);
  bool matches(RestockItem i) {
    final q = i.product.currentQuantity;
    return i.product.name.toLowerCase().contains(search) &&
        (category == null || category == i.category) &&
        switch (filter) {
          'NEEDS' => i.shortage > 0,
          'LOW' => q > 0 && i.shortage > 0,
          'OUT' => q == 0,
          'SELECTA' => i.isSelecta,
          _ => true,
        };
  }

  Widget _tabletBody() => SafeArea(
    child: FutureBuilder<List<RestockItem>>(
      future: allData,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return AppStateView.error(
            title: 'Could not load restock list',
            actionLabel: 'Try Again',
            onAction: () => setState(reload),
          );
        }
        if (!snapshot.hasData) {
          return const AppLoadingView(label: 'Loading restock list…');
        }
        final all = snapshot.data!;
        final visible = all.where(matches).toList();
        if (sort == 'Name') {
          visible.sort(
            (a, b) => a.product.name.toLowerCase().compareTo(
              b.product.name.toLowerCase(),
            ),
          );
        }
        if (sort == 'Highest cost') {
          visible.sort(
            (a, b) => (b.estimatedCost ?? -1).compareTo(a.estimatedCost ?? -1),
          );
        }
        final categories =
            all
                .map((i) => i.category)
                .where((v) => v.isNotEmpty)
                .toSet()
                .toList()
              ..sort();
        final owner = widget.inventory.canAdjustStock;
        return LayoutBuilder(
          builder: (_, box) {
            final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
            final wide = box.maxWidth >= 780 * scale;
            return ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 18),
              itemCount: 1 + (visible.isEmpty ? 1 : visible.length),
              itemBuilder: (_, index) {
                if (index > 0) {
                  return visible.isEmpty
                      ? SizedBox(height: 220, child: _emptyList())
                      : _tabletRow(visible[index - 1], wide, owner);
                }
                final field = AppSearchField(
                  controller: _tabletSearch,
                  hintText: 'Search products',
                  onChanged: (v) =>
                      setState(() => search = v.trim().toLowerCase()),
                );
                Widget menu(
                  String label,
                  List<String> choices,
                  ValueChanged<String> select,
                ) => PopupMenuButton<String>(
                  tooltip: label,
                  onSelected: select,
                  itemBuilder: (_) => [
                    for (final v in choices)
                      PopupMenuItem(value: v, child: Text(v)),
                  ],
                  child: Container(
                    height: 48,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: Theme.of(context).colorScheme.outlineVariant,
                      ),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const Icon(Icons.expand_more),
                      ],
                    ),
                  ),
                );
                final menus = Row(
                  children: [
                    Expanded(
                      child: menu(
                        category ?? 'All categories',
                        ['All categories', ...categories],
                        (v) => setState(
                          () => category = v == 'All categories' ? null : v,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: menu(sort, [
                        'Most urgent',
                        'Name',
                        if (owner) 'Highest cost',
                      ], (v) => setState(() => sort = v)),
                    ),
                  ],
                );
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _summary(all),
                    const SizedBox(height: 12),
                    if (wide)
                      Row(
                        children: [
                          Expanded(child: field),
                          const SizedBox(width: 12),
                          Expanded(child: menus),
                        ],
                      )
                    else ...[
                      field,
                      const SizedBox(height: 8),
                      menus,
                    ],
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        for (final (key, label) in const [
                          ('ALL', 'All'),
                          ('NEEDS', 'Needs Restock'),
                          ('LOW', 'Low Stock'),
                          ('OUT', 'Out of Stock'),
                          ('SELECTA', 'Selecta'),
                        ])
                          ChoiceChip(
                            label: Text(label),
                            selected: filter == key,
                            onSelected: (_) => choose(key),
                          ),
                        Text(
                          '${visible.length} ${visible.length == 1 ? "product" : "products"}',
                        ),
                      ],
                    ),
                    if (wide)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        child: DefaultTextStyle.merge(
                          style: const TextStyle(fontWeight: FontWeight.bold),
                          child: _columns(
                            const Text('Product'),
                            const Text('Stock on hand'),
                            const Text('Suggested purchase'),
                            owner ? const Text('Est. cost') : null,
                            const SizedBox.shrink(),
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
    ),
  );

  Widget _summary(List<RestockItem> all) {
    final out = all.where((i) => i.product.currentQuantity == 0).length;
    final needs = all.where((i) => i.shortage > 0).length;
    final colors = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (_, box) {
        final stacked =
            box.maxWidth < MediaQuery.textScalerOf(context).scale(14) * 36;
        return Wrap(
          spacing: 10,
          runSpacing: 6,
          children: [
            for (final (key, label, n, color) in [
              ('NEEDS', 'Needs Restock', needs, colors.primary),
              (
                'LOW',
                'Low Stock',
                needs - out,
                Theme.of(context).brightness == Brightness.dark
                    ? Colors.amber.shade200
                    : Colors.brown.shade700,
              ),
              ('OUT', 'Out of Stock', out, colors.error),
            ])
              SizedBox(
                width: stacked ? box.maxWidth : (box.maxWidth - 20) / 3,
                child: Card(
                  margin: EdgeInsets.zero,
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => choose(filter == key ? 'ALL' : key),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              label,
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                          ),
                          Text(
                            '$n',
                            style: TextStyle(
                              fontSize: 22,
                              color: color,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const Icon(Icons.chevron_right),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _columns(
    Widget name,
    Widget stock,
    Widget purchase,
    Widget? cost,
    Widget action,
  ) => Row(
    children: [
      Expanded(flex: 34, child: name),
      Expanded(flex: 20, child: stock),
      Expanded(flex: 22, child: purchase),
      if (cost != null) Expanded(flex: 16, child: cost),
      SizedBox(width: 122, child: action),
    ],
  );

  Widget _tabletRow(RestockItem item, bool wide, bool owner) {
    final p = item.product;
    final theme = Theme.of(context);
    final (status, color) = p.currentQuantity == 0
        ? ('Out of stock', theme.colorScheme.error)
        : item.shortage > 0
        ? (
            'Low stock',
            theme.brightness == Brightness.dark
                ? Colors.amber.shade200
                : Colors.brown.shade700,
          )
        : ('In stock', theme.colorScheme.primary);
    final name = Row(
      children: [
        SizedBox.square(
          dimension: 44,
          child: ProductImage(path: p.photoPath, borderRadius: 8),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(p.name, style: theme.textTheme.titleMedium),
              Text(item.category),
              if (item.isConsignment)
                Text(item.consignorName ?? 'Supplier stock'),
            ],
          ),
        ),
      ],
    );
    final stockInfo = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(productQuantityText(p, p.currentQuantity)),
        Text(status, style: TextStyle(color: color)),
      ],
    );
    final n = item.packageCount;
    final package = p.defaultPurchasePackageName ?? 'package';
    final suggestion = n == 0
        ? const Text('—')
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$n $package${n == 1 || package.endsWith("s")
                    ? ""
                    : package.endsWith("x")
                    ? "es"
                    : "s"}',
              ),
              Text(productQuantityText(p, n * p.defaultPurchaseBaseQuantity!)),
            ],
          );
    final cost = owner
        ? Text(
            item.estimatedCost == null
                ? '—'
                : standardMoney(item.estimatedCost!),
          )
        : null;
    final action = FilledButton.tonal(
      onPressed: owner ? () => stock(item) : null,
      child: Text(
        item.isConsignment ? 'Receive Consignment' : 'Stock In',
        textAlign: TextAlign.center,
      ),
    );
    return Card(
      margin: const EdgeInsets.only(bottom: 6),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: wide
            ? _columns(name, stockInfo, suggestion, cost, action)
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  name,
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 18,
                    runSpacing: 8,
                    children: [
                      stockInfo,
                      if (n > 0) ...[suggestion, ?cost],
                    ],
                  ),
                  const SizedBox(height: 8),
                  action,
                ],
              ),
      ),
    );
  }

  Widget _compactBody() => FutureBuilder<List<RestockItem>>(
    future: data,
    builder: (_, snapshot) {
      final visible = (snapshot.data ?? const <RestockItem>[])
          .where((item) => item.product.name.toLowerCase().contains(search))
          .toList();
      Widget? state;
      if (snapshot.hasError) {
        state = AppStateView.error(
          title: 'Could not load restock list',
          actionLabel: 'Try Again',
          onAction: () => setState(reload),
        );
      } else if (!snapshot.hasData) {
        state = const AppLoadingView(label: 'Loading restock list…');
      } else if (visible.isEmpty) {
        state = _emptyList();
      }
      return ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        itemCount: visible.length + 2 + (state == null ? 0 : 1),
        itemBuilder: (_, index) {
          if (index == 0) return _compactSummary();
          if (index == 1) return _compactFilters();
          if (state != null) return SizedBox(height: 280, child: state);
          return _compactCard(visible[index - 2]);
        },
      );
    },
  );

  Widget _emptyList() {
    final showingAll = filter == 'ALL' && search.isEmpty;
    return AppStateView.empty(
      title: showingAll ? 'No products yet' : 'No products match this view',
      message: showingAll ? 'Add products in Products to see them here.' : null,
    );
  }

  Widget _compactSummary() => FutureBuilder<List<RestockItem>>(
    future: allData,
    builder: (_, snapshot) {
      final items = snapshot.data ?? const <RestockItem>[];
      final low = items
          .where(
            (item) =>
                item.product.currentQuantity > 0 &&
                item.product.currentQuantity <= item.product.minimumStockLevel,
          )
          .length;
      final out = items
          .where((item) => item.product.currentQuantity <= 0)
          .length;
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              Chip(label: Text('Needs Restock: ${low + out}')),
              Chip(label: Text('Low Stock: $low')),
              Chip(label: Text('Out of Stock: $out')),
            ],
          ),
        ),
      );
    },
  );

  Widget _compactFilters() => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSearchField(
          hintText: 'Search products',
          onChanged: (value) =>
              setState(() => search = value.trim().toLowerCase()),
        ),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            spacing: 8,
            children: [
              for (final option in [
                ('ALL', 'All'),
                ('LOW', 'Low Stock'),
                ('OUT', 'Out of Stock'),
                ('SELECTA', 'Selecta'),
              ])
                ChoiceChip(
                  label: Text(option.$2),
                  selected: filter == option.$1,
                  onSelected: (_) => setState(() {
                    filter = option.$1;
                    reload();
                  }),
                ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _compactCard(RestockItem item) {
    final quantity = item.product.currentQuantity;
    final out = quantity <= 0;
    final low = !out && quantity <= item.product.minimumStockLevel;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 52,
                    height: 52,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: ProductImage(path: item.product.photoPath),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.product.name,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        Text(
                          'Current: ${productQuantityText(item.product, quantity)}',
                        ),
                        if (item.isConsignment && item.consignorName != null)
                          Text(item.consignorName!),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                out
                    ? 'OUT OF STOCK'
                    : low
                    ? 'LOW STOCK'
                    : 'IN STOCK',
                style: TextStyle(
                  color: out || low
                      ? Theme.of(context).colorScheme.error
                      : Theme.of(context).colorScheme.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: widget.inventory.canAdjustStock
                    ? () => stock(item)
                    : null,
                child: Text(
                  item.isConsignment ? 'Receive Consignment' : 'Stock In',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
