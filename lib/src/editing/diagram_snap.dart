import 'dart:ui';

/// A snapped origin and optional diagram-space guidelines.
typedef DiagramSnapResult = ({Offset position, double? guideX, double? guideY});

/// Snaps a moving node to a grid or nearby edges and centers.
/// [tolerance] is measured in logical viewport pixels.
class DiagramSnap {
  const DiagramSnap({
    this.gridSize = 16,
    this.tolerance = 6,
    this.alignToNodes = true,
  }) : assert(gridSize >= 0, 'gridSize must be non-negative'),
       assert(tolerance >= 0, 'tolerance must be non-negative');

  final double gridSize;
  final double tolerance;
  final bool alignToNodes;

  DiagramSnapResult snapPosition(
    Offset proposed, {
    required Size size,
    Iterable<Rect> neighbors = const [],
    double scale = 1,
  }) {
    if (!scale.isFinite || scale <= 0) {
      throw ArgumentError.value(scale, 'scale');
    }
    final limit = tolerance / scale;
    final x = _AxisSnap(proposed.dx, size.width, limit, gridSize);
    final y = _AxisSnap(proposed.dy, size.height, limit, gridSize);
    if (alignToNodes) {
      for (final rect in neighbors) {
        x.align(rect.left, rect.right);
        y.align(rect.top, rect.bottom);
      }
    }
    return (
      position: Offset(x.position, y.position),
      guideX: x.guide,
      guideY: y.guide,
    );
  }
}

class _AxisSnap {
  _AxisSnap(this.origin, this.extent, this.limit, double gridSize)
    : position = origin {
    if (gridSize > 0) consider(origin, (origin / gridSize).round() * gridSize);
  }
  final double origin;
  final double extent;
  final double limit;
  double position;
  double? guide;

  void consider(double anchor, double target) {
    final delta = target - anchor;
    if (delta.abs() > limit ||
        (guide != null && delta.abs() >= (position - origin).abs())) {
      return;
    }
    position = origin + delta;
    guide = target;
  }

  void align(double start, double end) {
    for (final target in [start, (start + end) / 2, end]) {
      consider(origin, target);
      consider(origin + extent / 2, target);
      consider(origin + extent, target);
    }
  }
}
