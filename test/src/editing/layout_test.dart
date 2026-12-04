import 'package:diagram_editor/diagram_editor.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'layered layout places connected groups apart and preserves child offsets',
    () {
      final c = DiagramController<void, void>()
        ..addComponent(ComponentData(id: 'source', size: const Size(100, 50)))
        ..addComponent(ComponentData(id: 'port', position: const Offset(5, 5)))
        ..addComponent(
          ComponentData(id: 'destination', position: const Offset(0, 200)),
        )
        ..setComponentParent('port', 'source')
        ..connect(sourceComponentId: 'port', targetComponentId: 'destination')
        ..applyLayout(const LayeredDiagramLayout(columnGap: 60));
      expect(c.getComponent('destination').position.dx, 160);
      expect(
        c.getComponent('port').position - c.getComponent('source').position,
        const Offset(5, 5),
      );
      c.dispose();
    },
  );
}
