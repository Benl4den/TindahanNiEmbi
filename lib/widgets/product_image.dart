import 'dart:io';

import 'package:flutter/material.dart';

/// Displays product photography consistently without stretching small images.
class ProductImage extends StatelessWidget {
  const ProductImage({
    super.key,
    required this.path,
    this.placeholderIcon = Icons.inventory_2_outlined,
    this.borderRadius = 0,
  });

  final String path;
  final IconData placeholderIcon;
  final double borderRadius;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(borderRadius),
    child: ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainer,
      child: path.isEmpty
          ? _placeholder(context)
          : LayoutBuilder(
              builder: (context, box) {
                final scale = MediaQuery.devicePixelRatioOf(context);
                final source = FileImage(File(path));
                final ImageProvider image =
                    box.hasBoundedWidth && box.hasBoundedHeight
                    ? ResizeImage(
                        source,
                        width: (box.maxWidth * scale).ceil().clamp(1, 4096),
                        height: (box.maxHeight * scale).ceil().clamp(1, 4096),
                        policy: ResizeImagePolicy.fit,
                      )
                    : source;
                return Image(
                  image: image,
                  fit: BoxFit.scaleDown,
                  filterQuality: FilterQuality.medium,
                  gaplessPlayback: false,
                  errorBuilder: (_, _, _) => _placeholder(context),
                );
              },
            ),
    ),
  );

  Widget _placeholder(BuildContext context) => Center(
    child: Icon(
      placeholderIcon,
      size: 42,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    ),
  );
}
