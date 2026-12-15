import '../layout/tablet_layout.dart';
import 'tablet_theme.dart';

import 'package:flutter/material.dart';

/// Decide before the sidebar reduces the workspace's MediaQuery width.
class PhoneTheme extends InheritedWidget {
  const PhoneTheme._({required this.phone, required super.child});
  final bool phone;

  static bool isPhone(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PhoneTheme>()?.phone ??
      !TabletLayout.usesSidebar(context);

  static Widget wrap(BuildContext context, Widget? child) {
    final phone = isPhone(context);
    return PhoneTheme._(
      phone: phone,
      child: Theme(
        data: phone
            ? compact(context)
            : TabletTheme.from(context),
        child: child!,
      ),
    );
  }

  @override
  bool updateShouldNotify(PhoneTheme oldWidget) => phone != oldWidget.phone;

  static Color accent(ThemeData theme) => theme.brightness == Brightness.dark
      ? const Color(0xFF8CF5BE)
      : theme.colorScheme.primary;

  static ThemeData compact(BuildContext context) {
    final theme = Theme.of(context);
    final text = theme.textTheme;
    Color navColor(Set<WidgetState> states) =>
        states.contains(WidgetState.selected)
        ? accent(theme)
        : theme.colorScheme.onSurfaceVariant;
    final font = (MediaQuery.sizeOf(context).shortestSide / 28).clamp(
      13.0,
      14.0,
    );
    final label = text.labelLarge?.copyWith(
      fontSize: font,
      fontWeight: FontWeight.w600,
    );
    final compact = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size(48, 40)),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      ),
      iconSize: const WidgetStatePropertyAll(18),
      tapTargetSize: MaterialTapTargetSize.padded,
      textStyle: WidgetStatePropertyAll(
        TextStyle(fontSize: font, fontWeight: FontWeight.w600),
      ),
    );
    final body = text.bodyMedium?.copyWith(fontSize: font);
    return theme.copyWith(
      textTheme: text.copyWith(
        displaySmall: text.displaySmall?.copyWith(fontSize: font + 9),
        labelLarge: label,
        labelMedium: text.labelMedium?.copyWith(fontSize: 12),
        bodySmall: text.bodySmall?.copyWith(fontSize: 12),
        bodyMedium: body,
        bodyLarge: text.bodyLarge?.copyWith(fontSize: font + 1),
        titleSmall: text.titleSmall?.copyWith(fontSize: font),
        titleMedium: text.titleMedium?.copyWith(fontSize: font + 1),
        titleLarge: text.titleLarge?.copyWith(fontSize: font + 2),
        headlineSmall: text.headlineSmall?.copyWith(fontSize: font + 5),
      ),
      appBarTheme: theme.appBarTheme.copyWith(
        toolbarHeight: 48,
        titleSpacing: 12,
        leadingWidth: 48,
        iconTheme: theme.appBarTheme.iconTheme?.copyWith(size: 21),
        actionsIconTheme: theme.appBarTheme.actionsIconTheme?.copyWith(
          size: 21,
        ),
        titleTextStyle: TextStyle(
          fontSize: font + 4,
          fontWeight: FontWeight.w600,
          height: 1.2,
          color: theme.colorScheme.onSurface,
        ),
      ),
      inputDecorationTheme: theme.inputDecorationTheme.copyWith(
        isDense: true,
        labelStyle:
            theme.inputDecorationTheme.labelStyle?.copyWith(fontSize: font) ??
            body,
        hintStyle:
            theme.inputDecorationTheme.hintStyle?.copyWith(fontSize: font) ??
            body,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 12,
        ),
      ),
      navigationBarTheme: theme.navigationBarTheme.copyWith(
        height: 62,
        backgroundColor: theme.scaffoldBackgroundColor,
        indicatorColor: Colors.transparent,
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(color: navColor(states), size: 24),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            fontFamily: 'Inter',
            fontSize: 12,
            color: navColor(states),
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w700
                : FontWeight.w500,
          ),
        ),
      ),
      dialogTheme: theme.dialogTheme.copyWith(
        insetPadding: const EdgeInsets.all(16),
        titleTextStyle: (theme.dialogTheme.titleTextStyle ?? text.titleLarge)
            ?.copyWith(fontSize: font + 4),
        contentTextStyle: body,
      ),
      listTileTheme: theme.listTileTheme.copyWith(
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
        minTileHeight: 48,
        minLeadingWidth: 24,
        horizontalTitleGap: 10,
      ),
      chipTheme: theme.chipTheme.copyWith(
        labelStyle: theme.chipTheme.labelStyle?.copyWith(fontSize: 12),
        secondaryLabelStyle: theme.chipTheme.secondaryLabelStyle?.copyWith(
          fontSize: 12,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
      ),
      tabBarTheme: theme.tabBarTheme.copyWith(
        labelStyle: theme.tabBarTheme.labelStyle?.copyWith(fontSize: font),
        unselectedLabelStyle: theme.tabBarTheme.unselectedLabelStyle?.copyWith(
          fontSize: font,
        ),
      ),
      dataTableTheme: theme.dataTableTheme.copyWith(
        headingTextStyle: theme.dataTableTheme.headingTextStyle?.copyWith(
          fontSize: font,
        ),
        dataTextStyle: theme.dataTableTheme.dataTextStyle?.copyWith(
          fontSize: font,
        ),
        horizontalMargin: 12,
        columnSpacing: 16,
      ),
      textButtonTheme: TextButtonThemeData(
        style: compact.merge(theme.textButtonTheme.style),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: compact.merge(theme.elevatedButtonTheme.style),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: compact.merge(theme.filledButtonTheme.style),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: compact.merge(theme.outlinedButtonTheme.style),
      ),
    );
  }
}
