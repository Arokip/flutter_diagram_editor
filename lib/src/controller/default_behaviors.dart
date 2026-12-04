import 'package:diagram_editor/src/controller/diagram_controller.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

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

  /// Zooms about the pointer location for vertical mouse-wheel scrolling.
  void handleCanvasPointerSignal(PointerSignalEvent event) {
    if (!canvasConfig.enableZoom ||
        event is! PointerScrollEvent ||
        event.scrollDelta.dy == 0) {
      return;
    }
    final factor = event.scrollDelta.dy < 0
        ? (1 / mouseScrollSpeed)
        : mouseScrollSpeed;
    final scale = keepScaleInBounds(factor, canvasScale);
    if (scale == 1) return;
    final focalPoint = event.localPosition - canvasPosition;
    setViewport(
      position: canvasPosition + focalPoint * (1 - scale),
      scale: canvasScale * scale,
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
    hideAllLinkJoints();
    showLinkJoints(linkId);
  }

  /// Call on link scale start — inserts a new joint at the tapped segment.
  int? handleLinkScaleStart(
    String linkId,
    ScaleStartDetails details, {
    Offset? grabPosition,
  }) {
    hideAllLinkJoints();
    showLinkJoints(linkId);
    final segmentIndex = determineLinkSegmentIndex(
      linkId,
      grabPosition ?? details.localFocalPoint,
    );
    if (segmentIndex != null) {
      insertLinkJoint(linkId, details.localFocalPoint, segmentIndex);
    }
    return segmentIndex;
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
    hideAllLinkJoints();
    showLinkJoints(linkId);
    final segmentIndex = determineLinkSegmentIndex(
      linkId,
      details.localPosition,
    );
    if (segmentIndex != null) {
      insertLinkJoint(linkId, details.localPosition, segmentIndex);
    }
    return segmentIndex;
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
