import 'package:diagram_editor/diagram_editor.dart';
// Material is bundled with the minimum supported Flutter SDK.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  DiagramController<void, String> graph() =>
      DiagramController<void, String>(
          connectionValidator: (_, source, _, target) =>
              source == 'out' && target == 'in',
        )
        ..addComponent(
          ComponentData(id: 'a', ports: const {'out': Alignment.centerRight}),
        )
        ..addComponent(
          ComponentData(
            id: 'b',
            position: const Offset(250, 0),
            ports: const {
              'in': Alignment.centerLeft,
              'no': Alignment.centerRight,
            },
          ),
        );

  testWidgets('port drags inside nodes connect only valid named ports', (
    tester,
  ) async {
    final c = graph();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DiagramEditor(
            controller: c,
            componentBuilder: (_, node) => Stack(
              children: [
                for (final entry in node.ports.entries)
                  Align(
                    alignment: entry.value,
                    child: DiagramPortHandle<void, String>(
                      controller: c,
                      componentId: node.id,
                      port: entry.key,
                      canStart: node.id == 'a',
                      routing: LinkRouting.orthogonal,
                      data: 'flow',
                      child: SizedBox(
                        key: ValueKey(entry.key),
                        width: 30,
                        height: 30,
                        child: const ColoredBox(color: Colors.blue),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    Future<void> connectTo(String port) async {
      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey('out'))),
      );
      await gesture.moveBy(const Offset(35, 0));
      await tester.pump();
      await gesture.moveTo(tester.getCenter(find.byKey(ValueKey(port))));
      await tester.pump();
      await gesture.up();
      await tester.pump();
    }

    await connectTo('no');
    expect(c.links, isEmpty);
    await connectTo('in');
    final edge = c.links.values.single;
    expect(
      (
        edge.sourceComponentId,
        edge.sourcePort,
        edge.targetComponentId,
        edge.targetPort,
      ),
      ('a', 'out', 'b', 'in'),
    );
    expect(edge.routing, LinkRouting.orthogonal);
    expect(edge.data, 'flow');
    expect(c.getComponent('a').position, Offset.zero);
  });

  testWidgets('matching port IDs connect across shared views only', (
    tester,
  ) async {
    final c = graph();
    final foreign = graph();
    final shared = DiagramController<void, String>.viewOf(c);
    Widget handle(
      DiagramController<void, String> view,
      String name, {
      bool source = false,
    }) => DiagramPortHandle(
      controller: view,
      componentId: source ? 'a' : 'b',
      port: source ? 'out' : 'in',
      child: SizedBox(
        key: ValueKey(name),
        width: 60,
        height: 60,
        child: const ColoredBox(color: Colors.black),
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Row(
          children: [
            handle(c, 'source', source: true),
            handle(foreign, 'foreign'),
            handle(shared, 'shared'),
          ],
        ),
      ),
    );
    final start = tester.getCenter(find.byKey(const ValueKey('source')));
    for (final key in ['foreign', 'shared']) {
      final target = tester.getCenter(find.byKey(ValueKey(key)));
      await tester.dragFrom(start, target - start);
      await tester.pump();
      expect(foreign.links, isEmpty);
      expect(c.links.length, key == 'foreign' ? 0 : 1);
    }
  });
}
