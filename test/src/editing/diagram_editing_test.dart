import 'package:diagram_editor/diagram_editor.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('undo a move after changing data used by a connection rule', () {
    final c =
        DiagramController<String, void>(
            connectionValidator: (s, _, t, _) => s.data == 'enabled',
            componentDataCodec: JsonCodec(
              encode: (x) => {'v': x},
              decode: (x) => x['v'] as String,
            ),
          )
          ..addComponent(ComponentData(id: 'a', data: 'enabled'))
          ..addComponent(ComponentData(id: 'b'))
          ..connect(sourceComponentId: 'a', targetComponentId: 'b');
    final e = DiagramEditing(c);
    c
      ..setComponentData('a', 'disabled')
      ..setComponentPosition('b', const Offset(100, 50));
    e.undo();
    expect(c.getComponent('b').position, Offset.zero);
    expect(c.links, hasLength(1));
    expect(
      () => c.deserialize(c.serialize(), mode: DiagramImportMode.replace),
      throwsFormatException,
    );
    e.dispose();
    c.dispose();
  });

  test(
    'a drag and its descendants undo together without moving the camera',
    () {
      final c = DiagramController<void, void>()
        ..addComponent(ComponentData(id: 'a'))
        ..addComponent(ComponentData(id: 'b', position: const Offset(120, 0)))
        ..setComponentParent('b', 'a');
      final e = DiagramEditing(c)
        ..selectAll()
        ..beginTransaction()
        ..moveSelection(const Offset(10, 0))
        ..moveSelection(const Offset(20, 0))
        ..endTransaction();
      expect(c.getComponent('b').position, const Offset(150, 0));
      c.panCanvas(const Offset(4, 5));
      e.undo();
      expect(c.getComponent('b').position, const Offset(120, 0));
      expect(c.canvasPosition, const Offset(4, 5));
      expect(e.canUndo, isFalse);
      e.redo();
      expect(c.getComponent('a').position, const Offset(30, 0));
      e.dispose();
      c.dispose();
    },
  );

  test('pasting a selected group preserves internal links and remaps IDs', () {
    final c = DiagramController<void, void>()
      ..addComponent(ComponentData(id: 'a'))
      ..addComponent(ComponentData(id: 'b', position: const Offset(150, 0)))
      ..addComponent(
        ComponentData(id: 'external', position: const Offset(500, 0)),
      )
      ..setComponentParent('b', 'a')
      ..connect(sourceComponentId: 'a', targetComponentId: 'b')
      ..connect(sourceComponentId: 'a', targetComponentId: 'external');
    final e = DiagramEditing(c)
      ..select('a')
      ..copySelection()
      ..paste();
    expect(c.components.length, 5);
    expect(c.links.length, 3);
    final copiedChild = c.components.values.singleWhere(
      (n) => n.position == const Offset(174, 24),
    );
    expect(copiedChild.parentId, isNot('a'));
    expect(
      c.getComponent(copiedChild.parentId!).childrenIds,
      contains(copiedChild.id),
    );
    e.undo();
    expect(c.components.length, 3);
    expect(c.links.length, 2);
    e.dispose();
    c.dispose();
  });

  test('alignment tolerance has a fixed viewport size', () {
    const snap = DiagramSnap(gridSize: 0, tolerance: 4);
    final result = snap.snapPosition(
      const Offset(98.5, 72),
      size: const Size(10, 10),
      neighbors: [const Rect.fromLTWH(100, 0, 20, 20)],
      scale: 2,
    );
    expect(result.position, const Offset(100, 72));
    expect(result.guideX, 100);
    expect(result.guideY, isNull);
  });
}
