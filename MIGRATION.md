# Migrating to diagram_editor 2.0

## Start with saved data

Back up a representative saved diagram and configure codecs for your application payloads. Load the original into a fresh controller, inspect node and edge IDs, ports, parent relationships, custom payloads, styles and bends, then save the result under a new key. Reopen that copy before switching your application to the new storage key. New saves include `schema_version: 2`.

```dart
final document = DiagramController<void, void>();
document.deserialize(oldJson, mode: DiagramImportMode.replace);
final migratedJson = document.serialize();
document.dispose();
```

Use the actual generic types and codecs when old files contain application data. The importer accepts the built-in graph formats produced by 1.0 and 0.2.3. It reads legacy numeric style enums and derives connection indexes from the edges. Custom encodings and application-specific payload changes belong in your codecs. Old child-node ports can continue to be ordinary child nodes. Convert them to named ports only when your application can identify their semantics.

A failed replacement preserves the previous document. Handle `FormatException` to show an import error. Merge mode requires disjoint node and link IDs. Choose replacement explicitly when reopening a file. Avoid clearing the active controller before loading. If connection rules have changed since saving, you can reopen previously accepted edges with `validateConnections: false`. Port references, endpoints and hierarchy still undergo validation.

## From 1.x

| Previously | In 2.0 |
| --- | --- |
| Manual move callbacks for every node | Default node drag or supply your own component scale callbacks. Pass `DiagramEditing` for selection and history. |
| Call `updateLinks` after changing the size or bounds | Use `setComponentSize`, `resizeComponent` or `setComponentPosition`. Connected endpoints update with the node. |
| Mutate payload fields then call a redraw method | Replace typed data with `setComponentData` or `setLinkData`. Use `setLinkStyle` to restyle an existing edge. |
| Mutate node, parent and link lists directly | Use controller operations for relationships, ordering and joints. Read-only graph views protect the indexes. |
| Use `updateCanvas` to commit a programmatic pan | Viewport setters notify automatically. Use `fitToDiagram` and explicit coordinate converters. |
| Observe the controller for autosave | Listen to `documentChanges` to include node/edge edits and exclude camera movement. |
| Reuse one controller as a second independent viewport | Create `DiagramController.viewOf(main)` and dispose it with the secondary view. |
| Generate your own edge-ID mapping | Pass `id:` to `connect` for stable backend IDs. |
| Reuse implicit overwrites to update existing records | Use an update operation or replace the entire document. Duplicate IDs in a merge are errors. |

## From 0.2.x

1. Replace the editor context and policy mixins with a controller owned by widget State. Supply the controller and a component builder to the editor. Move initialization into `initState`.
2. Replace reader/writer chains with direct calls. For example, `canvasWriter.model.addComponent(...)` becomes `diagram.addComponent(...)`, and `connectTwoComponents` becomes `diagram.connect(...)`.
3. Supply custom widget bodies through `componentBuilder`. Move optional link and canvas behavior to individual callbacks. Use `linkEndpointAligner` on the controller to supply a shape strategy.
4. Type application payloads with `<C, L>`. Provide a codec for each payload and apply the data migration above. Capture document edits with `documentChanges`.
5. Replace shared-model editor contexts with `DiagramController.viewOf` for minimaps or alternate views. Test mouse, touch and keyboard input independently, including interactive controls inside your nodes.

The [complete example](example/lib/main.dart) starts with two connected steps and lets you add, drag, select, undo, save and restore them. The [gallery](https://arokip.github.io/fdl_demo_app/) includes larger integrations.
