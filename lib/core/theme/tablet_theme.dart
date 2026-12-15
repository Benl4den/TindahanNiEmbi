import 'package:flutter/material.dart';

import '../layout/tablet_layout.dart';
import 'phone_theme.dart';

/// Tablet routes share comfortable controls and bounded dialog widths.
class TabletTheme {
  static EdgeInsets pagePadding(BuildContext context, double original) {
    if (PhoneTheme.isPhone(context)) return EdgeInsets.all(original);
    final size = MediaQuery.sizeOf(context);
    return EdgeInsets.symmetric(
      horizontal: size.width < 720 ? 16 : 20,
      vertical: size.height < 700 ? 12 : 16,
    );
  }

  static ThemeData from(BuildContext context) {
    final theme = Theme.of(context);
    final short = MediaQuery.sizeOf(context).height < 700;
    return theme.copyWith(
      appBarTheme: theme.appBarTheme.copyWith(
        toolbarHeight: 56,
        titleSpacing: 16,
      ),
      inputDecorationTheme: theme.inputDecorationTheme.copyWith(
        contentPadding: EdgeInsets.symmetric(
          horizontal: 14,
          vertical: short ? 12 : 16,
        ),
      ),
      listTileTheme: theme.listTileTheme.copyWith(
        minTileHeight: 56,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: (theme.filledButtonTheme.style ?? const ButtonStyle()).copyWith(
          minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: (theme.outlinedButtonTheme.style ?? const ButtonStyle()).copyWith(
          minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          ),
        ),
      ),
      dialogTheme: theme.dialogTheme.copyWith(
        constraints: TabletLayout.dialog,
        insetPadding: const EdgeInsets.all(20),
      ),
      bottomSheetTheme: theme.bottomSheetTheme.copyWith(
        constraints: const BoxConstraints(maxWidth: 760),
      ),
    );
  }
}
