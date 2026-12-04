import 'package:diagram_editor/src/controller/default_behaviors.dart';
import 'package:diagram_editor/src/controller/diagram_controller.dart';
import 'package:diagram_editor/src/editing/diagram_editing.dart';
import 'package:diagram_editor/src/model/component_data.dart';
import 'package:diagram_editor/src/model/link_data.dart';
import 'package:diagram_editor/src/util/link_attachment.dart';
import 'package:diagram_editor/src/widget/diagram_canvas.dart';
import 'package:diagram_editor/src/widget/diagram_port_handle.dart';
import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// The main widget for building interactive diagrams.
///
/// Supply a [controller] and a [componentBuilder] to display draggable nodes.
/// A custom component scale handler takes ownership of that gesture. With
/// [editing], tapping selects a node and dragging moves the selected group.
///
/// Canvas, link and joint defaults run before their respective callbacks.
/// Canvas gestures update the transform preview during movement and commit
/// position and scale on release. Disable [enableDefaultPanZoom],
/// [enableDefaultLinkControl] or [enableDefaultJointControl] to replace them.
class DiagramEditor<C, L> extends StatefulWidget {
  const DiagramEditor({
    required this.controller,
    required this.componentBuilder,
    super.key,
    this.editing,
    this.enableDefaultComponentDrag = true,
    this.cullOffscreen = false,
    this.showPorts = false,
    this.portBuilder,
    this.portHitSize = 36,
    this.cullMargin = 256,
    this.linkEndpointAlignment,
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
    this.enableDefaultPanZoom = true,
    this.enableDefaultLinkControl = true,
    this.enableDefaultJointControl = true,
    this.linksOnTop = true,
    this.onInit,
  }) : assert(
         portHitSize > 0 && portHitSize < double.infinity,
         'portHitSize must be finite and positive',
       ),
       assert(cullMargin >= 0, 'cullMargin must be nonnegative');

  /// The controller that manages diagram state.
  final DiagramController<C, L> controller;

  /// Optional editing session used for tap selection and undoable group drags.
  /// Its controller must be the same view as [controller].
  final DiagramEditing<C, L>? editing;

  /// Enables dragging nodes when no component scale callback is supplied.
  final bool enableDefaultComponentDrag;

  /// Builds only components and links near the viewport. Offscreen widgets
  /// are unmounted, so persistent node state should live in the document.
  final bool cullOffscreen;

  /// Additional logical pixels of content to keep around the visible area.
  final double cullMargin;

  /// Draws interactive handles at each named port. Defaults to false.
  /// Supplying [portBuilder] also enables the port layer.
  final bool showPorts;

  /// Customizes a handle or returns null to hide it. Ports paint above links
  /// and nodes, in node stacking order, below the canvas foreground.
  final DiagramPortBuilder<C>? portBuilder;

  /// Width and height of the port builder's square in diagram units.
  /// The port scales around its connection anchor with the node. At low zoom,
  /// its touch area retains at least this many logical pixels after zooming.
  final double portHitSize;

  /// Builds the visual representation of each component.
  final Widget Function(BuildContext context, ComponentData<C> data)
  componentBuilder;

  /// Link endpoint alignment strategy.
  /// Defaults to [LinkAttachment.rectangular].
  final LinkEndpointAligner? linkEndpointAlignment;

  // ---- Builder params ----

  /// Builds overlay widgets per component (e.g. selection handles).
  final Widget Function(BuildContext context, ComponentData<C> data)?
  componentOverlayBuilder;

  /// Builds underlay widgets per component.
  final Widget Function(BuildContext context, ComponentData<C> data)?
  componentUnderlayBuilder;

  /// Builds custom widgets on links.
  final Widget Function(BuildContext context, LinkData<L> data)?
  linkWidgetBuilder;

  /// Background widgets behind all components and links.
  final List<Widget> Function(BuildContext context)? backgroundBuilder;

  /// Foreground widgets on top of all components and links.
  final List<Widget> Function(BuildContext context)? foregroundBuilder;

  // ---- Canvas callbacks ----

  /// Handles a tap on the background. With an editing session, the default
  /// action clears the selection.
  final VoidCallback? onCanvasTap;
  final void Function(TapDownDetails details)? onCanvasTapDown;

  /// Receives the canvas-local tap position. Convert it with
  /// [DiagramController.viewportToDiagram] to place a node at the pointer.
  final void Function(TapUpDetails details)? onCanvasTapUp;
  final VoidCallback? onCanvasLongPress;
  final void Function(LongPressStartDetails details)? onCanvasLongPressStart;
  final void Function(LongPressMoveUpdateDetails details)?
  onCanvasLongPressMoveUpdate;
  final void Function(LongPressEndDetails details)? onCanvasLongPressEnd;
  final VoidCallback? onCanvasLongPressUp;
  final void Function(ScaleStartDetails details)? onCanvasScaleStart;

  /// Receives pan or pinch updates after the built-in camera preview, when
  /// enabled. The committed viewport changes when the gesture ends.
  final void Function(ScaleUpdateDetails details)? onCanvasScaleUpdate;

  /// Runs at the end of the gesture, after the built-in camera commit.
  final void Function(ScaleEndDetails details)? onCanvasScaleEnd;

  /// Observes wheel and trackpad signals. Disable [enableDefaultPanZoom]
  /// to implement your own navigation in this callback.
  final void Function(PointerSignalEvent event)? onCanvasPointerSignal;

  // ---- Component callbacks ----

  /// Handles a tap on the node with this ID. Supplying this callback replaces
  /// tap-to-select. Call the editing session to update selection yourself.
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

  /// Handles custom node drags. Supplying a component scale handler takes
  /// ownership of the drag, including any selection or history transaction.
  final void Function(String id, ScaleUpdateDetails details)?
  onComponentScaleUpdate;
  final void Function(String id, ScaleEndDetails details)? onComponentScaleEnd;
  final void Function(String id, PointerSignalEvent event)?
  onComponentPointerSignal;

  // ---- Link callbacks ----

  final void Function(String id)? onLinkTap;
  final void Function(String id, TapDownDetails details)? onLinkTapDown;

  /// Observes release on a link. With [enableDefaultLinkControl], the default
  /// link action runs before this callback.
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

  // ---- Joint callbacks ----

  final void Function(int index, String linkId)? onLinkJointTap;

  /// Observes a long press on a bend. With [enableDefaultJointControl], the
  /// editor removes the bend before calling this handler.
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

  // ---- Config ----

  /// Whether default pan/zoom behavior is enabled. Defaults to true.
  final bool enableDefaultPanZoom;

  /// Whether default link control behavior is enabled. Defaults to true.
  final bool enableDefaultLinkControl;

  /// Whether default joint control behavior is enabled. Defaults to true.
  final bool enableDefaultJointControl;

  /// Whether links are rendered on top of components. Defaults to true.
  final bool linksOnTop;

  /// Called once after the widget is initialized.
  final VoidCallback? onInit;

  @override
  State<DiagramEditor<C, L>> createState() => _DiagramEditorState<C, L>();
}

class _DiagramEditorState<C, L> extends State<DiagramEditor<C, L>> {
  (LinkData<L>, Object)? _heldJoint;
  (LinkData<L>, Offset)? _linkDown;

  int? _heldIndex(String linkId) {
    final held = _heldJoint;
    if (held == null || !identical(widget.controller.links[linkId], held.$1)) {
      return null;
    }
    return held.$1.indexOfJoint(held.$2);
  }

  bool _isCurrentLink(String id) =>
      _linkDown != null &&
      identical(_linkDown!.$1, widget.controller.links[id]);
  late GlobalKey _repaintKey;
  DiagramEditing<C, L>? _dragEditing;
  DiagramEditing<C, L>? _linkEditing;
  final _activePointers = <int>{};

  void _pointerStarted(PointerEvent event) =>
      _activePointers.add(event.pointer);

  void _pointerEnded(PointerEvent event) {
    if (!_activePointers.remove(event.pointer) || _activePointers.isNotEmpty) {
      return;
    }
    // A culled or removed node, link or joint loses its recognizer before
    // onScaleEnd. The editor still receives the end of the pointer sequence.
    _endDrag();
    _endLinkEdit();
  }

  void _startLinkEdit() {
    _endLinkEdit();
    _linkEditing = widget.editing?..beginTransaction();
  }

  void _endLinkEdit() {
    final editing = _linkEditing;
    _linkEditing = null;
    _heldJoint = null;
    editing?.endTransaction();
  }

  bool _panning = false;
  Set<String> _selected = const {};

  void _listenToSelection() {
    final editing = widget.editing;
    _selected = editing?.selectedIds.toSet() ?? const {};
    editing?.addListener(_selectionChanged);
  }

  void _selectionChanged() {
    final selected = widget.editing!.selectedIds;
    if (!setEquals(selected, _selected)) {
      setState(() => _selected = selected.toSet());
    }
  }

  bool get _defaultDrag =>
      widget.enableDefaultComponentDrag &&
      widget.onComponentScaleStart == null &&
      widget.onComponentScaleUpdate == null &&
      widget.onComponentScaleEnd == null;

  @override
  void initState() {
    super.initState();
    _repaintKey = widget.controller.attachCanvas();
    _listenToSelection();
    _applyAligner();
    widget.onInit?.call();
  }

  void _applyAligner() {
    final align = widget.linkEndpointAlignment;
    if (align != null && widget.controller.linkEndpointAligner != align) {
      widget.controller.linkEndpointAligner = align;
    }
    assert(
      widget.editing == null ||
          identical(widget.controller, widget.editing!.controller),
      'An editing session must use the same controller as its editor.',
    );
  }

  @override
  void didUpdateWidget(DiagramEditor<C, L> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.editing != oldWidget.editing) {
      oldWidget.editing?.removeListener(_selectionChanged);
      _listenToSelection();
    }
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.detachCanvas(_repaintKey);
      _repaintKey = widget.controller.attachCanvas();
      _linkDown = null;
      _heldJoint = null;
    }
    if (oldWidget.editing != widget.editing || !_defaultDrag) _endDrag();
    if (oldWidget.editing != widget.editing ||
        oldWidget.enableDefaultLinkControl != widget.enableDefaultLinkControl ||
        oldWidget.enableDefaultJointControl !=
            widget.enableDefaultJointControl) {
      _endLinkEdit();
    }
    if (_panning &&
        (oldWidget.controller != widget.controller ||
            !widget.enableDefaultPanZoom)) {
      oldWidget.controller.handleCanvasScaleEnd(ScaleEndDetails());
      _panning = false;
    }
    _applyAligner();
  }

  @override
  void dispose() {
    widget.editing?.removeListener(_selectionChanged);
    _endDrag();
    _endLinkEdit();
    if (_panning) widget.controller.handleCanvasScaleEnd(ScaleEndDetails());
    widget.controller.detachCanvas(_repaintKey);
    super.dispose();
  }

  bool get _additiveSelection => HardwareKeyboard.instance.isShiftPressed;

  void _startDrag(String id, ScaleStartDetails details) {
    _endDrag();
    final editing = widget.editing;
    if (editing == null) return;
    if (!editing.selectedIds.contains(id)) {
      editing.select(id, additive: _additiveSelection);
    }
    _dragEditing = editing..beginTransaction();
  }

  void _updateDrag(String id, ScaleUpdateDetails details) {
    if (details.focalPointDelta == Offset.zero) return;
    final editing = _dragEditing;
    if (editing != null) {
      editing.moveSelection(details.focalPointDelta);
    } else {
      widget.controller.moveComponentWithChildren(id, details.focalPointDelta);
    }
  }

  void _endDrag() {
    final editing = _dragEditing;
    _dragEditing = null;
    editing?.endTransaction();
  }

  // ===========================================================================
  // Compose user callbacks with default behaviors
  // ===========================================================================

  void _onCanvasScaleStart(ScaleStartDetails details) {
    if (widget.enableDefaultPanZoom) {
      _panning = true;
      widget.controller.handleCanvasScaleStart(details);
    }
    widget.onCanvasScaleStart?.call(details);
  }

  void _onCanvasScaleUpdate(ScaleUpdateDetails details) {
    if (widget.enableDefaultPanZoom) {
      widget.controller.handleCanvasScaleUpdate(details);
    }
    widget.onCanvasScaleUpdate?.call(details);
  }

  void _onCanvasScaleEnd(ScaleEndDetails details) {
    if (widget.enableDefaultPanZoom) {
      widget.controller.handleCanvasScaleEnd(details);
      _panning = false;
    }
    widget.onCanvasScaleEnd?.call(details);
  }

  void _onCanvasPointerSignal(PointerSignalEvent event) {
    if (widget.enableDefaultPanZoom) {
      widget.controller.handleCanvasPointerSignal(event);
    }
    widget.onCanvasPointerSignal?.call(event);
  }

  void _onLinkTapUp(String linkId, TapUpDetails details) {
    if (widget.enableDefaultLinkControl && _isCurrentLink(linkId)) {
      widget.controller.handleLinkTapUp(linkId, details);
    }
    widget.onLinkTapUp?.call(linkId, details);
  }

  void _onLinkScaleStart(String linkId, ScaleStartDetails details) {
    if (widget.enableDefaultLinkControl && _isCurrentLink(linkId)) {
      _startLinkEdit();
      _heldJoint = widget.controller.startLinkJointDrag(
        linkId,
        _linkDown!.$2,
        details.localFocalPoint,
      );
    }
    widget.onLinkScaleStart?.call(linkId, details);
  }

  void _onLinkScaleUpdate(String linkId, ScaleUpdateDetails details) {
    if (widget.enableDefaultLinkControl) {
      widget.controller.handleLinkScaleUpdate(
        linkId,
        details,
        _heldIndex(linkId),
      );
    }
    widget.onLinkScaleUpdate?.call(linkId, details);
  }

  void _onLinkLongPressStart(String linkId, LongPressStartDetails details) {
    if (widget.enableDefaultLinkControl && _isCurrentLink(linkId)) {
      _startLinkEdit();
      _heldJoint = widget.controller.startLinkJointDrag(
        linkId,
        details.localPosition,
        details.localPosition,
      );
    }
    widget.onLinkLongPressStart?.call(linkId, details);
  }

  void _onLinkLongPressMoveUpdate(
    String linkId,
    LongPressMoveUpdateDetails details,
  ) {
    if (widget.enableDefaultLinkControl) {
      widget.controller.handleLinkLongPressMoveUpdate(
        linkId,
        details,
        _heldIndex(linkId),
      );
    }
    widget.onLinkLongPressMoveUpdate?.call(linkId, details);
  }

  void _onJointLongPress(int jointIndex, String linkId) {
    if (widget.enableDefaultJointControl) {
      widget.controller.handleJointLongPress(jointIndex, linkId);
    }
    widget.onLinkJointLongPress?.call(jointIndex, linkId);
  }

  void _onJointScaleUpdate(
    int jointIndex,
    String linkId,
    ScaleUpdateDetails details,
  ) {
    if (widget.enableDefaultJointControl) {
      widget.controller.handleJointScaleUpdate(jointIndex, linkId, details);
    }
    widget.onLinkJointScaleUpdate?.call(jointIndex, linkId, details);
  }

  @override
  Widget build(BuildContext context) {
    final canvas = ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        return DiagramCanvas<C, L>(
          controller: widget.controller,
          repaintKey: _repaintKey,
          cullOffscreen: widget.cullOffscreen,
          cullMargin: widget.cullMargin,
          prioritizeMultitouch:
              widget.enableDefaultPanZoom &&
              (widget.controller.canvasConfig.enablePan ||
                  widget.controller.canvasConfig.enableZoom),
          showPorts: widget.showPorts || widget.portBuilder != null,
          portBuilder: widget.portBuilder,
          portHitSize: widget.portHitSize,
          onLinkPointerDown: widget.enableDefaultLinkControl
              ? (id, point) {
                  final edge = widget.controller.links[id];
                  _linkDown = edge == null ? null : (edge, point);
                }
              : null,
          componentBuilder: widget.componentBuilder,
          componentOverlayBuilder: widget.componentOverlayBuilder,
          componentUnderlayBuilder: widget.componentUnderlayBuilder,
          linkWidgetBuilder: widget.linkWidgetBuilder,
          backgroundBuilder: widget.backgroundBuilder,
          foregroundBuilder: widget.foregroundBuilder,
          linksOnTop: widget.linksOnTop,
          // Canvas
          onCanvasTap: widget.onCanvasTap ?? widget.editing?.clearSelection,
          onCanvasTapDown: widget.onCanvasTapDown,
          onCanvasTapUp: widget.onCanvasTapUp,
          onCanvasLongPress: widget.onCanvasLongPress,
          onCanvasLongPressStart: widget.onCanvasLongPressStart,
          onCanvasLongPressMoveUpdate: widget.onCanvasLongPressMoveUpdate,
          onCanvasLongPressEnd: widget.onCanvasLongPressEnd,
          onCanvasLongPressUp: widget.onCanvasLongPressUp,
          onCanvasScaleStart: widget.enableDefaultPanZoom
              ? _onCanvasScaleStart
              : widget.onCanvasScaleStart,
          onCanvasScaleUpdate: widget.enableDefaultPanZoom
              ? _onCanvasScaleUpdate
              : widget.onCanvasScaleUpdate,
          onCanvasScaleEnd: widget.enableDefaultPanZoom
              ? _onCanvasScaleEnd
              : widget.onCanvasScaleEnd,
          onCanvasPointerSignal: widget.enableDefaultPanZoom
              ? _onCanvasPointerSignal
              : widget.onCanvasPointerSignal,
          // Component
          onComponentTap:
              widget.onComponentTap ??
              (widget.editing == null
                  ? null
                  : (id) => widget.editing!.select(
                      id,
                      additive: _additiveSelection,
                    )),
          onComponentTapDown: widget.onComponentTapDown,
          onComponentTapUp: widget.onComponentTapUp,
          onComponentLongPress: widget.onComponentLongPress,
          onComponentLongPressStart: widget.onComponentLongPressStart,
          onComponentLongPressMoveUpdate: widget.onComponentLongPressMoveUpdate,
          onComponentLongPressEnd: widget.onComponentLongPressEnd,
          onComponentLongPressUp: widget.onComponentLongPressUp,
          onComponentScaleStart: _defaultDrag
              ? _startDrag
              : widget.onComponentScaleStart,
          onComponentScaleUpdate: _defaultDrag
              ? _updateDrag
              : widget.onComponentScaleUpdate,
          onComponentScaleEnd: _defaultDrag
              ? (id, d) => _endDrag()
              : widget.onComponentScaleEnd,
          onComponentPointerSignal: widget.onComponentPointerSignal,
          // Link — compose with defaults
          onLinkTap: widget.onLinkTap,
          onLinkTapDown: widget.onLinkTapDown,
          onLinkTapUp: widget.enableDefaultLinkControl
              ? _onLinkTapUp
              : widget.onLinkTapUp,
          onLinkLongPress: widget.onLinkLongPress,
          onLinkLongPressStart: widget.enableDefaultLinkControl
              ? _onLinkLongPressStart
              : widget.onLinkLongPressStart,
          onLinkLongPressMoveUpdate: widget.enableDefaultLinkControl
              ? _onLinkLongPressMoveUpdate
              : widget.onLinkLongPressMoveUpdate,
          onLinkLongPressEnd: widget.enableDefaultLinkControl
              ? (id, d) {
                  _endLinkEdit();
                  widget.onLinkLongPressEnd?.call(id, d);
                }
              : widget.onLinkLongPressEnd,
          onLinkLongPressUp: widget.onLinkLongPressUp,
          onLinkScaleStart: widget.enableDefaultLinkControl
              ? _onLinkScaleStart
              : widget.onLinkScaleStart,
          onLinkScaleUpdate: widget.enableDefaultLinkControl
              ? _onLinkScaleUpdate
              : widget.onLinkScaleUpdate,
          onLinkScaleEnd: widget.enableDefaultLinkControl
              ? (id, d) {
                  _endLinkEdit();
                  widget.onLinkScaleEnd?.call(id, d);
                }
              : widget.onLinkScaleEnd,
          onLinkPointerSignal: widget.onLinkPointerSignal,
          // Joint — compose with defaults
          onLinkJointTap: widget.onLinkJointTap,
          onLinkJointLongPress: widget.enableDefaultJointControl
              ? _onJointLongPress
              : widget.onLinkJointLongPress,
          onLinkJointLongPressStart: widget.onLinkJointLongPressStart,
          onLinkJointLongPressMoveUpdate: widget.onLinkJointLongPressMoveUpdate,
          onLinkJointLongPressEnd: widget.onLinkJointLongPressEnd,
          onLinkJointLongPressUp: widget.onLinkJointLongPressUp,
          onLinkJointScaleStart: widget.enableDefaultJointControl
              ? (index, id, d) {
                  _startLinkEdit();
                  widget.onLinkJointScaleStart?.call(index, id, d);
                }
              : widget.onLinkJointScaleStart,
          onLinkJointScaleUpdate: widget.enableDefaultJointControl
              ? _onJointScaleUpdate
              : widget.onLinkJointScaleUpdate,
          onLinkJointScaleEnd: widget.enableDefaultJointControl
              ? (index, id, d) {
                  _endLinkEdit();
                  widget.onLinkJointScaleEnd?.call(index, id, d);
                }
              : widget.onLinkJointScaleEnd,
        );
      },
    );
    return Listener(
      onPointerDown: _pointerStarted,
      onPointerPanZoomStart: _pointerStarted,
      onPointerUp: _pointerEnded,
      onPointerCancel: _pointerEnded,
      onPointerPanZoomEnd: _pointerEnded,
      child:
          (widget.showPorts || widget.portBuilder != null) &&
              Overlay.maybeOf(context) == null
          ? Overlay.wrap(child: canvas)
          : canvas,
    );
  }
}
