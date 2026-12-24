import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/formatters/number_format.dart';
import '../../../repositories/operations_repository.dart';

/// Draws only elapsed buckets. A real reversal may put a point below zero.
class SalesTrendChart extends StatefulWidget {
  const SalesTrendChart({
    super.key,
    required this.points,
    required this.hourly,
    this.grid = false,
  });
  final List<SalesPoint> points;
  final bool hourly, grid;
  @override
  State<SalesTrendChart> createState() => _SalesTrendChartState();
}

class _SalesTrendChartState extends State<SalesTrendChart> {
  int? selected;
  Timer? dismiss;

  @override
  void didUpdateWidget(SalesTrendChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.points != widget.points) {
      dismiss?.cancel();
      selected = null;
    }
  }

  @override
  void dispose() {
    dismiss?.cancel();
    super.dispose();
  }

  void _choose(int index) {
    dismiss?.cancel();
    if (index != selected) setState(() => selected = index);
  }

  void _release() {
    dismiss?.cancel();
    dismiss = Timer(const Duration(milliseconds: 1500), () {
      setState(() => selected = null);
    });
  }

  String _label(SalesPoint point) {
    final local = MaterialLocalizations.of(context);
    String time(int minute) => local.formatTimeOfDay(
      TimeOfDay(hour: point.at.hour, minute: minute),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    return widget.hourly
        ? '${time(0)} – ${time(59)}'
        : local.formatMediumDate(point.at);
  }

  @override
  Widget build(BuildContext context) {
    final last = widget.points.length - 1;
    final current = selected ?? last;
    final point = widget.points[current];
    String description(SalesPoint p) =>
        '${_label(p)}, ${standardMoney(p.cents)}';
    return Semantics(
      label: 'Sales trend',
      value: description(point),
      increasedValue: current < last
          ? description(widget.points[current + 1])
          : null,
      decreasedValue: current > 0
          ? description(widget.points[current - 1])
          : null,
      onIncrease: current < last ? () => _choose(current + 1) : null,
      onDecrease: current > 0 ? () => _choose(current - 1) : null,
      child: LayoutBuilder(
        builder: (context, box) {
          void selectAt(Offset position) {
            final fraction = ((position.dx - 6) / (box.maxWidth - 12)).clamp(
              0.0,
              1.0,
            );
            _choose((fraction * last).round());
          }

          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (details) {
              selectAt(details.localPosition);
              _release();
            },
            onHorizontalDragStart: (details) => selectAt(details.localPosition),
            onHorizontalDragUpdate: (details) =>
                selectAt(details.localPosition),
            onHorizontalDragEnd: (_) => _release(),
            onHorizontalDragCancel: _release,
            child: Stack(
              fit: StackFit.expand,
              children: [
                TweenAnimationBuilder<double>(
                  key: ObjectKey(widget.points),
                  tween: Tween(begin: 0, end: 1),
                  curve: Curves.easeOut,
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 300),
                  builder: (_, progress, _) => CustomPaint(
                    painter: _TrendPainter(
                      widget.points,
                      selected,
                      progress,
                      widget.grid,
                    ),
                  ),
                ),
                if (selected != null)
                  Align(
                    alignment: Alignment.topCenter,
                    child: ExcludeSemantics(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xF0112E25),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _label(point),
                                style: const TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 11,
                                  color: Colors.white,
                                ),
                              ),
                              Text(
                                standardMoney(point.cents),
                                style: const TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _TrendPainter extends CustomPainter {
  const _TrendPainter(this.points, this.selected, this.progress, this.grid);
  final bool grid;
  final List<SalesPoint> points;
  final int? selected;
  final double progress;
  static const mint = Color(0xFF83F5B8);

  @override
  void paint(Canvas canvas, Size size) {
    if (grid) {
      final pen = Paint()..color = Colors.white.withValues(alpha: .13);
      for (var i = 0; i <= 4; i++) {
        final y = 8 + (size.height - 16) * i / 4;
        canvas.drawLine(Offset(6, y), Offset(size.width - 6, y), pen);
      }
    }
    final low = points.fold<int>(0, (v, p) => math.min(v, p.cents));
    final high = points.fold<int>(0, (v, p) => math.max(v, p.cents));
    final span = math.max(1, high - low);
    double y(int value) => high == low
        ? size.height - 8
        : 8 + (size.height - 16) * (high - value) / span;
    Offset position(int index) => Offset(
      points.length == 1
          ? size.width / 2
          : 6 + (size.width - 12) * index / (points.length - 1),
      y(points[index].cents),
    );
    final first = position(0);
    final last = position(points.length - 1);
    final line = Path()..moveTo(first.dx, first.dy);
    for (var i = 1; i < points.length; i++) {
      final a = position(i - 1), b = position(i);
      // Horizontal tangents keep each segment between its two recorded values.
      final middle = (a.dx + b.dx) / 2;
      line.cubicTo(middle, a.dy, middle, b.dy, b.dx, b.dy);
    }
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, size.width * progress, size.height));
    if (low < 0 || high == low) {
      canvas.drawLine(
        Offset(6, y(0)),
        Offset(size.width - 6, y(0)),
        Paint()..color = Colors.white38,
      );
    }
    final area = Path.from(line)
      ..lineTo(last.dx, y(0))
      ..lineTo(first.dx, y(0))
      ..close();
    canvas.drawPath(
      area,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x6583F5B8), Color(0x0083F5B8)],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      line,
      Paint()
        ..color = mint
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.3
        ..strokeCap = StrokeCap.round,
    );
    final active = selected == null ? last : position(selected!);
    canvas.drawCircle(active, 5, Paint()..color = mint);
    canvas.drawCircle(active, 3, Paint()..color = Colors.white);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_TrendPainter old) =>
      old.grid != grid ||
      old.points != points ||
      old.selected != selected ||
      old.progress != progress;
}
