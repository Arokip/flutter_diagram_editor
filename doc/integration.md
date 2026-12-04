# Integrating the editor

## Geometry and coordinates

Store component origins, sizes and port anchors in diagram coordinates. Flutter pointer events arrive in logical pixels relative to the receiving widget. For example, when a canvas tap creates a component, pass the canvas-local tap position through `viewportToDiagram` before assigning it to `ComponentData.position`. For an event received by an external overlay, first use the editor's render box to convert the global pointer position to its local position.

| Operation | Coordinates |
| --- | --- |
| `setComponentPosition`, `setComponentSize`, `selectInRect`, `DiagramSnap.snapPosition` | Absolute diagram coordinates or dimensions |
| `moveComponent`, `moveSelection`, `moveLinkJoint` | Editor-local pixel delta. The controller accounts for zoom. |
| `insertLinkJoint`, `setLinkJointPosition` | Editor-local pixel position. The controller accounts for zoom and pan. |
| `link.linkPoints`, `link.pointAt(0.5)` | Diagram coordinates. The first collection contains editable anchors. The second method samples the displayed route. |
| `setViewport` | Editor-local pan offset and absolute zoom |
| `fitToDiagram`, `DiagramMinimap.viewportSize` | Size of the actual editor after layout |

Use a `LayoutBuilder` around the editing surface to obtain its size after toolbars and side panels take their space. Independent editors can display the same graph with their own zoom, selection and keyboard focus.

## Wheel and trackpad zoom

On the web, vertical two-finger scrolling and mouse-wheel scrolling zoom around the pointer. The amount is proportional to the distance scrolled. A pinch uses the browser's scale factor. Both update the committed viewport immediately, including when the pointer is over a node. Set `CanvasConfig.mouseScrollSpeed` to adjust wheel sensitivity. At the default of 0.8, scrolling 100 logical pixels down multiplies the scale by 0.8. Scrolling the same distance up reverses it. Both inputs honor `minScale`, `maxScale` and `enableZoom`.

Native trackpad pan and pinch use the live canvas transform and commit the camera when the gesture ends.

## Editing commands and persistence

A controller publishes graph structure changes to views. Individual components and links also notify their own listeners. For autosave, subscribe to `controller.documentChanges` once. Remove that listener and cancel any outstanding debounce timer before disposal. Serialize the document with codecs for your custom data. If storage writes can overlap, serialize writes or use revision checks so a slower, older write cannot replace a newer save.

Use `controller.batch` when an operation changes several items. A synchronous batch emits one document notification after nested batches finish. Applied mutations remain if a user callback throws. For external data, use `deserialize(mode: DiagramImportMode.replace)` for validated, atomic replacement.

An editing session records one undo entry per document change. Use `editing.transaction` around a compound command, or pair `beginTransaction` and `endTransaction` around a gesture. Handle cancellation as well as release. History stores JSON snapshots, so supply codecs for persistent data and choose a limit appropriate to your graph. A history limit of zero enables selection and the clipboard without taking a snapshot on every edit.

## Subgraphs and clipboard

Call `serializeSubgraph(ids)` to export selected roots, their descendants and edges entirely inside that set. A parent outside the set is detached. Pass `includeDescendants: false` to export precisely the specified IDs. The resulting document is valid input to `deserialize`. The selection clipboard uses the same export and generates fresh IDs on paste, preserving internal links, port names and manual bends. Only selected payloads require encoding when copying with history disabled.

## Widget state and large documents

Keep controllers and editing sessions in widget State, and dispose sessions before their controllers. Widgets may leave the tree when offscreen culling is enabled. Commit any field value that must survive unmounting into graph data or an application-owned model. Use component IDs for external stores.

Start with ordinary widgets. Enable culling when a substantial part of your scene is offscreen. Profile realistic node bodies and link styles with the [frame benchmark](https://arokip.github.io/fdl_demo_app/#/benchmark). A path with several bends, arrowheads and dashes has more paint work than a straight line. The benchmark reports intervals between frames, including scheduling delays. For separate build and raster times, inspect Flutter DevTools on the target device.
