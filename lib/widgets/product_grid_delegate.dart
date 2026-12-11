import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Uses the width available to the grid after navigation and padding.
class ProductGridDelegate extends SliverGridDelegate {
  ProductGridDelegate({
    required BuildContext context,
    required this.minTileWidth,
    required this.tileHeight,
    required this.spacing,
  }) : scale = math.max(1, MediaQuery.textScalerOf(context).scale(14) / 14);

  final double minTileWidth;
  final double tileHeight;
  final double spacing;
  final double scale;

  @override
  SliverGridLayout getLayout(SliverConstraints constraints) {
    final count =
        ((constraints.crossAxisExtent + spacing) /
                (minTileWidth * scale + spacing))
            .floor();
    return SliverGridDelegateWithFixedCrossAxisCount(
      crossAxisCount: math.max(1, count),
      mainAxisExtent: tileHeight * scale,
      crossAxisSpacing: spacing,
      mainAxisSpacing: spacing,
    ).getLayout(constraints);
  }

  @override
  bool shouldRelayout(ProductGridDelegate oldDelegate) =>
      minTileWidth != oldDelegate.minTileWidth ||
      tileHeight != oldDelegate.tileHeight ||
      spacing != oldDelegate.spacing ||
      scale != oldDelegate.scale;
}
