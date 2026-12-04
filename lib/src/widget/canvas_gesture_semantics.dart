import 'dart:ui' show SemanticsHitTestBehavior;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Keeps the gesture's accessibility actions while routing pointer input
/// through the hit test of the painted diagram.
Widget withCanvasGestureSemantics(Widget child) =>
    kIsWeb ? _CanvasGestureSemantics(child: child) : child;

class _CanvasGestureSemantics extends SingleChildRenderObjectWidget {
  const _CanvasGestureSemantics({required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderCanvasGestureSemantics();
}

class _RenderCanvasGestureSemantics extends RenderProxyBox {
  @override
  void describeSemanticsConfiguration(SemanticsConfiguration config) {
    super.describeSemanticsConfiguration(config);
    config.isSemanticBoundary = true;
  }

  @override
  void assembleSemanticsNode(
    SemanticsNode node,
    SemanticsConfiguration config,
    Iterable<SemanticsNode> children,
  ) {
    // Set the behavior after the GestureDetector's actions are merged.
    // Setting it on a separate Semantics widget prevents that merge.
    super.assembleSemanticsNode(
      node,
      config.copy()..hitTestBehavior = SemanticsHitTestBehavior.transparent,
      children,
    );
  }
}
