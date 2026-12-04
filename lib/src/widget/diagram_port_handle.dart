import 'package:diagram_editor/src/controller/diagram_controller.dart';
import 'package:diagram_editor/src/model/link_data.dart';
import 'package:diagram_editor/src/model/link_style.dart';
import 'package:flutter/widgets.dart';

/// Drag a connection from this named port to another handle in the document.
///
/// Place the handle at the alignment in the component's port map. Its [child]
/// defines the hit area. Use [canStart] and [canAccept] for one-way ports.
/// The source supplies [routing], [linkStyle] and [data] for the new link.
/// The controller's connection validator runs before a drop is accepted.
class DiagramPortHandle<C, L> extends StatelessWidget {
  const DiagramPortHandle({
    required this.controller,
    required this.componentId,
    required this.port,
    required this.child,
    super.key,
    this.canStart = true,
    this.canAccept = true,
    this.routing = LinkRouting.direct,
    this.linkStyle,
    this.data,
    this.feedback,
  });

  final DiagramController<C, L> controller;
  final String componentId;
  final String port;
  final Widget child;
  final bool canStart;
  final bool canAccept;
  final LinkRouting routing;
  final LinkStyle? linkStyle;
  final L? data;

  /// Widget shown under the pointer while connecting.
  /// Defaults to a dot in the link color.
  final Widget? feedback;

  bool _accepts(_PortDrag<C, L> drag) =>
      canAccept &&
      identical(drag.document, controller.documentChanges) &&
      (drag.componentId != componentId || drag.port != port) &&
      controller.canConnect(
        sourceComponentId: drag.componentId,
        sourcePort: drag.port,
        targetComponentId: componentId,
        targetPort: port,
      );

  @override
  Widget build(BuildContext context) {
    var handle = child;
    if (canStart) {
      handle = Draggable<_PortDrag<C, L>>(
        data: _PortDrag(
          document: controller.documentChanges,
          componentId: componentId,
          port: port,
          routing: routing,
          linkStyle: linkStyle,
          data: data,
        ),
        dragAnchorStrategy: pointerDragAnchorStrategy,
        feedback:
            feedback ??
            SizedBox.square(
              dimension: 12,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: (linkStyle ?? const LinkStyle()).color,
                ),
              ),
            ),
        child: handle,
      );
    }
    if (!canAccept) return handle;
    return DragTarget<_PortDrag<C, L>>(
      onWillAcceptWithDetails: (details) => _accepts(details.data),
      onAcceptWithDetails: (details) {
        final drag = details.data;
        // The source or validation rule can change during the drag.
        if (!_accepts(drag)) return;
        controller.connect(
          sourceComponentId: drag.componentId,
          sourcePort: drag.port,
          targetComponentId: componentId,
          targetPort: port,
          routing: drag.routing,
          linkStyle: drag.linkStyle,
          data: drag.data,
        );
      },
      builder: (context, candidates, rejected) => handle,
    );
  }
}

class _PortDrag<C, L> {
  const _PortDrag({
    required this.document,
    required this.componentId,
    required this.port,
    required this.routing,
    required this.linkStyle,
    required this.data,
  });

  final Listenable document;
  final String componentId;
  final String port;
  final LinkRouting routing;
  final LinkStyle? linkStyle;
  final L? data;
}
