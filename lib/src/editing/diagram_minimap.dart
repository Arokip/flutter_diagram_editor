import 'dart:math' as math;

import 'package:diagram_editor/src/controller/diagram_controller.dart';
import 'package:flutter/widgets.dart';

/// A lightweight overview of the document. Tap or drag to center the editor.
/// [viewportSize] is the size of the main editor in logical pixels.
class DiagramMinimap<C, L> extends StatelessWidget {
  const DiagramMinimap({
    required this.controller,
    required this.viewportSize,
    this.size = const Size(180, 120),
    this.nodeColor = const Color(0xff637b89),
    this.backgroundColor = const Color(0xfff0f4f6),
    this.viewportColor = const Color(0xff08766e),
    this.interactive = true,
    super.key,
  });

  final DiagramController<C, L> controller;
  final Size viewportSize;
  final Size size;
  final Color nodeColor;
  final Color backgroundColor;
  final Color viewportColor;
  final bool interactive;

  @override
  Widget build(BuildContext context) => SizedBox.fromSize(
    size: size,
    child: ClipRect(
      child: ColoredBox(
        color: backgroundColor,
        child: ListenableBuilder(
          listenable: controller.documentChanges,
          builder: (context, _) {
            final rects = controller.components.values
                .map((n) => n.position & n.size)
                .toList();
            final paths = controller.links.values
                .map((l) => l.routedPoints)
                .toList();
            var bounds = rects.isEmpty
                ? const Rect.fromLTWH(0, 0, 1, 1)
                : rects.first;
            for (final rect in rects.skip(1)) {
              bounds = bounds.expandToInclude(rect);
            }
            for (final path in paths) {
              for (final p in path) {
                bounds = bounds.expandToInclude(Rect.fromPoints(p, p));
              }
            }
            bounds = bounds.inflate(12);
            return LayoutBuilder(
              builder: (context, constraints) {
                final mapSize = constraints.biggest;
                if (mapSize.isEmpty) return const SizedBox.shrink();
                final scale = math.min(
                  mapSize.width / bounds.width,
                  mapSize.height / bounds.height,
                );
                final shift =
                    mapSize.center(Offset.zero) - bounds.center * scale;
                Offset project(Offset p) => p * scale + shift;
                void center(Offset p) {
                  final world = (p - shift) / scale;
                  controller.setCanvasPosition(
                    viewportSize.center(Offset.zero) -
                        world * controller.canvasScale,
                  );
                }

                return Semantics(
                  label: 'Diagram overview',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapUp: interactive
                        ? (d) => center(d.localPosition)
                        : null,
                    onPanUpdate: interactive
                        ? (d) => center(d.localPosition)
                        : null,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        RepaintBoundary(
                          child: CustomPaint(
                            painter: _Overview(
                              rects,
                              paths,
                              project,
                              nodeColor,
                            ),
                          ),
                        ),
                        CustomPaint(
                          painter: _Camera(
                            controller,
                            viewportSize,
                            project,
                            viewportColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    ),
  );
}

class _Overview extends CustomPainter {
  _Overview(this.rects, this.paths, this.project, this.color);
  final List<Rect> rects;
  final List<List<Offset>> paths;
  final Offset Function(Offset) project;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color.withValues(alpha: 0.55);
    for (final path in paths) {
      for (var i = 1; i < path.length; i++) {
        canvas.drawLine(project(path[i - 1]), project(path[i]), paint);
      }
    }
    paint.color = color;
    for (final rect in rects) {
      canvas.drawRect(
        Rect.fromPoints(project(rect.topLeft), project(rect.bottomRight)),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_Overview oldDelegate) => true;
}

class _Camera<C, L> extends CustomPainter {
  _Camera(this.controller, this.viewport, this.project, this.color)
    : super(
        repaint: Listenable.merge([controller, controller.viewportTransform]),
      );
  final DiagramController<C, L> controller;
  final Size viewport;
  final Offset Function(Offset) project;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final inverse = Matrix4.inverted(controller.viewportTransform.value);
    Offset corner(Offset p) => project(
      controller.viewportToDiagram(MatrixUtils.transformPoint(inverse, p)),
    );
    final rect = Rect.fromPoints(
      corner(Offset.zero),
      corner(viewport.bottomRight(Offset.zero)),
    );
    canvas
      ..drawRect(rect, Paint()..color = color.withValues(alpha: 0.12))
      ..drawRect(
        rect,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
  }

  @override
  bool shouldRepaint(_Camera<C, L> oldDelegate) => true;
}
