# Extending the diagram editor

A typical application owns a controller for the lifetime of an open diagram. It supplies Flutter widgets for node bodies and keeps domain rules, storage and menus in the application. Import the public barrel `package:diagram_editor/diagram_editor.dart`.

## Where an extension belongs

| To change | Extend the editor here |
| --- | --- |
| The graph and its invariants | Use controller commands to add nodes and links and set parent relationships. Return a decision from `connectionValidator` for application-specific connection rules. |
| Document persistence | Register a `JsonCodec` for each application payload. Listen to `documentChanges`, debounce writes to your store, and load through `deserialize`. |
| Node appearance and controls | Return an ordinary Flutter widget from `componentBuilder`. Keep persistent values in the document or application state. For transient Flutter state, key child widgets by identity when necessary. |
| Port visuals and input | Set `showPorts` or return an application widget from `portBuilder`. An independent hit area supports exterior anchors and touch input. See [ports](ports.md). |
| Link geometry | Choose a named port, use `LinkAttachment` for the node shape, or set a custom endpoint aligner on the controller. Choose direct, orthogonal or smooth routing. Apply a corner radius to polylines, edit joints and style both arrowheads. See [connectors](connectors.md). |
| Input | Supply only the callbacks you need. Disable the corresponding built-in canvas, link or joint behavior when replacing it. A custom component scale handler owns that drag. |
| Selection, history and shortcuts | Attach `DiagramEditing` to an editor. The undo stack has a configurable limit. Wrap related commands in one transaction. Place `DiagramShortcuts` around the editing surface. |
| Camera and navigation | Use one controller per independent camera. `DiagramController.viewOf` attaches a second camera to the same graph. `DiagramMinimap` shows an overview and recenters the main camera. |
| Automatic placement | Implement `DiagramLayout.arrange` to return top-level group positions in diagram coordinates. The controller applies positions and preserves offsets within each group. |

### Touch gestures

With default navigation enabled, place two fingers on the editor before dragging to pan or pinch the camera. The gesture can start on cards, links or ports. One finger can still edit an item or operate a button inside a card. Applications that provide their own multi-touch tool can disable this camera behavior with `enableDefaultPanZoom: false`.

### Rendering behavior

The canvas keeps stable widget identity for nodes and links. The default pan/pinch gestures preview a transform of the rendered scene and commit the camera at the end of the gesture. Offscreen culling is opt-in. It trades widget lifetime for a smaller set of mounted widgets and can be helpful when most of a large graph is outside the viewport. The gallery includes a workload for comparing both settings with the same graph.

### Scope inherited from the original thesis

The original requirements group naturally by what a developer changes. Use this table when adapting a policy-based editor or reviewing a new backend for the library.

| Thesis requirements | Integration surface in 2.0 |
| --- | --- |
| F01–F05. Embedded canvas, sizing, navigation and gestures | Lay out `DiagramEditor` with standard Flutter constraints. Configure its camera and canvas callbacks. |
| F06–F10. Observable graph, insertion, deletion and positioning | `DiagramController`, `documentChanges`, `addComponent`, `removeComponent`, `moveComponent`, `setComponentPosition` |
| F11–F17. Node widgets, sizes, stacking, types, payloads, appearance and gestures | `componentBuilder`, `setComponentSize`, `setComponentZOrder`, `ComponentData.type`, typed payloads and component callbacks |
| F18–F20. Parent relationships and subtree operations | `setComponentParent`, `moveComponentWithChildren`, `removeComponentWithChildren` |
| F21–F27. Connections, appearance, payloads, bends, attachment and gestures | `connect`, `removeLink`, `LinkStyle`, `setLinkData`, joint commands, alignment policies, ports and link callbacks |
| F28–F29. Initialization and custom behavior | Build the initial graph in `initState`. Compose application commands with `batch` or an editing transaction. |
| F30–F32. Additional canvas, node and link elements | `backgroundBuilder`, `foregroundBuilder`, `componentOverlayBuilder`, `componentUnderlayBuilder`, `linkWidgetBuilder` |
