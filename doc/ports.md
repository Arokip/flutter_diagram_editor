# Named ports

A port is an anchor on a component. The component owns its position in the document. Each editor decides how to draw the handle, which connections it may start or accept, and how large its touch area should be.

## Start with a pair of anchors

```dart
final diagram = DiagramController<void, void>(
  connectionValidator: (source, output, target, input) =>
      source.id != target.id && output == 'out' && input == 'in',
)
  ..addComponent(ComponentData(
    id: 'Scan', position: const Offset(40, 80),
    ports: const {'out': Alignment.centerRight},
  ))
  ..addComponent(ComponentData(
    id: 'Index', position: const Offset(260, 120),
    ports: const {'in': Alignment.centerLeft},
  ));
```

Set `showPorts: true` on a `DiagramEditor` to display and connect its named anchors. The default glyph is a ring 14 diagram units wide, centered on the anchor. Use `Alignment.centerLeft`, `Alignment.centerRight`, `Alignment.topCenter` or `Alignment.bottomCenter` to place half of the ring on each side of the card boundary. Both built-in and custom port widgets scale continuously with their node during a pinch and keep that size on release. The editor gives the builder a square measuring `portHitSize` diagram units per side (36 by default). At low zoom an invisible touch area keeps its committed width and height at least that many logical pixels. An idle input-only ring has a transparent center so the tip of a link with zero target gap is visible where it arrives. The handle can receive input over an existing edge as well as over empty canvas.

For a port entirely outside its card, use a Flutter alignment beyond the normal range. On a 100-unit-wide card, `Alignment(1.4, 0)` puts the anchor 20 diagram units to the right of the card. The endpoint, handle and hit area follow the same anchor when the card moves or resizes. Viewport culling accounts for the port even when its card is offscreen.

## Customize the port

Provide a `portBuilder` to enable the port layer and customize each handle. A handle created here inherits its controller, node ID and port name. The following editor gives each side a direction, an accessible name, a connection style and a 44-pixel touch area.

```dart
final editor = DiagramEditor<void, void>(
  controller: diagram,
  portHitSize: 44,
  componentBuilder: (_, node) => ColoredBox(
    color: const Color(0xffe7eff8),
    child: Center(child: Text(node.id)),
  ),
  portBuilder: (_, node, name) => DiagramPortHandle<void, void>(
    canStart: name == 'out',
    canAccept: name == 'in',
    color: const Color(0xff345a85),
    diameter: 14,
    semanticLabel: '${node.id} ${name == 'out' ? 'output' : 'input'}',
    routing: LinkRouting.orthogonal,
    linkStyle: const LinkStyle(arrowType: ArrowType.pointedArrow),
  ),
);
```

The source handle supplies the new link's routing, style and optional typed data. During a drag, a line follows the pointer. Eligible targets highlight when the pointer enters their touch area. The controller checks the connection again at drop time, including changes made from another view. Moving the pointer off all targets or cancelling the gesture leaves the document intact.

For a custom glyph, pass `child` to `DiagramPortHandle`. Use `builder` instead when its appearance depends on the pointer or current drag.

```dart
final custom = DiagramPortHandle<void, void>(
  canStart: false,
  builder: (context, state) {
    final color = switch (state) {
      DiagramPortState.accepted => const Color(0xff15704a),
      DiagramPortState.rejected => const Color(0xffa43c45),
      DiagramPortState.hovered || DiagramPortState.dragging =>
        const Color(0xff325c91),
      DiagramPortState.idle => const Color(0xff65809a),
    };
    return SizedBox.square(
      dimension: 14,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(4),
        ),
      ),
    );
  },
);
```

Return `null` from the editor's builder to hide an individual handle. Links can still use that named anchor. Named handles draw above the nodes and edges and below the editor's foreground widgets. The frontmost node has priority where port hit areas overlap. A foreground widget can implement an active tool and intercept input there. To bind a handle elsewhere in the UI, pass its `controller`, `componentId` and `port` explicitly. The surrounding widget then owns its size, hit testing and placement.

## Change anchors in a running editor

```dart
diagram.setComponentPorts('Scan', {
  ...diagram.getComponent('Scan').ports,
  'out': const Alignment(1.4, 0),
  'retry': Alignment.bottomCenter,
});
```

This updates every view, realigns connected links and emits one document change. The map is a complete replacement. Keep the name of any port with incident links. Remove those links first when retiring a connected port, and group the commands in an editing transaction if they should undo together. Named anchors and link references are included in versioned JSON.
