import 'dart:async';
import 'dart:math' as math;

import 'package:diagram_editor/src/controller/diagram_controller.dart';
import 'package:diagram_editor/src/model/component_data.dart';
import 'package:diagram_editor/src/model/link_data.dart';
import 'package:diagram_editor/src/model/link_style.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Builds a widget centered on a named port. Returning null hides the handle.
typedef DiagramPortBuilder<C> =
    Widget? Function(BuildContext context, ComponentData<C> node, String port);

/// Interaction currently displayed by a port handle.
enum DiagramPortState {
  /// No pointer is interacting with the handle.
  idle,

  /// A mouse pointer is over the handle.
  hovered,

  /// A connection drag started here.
  dragging,

  /// Dropping the current drag here would create a link.
  accepted,

  /// This target rejected the current drag.
  rejected,
}

/// Connects named ports by dragging between their handles.
///
/// In the editor's port builder, the handle inherits its controller, node ID
/// and port name. Supply all three when placing a handle in a custom widget.
/// Use [child] for a static glyph or [builder] to react to interaction state.
class DiagramPortHandle<C, L> extends StatefulWidget {
  /// Creates an interactive port. Its source configures each new link.
  const DiagramPortHandle({
    this.controller,
    this.componentId,
    this.port,
    this.child,
    this.builder,
    this.color = const Color(0xff3469a8),
    this.diameter = 14,
    this.semanticLabel,
    this.canStart = true,
    this.canAccept = true,
    this.routing = LinkRouting.direct,
    this.linkStyle,
    this.data,
    this.feedback,
    super.key,
  }) : assert(child == null || builder == null, 'Choose child or builder'),
       assert(
         diameter > 0 && diameter < double.infinity,
         'diameter must be finite and positive',
       );

  /// Explicit owner for a handle outside the editor's port builder.
  final DiagramController<C, L>? controller;

  /// Node ID for an explicitly bound handle.
  final String? componentId;

  /// Named anchor on the owning node.
  final String? port;

  /// Custom glyph centered in the hit area.
  final Widget? child;

  /// Builds a replacement glyph for each interaction state.
  final Widget Function(BuildContext, DiagramPortState)? builder;

  /// Accent used by the built-in marker and connection preview.
  final Color color;

  /// Diameter of the built-in marker in diagram units inside a port layer.
  final double diameter;

  /// Accessible description, for example "Publish task output".
  final String? semanticLabel;

  /// Allows a pointer to start a new connection here.
  final bool canStart;

  /// Allows an incoming connection, subject to document validation.
  final bool canAccept;

  /// Route used when a connection starts here.
  final LinkRouting routing;

  /// Stroke and markers to use for a connection starting here.
  final LinkStyle? linkStyle;

  /// Application data to attach to a newly created connection.
  final L? data;

  /// Custom widget anchored to the pointer while making a connection.
  final Widget? feedback;

  @override
  State<DiagramPortHandle<C, L>> createState() =>
      _DiagramPortHandleState<C, L>();
}

class _DiagramPortHandleState<C, L> extends State<DiagramPortHandle<C, L>> {
  bool _hovered = false;
  _PortDrag? _source;
  _HeldPortDrag? _gesture;
  void Function(Object)? _endPreview;

  void _cancelDrag() {
    if (_source == null) return;
    _source = null;
    _gesture?.cancelAfterBuild();
    _gesture = null;
    final clear = _endPreview;
    if (clear != null) scheduleMicrotask(() => clear(this));
  }

  @override
  void dispose() {
    _cancelDrag();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final slot = context.dependOnInheritedWidgetOfExactType<_PortSlot>();
    final c = widget.controller ?? slot?.controller as DiagramController<C, L>?;
    final id = widget.componentId ?? slot?.componentId;
    final port = widget.port ?? slot?.port;
    if (c == null || id == null || port == null) {
      throw FlutterError(
        'A DiagramPortHandle outside the editor portBuilder '
        'needs a controller, componentId and port.',
      );
    }
    final source = _source;
    if (source != null &&
        (!widget.canStart ||
            !identical(source.document, c.documentChanges) ||
            !identical(source.source, c.components[id]) ||
            source.componentId != id ||
            source.port != port)) {
      _cancelDrag();
    }
    _endPreview = slot?.endPreview;
    bool accepts(_PortDrag drag) =>
        widget.canAccept &&
        identical(drag.document, c.documentChanges) &&
        identical(drag.source, c.components[drag.componentId]) &&
        (drag.componentId != id || drag.port != port) &&
        c.canConnect(
          sourceComponentId: drag.componentId,
          sourcePort: drag.port,
          targetComponentId: id,
          targetPort: port,
        );
    void clearPreview() => slot?.endPreview(this);

    return DragTarget<_PortDrag>(
      hitTestBehavior: HitTestBehavior.opaque,
      onWillAcceptWithDetails: (details) => accepts(details.data),
      onAcceptWithDetails: (details) {
        final drag = details.data;
        // An edit in a second view may invalidate a previously accepted port.
        if (accepts(drag)) drag.connect(id, port);
      },
      builder: (context, candidates, rejected) {
        final state = switch ((
          _source != null,
          widget.canAccept && candidates.isNotEmpty,
          candidates.isNotEmpty || rejected.isNotEmpty,
          _hovered,
        )) {
          (true, _, _, _) => DiagramPortState.dragging,
          (_, true, _, _) => DiagramPortState.accepted,
          (_, _, true, _) => DiagramPortState.rejected,
          (_, _, _, true) => DiagramPortState.hovered,
          _ => DiagramPortState.idle,
        };
        var glyph =
            widget.builder?.call(context, state) ??
            widget.child ??
            _PortGlyph(
              state: state,
              color: widget.color,
              filled: widget.canStart,
              diameter: widget.diameter,
            );
        // Keep external legacy handles sized to their child under loose
        // constraints. The editor slot itself supplies a generous touch area.
        glyph = Center(widthFactor: 1, heightFactor: 1, child: glyph);
        if (widget.canStart) {
          final style = widget.linkStyle;
          final routing = widget.routing;
          final data = widget.data;
          final drag = _PortDrag(
            c.documentChanges,
            c.components[id],
            id,
            port,
            (target, targetPort) => c.connect(
              sourceComponentId: id,
              sourcePort: port,
              targetComponentId: target,
              targetPort: targetPort,
              routing: routing,
              linkStyle: style,
              data: data,
            ),
          );
          glyph = _PortDraggable(
            data: drag,
            onHeld: (gesture) => _gesture = gesture,
            onDragStarted: () => setState(() => _source = drag),
            onDragUpdate: (event) => slot?.preview(
              this,
              id,
              port,
              event.globalPosition,
              style?.color ?? widget.color,
            ),
            onDragEnd: (_) {
              _gesture = null;
              setState(() => _source = null);
              clearPreview();
            },
            feedback:
                widget.feedback ??
                FractionalTranslation(
                  translation: const Offset(-.5, -.5),
                  child: _PortGlyph(
                    state: DiagramPortState.dragging,
                    color: style?.color ?? widget.color,
                    filled: true,
                    diameter: 10,
                  ),
                ),
            child: glyph,
          );
        }
        return MouseRegion(
          cursor: widget.canStart
              ? SystemMouseCursors.precise
              : MouseCursor.defer,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: Semantics(
            label: widget.semanticLabel ?? '$id $port',
            child: glyph,
          ),
        );
      },
    );
  }
}

// Flutter's drag avatar normally outlives its source. Retain the active
// gesture so losing a port can also release its target and overlay feedback.
class _PortDraggable extends Draggable<_PortDrag> {
  const _PortDraggable({
    required super.data,
    required this.onHeld,
    required super.onDragStarted,
    required super.onDragUpdate,
    required super.onDragEnd,
    required super.feedback,
    required super.child,
  }) : super(
         hitTestBehavior: HitTestBehavior.opaque,
         maxSimultaneousDrags: 1,
         dragAnchorStrategy: pointerDragAnchorStrategy,
       );

  final ValueChanged<_HeldPortDrag> onHeld;

  @override
  MultiDragGestureRecognizer createRecognizer(
    GestureMultiDragStartCallback onStart,
  ) => super.createRecognizer((position) {
    final avatar = onStart(position);
    if (avatar == null) return null;
    final gesture = _HeldPortDrag(avatar);
    onHeld(gesture);
    return gesture;
  });
}

class _HeldPortDrag extends Drag {
  _HeldPortDrag(this._avatar);
  Drag? _avatar;

  // Detach immediately to prevent a late drop. Flutter updates target and
  // overlay widgets when cancelling, so finish that part outside the build.
  void cancelAfterBuild() {
    final avatar = _avatar;
    _avatar = null;
    if (avatar != null) scheduleMicrotask(avatar.cancel);
  }

  @override
  void update(DragUpdateDetails details) => _avatar?.update(details);

  @override
  void end(DragEndDetails details) => _avatar?.end(details);

  @override
  void cancel() => _avatar?.cancel();
}

class _PortGlyph extends StatelessWidget {
  const _PortGlyph({
    required this.state,
    required this.color,
    required this.filled,
    required this.diameter,
  });
  final DiagramPortState state;
  final Color color;
  final bool filled;
  final double diameter;

  @override
  Widget build(BuildContext context) {
    final ink = switch (state) {
      DiagramPortState.accepted => const Color(0xff078351),
      DiagramPortState.rejected => const Color(0xffb33e44),
      _ => color,
    };
    final active = state != DiagramPortState.idle;
    return SizedBox.square(
      dimension: diameter,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: filled || active ? const Color(0xffffffff) : null,
          border: Border.all(color: ink, width: 2),
          boxShadow: [
            if (filled || active)
              BoxShadow(
                color: ink.withValues(alpha: active ? .24 : .13),
                spreadRadius: active ? 3 : 1,
              ),
          ],
        ),
        child: Center(
          child: filled || active
              ? Container(
                  width: diameter * .38,
                  height: diameter * .38,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: ink),
                )
              : null,
        ),
      ),
    );
  }
}

class _PortDrag {
  const _PortDrag(
    this.document,
    this.source,
    this.componentId,
    this.port,
    this.connect,
  );
  final Listenable document;
  final Object? source;
  final String componentId;
  final String port;
  final void Function(String target, String targetPort) connect;
}

/// Internal interaction layer, painted above the scene so existing edges
/// beneath an anchor cannot steal the start of a new connection.
class DiagramPortLayer<C, L> extends StatefulWidget {
  const DiagramPortLayer({
    required this.controller,
    required this.nodes,
    required this.builder,
    required this.hitSize,
    super.key,
  });
  final DiagramController<C, L> controller;
  final Iterable<ComponentData<C>> nodes;
  final DiagramPortBuilder<C>? builder;
  final double hitSize;

  @override
  State<DiagramPortLayer<C, L>> createState() => _DiagramPortLayerState<C, L>();
}

typedef _Stroke = ({
  Object owner,
  String id,
  String port,
  Offset tip,
  Color color,
});

class _PortPreview extends ValueNotifier<_Stroke?> {
  _PortPreview(this.geometry) : super(null);
  final Listenable geometry;

  @override
  set value(_Stroke? next) {
    if (value == null && next != null) geometry.addListener(notifyListeners);
    if (value != null && next == null) geometry.removeListener(notifyListeners);
    super.value = next;
  }

  @override
  void dispose() {
    if (value != null) geometry.removeListener(notifyListeners);
    super.dispose();
  }
}

class _DiagramPortLayerState<C, L> extends State<DiagramPortLayer<C, L>> {
  late final _stroke = _PortPreview(
    Listenable.merge([
      widget.controller.documentChanges,
      widget.controller.viewportTransform,
      widget.controller,
    ]),
  );

  void _preview(Object owner, String id, String port, Offset tip, Color color) {
    _stroke.value = (owner: owner, id: id, port: port, tip: tip, color: color);
  }

  (Offset, Offset)? _endpoints(_Stroke stroke) {
    final c = widget.controller;
    final node = c.components[stroke.id];
    final anchor = node?.ports[stroke.port];
    final box = context.findRenderObject() as RenderBox?;
    if (node == null || anchor == null || box == null) return null;
    return (
      c.diagramToViewport(node.position + node.getPointOnComponent(anchor)),
      box.globalToLocal(stroke.tip),
    );
  }

  void _endPreview(Object owner) {
    if (mounted && identical(_stroke.value?.owner, owner)) _stroke.value = null;
  }

  @override
  void dispose() {
    _stroke.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    clipBehavior: Clip.none,
    children: [
      IgnorePointer(
        child: RepaintBoundary(
          child: CustomPaint(painter: _PortPreviewPainter(_stroke, _endpoints)),
        ),
      ),
      for (final node in widget.nodes)
        for (final entry in node.ports.entries)
          ListenableBuilder(
            key: ValueKey((node.id, entry.key)),
            listenable: node,
            builder: (context, _) {
              final position = widget.controller.diagramToViewport(
                node.position + node.getPointOnComponent(entry.value),
              );
              final builder = widget.builder;
              final handle = builder == null
                  ? DiagramPortHandle<C, L>()
                  : builder(context, node, entry.key);
              if (handle == null) return const SizedBox.shrink();
              final extent = widget.hitSize * widget.controller.canvasScale;
              final touchExtent = math.max(widget.hitSize, extent);
              return Positioned.fromRect(
                rect: Rect.fromCenter(
                  center: position,
                  width: touchExtent,
                  height: touchExtent,
                ),
                child: _PortTouchArea(
                  child: SizedBox.square(
                    dimension: extent,
                    child: FittedBox(
                      fit: BoxFit.fill,
                      child: SizedBox.square(
                        dimension: widget.hitSize,
                        child: _PortSlot(
                          controller: widget.controller,
                          componentId: node.id,
                          port: entry.key,
                          preview: _preview,
                          endPreview: _endPreview,
                          child: handle,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
    ],
  );
}

// Keep the handle in diagram coordinates while offering touch slop at low
// zoom. Custom controls receive ordinary local events and keep their layout.
class _PortTouchArea extends SingleChildRenderObjectWidget {
  const _PortTouchArea({required super.child});

  @override
  RenderPositionedBox createRenderObject(BuildContext context) =>
      _RenderPortTouchArea();
}

class _RenderPortTouchArea extends RenderPositionedBox {
  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    final box = child!;
    final offset = (box.parentData! as BoxParentData).offset;
    final bounds = offset & box.size;
    if (bounds.contains(position)) {
      return super.hitTestChildren(result, position: position);
    }
    // Outside the glyph, ask its center whether it accepts input. Preserve
    // the actual paint transform so pointer positions and drags stay exact.
    return result.addWithPaintOffset(
      offset: offset,
      position: position,
      hitTest: (result, _) =>
          box.hitTest(result, position: box.size.center(Offset.zero)),
    );
  }
}

class _PortSlot extends InheritedWidget {
  const _PortSlot({
    required this.controller,
    required this.componentId,
    required this.port,
    required this.preview,
    required this.endPreview,
    required super.child,
  });
  final DiagramController<dynamic, dynamic> controller;
  final String componentId;
  final String port;
  final void Function(Object, String, String, Offset, Color) preview;
  final void Function(Object) endPreview;
  @override
  bool updateShouldNotify(_PortSlot oldWidget) =>
      oldWidget.controller != controller ||
      oldWidget.componentId != componentId ||
      oldWidget.port != port;
}

class _PortPreviewPainter extends CustomPainter {
  _PortPreviewPainter(this.stroke, this.endpoints) : super(repaint: stroke);
  final ValueNotifier<_Stroke?> stroke;
  final (Offset, Offset)? Function(_Stroke) endpoints;
  @override
  void paint(Canvas canvas, Size size) {
    final line = stroke.value;
    if (line == null) return;
    final points = endpoints(line);
    if (points == null) return;
    final (start, end) = points;
    final path = Path()
      ..moveTo(start.dx, start.dy)
      ..lineTo(end.dx, end.dy);
    canvas.drawPath(
      path,
      Paint()
        ..color = line.color.withValues(alpha: .8)
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_PortPreviewPainter oldDelegate) =>
      oldDelegate.stroke != stroke;
}
