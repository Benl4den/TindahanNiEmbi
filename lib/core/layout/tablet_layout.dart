import 'dart:math' as math;

import 'package:flutter/widgets.dart';

enum TabletWidth { compact, medium, large, extraLarge }

/// Classify the whole window before navigation takes any space. A short,
/// narrow split-screen window uses the same compact controls as a phone.
class TabletLayout {
  const TabletLayout(this.window);

  final Size window;
  static const minimumWidth = 600.0;

  static bool usesSidebar(BuildContext context) {
    final window = MediaQuery.sizeOf(context);
    return window.width >= 900 || window.shortestSide >= minimumWidth;
  }

  TabletWidth get widthClass => switch (window.width) {
    < 840 => TabletWidth.compact,
    < 1200 => TabletWidth.medium,
    < 1600 => TabletWidth.large,
    _ => TabletWidth.extraLarge,
  };

  bool get compact => widthClass == TabletWidth.compact;
  double get margin => compact ? 4 : 8;
  double get railWidth => compact ? 76 : 88;
  double get panelWidth => (window.width * .29).clamp(264, 308);
  double get navigationFontSize => 15;
  double get navigationIconSize => compact ? 24 : 27;

  static const customerForm = BoxConstraints(maxWidth: 720);
  static const productForm = BoxConstraints(maxWidth: 760);
  static const dialog = BoxConstraints(minWidth: 280, maxWidth: 640);

  static int gridColumns(double width, double minimumTileWidth, double gap) =>
      math.max(1, ((width + gap) / (minimumTileWidth + gap)).floor());
}
