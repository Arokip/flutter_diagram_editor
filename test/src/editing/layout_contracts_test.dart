import 'package:diagram_editor/diagram_editor.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const size = Size(70, 32);
  const layout = LayeredDiagramLayout(columnGap: 10, rowGap: 8);
  test('cycles and disconnected roots produce repeatable disjoint bounds', () {
    const sizes = {'a': size, 'b': size, 'c': size, 'd': size};
    const edges = {
      'a': {'b'},
      'b': {'c'},
      'c': {'a'},
    };
    final result = layout.arrange(sizes, edges);
    expect(result, layout.arrange(sizes, edges));
    expect(result.keys.toSet(), sizes.keys.toSet());
    for (final a in result.entries) {
      for (final b in result.entries.where((e) => e.key != a.key)) {
        expect((a.value & size).overlaps(b.value & size), isFalse);
      }
    }
  });
  test(
    'empty layers return no placements',
    () => expect(layout.arrange({}, {}), isEmpty),
  );
  test('unknown source in a standalone layout is a useful input error', () {
    expect(
      () => layout.arrange(
        {'a': size},
        {
          'missing': {'a'},
        },
      ),
      throwsArgumentError,
    );
  });
  test('unknown target in a standalone layout is a useful input error', () {
    expect(
      () => layout.arrange(
        {'a': size},
        {
          'a': {'missing'},
        },
      ),
      throwsArgumentError,
    );
  });
  test('invalid geometry cannot produce non-finite layout results', () {
    expect(() => layout.arrange({'a': Size.infinite}, {}), throwsArgumentError);
    expect(
      () => const LayeredDiagramLayout(
        origin: Offset.infinite,
      ).arrange({'a': size}, {}),
      throwsArgumentError,
    );
  });
  test(
    'laying out nested groups publishes one edit and preserves hierarchy',
    () {
      final g = DiagramController<void, void>();
      for (var i = 0; i < 200; i++) {
        g.addComponent(
          ComponentData(
            id: 'n$i',
            position: Offset(i.toDouble() + 12, i.toDouble() + 50),
            size: size,
          ),
        );
        if (i > 0) g.setComponentParent('n$i', 'n${i - 1}');
      }
      final e = DiagramEditing(g);
      var changes = 0;
      g.documentChanges.addListener(() => changes++);
      g.applyLayout(layout);
      expect(changes, 1);
      expect(g.getComponent('n199').position, const Offset(199, 199));
      expect(g.getComponent('n199').parentId, 'n198');
      e.undo();
      expect(g.getComponent('n0').position, const Offset(12, 50));
      e.dispose();
      g.dispose();
    },
  );
}
