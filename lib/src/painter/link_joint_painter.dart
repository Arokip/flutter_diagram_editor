import 'package:flutter/widgets.dart';

/// Paints a link joint (draggable point on a link).
class LinkJointPainter extends CustomPainter {
  LinkJointPainter({
    required this.location,
    required this.radius,
    required this.scale,
    required this.color,
  }) : assert(radius > 0, 'radius must be greater than 0');

  /// The position of the joint.
  final Offset location;

  /// The radius of the joint circle.
  final double radius;

  /// The current canvas scale.
  final double scale;

  /// The color of the joint.
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final extent = (radius * scale).clamp(3.0, 7.0);
    final fill = Paint()..color = const Color(0xffffffff);
    final outline = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas
      ..drawCircle(location, extent, fill)
      ..drawCircle(location, extent, outline);
  }

  @override
  bool shouldRepaint(covariant LinkJointPainter oldDelegate) {
    return oldDelegate.location != location ||
        oldDelegate.radius != radius ||
        oldDelegate.scale != scale ||
        oldDelegate.color != color;
  }

  @override
  bool hitTest(Offset position) {
    final target = (scale * radius + 3).clamp(10.0, 14.0);
    return (position - location).distanceSquared <= target * target;
  }
}
