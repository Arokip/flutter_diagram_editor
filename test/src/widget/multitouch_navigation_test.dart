import 'package:diagram_editor/diagram_editor.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const cases = {
    'two separate cards': (Offset(125, 125), Offset(375, 125)),
    'the same card': (Offset(115, 115), Offset(175, 115)),
    'a card and blank canvas': (Offset(125, 125), Offset(325, 225)),
    'the middle of a wire': (Offset(210, 140), Offset(265, 140)),
    'two interactive ports': (Offset(180, 140), Offset(345, 140)),
  };

  for (final entry in cases.entries) {
    testWidgets('a two-finger pinch navigates over ${entry.key}', (
      tester,
    ) async {
      final graph = DiagramController<void, void>()
        ..addComponent(
          ComponentData(
            id: 'a',
            position: const Offset(100, 100),
            ports: const {'out': Alignment.centerRight},
          ),
        )
        ..addComponent(
          ComponentData(
            id: 'b',
            position: const Offset(345, 100),
            ports: const {'in': Alignment.centerLeft},
          ),
        )
        ..connect(
          sourceComponentId: 'a',
          sourcePort: 'out',
          targetComponentId: 'b',
          targetPort: 'in',
        );
      final editing = DiagramEditing(graph);
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: DiagramEditor(
            controller: graph,
            editing: editing,
            showPorts: true,
            componentBuilder: (_, _) => const SizedBox.expand(),
          ),
        ),
      );
      final before = graph.serialize();
      final (a, b) = entry.value;
      final center = (a + b) / 2;
      final one = await tester.startGesture(a);
      final two = await tester.startGesture(b);
      for (var step = 1; step <= 8; step++) {
        await one.moveTo(a + (a - center) * (step / 8));
        await two.moveTo(b + (b - center) * (step / 8));
        await tester.pump();
      }
      expect(graph.transformScale, closeTo(2, 1e-6));
      await two.up();
      await one.up();
      await tester.pump();
      expect(graph.canvasScale, closeTo(2, 1e-6));
      expect(
        (graph.diagramToViewport(center) - center).distance,
        lessThan(.01),
      );
      expect(graph.serialize(), before);
      expect(editing.selectedIds, isEmpty);
      expect(editing.canUndo, isFalse);
      await tester.pumpWidget(const SizedBox());
      editing.dispose();
      graph.dispose();
    });
  }
  testWidgets('cancelling a pinch releases the camera for the next node drag', (
    tester,
  ) async {
    final diagram = DiagramController<void, void>()
      ..addComponent(ComponentData(id: 'a', position: const Offset(100, 100)));
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: DiagramEditor(
          controller: diagram,
          componentBuilder: (_, _) => const SizedBox.expand(),
        ),
      ),
    );
    final first = await tester.startGesture(const Offset(110, 125));
    final second = await tester.startGesture(const Offset(164, 125));
    await first.moveBy(const Offset(-15, 0));
    await second.moveBy(const Offset(15, 0));
    final preview = diagram.transformScale;
    expect(preview, greaterThan(1));
    await first.cancel();
    await second.cancel();
    await tester.pump();
    expect(diagram.transformScale, 1);
    expect(diagram.canvasScale, closeTo(preview, .0001));
    final node = diagram.getComponent('a');
    final start = node.position;
    final drag = await tester.startGesture(
      diagram.diagramToViewport(start + const Offset(30, 30)),
    );
    await drag.moveBy(const Offset(35, 0));
    await drag.moveBy(const Offset(25, 0));
    await drag.up();
    await tester.pump();
    expect(node.position.dx, greaterThan(start.dx));
    expect(diagram.canvasScale, closeTo(preview, .0001));
    await tester.pumpWidget(const SizedBox());
    diagram.dispose();
  });

  testWidgets('an application can own a two-finger gesture inside a node', (
    tester,
  ) async {
    final diagram = DiagramController<void, void>()
      ..addComponent(ComponentData(id: 'a', position: const Offset(100, 100)));
    var customScale = 1.0;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: DiagramEditor(
          controller: diagram,
          enableDefaultPanZoom: false,
          componentBuilder: (_, _) => const SizedBox.expand(),
          onComponentScaleUpdate: (_, details) => customScale = details.scale,
        ),
      ),
    );
    final first = await tester.startGesture(const Offset(115, 125));
    final second = await tester.startGesture(const Offset(160, 125));
    for (var i = 0; i < 6; i++) {
      await first.moveBy(const Offset(-8, 0));
      await second.moveBy(const Offset(8, 0));
    }
    await first.up();
    await second.up();
    await tester.pump();
    expect(customScale, greaterThan(1));
    expect(diagram.canvasScale, 1);
    await tester.pumpWidget(const SizedBox());
    diagram.dispose();
  });
}
