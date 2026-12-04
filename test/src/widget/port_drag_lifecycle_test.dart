import 'package:diagram_editor/diagram_editor.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final removeHandle in [false, true]) {
    final change = removeHandle ? 'hiding' : 'disabling';
    testWidgets('$change the source cancels its pending connection', (
      tester,
    ) async {
      final graph = DiagramController<void, void>()
        ..addComponent(
          ComponentData(id: 'a', ports: const {'out': Alignment.centerRight}),
        )
        ..addComponent(
          ComponentData(
            id: 'b',
            position: const Offset(250, 0),
            ports: const {'in': Alignment.centerLeft},
          ),
        );

      Widget editor({required bool enabled}) => Directionality(
        textDirection: TextDirection.ltr,
        child: DiagramEditor<void, void>(
          controller: graph,
          componentBuilder: (_, _) => const SizedBox.expand(),
          portBuilder: (_, node, name) {
            if (node.id == 'a' && !enabled && removeHandle) return null;
            return DiagramPortHandle<void, void>(
              canStart: node.id == 'a' && enabled,
              builder: (_, state) => Text('${node.id}-${state.name}'),
            );
          },
        ),
      );
      await tester.pumpWidget(editor(enabled: true));
      final gesture = await tester.startGesture(const Offset(80, 40));
      await gesture.moveTo(const Offset(130, 40));
      await tester.pump();
      await gesture.moveTo(const Offset(250, 40));
      await tester.pump();
      expect(find.text('b-accepted'), findsOneWidget);
      await tester.pumpWidget(editor(enabled: false));
      await tester.pump();
      expect(find.text('b-accepted'), findsNothing);
      await tester.pumpWidget(editor(enabled: true));
      await gesture.up();
      await tester.pump();
      expect(graph.links, isEmpty);
      expect(find.text('a-dragging'), findsNothing);
      final preview = paints
        ..path(color: const Color(0xff3469a8).withValues(alpha: .8));
      expect(find.byKey(graph.canvasGlobalKey), isNot(preview));
    });
  }

  testWidgets('disabling a hovered target updates its acceptance state', (
    tester,
  ) async {
    final graph = DiagramController<void, void>()
      ..addComponent(
        ComponentData(id: 'a', ports: const {'out': Alignment.centerRight}),
      )
      ..addComponent(
        ComponentData(
          id: 'b',
          position: const Offset(250, 0),
          ports: const {'in': Alignment.centerLeft},
        ),
      );
    Widget editor({required bool allow}) => Directionality(
      textDirection: TextDirection.ltr,
      child: DiagramEditor<void, void>(
        controller: graph,
        componentBuilder: (_, _) => const SizedBox.expand(),
        portBuilder: (_, node, name) => DiagramPortHandle<void, void>(
          canAccept: allow,
          builder: (_, state) => Text('${node.id}-${state.name}'),
        ),
      ),
    );
    await tester.pumpWidget(editor(allow: true));
    final gesture = await tester.startGesture(const Offset(80, 40));
    await gesture.moveTo(const Offset(130, 40));
    await gesture.moveTo(const Offset(250, 40));
    await tester.pump();
    expect(find.text('b-accepted'), findsOneWidget);
    await tester.pumpWidget(editor(allow: false));
    expect(find.text('b-rejected'), findsOneWidget);
    await gesture.up();
    await tester.pump();
    expect(graph.links, isEmpty);
  });

  testWidgets('a held preview follows shared edits and viewport changes', (
    tester,
  ) async {
    final graph = DiagramController<void, void>()
      ..addComponent(
        ComponentData(id: 'a', ports: const {'out': Alignment.centerRight}),
      );
    final peer = DiagramController<void, void>.viewOf(graph);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: DiagramEditor<void, void>(
          controller: graph,
          componentBuilder: (_, _) => const SizedBox.expand(),
          showPorts: true,
        ),
      ),
    );
    const pointer = Offset(160, 90);
    final gesture = await tester.startGesture(const Offset(80, 40));
    await gesture.moveTo(const Offset(125, 70));
    await gesture.moveTo(pointer);
    await tester.pump();
    void expectPreview(Offset source) {
      expect(
        find.byKey(graph.canvasGlobalKey),
        paints..something((method, args) {
          if (method != #drawPath) {
            return false;
          }
          return (args[0] as Path).getBounds() ==
              Rect.fromPoints(source, pointer);
        }),
      );
    }

    expectPreview(const Offset(80, 40));
    peer.setComponentPosition('a', const Offset(20, 15));
    await tester.pump();
    expectPreview(const Offset(100, 55));
    graph.setViewport(position: const Offset(7, 9), scale: 2);
    await tester.pump();
    expectPreview(const Offset(207, 119));
    await gesture.cancel();
    await tester.pumpWidget(const SizedBox.shrink());
    peer.dispose();
    graph.dispose();
  });
}
