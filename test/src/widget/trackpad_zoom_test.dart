import 'package:diagram_editor/diagram_editor.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const pointer = Offset(160, 140);
  const localPointer = Offset(140, 110);

  Future<DiagramController<void, void>> mount(WidgetTester tester) async {
    final diagram = DiagramController<void, void>()
      ..addComponent(ComponentData(id: 'node', position: const Offset(100, 80)))
      ..setViewport(position: const Offset(12, 8), scale: 1.2);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Padding(
          padding: const EdgeInsets.only(left: 20, top: 30),
          child: DiagramEditor(
            controller: diagram,
            componentBuilder: (_, _) => const SizedBox.expand(),
          ),
        ),
      ),
    );
    return diagram;
  }

  testWidgets(
    'fractional trackpad wheel deltas compose and keep the focal point',
    (tester) async {
      final diagram = await mount(tester);
      final documentPoint = diagram.viewportToDiagram(localPointer);
      const start = 1.2;
      Future<void> scroll(double delta) async {
        tester.binding.handlePointerEvent(
          PointerScrollEvent(
            position: pointer,
            kind: PointerDeviceKind.trackpad,
            scrollDelta: Offset(0, delta),
          ),
        );
        await tester.pump();
        expect(
          (diagram.diagramToViewport(documentPoint) - localPointer).distance,
          lessThan(1e-8),
        );
      }

      await scroll(-.25);
      expect(diagram.canvasScale, inExclusiveRange(start, start + .005));
      for (var i = 0; i < 7; i++) {
        await scroll(-.25);
      }
      final gradual = diagram.canvasScale;
      await scroll(2);
      expect(diagram.canvasScale, closeTo(start, 1e-10));
      await scroll(-2);
      expect(diagram.canvasScale, closeTo(gradual, 1e-10));
      await scroll(-1000000000);
      expect(diagram.canvasScale, diagram.maxScale);
      await scroll(1000000000);
      expect(diagram.canvasScale, diagram.minScale);
    },
  );

  testWidgets('browser pinch scale signals zoom about the local pointer', (
    tester,
  ) async {
    final diagram = await mount(tester);
    final documentPoint = diagram.viewportToDiagram(localPointer);
    for (final (factor, expected) in [(1.025, 1.23), (2.0, 2.46), (.5, 1.23)]) {
      tester.binding.handlePointerEvent(
        PointerScaleEvent(
          position: pointer,
          kind: PointerDeviceKind.trackpad,
          scale: factor,
        ),
      );
      await tester.pump();
      expect(diagram.canvasScale, closeTo(expected, 1e-10));
      expect(
        (diagram.diagramToViewport(documentPoint) - localPointer).distance,
        lessThan(1e-8),
      );
    }
  });

  testWidgets('a zoom-aware node and its hit area update on the next frame', (
    tester,
  ) async {
    final diagram = DiagramController<void, void>()
      ..addComponent(ComponentData(id: 'n', position: const Offset(100, 80)));
    String? tapped;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: DiagramEditor(
          controller: diagram,
          componentBuilder: (_, _) => Text('zoom ${diagram.canvasScale}'),
          onComponentTap: (id) => tapped = id,
        ),
      ),
    );
    tester.binding.handlePointerEvent(
      const PointerScaleEvent(position: Offset(20, 20), scale: 2),
    );
    expect(diagram.canvasScale, 2);
    await tester.pump();
    expect(find.text('zoom 2.0'), findsOneWidget);
    await tester.tapAt(const Offset(270, 200));
    expect(tapped, 'n');
  });

  test('disabled, horizontal and invalid signals leave the camera still', () {
    final diagram = DiagramController<void, void>();
    final locked = DiagramController<void, void>(
      canvasConfig: const CanvasConfig(enableZoom: false),
    );
    for (final event in const [
      PointerScrollEvent(scrollDelta: Offset(35, 0)),
      PointerScrollEvent(scrollDelta: Offset(0, double.nan)),
      PointerScaleEvent(scale: double.nan),
      PointerScaleEvent(scale: 0),
    ]) {
      diagram.handleCanvasPointerSignal(event);
    }
    locked
      ..handleCanvasPointerSignal(
        const PointerScrollEvent(scrollDelta: Offset(0, -100)),
      )
      ..handleCanvasPointerSignal(const PointerScaleEvent(scale: 2));
    for (final controller in [diagram, locked]) {
      expect(controller.canvasScale, 1);
      expect(controller.canvasPosition, Offset.zero);
      controller.dispose();
    }
  });

  testWidgets('native trackpad pinch over a node leaves the node still', (
    tester,
  ) async {
    final diagram = await mount(tester);
    final start = diagram.getComponent('node').position;
    final gesture = await tester.createGesture(
      kind: PointerDeviceKind.trackpad,
    );
    await gesture.panZoomStart(pointer);
    await gesture.panZoomUpdate(pointer, pan: const Offset(8, 4), scale: 1.2);
    await tester.pump();
    await gesture.panZoomUpdate(pointer, pan: const Offset(16, 8), scale: 1.5);
    await tester.pump();
    await gesture.panZoomEnd();
    await tester.pump();
    expect(diagram.canvasScale, greaterThan(1.2));
    expect(diagram.getComponent('node').position, start);
  });
}
