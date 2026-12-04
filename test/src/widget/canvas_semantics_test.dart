import 'dart:ui' show SemanticsAction, SemanticsHitTestBehavior;

import 'package:diagram_editor/diagram_editor.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'canvas-sized semantics targets let pointer hits reach the graph',
    (tester) async {
      final diagram = DiagramController<void, void>()
        ..addComponent(ComponentData(id: 'a', size: const Size(40, 40)))
        ..addComponent(
          ComponentData(
            id: 'b',
            position: const Offset(200, 0),
            size: const Size(40, 40),
          ),
        )
        ..connect(id: 'edge', sourceComponentId: 'a', targetComponentId: 'b')
        ..insertLinkJoint('edge', const Offset(100, 40), 1)
        ..showLinkJoints('edge');
      final activations = <String>[];
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: DiagramEditor(
            controller: diagram,
            onCanvasTap: () => activations.add('canvas'),
            onComponentTap: activations.add,
            onLinkTap: activations.add,
            onLinkJointTap: (i, _) => activations.add('joint $i'),
            componentBuilder: (_, node) => Text(node.id),
          ),
        ),
      );

      final taps = find.semantics.byAction(SemanticsAction.tap).evaluate();
      for (final node in taps) {
        if (node.rect.size == tester.getSize(find.byType(Directionality))) {
          expect(
            node.hitTestBehavior,
            kIsWeb
                ? SemanticsHitTestBehavior.transparent
                : SemanticsHitTestBehavior.defer,
          );
        }
        node.owner!.performAction(node.id, SemanticsAction.tap);
      }
      expect(
        activations,
        unorderedEquals(['a', 'b', 'edge', 'joint 1', 'canvas']),
      );

      await tester.pumpWidget(const SizedBox.shrink());
      diagram.dispose();
    },
  );
}
