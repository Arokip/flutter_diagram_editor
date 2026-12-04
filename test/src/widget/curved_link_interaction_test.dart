import 'package:diagram_editor/diagram_editor.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('a smooth connection can be reshaped and undone at zoom', (
    tester,
  ) async {
    final diagram = DiagramController<void, void>()
      ..addComponent(
        ComponentData(
          id: 'a',
          position: const Offset(20, 40),
          size: const Size(40, 40),
          ports: const {'p': Alignment.centerRight},
        ),
      )
      ..addComponent(
        ComponentData(
          id: 'b',
          position: const Offset(250, 160),
          size: const Size(40, 40),
          ports: const {'p': Alignment.centerLeft},
        ),
      )
      ..connect(
        id: 'l',
        sourceComponentId: 'a',
        targetComponentId: 'b',
        sourcePort: 'p',
        targetPort: 'p',
        routing: LinkRouting.smooth,
      )
      ..setViewport(position: const Offset(8, 12), scale: 1.6);
    final editing = DiagramEditing(diagram);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: DiagramEditor(
          controller: diagram,
          editing: editing,
          componentBuilder: (_, node) => const SizedBox.expand(),
        ),
      ),
    );
    final before = diagram.getLink('l').routedPoints;
    final start = diagram.diagramToViewport(diagram.getLink('l').pointAt(.3));
    final gesture = await tester.startGesture(start);
    await gesture.moveBy(const Offset(20, 0));
    await gesture.moveBy(const Offset(-15, 50));
    await tester.pump();
    await gesture.up();
    final edge = diagram.getLink('l');
    expect(edge.linkPoints, hasLength(3));
    expect(edge.routedPoints, contains(edge.linkPoints[1]));
    editing.undo();
    expect(diagram.getLink('l').routedPoints, before);
    await tester.pumpWidget(const SizedBox.shrink());
    editing.dispose();
    diagram.dispose();
  });

  testWidgets('culling retains a marker when both nodes are outside', (
    tester,
  ) async {
    final c = DiagramController<void, void>()
      ..addComponent(
        ComponentData(
          id: 'a',
          position: const Offset(20, -60),
          size: const Size(20, 20),
          ports: const {'p': Alignment.centerRight},
        ),
      )
      ..addComponent(
        ComponentData(
          id: 'b',
          position: const Offset(190, -60),
          size: const Size(20, 20),
          ports: const {'p': Alignment.centerLeft},
        ),
      )
      ..connect(
        id: 'e',
        sourceComponentId: 'a',
        targetComponentId: 'b',
        sourcePort: 'p',
        targetPort: 'p',
        linkStyle: const LinkStyle(
          arrowType: ArrowType.centerCircle,
          arrowSize: 65,
        ),
      );
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: DiagramEditor(
          controller: c,
          cullMargin: 0,
          cullOffscreen: true,
          componentBuilder: (_, n) => Text(n.id),
          linkWidgetBuilder: (_, l) => const Align(child: Text('overlay')),
        ),
      ),
    );
    expect(find.text('a'), findsNothing);
    expect(find.text('b'), findsNothing);
    expect(find.text('overlay'), findsOneWidget);
    c.setLinkStyle('e', const LinkStyle());
    await tester.pump();
    expect(find.text('overlay'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    c.dispose();
  });
}
