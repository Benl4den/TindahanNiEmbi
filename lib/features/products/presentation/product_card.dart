import 'package:flutter/material.dart';

import '../../../core/constants/app_strings.dart';
import '../../../core/formatters/number_format.dart';
import '../../../models/product.dart';
import '../../../widgets/status_badge.dart';
import '../../../widgets/product_image.dart';

class ProductCard extends StatelessWidget {
  const ProductCard({
    super.key,
    required this.product,
    required this.onDetails,
    required this.onEdit,
    required this.onArchive,
    this.onRestore,
    this.categoryName,
    this.compact = false,
    this.inventoryGroups = const [],
  });
  final bool compact;
  final Product product;
  final VoidCallback onDetails;
  final VoidCallback onEdit;
  final VoidCallback onArchive;
  final VoidCallback? onRestore;
  final String? categoryName;
  final List<String> inventoryGroups;

  String get _status => switch (product.stockStatus) {
    ProductStockStatus.outOfStock => AppStrings.outOfStock,
    ProductStockStatus.lowStock => AppStrings.lowStock,
    ProductStockStatus.inStock => AppStrings.inStock,
  };

  String get _stockQuantity {
    if (product.baseUnitCode == 'GRAM') {
      return '${_trim(product.currentQuantity / 1000)} kg';
    }
    if (product.baseUnitCode == 'MILLILITER' &&
        product.currentQuantity >= 1000) {
      return '${_trim(product.currentQuantity / 1000)} L';
    }
    return '${standardNumber(product.currentQuantity)} ${product.baseUnitLabel}';
  }

  String _trim(double value) => value == value.roundToDouble()
      ? value.toStringAsFixed(0)
      : value.toStringAsFixed(3).replaceFirst(RegExp(r'0+$'), '');

  @override
  Widget build(BuildContext context) {
    if (compact) return _phoneCard(context);
    final warning = product.stockStatus != ProductStockStatus.inStock;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onDetails,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: ProductImage(path: product.photoPath)),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    product.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${standardMoney(product.sellingPriceCentavos)}  •  Stock: $_stockQuantity',
                    style: Theme.of(context).textTheme.bodyLarge,
                  ),
                  Text(
                    '${categoryName ?? 'Uncategorized'}${inventoryGroups.isEmpty ? '' : ' • ${inventoryGroups.join(', ')}'}',
                  ),
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: StatusBadge(
                      label: _status,
                      status:
                          product.stockStatus == ProductStockStatus.outOfStock
                          ? AppStatus.critical
                          : product.stockStatus == ProductStockStatus.lowStock
                          ? AppStatus.attention
                          : AppStatus.normal,
                      icon: warning
                          ? Icons.warning_amber
                          : Icons.check_circle_outline,
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (product.isArchived)
                    OutlinedButton.icon(
                      onPressed: onRestore,
                      icon: const Icon(Icons.unarchive_outlined),
                      label: const Text('Restore Product'),
                    )
                  else
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: onEdit,
                            child: const Text(AppStrings.edit),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton.outlined(
                          tooltip: AppStrings.archive,
                          onPressed: onArchive,
                          icon: const Icon(Icons.archive_outlined),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _phoneCard(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final stockColor = switch (product.stockStatus) {
      ProductStockStatus.outOfStock => colors.error,
      ProductStockStatus.lowStock =>
        Theme.of(context).brightness == Brightness.dark
            ? Colors.orange.shade200
            : Colors.orange.shade900,
      ProductStockStatus.inStock => colors.onSurfaceVariant,
    };
    final price = standardMoney(product.sellingPriceCentavos);
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onDetails,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ProductImage(path: product.photoPath),
                  Positioned(
                    right: 0,
                    top: 0,
                    child: PopupMenuButton<VoidCallback>(
                      tooltip: 'Actions for ${product.name}',
                      icon: CircleAvatar(
                        radius: 13,
                        backgroundColor: colors.surface,
                        child: Icon(
                          Icons.more_horiz,
                          size: 18,
                          color: colors.onSurface,
                        ),
                      ),
                      onSelected: (action) => action(),
                      itemBuilder: (_) => [
                        PopupMenuItem(
                          enabled: false,
                          child: Text(
                            [
                              categoryName ?? 'Uncategorized',
                              ...inventoryGroups,
                            ].join(' • '),
                          ),
                        ),
                        PopupMenuItem(
                          value: onDetails,
                          child: const Text('Details'),
                        ),
                        if (product.isArchived)
                          PopupMenuItem(
                            value: onRestore,
                            child: const Text('Restore Product'),
                          )
                        else ...[
                          PopupMenuItem(
                            value: onEdit,
                            child: const Text(AppStrings.edit),
                          ),
                          PopupMenuItem(
                            value: onArchive,
                            child: const Text(AppStrings.archive),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(7, 5, 7, 7),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    height:
                        (MediaQuery.textScalerOf(context).scale(13) * 1.2)
                            .ceilToDouble() *
                        2,
                    child: Text(
                      product.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.2,
                        fontWeight: FontWeight.w600,
                        color: colors.onSurface,
                      ),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    price,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.2,
                      fontWeight: FontWeight.bold,
                      color: colors.primary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    product.stockStatus == ProductStockStatus.outOfStock
                        ? _status
                        : '${product.stockStatus == ProductStockStatus.lowStock ? "Low · " : ""}$_stockQuantity',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.2,
                      color: stockColor,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
