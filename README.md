# diagram_editor

Build interactive diagram editors with Flutter widgets as nodes. Connect nodes or named ports, edit link bends, and share a typed document between independent views. The package works offline and lets the host application own storage, UI and connection rules.

[Try the gallery](https://arokip.github.io/fdl_demo_app/) · [Gallery source](https://github.com/Arokip/fdl_demo_app) · [Published API reference](https://pub.dev/documentation/diagram_editor/latest/) · [Migration guide](MIGRATION.md) · [Extending the editor](doc/design.md)

<img src="https://raw.githubusercontent.com/Arokip/flutter_diagram_editor/master/doc/images/workflow.png" alt="Publication workflow with six stages, edge-centered ports and editable curved connections" width="900">

## Run the included example

From a checkout of this repository, run the workflow with Flutter 3.41.9 or later.

```sh
cd example
flutter pub get
flutter run -d chrome
```

Tap empty space to add a step. Drag a right port onto a left port to connect two steps. Select a step to delete it, then use Undo. Save takes a JSON snapshot in memory for the current session. [Example source](example/lib/main.dart) · [Twelve live examples](https://arokip.github.io/fdl_demo_app/)

## Start with two nodes

For an application using the published 2.x API, run `flutter pub add 'diagram_editor:^2.0.0'`. Place the editor inside a bounded widget such as a Scaffold body, Expanded or SizedBox. Create the controller in State so the diagram survives parent rebuilds.

```dart
import 'package:diagram_editor/diagram_editor.dart';
import 'package:flutter/widgets.dart';

class Flow extends StatefulWidget {
  const Flow({super.key});

  @override
  State<Flow> createState() => _FlowState();
}

class _FlowState extends State<Flow> {
  final diagram = DiagramController<void, void>();

  @override
  void initState() {
    super.initState();
    diagram
      ..addComponent(ComponentData(id: 'Input', position: const Offset(24, 40)))
      ..addComponent(ComponentData(id: 'Output', position: const Offset(200, 120)))
      ..connect(sourceComponentId: 'Input', targetComponentId: 'Output');
  }

  @override
  Widget build(BuildContext context) => DiagramEditor<void, void>(
    controller: diagram,
    componentBuilder: (_, node) => ColoredBox(
      color: const Color(0xffc7eddc),
      child: Center(child: Text(node.id)),
    ),
  );

  @override
  void dispose() {
    diagram.dispose();
    super.dispose();
  }
}
```

Drag a node, pan empty space, pinch or scroll to zoom. Long-press a link and drag to add a bend. Custom node gestures can override built-in dragging. A node body can contain text fields, controls or custom painting.

## Choose the features your application needs

| Use case | Public entry point |
| --- | --- |
| Typed application data | `DiagramController<C, L>`, `ComponentData<C>`, `LinkData<L>`, `setComponentData`, `setLinkData` |
| Connection rules | Named `ports`, `connectionValidator`, `canConnect`, explicit edge IDs |
| Shape-aware edges | `LinkAttachment` or a custom endpoint aligner, `LinkStyle`, direct, orthogonal or smooth routing, editable joints |
| Containers | `setComponentParent`, `moveComponentWithChildren`, `removeComponentWithChildren`, z-order controls |
| Selection and history | Pass a `DiagramEditing(controller)` to `DiagramEditor(editing: ...)`. Use its selected IDs to style nodes. |
| Keyboard editing | Wrap the editor in `DiagramShortcuts(editing: ..., child: ...)` for delete, select all, arrows, local copy/paste and undo/redo. |
| Alignment | `DiagramSnap.snapPosition` returns the snapped origin and optional guide coordinates for a custom drag tool. |
| Automatic arrangement | `controller.applyLayout(const LayeredDiagramLayout())`, or implement `DiagramLayout` for a domain layout. |
| Overview | Supply the editor's size to `DiagramMinimap`. Use `DiagramController.viewOf(main)` for a second fully interactive editor with an independent camera. |
| Layers and overlays | Background, foreground, node overlays/underlays, edge widgets and configurable link stacking |
| Persistence | `serialize`, `deserialize`, `JsonCodec<T>` and `documentChanges` for autosave |
| Large diagrams | Batch setup with `controller.batch`. Enable `cullOffscreen` for sparse scenes after profiling. |

### Connect named ports

Ports use alignment coordinates relative to the node bounds. Edges retain the port ID across moves, resizes and JSON round trips. Applications can use node data to implement directional or type-specific rules.

```dart
final diagram = DiagramController<void, void>(
  connectionValidator: (source, output, target, input) =>
      source.id != target.id && output == 'out' && input == 'in',
);
diagram
  ..addComponent(ComponentData(id: 'read', ports: const {'out': Alignment.centerRight}))
  ..addComponent(ComponentData(
    id: 'write', position: const Offset(220, 0),
    ports: const {'in': Alignment.centerLeft},
  ))
  ..connect(
    id: 'pipeline-1', sourceComponentId: 'read', sourcePort: 'out',
    targetComponentId: 'write', targetPort: 'in', routing: LinkRouting.orthogonal,
  );
```

Set `showPorts: true` to display standard handles. For a custom widget, use `portBuilder`. A `DiagramPortHandle` inside that builder inherits its node, port name and controller. The glyph scales with its node throughout zoom. Use `canStart` and `canAccept` to distinguish inputs from outputs. [Port positioning and touch targets](doc/ports.md)

Choose `LinkRouting.direct` for straight segments, `LinkRouting.orthogonal` for right angles, or `LinkRouting.smooth` for a curve through editable waypoints. Set `cornerRadius` to round a bend, `arrowType` for the target marker and `backArrowType` for the source. Position a label with `link.pointAt(0.5)`. [Connector styling and editing](doc/connectors.md)

### Save, restore and observe changes

Define a codec for each non-null payload type you want to save. Keep the resulting JSON in your own file, database or API. The library stores nodes, links and their data. Each view manages its own camera.

```dart
final diagram = DiagramController<String, void>(
  componentDataCodec: JsonCodec<String>(
    encode: (label) => {'label': label},
    decode: (json) => json['label'] as String,
  ),
);
diagram.addComponent(ComponentData(id: 'task', data: 'Review'));
final json = diagram.serialize();
diagram.deserialize(json, mode: DiagramImportMode.replace);
```

Use `documentChanges.addListener` for document edits and remove the listener when finished. `batch` coalesces synchronous operations into one notification. Replacement loads validate the incoming graph before exchanging it with the current one. Merge mode accepts a self-contained diagram with disjoint IDs.

### Coordinates, views and history

Positions, sizes, port geometry and saved bend points use diagram coordinates. Convert an editor-local pointer position with `viewportToDiagram`, or project a point with `diagramToViewport`. The convenience delta methods `moveComponent` and `moveSelection` accept viewport pixels. Use `setComponentPosition` to supply an absolute diagram position. Use `fitToDiagram` with the actual viewport size.

`DiagramEditing` provides bounded snapshot history and a local diagram clipboard. Supply codecs for persistent payloads. Wrap a multi-step command in `editing.transaction(...)` and use `beginTransaction/endTransaction` to group a custom drag. For selection alone choose `historyLimit: 0`. Use one editing instance for the main editing surface. Dispose editing instances and views you own.

When culling is enabled, offscreen nodes can leave the widget tree. Keep form values in document data or an application-owned model if they should survive unmounting. Use the gallery benchmark on the target device to compare your node widgets and graph density. Benchmark release or profile builds.

## Examples to explore

| Example | Try this |
| --- | --- |
| [Workflow](https://arokip.github.io/fdl_demo_app/#/workflow) | Edit the prepared publication workflow, drag a port to connect two stages and change the connector style. |
| [Audio patch bay](https://arokip.github.io/fdl_demo_app/#/patch-bay) | Follow the audio channels and change the mix. |
| [Data lineage](https://arokip.github.io/fdl_demo_app/#/lineage) | Select a dataset and inspect its upstream dependencies. |
| [State machine](https://arokip.github.io/fdl_demo_app/#/state-machine) | Advance the current state and follow the active transition. |
| [Document exchange](https://arokip.github.io/fdl_demo_app/#/documents) | Import a legacy file, inspect the resulting graph and save it again. |
| [Frame benchmark](https://arokip.github.io/fdl_demo_app/#/benchmark) | Pan, zoom and move a node with 1,000 nodes and 975 links. |

For coordinate conventions, command grouping and autosave, see the [integration guide](doc/integration.md).

## Develop and publish

The package requires Flutter 3.41.9 or later and Dart 3.11 or later. Run `flutter pub get`, `flutter analyze`, `flutter test`, and `flutter pub publish --dry-run` from the package root. From `example/`, run `flutter test` and `flutter build web --release` to verify the app distributed with the package. The [gallery repository](https://github.com/Arokip/fdl_demo_app) contains the platform projects for testing on a phone, desktop or browser. Maintainers can publish the verified package with `flutter pub publish`.

CI also compiles the documentation snippets with `dart run tool/check_docs.dart` and runs the [pub.dev package analyzer](https://pub.dev/packages/pana). Install the WebP command-line tools (`webp` on Ubuntu or Homebrew) so the analyzer can process the gallery screenshots. To reproduce the score with the same analyzer, run `dart pub global activate pana 0.23.19` followed by `dart pub global run pana:pana --exit-code-threshold 0 .` using the Flutter SDK from the latest CI job. The public score updates after publication.

Licensed under the [MIT license](LICENSE).
