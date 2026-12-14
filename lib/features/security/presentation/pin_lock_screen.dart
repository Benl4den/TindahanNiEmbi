import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_theme.dart';

/// Only the number of filled indicators crosses into the presentation layer.
class PinLockScreen extends StatelessWidget {
  const PinLockScreen({
    super.key,
    required this.name,
    required this.isStaff,
    required this.count,
    required this.incorrect,
    required this.error,
    required this.onDigit,
    required this.onBackspace,
    required this.onSwitch,
    required this.canSwitch,
  });

  final String name;
  final bool isStaff, incorrect, canSwitch;
  final int count;
  final String? error;
  final ValueChanged<String>? onDigit;
  final VoidCallback? onBackspace, onSwitch;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final colors = theme.colorScheme;
    final background = dark ? theme.scaffoldBackgroundColor : AppTheme.surface;
    final palette = dark
        ? colors.copyWith(
            primary: context.semanticColors.success,
            outline: const Color(0xFF82938A),
            primaryContainer: const Color(0xFF193C2D),
            onSurfaceVariant: theme.textTheme.bodySmall?.color,
          )
        : colors.copyWith(
            primary: const Color(0xFF00875A),
            onSurface: const Color(0xFF181D1B),
            onSurfaceVariant: const Color(0xFF747B78),
            primaryContainer: const Color(0xFFDDF7EC),
            outline: const Color(0xFF858C89),
          );
    final overlay = dark
        ? SystemUiOverlayStyle.light
        : SystemUiOverlayStyle.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlay.copyWith(
        statusBarColor: background,
        systemNavigationBarColor: background,
        systemNavigationBarIconBrightness: dark
            ? Brightness.light
            : Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: background,
        body: SafeArea(
          child: DefaultTextStyle.merge(
            style: const TextStyle(fontFamily: 'Inter'),
            child: LayoutBuilder(
              builder: (context, box) {
                final split = box.maxHeight < 500 && box.maxWidth >= 540;
                final height = box.maxHeight.clamp(0.0, 840.0);
                final compact = height < 600;
                final rowHeight = (split ? (height - 60) / 4 : height * .091)
                    .clamp(48.0, 76.0);

                final keypad = Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final row in const ['123', '456', '789', ' 0<'])
                      SizedBox(
                        height: rowHeight,
                        child: Row(
                          children: [
                            for (final key in row.characters)
                              Expanded(
                                child: key == ' '
                                    ? const SizedBox.shrink()
                                    : _key(key, palette, rowHeight),
                              ),
                          ],
                        ),
                      ),
                    if (onSwitch != null)
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          minimumSize: const Size(48, 48),
                          foregroundColor: palette.primary,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          textStyle: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        onPressed: canSwitch ? onSwitch : null,
                        icon: const Icon(Icons.swap_horiz, size: 24),
                        label: const Text(
                          'Switch Account',
                          textAlign: TextAlign.center,
                        ),
                      ),
                  ],
                );
                return Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 6,
                    ),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: split ? 784 : 384),
                      child: split
                          ? Row(
                              children: [
                                Expanded(child: _profile(palette, 56)),
                                const SizedBox(width: 16),
                                Expanded(child: keypad),
                              ],
                            )
                          : ConstrainedBox(
                              constraints: BoxConstraints(
                                minHeight: math.max(0, height - 12),
                              ),
                              child: Column(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceEvenly,
                                children: [
                                  _brand(palette),
                                  SizedBox(height: compact ? 0 : 8),
                                  _identity(palette, compact ? 72 : 92),
                                  _indicators(palette),
                                  keypad,
                                ],
                              ),
                            ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _profile(ColorScheme colors, double diameter) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      _brand(colors),
      const SizedBox(height: 10),
      _identity(colors, diameter),
      const SizedBox(height: 12),
      _indicators(colors),
    ],
  );

  Widget _brand(ColorScheme colors) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.storefront_outlined, color: colors.primary, size: 36),
        const SizedBox(width: 8),
        Text(
          'TindaSari PH',
          style: TextStyle(
            fontSize: 23,
            fontWeight: FontWeight.w700,
            color: colors.onSurface,
          ),
        ),
      ],
    ),
  );

  Widget _identity(ColorScheme colors, double diameter) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: diameter,
        height: diameter,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: colors.primaryContainer,
        ),
        alignment: Alignment.center,
        child: ExcludeSemantics(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              name.characters.take(1).toString().toUpperCase(),
              style: TextStyle(
                fontSize: diameter * .52,
                fontWeight: FontWeight.w700,
                color: colors.primary,
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: 4),
      Text(
        isStaff ? 'Staff' : 'Owner',
        style: TextStyle(
          color: colors.onSurfaceVariant,
          fontSize: 16,
          fontWeight: FontWeight.w500,
          height: 1.25,
        ),
      ),
      const SizedBox(height: 10),
      Text(
        'Welcome back, $name',
        textAlign: TextAlign.center,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: colors.onSurface,
          fontSize: 26,
          fontWeight: FontWeight.w700,
          height: 1.2,
        ),
      ),
      const SizedBox(height: 6),
      Semantics(
        liveRegion: true,
        child: Text(
          error ?? 'Enter your PIN to continue',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: error == null ? colors.onSurfaceVariant : colors.error,
            fontSize: 17,
            fontWeight: FontWeight.w400,
            height: 1.25,
          ),
        ),
      ),
    ],
  );

  Widget _indicators(ColorScheme colors) => TweenAnimationBuilder<double>(
    key: ValueKey(incorrect),
    tween: Tween(begin: 0, end: incorrect ? 1 : 0),
    duration: const Duration(milliseconds: 360),
    builder: (_, t, child) => Transform.translate(
      offset: Offset(7 * math.sin(6 * math.pi * t) * (1 - t), 0),
      child: child,
    ),
    child: Semantics(
      label: '$count PIN digits entered',
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < 4; i++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              margin: const EdgeInsets.symmetric(horizontal: 11),
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: incorrect
                    ? colors.error
                    : i < count
                    ? colors.primary
                    : Colors.transparent,
                border: Border.all(
                  width: 2,
                  color: incorrect
                      ? colors.error
                      : i < count
                      ? colors.primary
                      : colors.outline,
                ),
              ),
            ),
        ],
      ),
    ),
  );

  Widget _key(String key, ColorScheme colors, double height) {
    final erase = key == '<';
    return Center(
      child: SizedBox.square(
        dimension: height,
        child: InkResponse(
          containedInkWell: true,
          customBorder: const CircleBorder(),
          highlightColor: colors.primary.withValues(alpha: .08),
          splashColor: colors.primary.withValues(alpha: .12),
          onTap: erase
              ? onBackspace
              : onDigit == null
              ? null
              : () => onDigit!(key),
          child: Center(
            child: erase
                ? Icon(
                    Icons.backspace_outlined,
                    semanticLabel: 'Backspace',
                    size: 32,
                    color: colors.onSurface,
                  )
                : FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      key,
                      style: TextStyle(
                        color: colors.onSurface,
                        fontSize: 34,
                        height: 1.1,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
