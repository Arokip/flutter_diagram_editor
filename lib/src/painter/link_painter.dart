import 'package:diagram_editor/src/model/link_data.dart';
import 'package:diagram_editor/src/model/link_style.dart';
import 'package:flutter/widgets.dart';

/// Paints a document-space centerline and markers in its viewport transform.
class LinkPainter extends CustomPainter {
  LinkPainter({
    required LinkData<dynamic> link,
    required this.position,
    required this.scale,
    required this.segmentHitTest,
  }) : stroke = link.createStrokePath(),
       front = link.linkStyle.arrowType == ArrowType.none
           ? null
           : link.createMarkerPath(),
       back = link.linkStyle.backArrowType == ArrowType.none
           ? null
           : link.createMarkerPath(source: true),
       linkStyle = link.linkStyle,
       revision = link.revision,
       identity = link;

  final bool Function(Offset point)? segmentHitTest;
  final Path stroke;
  final Path? front;
  final Path? back;
  final Offset position;
  final double scale;
  final LinkStyle linkStyle;
  final int revision;
  final Object identity;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = linkStyle.color
      ..strokeWidth = linkStyle.lineWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    canvas
      ..save()
      ..translate(position.dx, position.dy)
      ..scale(scale)
      ..drawPath(stroke, paint);
    paint.style = PaintingStyle.fill;
    if (back case final path?) canvas.drawPath(path, paint);
    if (front case final path?) canvas.drawPath(path, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(LinkPainter oldDelegate) =>
      oldDelegate.identity != identity ||
      oldDelegate.revision != revision ||
      oldDelegate.position != position ||
      oldDelegate.scale != scale;

  @override
  bool hitTest(Offset position) => segmentHitTest?.call(position) ?? false;
}
