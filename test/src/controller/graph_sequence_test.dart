import 'dart:math';

import 'package:diagram_editor/diagram_editor.dart';
import 'package:flutter_test/flutter_test.dart';

void checkGraph(DiagramController<void, void> graph) {
  final ids = graph.components.keys.toSet();
  for (final n in graph.components.values) {
    final parent = n.parentId;
    if (parent != null) {
      expect(graph.getComponent(parent).childrenIds, contains(n.id));
    }
    expect(n.childrenIds.toSet().length, n.childrenIds.length);
    final ancestors = {n.id};
    var cursor = parent;
    while (cursor != null) {
      expect(ancestors.add(cursor), isTrue);
      cursor = graph.getComponent(cursor).parentId;
    }
    for (final child in n.childrenIds) {
      expect(graph.getComponent(child).parentId, n.id);
    }
    for (final c in n.connections) {
      final l = graph.getLink(c.linkId);
      final outgoing = c is OutgoingConnection;
      expect(n.id, outgoing ? l.sourceComponentId : l.targetComponentId);
      expect(
        c.otherComponentId,
        outgoing ? l.targetComponentId : l.sourceComponentId,
      );
    }
  }
  for (final edge in graph.links.values) {
    expect(ids, containsAll({edge.sourceComponentId, edge.targetComponentId}));
    expect(
      graph
          .getComponent(edge.sourceComponentId)
          .connections
          .whereType<OutgoingConnection>()
          .where((c) => c.linkId == edge.id),
      hasLength(1),
    );
    expect(
      graph
          .getComponent(edge.targetComponentId)
          .connections
          .whereType<IncomingConnection>()
          .where((c) => c.linkId == edge.id),
      hasLength(1),
    );
    expect(edge.linkPoints.every((p) => p.isFinite), isTrue);
  }
  final sorted = graph.componentsSorted.map((n) => n.zOrder).toList();
  expect(sorted, orderedEquals([...sorted]..sort()));
}

void main() {
  for (final seed in [7, 32, 481, 12345]) {
    test('graph invariants hold across 180 edits, seed $seed', () {
      final rng = Random(seed);
      final graph = DiagramController<void, void>();
      final view = DiagramController.viewOf(graph);
      final editing = DiagramEditing(graph, historyLimit: 8);
      var sequence = 0;
      void add() => graph.addComponent(
        ComponentData(
          id: 'n${sequence++}',
          position: Offset(rng.nextDouble() * 500, rng.nextDouble() * 350),
        ),
      );
      for (var i = 0; i < 8; i++) {
        add();
      }
      for (var i = 0; i < 180; i++) {
        final nodes = graph.components.keys.toList();
        if (nodes.isEmpty) {
          add();
          continue;
        }
        final a = nodes[rng.nextInt(nodes.length)];
        final b = nodes[rng.nextInt(nodes.length)];
        switch (rng.nextInt(13)) {
          case 0:
            add();
          case 1:
            graph.connect(sourceComponentId: a, targetComponentId: b);
          case 2:
            graph.moveComponentsWithChildren([a, b], const Offset(-3.2, 4.7));
          case 3:
            graph.bringToFrontWithChildren(a);
          case 4:
            graph.removeComponent(a);
          case 5:
            if (a != b &&
                graph.getComponent(a).parentId == null &&
                graph.getComponent(b).parentId == null) {
              graph.setComponentParent(a, b);
            }
          case 6:
            graph.removeComponentParent(a);
          case 7:
            editing.undo();
          case 8:
            editing.redo();
          case 9:
            editing
              ..select(a)
              ..copySelection()
              ..paste();
          case 10:
            if (graph.links.isNotEmpty) {
              graph.removeLink(graph.links.keys.first);
            }
          case 11:
            graph.deserialize(
              graph.serialize(),
              mode: DiagramImportMode.replace,
            );
          case 12:
            view.panCanvas(const Offset(2, 7));
        }
        checkGraph(graph);
        expect(view.components.length, graph.components.length);
        expect(graph.canvasPosition, Offset.zero);
        expect(editing.selectedIds.every(graph.componentExists), isTrue);
      }
      final fresh = DiagramController<void, void>()
        ..deserialize(graph.serialize());
      checkGraph(fresh);
      expect(fresh.components.keys, graph.components.keys);
      expect(fresh.links.keys, graph.links.keys);
      fresh.dispose();
      editing.dispose();
      view.dispose();
      graph.dispose();
    });
  }
}
