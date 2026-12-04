import 'dart:math' as math;

import 'package:diagram_editor/src/controller/diagram_controller.dart';
import 'package:diagram_editor/src/model/component_data.dart';
import 'package:diagram_editor/src/model/link_data.dart';
import 'package:diagram_editor/src/widget/canvas_gesture_semantics.dart';
import 'package:diagram_editor/src/widget/component_widget.dart';
import 'package:diagram_editor/src/widget/diagram_port_handle.dart';
import 'package:diagram_editor/src/widget/link_widget.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

/// Internal canvas widget that renders all components and links.
class DiagramCanvas<C, L> extends StatelessWidget {
  const DiagramCanvas({
    required this.controller,
    required this.componentBuilder,
    required this.repaintKey,
    required this.cullOffscreen,
    required this.cullMargin,
    this.prioritizeMultitouch = true,
    this.showPorts = false,
    this.portBuilder,
    this.portHitSize = 36,
    super.key,
    this.onLinkPointerDown,
    this.componentOverlayBuilder,
    this.componentUnderlayBuilder,
    this.linkWidgetBuilder,
    this.backgroundBuilder,
    this.foregroundBuilder,
    this.onCanvasTap,
    this.onCanvasTapDown,
    this.onCanvasTapUp,
    this.onCanvasLongPress,
    this.onCanvasLongPressStart,
    this.onCanvasLongPressMoveUpdate,
    this.onCanvasLongPressEnd,
    this.onCanvasLongPressUp,
    this.onCanvasScaleStart,
    this.onCanvasScaleUpdate,
    this.onCanvasScaleEnd,
    this.onCanvasPointerSignal,
    this.onComponentTap,
    this.onComponentTapDown,
    this.onComponentTapUp,
    this.onComponentLongPress,
    this.onComponentLongPressStart,
    this.onComponentLongPressMoveUpdate,
    this.onComponentLongPressEnd,
    this.onComponentLongPressUp,
    this.onComponentScaleStart,
    this.onComponentScaleUpdate,
    this.onComponentScaleEnd,
    this.onComponentPointerSignal,
    this.onLinkTap,
    this.onLinkTapDown,
    this.onLinkTapUp,
    this.onLinkLongPress,
    this.onLinkLongPressStart,
    this.onLinkLongPressMoveUpdate,
    this.onLinkLongPressEnd,
    this.onLinkLongPressUp,
    this.onLinkScaleStart,
    this.onLinkScaleUpdate,
    this.onLinkScaleEnd,
    this.onLinkPointerSignal,
    this.onLinkJointTap,
    this.onLinkJointLongPress,
    this.onLinkJointLongPressStart,
    this.onLinkJointLongPressMoveUpdate,
    this.onLinkJointLongPressEnd,
    this.onLinkJointLongPressUp,
    this.onLinkJointScaleStart,
    this.onLinkJointScaleUpdate,
    this.onLinkJointScaleEnd,
    this.linksOnTop = true,
  });

  final DiagramController<C, L> controller;
  final GlobalKey repaintKey;
  final bool cullOffscreen;
  final double cullMargin;
  final bool prioritizeMultitouch;
  final bool showPorts;
  final DiagramPortBuilder<C>? portBuilder;
  final double portHitSize;
  final void Function(String id, Offset point)? onLinkPointerDown;

  // Builders
  final Widget Function(BuildContext context, ComponentData<C> data)
  componentBuilder;
  final Widget Function(BuildContext context, ComponentData<C> data)?
  componentOverlayBuilder;
  final Widget Function(BuildContext context, ComponentData<C> data)?
  componentUnderlayBuilder;
  final Widget Function(BuildContext context, LinkData<L> data)?
  linkWidgetBuilder;
  final List<Widget> Function(BuildContext context)? backgroundBuilder;
  final List<Widget> Function(BuildContext context)? foregroundBuilder;

  // Canvas callbacks
  final VoidCallback? onCanvasTap;
  final void Function(TapDownDetails details)? onCanvasTapDown;
  final void Function(TapUpDetails details)? onCanvasTapUp;
  final VoidCallback? onCanvasLongPress;
  final void Function(LongPressStartDetails details)? onCanvasLongPressStart;
  final void Function(LongPressMoveUpdateDetails details)?
  onCanvasLongPressMoveUpdate;
  final void Function(LongPressEndDetails details)? onCanvasLongPressEnd;
  final VoidCallback? onCanvasLongPressUp;
  final void Function(ScaleStartDetails details)? onCanvasScaleStart;
  final void Function(ScaleUpdateDetails details)? onCanvasScaleUpdate;
  final void Function(ScaleEndDetails details)? onCanvasScaleEnd;
  final void Function(PointerSignalEvent event)? onCanvasPointerSignal;

  // Component callbacks
  final void Function(String id)? onComponentTap;
  final void Function(String id, TapDownDetails details)? onComponentTapDown;
  final void Function(String id, TapUpDetails details)? onComponentTapUp;
  final void Function(String id)? onComponentLongPress;
  final void Function(String id, LongPressStartDetails details)?
  onComponentLongPressStart;
  final void Function(String id, LongPressMoveUpdateDetails details)?
  onComponentLongPressMoveUpdate;
  final void Function(String id, LongPressEndDetails details)?
  onComponentLongPressEnd;
  final void Function(String id)? onComponentLongPressUp;
  final void Function(String id, ScaleStartDetails details)?
  onComponentScaleStart;
  final void Function(String id, ScaleUpdateDetails details)?
  onComponentScaleUpdate;
  final void Function(String id, ScaleEndDetails details)? onComponentScaleEnd;
  final void Function(String id, PointerSignalEvent event)?
  onComponentPointerSignal;

  // Link callbacks
  final void Function(String id)? onLinkTap;
  final void Function(String id, TapDownDetails details)? onLinkTapDown;
  final void Function(String id, TapUpDetails details)? onLinkTapUp;
  final void Function(String id)? onLinkLongPress;
  final void Function(String id, LongPressStartDetails details)?
  onLinkLongPressStart;
  final void Function(String id, LongPressMoveUpdateDetails details)?
  onLinkLongPressMoveUpdate;
  final void Function(String id, LongPressEndDetails details)?
  onLinkLongPressEnd;
  final void Function(String id)? onLinkLongPressUp;
  final void Function(String id, ScaleStartDetails details)? onLinkScaleStart;
  final void Function(String id, ScaleUpdateDetails details)? onLinkScaleUpdate;
  final void Function(String id, ScaleEndDetails details)? onLinkScaleEnd;
  final void Function(String id, PointerSignalEvent event)? onLinkPointerSignal;

  // Joint callbacks
  final void Function(int index, String linkId)? onLinkJointTap;
  final void Function(int index, String linkId)? onLinkJointLongPress;
  final void Function(int index, String linkId, LongPressStartDetails details)?
  onLinkJointLongPressStart;
  final void Function(
    int index,
    String linkId,
    LongPressMoveUpdateDetails details,
  )?
  onLinkJointLongPressMoveUpdate;
  final void Function(int index, String linkId, LongPressEndDetails details)?
  onLinkJointLongPressEnd;
  final void Function(int index, String linkId)? onLinkJointLongPressUp;
  final void Function(int index, String linkId, ScaleStartDetails details)?
  onLinkJointScaleStart;
  final void Function(int index, String linkId, ScaleUpdateDetails details)?
  onLinkJointScaleUpdate;
  final void Function(int index, String linkId, ScaleEndDetails details)?
  onLinkJointScaleEnd;

  // Config
  final bool linksOnTop;

  @override
  Widget build(BuildContext context) {
    final canvas = RepaintBoundary(
      key: repaintKey,
      child: AbsorbPointer(
        absorbing: controller.shouldAbsorbPointer,
        child: Listener(
          onPointerSignal: onCanvasPointerSignal,
          child: GestureDetector(
            onTap: onCanvasTap,
            onTapDown: onCanvasTapDown,
            onTapUp: onCanvasTapUp,
            onLongPress: onCanvasLongPress,
            onLongPressStart: onCanvasLongPressStart,
            onLongPressMoveUpdate: onCanvasLongPressMoveUpdate,
            onLongPressEnd: onCanvasLongPressEnd,
            onLongPressUp: onCanvasLongPressUp,
            child: RawGestureDetector(
              gestures: {
                if (onCanvasScaleStart != null ||
                    onCanvasScaleUpdate != null ||
                    onCanvasScaleEnd != null)
                  _CanvasScaleRecognizer:
                      GestureRecognizerFactoryWithHandlers<
                        _CanvasScaleRecognizer
                      >(_CanvasScaleRecognizer.new, (recognizer) {
                        recognizer
                          ..prioritizeMultitouch = prioritizeMultitouch
                          ..gestureSettings = MediaQuery.maybeGestureSettingsOf(
                            context,
                          )
                          ..onStart = onCanvasScaleStart
                          ..onUpdate = onCanvasScaleUpdate
                          ..onEnd = onCanvasScaleEnd;
                      }),
              },
              child: ColoredBox(
                color: controller.canvasColor,
                child: ClipRect(
                  child: ValueListenableBuilder<Matrix4>(
                    valueListenable: controller.viewportTransform,
                    builder: (context, transform, child) =>
                        Transform(transform: transform, child: child),
                    child: cullOffscreen
                        ? _CulledScene(
                            controller: controller,
                            margin: cullMargin,
                            portHitSize: showPorts ? portHitSize : 0,
                            buildScene: _buildStack,
                          )
                        : _buildStack(
                            context,
                            controller.componentsSorted,
                            controller.links.values,
                          ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return withCanvasGestureSemantics(canvas);
  }

  Widget _buildStack(
    BuildContext context,
    Iterable<ComponentData<C>> nodes,
    Iterable<LinkData<L>> visibleLinks,
  ) {
    final components = _buildComponents(nodes);
    final links = _buildLinks(visibleLinks);
    final underlays = _buildUnderlays(nodes);

    return Stack(
      clipBehavior: Clip.none,
      fit: StackFit.expand,
      children: [
        if (backgroundBuilder != null) ...backgroundBuilder!(context),
        ...underlays,
        if (linksOnTop) ...components,
        ...links,
        if (!linksOnTop) ...components,
        if (showPorts)
          DiagramPortLayer<C, L>(
            key: ObjectKey(controller),
            controller: controller,
            nodes: nodes,
            builder: portBuilder,
            hitSize: portHitSize,
          ),
        if (foregroundBuilder != null) ...foregroundBuilder!(context),
      ],
    );
  }

  List<Widget> _buildComponents(Iterable<ComponentData<C>> nodes) {
    return nodes.map((componentData) {
      return ListenableBuilder(
        key: ValueKey(('component', componentData.id)),
        listenable: componentData,
        builder: (context, _) {
          return ComponentWidget<C, L>(
            controller: controller,
            componentData: componentData,
            componentBuilder: componentBuilder,
            componentOverlayBuilder: componentOverlayBuilder,
            onComponentTap: onComponentTap,
            onComponentTapDown: onComponentTapDown,
            onComponentTapUp: onComponentTapUp,
            onComponentLongPress: onComponentLongPress,
            onComponentLongPressStart: onComponentLongPressStart,
            onComponentLongPressMoveUpdate: onComponentLongPressMoveUpdate,
            onComponentLongPressEnd: onComponentLongPressEnd,
            onComponentLongPressUp: onComponentLongPressUp,
            onComponentScaleStart: onComponentScaleStart,
            onComponentScaleUpdate: onComponentScaleUpdate,
            onComponentScaleEnd: onComponentScaleEnd,
            onComponentPointerSignal: onComponentPointerSignal,
          );
        },
      );
    }).toList();
  }

  List<Widget> _buildLinks(Iterable<LinkData<L>> links) {
    return links.map((linkData) {
      return ListenableBuilder(
        key: ObjectKey(linkData),
        listenable: linkData,
        builder: (context, _) {
          return LinkWidget<C, L>(
            controller: controller,
            linkData: linkData,
            onLinkPointerDown: onLinkPointerDown,
            linkWidgetBuilder: linkWidgetBuilder,
            onLinkTap: onLinkTap,
            onLinkTapDown: onLinkTapDown,
            onLinkTapUp: onLinkTapUp,
            onLinkLongPress: onLinkLongPress,
            onLinkLongPressStart: onLinkLongPressStart,
            onLinkLongPressMoveUpdate: onLinkLongPressMoveUpdate,
            onLinkLongPressEnd: onLinkLongPressEnd,
            onLinkLongPressUp: onLinkLongPressUp,
            onLinkScaleStart: onLinkScaleStart,
            onLinkScaleUpdate: onLinkScaleUpdate,
            onLinkScaleEnd: onLinkScaleEnd,
            onLinkPointerSignal: onLinkPointerSignal,
            onLinkJointTap: onLinkJointTap,
            onLinkJointLongPress: onLinkJointLongPress,
            onLinkJointLongPressStart: onLinkJointLongPressStart,
            onLinkJointLongPressMoveUpdate: onLinkJointLongPressMoveUpdate,
            onLinkJointLongPressEnd: onLinkJointLongPressEnd,
            onLinkJointLongPressUp: onLinkJointLongPressUp,
            onLinkJointScaleStart: onLinkJointScaleStart,
            onLinkJointScaleUpdate: onLinkJointScaleUpdate,
            onLinkJointScaleEnd: onLinkJointScaleEnd,
          );
        },
      );
    }).toList();
  }

  List<Widget> _buildUnderlays(Iterable<ComponentData<C>> nodes) {
    if (componentUnderlayBuilder == null) return [];
    return nodes.map((componentData) {
      return ListenableBuilder(
        key: ValueKey(('underlay', componentData.id)),
        listenable: componentData,
        builder: (context, _) {
          return componentUnderlayBuilder!(context, componentData);
        },
      );
    }).toList();
  }
}

// Nodes, links and ports receive the pointer first in Flutter's hit path.
// Claim navigation when the second finger lands, before an item's drag
// reaches its slop threshold. One finger follows normal arena precedence.
class _CanvasScaleRecognizer extends ScaleGestureRecognizer {
  _CanvasScaleRecognizer() : super(dragStartBehavior: DragStartBehavior.start);

  bool prioritizeMultitouch = true;

  @override
  void handleEvent(PointerEvent event) {
    super.handleEvent(event);
    if (prioritizeMultitouch &&
        (event is PointerPanZoomStartEvent ||
            event is PointerDownEvent &&
                event.kind == PointerDeviceKind.touch &&
                pointerCount >= 2)) {
      resolve(GestureDisposition.accepted);
    }
  }
}

/// Recomputes the visible subset when geometry changes or the camera nears
/// the edge of the previously built region during a live pan or zoom.
class _CulledScene<C, L> extends StatefulWidget {
  const _CulledScene({
    required this.controller,
    required this.margin,
    required this.portHitSize,
    required this.buildScene,
  });

  final DiagramController<C, L> controller;
  final double margin;
  final double portHitSize;
  final Widget Function(
    BuildContext,
    Iterable<ComponentData<C>>,
    Iterable<LinkData<L>>,
  )
  buildScene;

  @override
  State<_CulledScene<C, L>> createState() => _CulledSceneState<C, L>();
}

class _CulledSceneState<C, L> extends State<_CulledScene<C, L>> {
  late Rect _builtRegion;
  Size? _viewportSize;
  late List<ComponentData<C>> _visibleNodes;
  late List<LinkData<L>> _visibleLinks;

  @override
  void initState() {
    super.initState();
    _listen(widget.controller);
  }

  void _listen(DiagramController<C, L> controller) {
    controller.viewportTransform.addListener(_previewChanged);
    controller.documentChanges.addListener(_documentChanged);
  }

  void _unlisten(DiagramController<C, L> controller) {
    controller.viewportTransform.removeListener(_previewChanged);
    controller.documentChanges.removeListener(_documentChanged);
  }

  @override
  void didUpdateWidget(_CulledScene<C, L> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller != oldWidget.controller) {
      _unlisten(oldWidget.controller);
      _listen(widget.controller);
    }
  }

  @override
  void dispose() {
    _unlisten(widget.controller);
    super.dispose();
  }

  List<ComponentData<C>> _nodesIn(Rect bounds) {
    final hitBounds = bounds.inflate(
      widget.portHitSize / (2 * math.min(1, widget.controller.canvasScale)),
    );
    return widget.controller.componentsSorted.where((node) {
      if (bounds.overlaps(node.position & node.size)) return true;
      return widget.portHitSize > 0 &&
          node.ports.values.any(
            (anchor) => hitBounds.contains(
              node.position + node.getPointOnComponent(anchor),
            ),
          );
    }).toList();
  }

  List<LinkData<L>> _linksIn(Rect bounds) => widget.controller.links.values
      .where((link) => link.intersectsRect(bounds))
      .toList();

  void _documentChanged() {
    if (_viewportSize == null) return;
    // The item listenables update existing children. Rebuild the scene only
    // when an edit brings an item into or out of the materialized region.
    if (!listEquals(_visibleNodes, _nodesIn(_builtRegion)) ||
        !listEquals(_visibleLinks, _linksIn(_builtRegion))) {
      setState(() {});
    }
  }

  Rect _visibleRegion(Size size) {
    final c = widget.controller;
    final origin = c.canvasPosition * c.transformScale + c.transformPosition;
    final scale = c.canvasScale * c.transformScale;
    return Rect.fromPoints(
      -origin / scale,
      (size.bottomRight(Offset.zero) - origin) / scale,
    );
  }

  void _previewChanged() {
    final size = _viewportSize;
    if (size == null) return;
    final visible = _visibleRegion(size);
    final built = _builtRegion;
    if (visible.left < built.left ||
        visible.top < built.top ||
        visible.right > built.right ||
        visible.bottom > built.bottom) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final size = _viewportSize = constraints.biggest;
      final c = widget.controller;
      final bounds = _builtRegion = _visibleRegion(
        size,
      ).inflate(widget.margin / (c.canvasScale * c.transformScale));
      _visibleNodes = _nodesIn(bounds);
      _visibleLinks = _linksIn(bounds);
      return widget.buildScene(context, _visibleNodes, _visibleLinks);
    },
  );
}
