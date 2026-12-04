import 'dart:convert' as convert;

import 'package:diagram_editor/diagram_editor.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('copy only encodes the payloads in the selected subgraph', () {
    final c = DiagramController<String, void>()
      ..addComponent(ComponentData(id: 'selected'))
      ..addComponent(ComponentData(id: 'other', data: 'unserializable'));
    final edit = DiagramEditing(c, historyLimit: 0)..select('selected');
    final json = convert.jsonDecode(edit.copySelection()!) as Map;
    expect(((json['components'] as List).single as Map)['id'], 'selected');
    edit.paste();
    expect(c.components.length, 3);
    expect(edit.canUndo, isFalse);
    edit.dispose();
    c.dispose();
  });

  test('history eviction retains exactly the configured depth', () {
    final c = DiagramController<void, void>();
    final e = DiagramEditing(c, historyLimit: 2);
    for (final id in ['a', 'b', 'c']) {
      c.addComponent(ComponentData(id: id));
    }
    e
      ..undo()
      ..undo()
      ..undo();
    expect(c.components.keys, ['a']);
    e
      ..redo()
      ..redo()
      ..redo();
    expect(c.components.keys, ['a', 'b', 'c']);
    e.dispose();
    c.dispose();
  });

  test('a fresh edit after undo clears the redo branch', () {
    final c = DiagramController<void, void>();
    final e = DiagramEditing(c);
    c.addComponent(ComponentData(id: 'first'));
    e.undo();
    c.addComponent(ComponentData(id: 'second'));
    expect(e.canRedo, isFalse);
    e.dispose();
    c.dispose();
  });

  test('deleting selected nodes twice inside a command is idempotent', () {
    final c = DiagramController<void, void>()
      ..addComponent(ComponentData(id: 'x'));
    final e = DiagramEditing(c)..select('x');
    e
      ..transaction(() {
        e
          ..deleteSelection()
          ..deleteSelection();
      })
      ..undo();
    expect(c.components.keys, ['x']);
    expect(e.canUndo, isFalse);
    e.dispose();
    c.dispose();
  });

  test(
    'rectangle selection uses document coordinates in an independent view',
    () {
      final c = DiagramController<void, void>()
        ..addComponent(ComponentData(id: 'a', position: const Offset(10, 20)))
        ..addComponent(
          ComponentData(id: 'b', position: const Offset(500, 400)),
        );
      final v = DiagramController.viewOf(c)
        ..setViewport(position: const Offset(-400, 20), scale: 2);
      final e = DiagramEditing(v)
        ..selectInRect(const Rect.fromLTWH(0, 0, 50, 50));
      expect(e.selectedIds, {'a'});
      e.selectInRect(const Rect.fromLTWH(500, 400, 40, 40), additive: true);
      expect(e.selectedIds, {'a', 'b'});
      c.removeComponent('a');
      expect(e.selectedIds, {'b'});
      e.dispose();
      v.dispose();
      c.dispose();
    },
  );

  test('exception in grouped edits closes the history transaction', () {
    final c = DiagramController<void, void>();
    final e = DiagramEditing(c);
    expect(
      () => e.transaction(() {
        c.addComponent(ComponentData(id: 'x'));
        throw StateError('cancel command');
      }),
      throwsStateError,
    );
    expect(e.canUndo, isTrue);
    e.undo();
    expect(c.components, isEmpty);
    e.dispose();
    c.dispose();
  });

  test('a cut subtree pasted without its parent is a self-contained graph', () {
    final c = DiagramController<void, void>()
      ..addComponent(ComponentData(id: 'parent'))
      ..addComponent(ComponentData(id: 'child'))
      ..addComponent(ComponentData(id: 'leaf'))
      ..setComponentParent('child', 'parent')
      ..setComponentParent('leaf', 'child')
      ..connect(
        id: 'inside',
        sourceComponentId: 'child',
        targetComponentId: 'leaf',
      )
      ..connect(
        id: 'outside',
        sourceComponentId: 'parent',
        targetComponentId: 'leaf',
      );
    final e = DiagramEditing(c)..select('child');
    final subgraph = DiagramController<void, void>()
      ..deserialize(e.copySelection()!);
    expect(subgraph.components.keys, ['child', 'leaf']);
    expect(subgraph.getComponent('child').parentId, isNull);
    expect(subgraph.links.keys, ['inside']);
    subgraph.dispose();
    e.dispose();
    c.dispose();
  });
}
