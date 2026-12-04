import 'dart:math' as math;

import 'package:diagram_editor/src/controller/diagram_controller.dart';
import 'package:diagram_editor/src/model/link_data.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:meta/meta.dart' show internal;

/// Default pan and zoom behavior for the canvas.
///
/// Ported from the old `CanvasControlPolicy` and `CanvasMovePolicy` mixins.
extension DefaultCanvasBehaviors<C, L> on DiagramController<C, L> {
  /// Call on [GestureDetector.onScaleStart] for the canvas.
  void handleCanvasScaleStart(ScaleStartDetails details) {
    baseScale = canvasScale;
    basePosition = canvasPosition;
    startFocalPoint = details.localFocalPoint;
    transformPosition = Offset.zero;
    transformScale = 1;
  }

  /// Previews the gesture with a transform over the existing canvas subtree.
  void handleCanvasScaleUpdate(ScaleUpdateDetails details) {
    final scale = canvasConfig.enableZoom
        ? keepScaleInBounds(details.scale, baseScale)
        : 1.0;
    final focalPoint = canvasConfig.enablePan
        ? details.localFocalPoint
        : startFocalPoint;
    final position = focalPoint - startFocalPoint * scale;
    if (position == transformPosition && scale == transformScale) return;
    transformPosition = position;
    transformScale = scale;
    viewportTransform.value = Matrix4.diagonal3Values(scale, scale, 1)
      ..setTranslationRaw(position.dx, position.dy, 0);
  }

  /// Commits the final preview to this view and rebuilds the scene once.
  void handleCanvasScaleEnd(ScaleEndDetails details) {
    if (transformPosition == Offset.zero && transformScale == 1) return;
    final position = basePosition * transformScale + transformPosition;
    final scale = baseScale * transformScale;
    transformScale = 1;
    transformPosition = Offset.zero;
    viewportTransform.value = Matrix4.identity();
    setViewport(position: position, scale: scale);
  }

  /// Zooms around the pointer using the scroll distance or the browser's
  /// relative pinch scale. Small trackpad events compose across a gesture.
  void handleCanvasPointerSignal(PointerSignalEvent event) {
    if (!canvasConfig.enableZoom) return;
    final double factor;
    if (event is PointerScrollEvent) {
      final delta = event.scrollDelta.dy;
      if (!delta.isFinite || delta == 0) return;
      factor = math.pow(mouseScrollSpeed, delta / 100).toDouble();
    } else if (event is PointerScaleEvent &&
        event.scale.isFinite &&
        event.scale > 0) {
      factor = event.scale;
    } else {
      return;
    }
    final nextScale = (canvasScale * factor).clamp(minScale, maxScale);
    if (nextScale == canvasScale) return;
    final focus = event.localPosition;
    setViewport(
      position: focus - (focus - canvasPosition) * (nextScale / canvasScale),
      scale: nextScale,
    );
  }

  /// Clamps [scale] so that the result stays within min/max bounds.
  double keepScaleInBounds(double scale, double currentCanvasScale) {
    var result = scale;
    if (scale * currentCanvasScale <= minScale) {
      result = minScale / currentCanvasScale;
    }
    if (scale * currentCanvasScale >= maxScale) {
      result = maxScale / currentCanvasScale;
    }
    return result;
  }
}

/// Default link gesture behavior.
///
/// Ported from the old `LinkControlPolicy` mixin.
/// Provides joint creation on tap/drag and joint visibility toggling.
extension DefaultLinkBehaviors<C, L> on DiagramController<C, L> {
  /// Call on link tap up — shows joints.
  void handleLinkTapUp(String linkId, TapUpDetails details) {
    final edge = links[linkId];
    if (edge == null) return;
    hideAllLinkJoints();
    if (identical(links[linkId], edge)) edge.showJoints();
  }

  /// Call on link scale start — inserts a new joint at the tapped segment.
  int? handleLinkScaleStart(
    String linkId,
    ScaleStartDetails details, {
    Offset? grabPosition,
  }) {
    final held = startLinkJointDrag(
      linkId,
      grabPosition ?? details.localFocalPoint,
      details.localFocalPoint,
    );
    return held?.$1.indexOfJoint(held.$2);
  }

  @internal
  (LinkData<L>, Object)? startLinkJointDrag(
    String id,
    Offset hit,
    Offset position,
  ) {
    final edge = links[id];
    if (edge == null) return null;
    hideAllLinkJoints();
    edge.showJoints();
    if (!identical(links[id], edge)) return null;
    final index = edge.determineLinkSegmentIndex(
      hit,
      canvasPosition,
      canvasScale,
    );
    if (index == null) return null;
    final token = edge.insertTrackedJoint(viewportToDiagram(position), index);
    return (edge, token);
  }

  /// Call on link scale update — moves the joint being dragged.
  void handleLinkScaleUpdate(
    String linkId,
    ScaleUpdateDetails details,
    int? segmentIndex,
  ) {
    if (segmentIndex != null) {
      setLinkJointPosition(linkId, details.localFocalPoint, segmentIndex);
    }
  }

  /// Call on link long press start — inserts a new joint.
  int? handleLinkLongPressStart(String linkId, LongPressStartDetails details) {
    final held = startLinkJointDrag(
      linkId,
      details.localPosition,
      details.localPosition,
    );
    return held?.$1.indexOfJoint(held.$2);
  }

  /// Call on link long press move update — moves the joint being dragged.
  void handleLinkLongPressMoveUpdate(
    String linkId,
    LongPressMoveUpdateDetails details,
    int? segmentIndex,
  ) {
    if (segmentIndex != null) {
      setLinkJointPosition(linkId, details.localPosition, segmentIndex);
    }
  }
}

/// Default joint gesture behavior.
///
/// Ported from the old `LinkJointControlPolicy` mixin.
extension DefaultJointBehaviors<C, L> on DiagramController<C, L> {
  /// Call on joint long press — removes the joint.
  void handleJointLongPress(int jointIndex, String linkId) {
    removeLinkJoint(linkId, jointIndex);
  }

  /// Call on joint scale update — moves the joint.
  void handleJointScaleUpdate(
    int jointIndex,
    String linkId,
    ScaleUpdateDetails details,
  ) {
    setLinkJointPosition(linkId, details.localFocalPoint, jointIndex);
  }
}
