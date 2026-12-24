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
      suggestedBaseQuantity: item.suggested,
      tabletRestock: !PhoneTheme.isPhone(context),
    );
    if (saved && mounted) setState(reload);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Restock')),
    body: PhoneTheme.isPhone(context) ? _compactBody() : _tabletBody(),
  );

  Widget _tabletBody() => SafeArea(
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1200),
        child: FutureBuilder<List<RestockItem>>(
          future: data,
          builder: (context, snapshot) {
            final ready = snapshot.connectionState == ConnectionState.done;
            final visible = (snapshot.data ?? const <RestockItem>[])
                .where(
                  (item) => item.product.name.toLowerCase().contains(search),
                )
                .toList();
            return CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _tabletSummary(),
                        const SizedBox(height: 12),
                        AppSearchField(
                          controller: _tabletSearch,
                          hintText: 'Search products',
                          onChanged: (value) => setState(
                            () => search = value.trim().toLowerCase(),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            for (final (key, label) in const [
                              ('ALL', 'All'),
                              ('LOW', 'Low Stock'),
                              ('OUT', 'Out of Stock'),
                              ('SELECTA', 'Selecta'),
                            ])
                              ChoiceChip(
                                label: Text(label),
                                selected: filter == key,
                                onSelected: (_) => setState(() {
                                  filter = key;
                                  reload();
                                }),
                              ),
                          ],
                        ),
                        if (ready && snapshot.hasData)
                          Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: Text(
                              '${visible.length} ${visible.length == 1 ? 'product' : 'products'}',
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                if (!ready || snapshot.hasError || visible.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: !ready
                        ? const AppLoadingView(label: 'Loading restock list…')
                        : snapshot.hasError
                        ? AppStateView.error(
                            title: 'Could not load restock list',
                            actionLabel: 'Try Again',
                            onAction: () => setState(reload),
                          )
                        : _emptyList(),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    sliver: SliverList.builder(
                      itemCount: visible.length,
                      itemBuilder: (_, index) => _tabletRow(visible[index]),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    ),
  );

  Widget _tabletSummary() => FutureBuilder<List<RestockItem>>(
    future: allData,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return TextButton(
          onPressed: () => setState(reload),
          child: const Text('Retry stock overview'),
        );
      }
      if (!snapshot.hasData) return const LinearProgressIndicator();
      final items = snapshot.data!;
      final low = items
          .where(
            (i) =>
                i.product.currentQuantity > 0 &&
                i.product.currentQuantity <= i.product.minimumStockLevel,
          )
          .length;
      final out = items.where((i) => i.product.currentQuantity <= 0).length;
      final colors = Theme.of(context).colorScheme;
      final metrics = [
        ('Needs Restock', low + out, colors.primary),
        ('Low Stock', low, _lowColor),
        ('Out of Stock', out, colors.error),
      ];
      return Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: LayoutBuilder(
            builder: (_, box) {
              final stacked =
                  box.maxWidth <
                  MediaQuery.textScalerOf(context).scale(14) * 18;
              return Wrap(
                runSpacing: 6,
                children: [
                  for (final (label, value, color) in metrics)
                    SizedBox(
                      width: stacked ? box.maxWidth : box.maxWidth / 3,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: stacked
                            ? Row(
                                children: [
                                  Expanded(child: Text(label)),
                                  Text('$value'),
                                ],
                              )
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '$value',
                                    style: Theme.of(context)
                                        .textTheme
                                        .headlineSmall
                                        ?.copyWith(
                                          color: color,
                                          fontWeight: FontWeight.bold,
                                        ),
                                  ),
                                  Text(
                                    label,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelLarge,
                                  ),
                                ],
                              ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      );
    },
  );

  Color get _lowColor => Theme.of(context).brightness == Brightness.dark
      ? Colors.amber.shade200
      : Colors.brown.shade700;

  Widget _tabletRow(RestockItem item) {
    final theme = Theme.of(context);
    final product = item.product;
    final quantity = product.currentQuantity;
    final (status, color) = quantity <= 0
        ? ('Out of stock', theme.colorScheme.error)
        : quantity <= product.minimumStockLevel
        ? ('Low stock', _lowColor)
        : ('In stock', theme.colorScheme.primary);
    final details = Row(
      children: [
        SizedBox.square(
          dimension: 44,
          child: ProductImage(path: product.photoPath, borderRadius: 8),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                product.name,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              Wrap(
                spacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(productQuantityText(product, quantity)),
                  Text(
                    status,
                    style: theme.textTheme.labelMedium?.copyWith(color: color),
                  ),
                ],
              ),
              if (item.isConsignment)
                Text(
                  item.consignorName ?? 'Supplier stock',
                  style: theme.textTheme.bodySmall,
                ),
            ],
          ),
        ),
      ],
    );
    final action = FilledButton.tonal(
      onPressed: widget.inventory.canAdjustStock ? () => stock(item) : null,
      child: Text(item.isConsignment ? 'Receive Consignment' : 'Stock In'),
    );
    return Card(
      margin: const EdgeInsets.only(bottom: 6),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: LayoutBuilder(
          builder: (_, box) =>
              box.maxWidth >= MediaQuery.textScalerOf(context).scale(14) * 28
              ? Row(
                  children: [
                    Expanded(child: details),
                    const SizedBox(width: 12),
                    action,
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [details, const SizedBox(height: 8), action],
                ),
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
