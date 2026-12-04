# Styling and editing connections

A link has two endpoint IDs, optional named ports, a routing strategy, editable waypoints and a visual style. Link IDs survive style and route changes. Applications can keep the same ID in their database, selection and undo history.

## Choose a route

| Route | Typical use | How waypoints behave |
| --- | --- | --- |
| `LinkRouting.direct` | Relationships and dependency graphs | Connects each waypoint with a straight segment. A positive `cornerRadius` rounds the turns. |
| `LinkRouting.orthogonal` | Wiring diagrams and data pipelines | Generates right-angle turns. Named edge ports guide the first and last segment. Set `cornerRadius` to soften elbows. |
| `LinkRouting.smooth` | Workflow branches and interactive patch cables | Draws a cubic spline through each editable waypoint. Set `curvature` between 0 and 1 to control how far the handles extend. |

The elbow router uses the two endpoint rectangles. Other cards can be avoided with manual waypoints or an application layout. Dragging a node, resizing a card and restoring JSON all recalculate the endpoint geometry. For a self-connection, the editor generates an exterior loop.

## Style both ends

This complete example creates a source, a destination, and a curved cable between their external ports. A diamond marks the source. A chevron follows the tangent at the destination.

```dart
import 'package:diagram_editor/diagram_editor.dart';
import 'package:flutter/widgets.dart';

DiagramController<void, void> createCable() {
  final diagram = DiagramController<void, void>();
  diagram
    ..addComponent(ComponentData(
      id: 'mixer',
      position: const Offset(30, 60),
      size: const Size(140, 72),
      ports: const {'send': Alignment(1.1, 0)},
    ))
    ..addComponent(ComponentData(
      id: 'reverb',
      position: const Offset(360, 170),
      size: const Size(140, 72),
      ports: const {'receive': Alignment(-1.1, 0)},
    ))
    ..connect(
      id: 'aux',
      sourceComponentId: 'mixer',
      sourcePort: 'send',
      targetComponentId: 'reverb',
      targetPort: 'receive',
      routing: LinkRouting.smooth,
      linkStyle: const LinkStyle(
        color: Color(0xff316fad),
        lineWidth: 3,
        arrowType: ArrowType.chevron,
        backArrowType: ArrowType.diamond,
        arrowSize: 8,
        backArrowSize: 5,
        curvature: .42,
        sourceGap: 6,
        targetGap: 8,
      ),
    );
  return diagram;
}
```

Arrow sizes, stroke width, dash lengths and corner rounding use diagram coordinates. Use `sourceGap` and `targetGap` to reserve space for your port glyphs. The visible tips stop that many diagram units before the centers of the ports. Both markers follow the local path direction and each reserves its own length. The painter reduces both markers proportionally on very short links. For a dashed connection, use `LineType.dashed` with `dashLength` and `dashGap`. The pattern follows the distance along the entire curve. `LineType.dotted` uses round caps and spaces dots according to line width.

## Restyle an existing edge

Use `setLinkRouting` to switch an existing cable to an elbow. Copy its current style with `copyWith` to preserve its color, widths and arrowheads. Wrap the commands in `editing.transaction` when the user should be able to undo both changes together.

```dart
void roundCable(DiagramEditing<void, void> editing, String id) {
  final diagram = editing.controller;
  editing.transaction(() {
    diagram
      ..setLinkRouting(id, LinkRouting.orthogonal)
      ..setLinkStyle(id, diagram.getLink(id).linkStyle.copyWith(
        cornerRadius: 16,
        lineType: LineType.dashed,
        dashLength: 10,
        dashGap: 5,
      ));
  });
}
```

## Place a label or edit a bend

Use `link.pointAt(.5)` to obtain the position halfway along the length of the visible line. Inside `linkWidgetBuilder`, project it to editor-local pixels with `diagram.diagramToViewport` before positioning a label. Fractions of 0 and 1 return the visible tips after applying port clearances. The model still stores the exact port centers in `linkPoints`. Use `IgnorePointer` around a decorative label to let pointer events reach the link.

Default link gestures let the user drag the stroke to insert a waypoint. Tap a link to show its handles, drag a handle to move it, and long-press a handle to remove it. In code, `insertLinkJoint` takes an editor-local position and a one-based segment index. The index returned by `determineLinkSegmentIndex` corresponds to the visible curve, including generated turns. `linkPoints` contains only the two endpoints and the user-editable waypoints. `routedPoints` includes the generated points used by the minimap.

Shared views track the waypoint being dragged even when another view inserts a waypoint before it. Removing the held waypoint or replacing its link ends that edit.

## Draw the same geometry elsewhere

`createPath()` gives you the exact centerline in diagram coordinates. For a custom painter, draw `createStrokePath()` with the link color, width, round cap and round join. Fill the two marker paths from `createMarkerPath(source: true)` and `createMarkerPath()`. Each method returns an independent path. `paintBounds` includes both arrowheads and the stroke.

Routing, waypoints, marker types and style settings round-trip through `serialize` and `deserialize`. Documents that omit rounding and curvature load with square corners and the default cubic tension. Existing direct and orthogonal routes retain their routing choice.

[Try the patch bay](https://arokip.github.io/fdl_demo_app/#/patch-bay) · [Interactive gallery](https://arokip.github.io/fdl_demo_app/)
