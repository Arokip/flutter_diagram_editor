import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Paints a grid on the canvas.
///
/// Useful as a canvas background widget.
class GridPainter extends CustomPainter {
  GridPainter({
    this.lineWidth = 1.0,
    this.lineColor = const Color(0xff000000),
    this.horizontalGap = 32.0,
    this.verticalGap = 32.0,
    this.offset = Offset.zero,
    this.scale = 1.0,
    this.showHorizontal = true,
    this.showVertical = true,
    this.lineLength = 1e4,
    this.isAntiAlias = true,
    this.matchParentSize = true,
  }) {
    if (!horizontalGap.isFinite ||
        horizontalGap <= 0 ||
        !verticalGap.isFinite ||
        verticalGap <= 0 ||
        !scale.isFinite ||
        scale <= 0 ||
        !offset.isFinite ||
        !lineWidth.isFinite ||
        lineWidth < 0 ||
        !lineLength.isFinite ||
        lineLength < 0) {
      throw ArgumentError(
        'Grid spacing and zoom must be finite and positive; '
        'offset, stroke and extent must be finite with nonnegative lengths.',
      );
    }
  }

  /// Width of the grid lines.
  final double lineWidth;

  /// Color of the grid lines.
  final Color lineColor;

  /// Horizontal gap between lines.
  final double horizontalGap;

  /// Vertical gap between lines.
  final double verticalGap;

  /// Offset of the grid.
  final Offset offset;

  /// Scale of the grid.
  final double scale;

  /// Whether to show horizontal lines.
  final bool showHorizontal;

  /// Whether to show vertical lines.
  final bool showVertical;

  /// Length of each line (used when [matchParentSize] is false).
  final double lineLength;

  /// Whether lines are anti-aliased.
  final bool isAntiAlias;

  /// Whether to match the parent widget size.
  final bool matchParentSize;

  @override
  void paint(Canvas canvas, Size size) {
    if (!size.isFinite || size.isEmpty) return;
    final bounds = matchParentSize
        ? Offset.zero & size
        : Rect.fromLTRB(
            -lineLength,
            -lineLength,
            lineLength,
            lineLength,
          ).intersect(Offset.zero & size);
    if (bounds.isEmpty) return;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..isAntiAlias = isAntiAlias
      ..color = lineColor
      ..strokeWidth = lineWidth;

    // Skip grid subdivisions that would be indistinguishable after zooming.
    // The stride is a whole number of cells, so the grid stays on its anchors.
    Iterable<double> ticks(double extent, double gap, double pan) sync* {
      final pitch = gap * scale;
      if (pitch <= 0 || !pitch.isFinite) return;
      final minimum = math.max(1, extent / 2048);
      final stride = pitch < minimum ? (minimum / pitch).ceilToDouble() : 1.0;
      final spacing = pitch * stride;
      if (!spacing.isFinite) return;
      final start = (pan % (gap * stride)) * scale;
      for (var i = 0; i <= 2048; i++) {
        final pixel = start + i * spacing;
        if (pixel > extent) break;
        yield pixel;
      }
    }

    if (showHorizontal) {
      for (final y in ticks(bounds.bottom, horizontalGap, offset.dy)) {
        canvas.drawLine(Offset(bounds.left, y), Offset(bounds.right, y), paint);
      }
    }
    if (showVertical) {
      for (final x in ticks(bounds.right, verticalGap, offset.dx)) {
        canvas.drawLine(Offset(x, bounds.top), Offset(x, bounds.bottom), paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant GridPainter oldDelegate) {
    return oldDelegate.lineWidth != lineWidth ||
        oldDelegate.lineColor != lineColor ||
        oldDelegate.horizontalGap != horizontalGap ||
        oldDelegate.verticalGap != verticalGap ||
        oldDelegate.offset != offset ||
        oldDelegate.scale != scale ||
        oldDelegate.showHorizontal != showHorizontal ||
        oldDelegate.showVertical != showVertical ||
        oldDelegate.lineLength != lineLength ||
        oldDelegate.isAntiAlias != isAntiAlias ||
        oldDelegate.matchParentSize != matchParentSize;
  }
}
