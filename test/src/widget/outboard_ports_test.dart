import 'package:diagram_editor/diagram_editor.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  DiagramController<void, String> graph() =>
      DiagramController<void, String>(
          connectionValidator: (_, from, _, to) => from == 'out' && to == 'in',
        )
        ..addComponent(
          ComponentData(
            id: 'source',
            position: const Offset(80, 60),
            size: const Size(100, 80),
            ports: const {'out': Alignment.centerRight},
          ),
        )
        ..addComponent(
          ComponentData(
            id: 'target',
            position: const Offset(300, 70),
            size: const Size(100, 80),
            ports: const {
              'in': Alignment.centerLeft,
              'bad': Alignment.centerRight,
            },
          ),
        );

  Widget scene(
    DiagramController<void, String> c, {
    bool defaults = false,
    bool cull = false,
    DiagramPortBuilder<void>? ports,
  }) => Directionality(
    textDirection: TextDirection.ltr,
    child: DiagramEditor<void, String>(
      controller: c,
      showPorts: defaults,
      portBuilder: ports,
      cullOffscreen: cull,
      cullMargin: 0,
      portHitSize: 44,
      componentBuilder: (_, n) =>
          ColoredBox(key: ValueKey(n.id), color: const Color(0xffcccccc)),
    ),
  );

  test('fit keeps unconnected exterior anchors within the padded viewport', () {
    final c = DiagramController<void, void>()
      ..addComponent(
        ComponentData(
          id: 'node',
          size: const Size(100, 50),
          ports: const {'far': Alignment(3, 0)},
        ),
      )
      ..fitToDiagram(const Size(230, 150), padding: 15);
    expect(c.diagramToViewport(const Offset(200, 25)).dx, closeTo(215, 1e-8));
    expect(c.diagramToViewport(Offset.zero).dx, closeTo(15, 1e-8));
    c.dispose();
  });

  test(
    'changing a self-link target port preserves both named ends and history',
    () {
      final c = DiagramController<void, void>()
        ..addComponent(
          ComponentData(
            id: 'n',
            ports: const {'a': Alignment.topCenter, 'b': Alignment.centerLeft},
          ),
        )
        ..connect(
          id: 'loop',
          sourceComponentId: 'n',
          targetComponentId: 'n',
          sourcePort: 'a',
          targetPort: 'b',
        );
      final e = DiagramEditing(c);
      c.setComponentPorts('n', const {
        'a': Alignment.bottomCenter,
        'b': Alignment.centerRight,
      });
      expect(c.getLink('loop').linkPoints, [
        const Offset(40, 80),
        const Offset(80, 40),
      ]);
      expect(
        () => c.setComponentPorts('n', const {'a': Alignment.center}),
        throwsStateError,
      );
      e.undo();
      expect(c.getComponent('n').ports['b'], Alignment.centerLeft);
      expect(c.getLink('loop').linkPoints, [
        const Offset(40, 0),
        const Offset(0, 40),
      ]);
      e.redo();
      expect(c.getComponent('n').ports['a'], Alignment.bottomCenter);
      e.dispose();
      c.dispose();
    },
  );

  testWidgets('named handles are opt-in and accept an exterior touch drag', (
    tester,
  ) async {
    final c = graph();
    await tester.pumpWidget(scene(c));
    expect(find.byType(DiagramPortHandle<void, String>), findsNothing);
    await tester.pumpWidget(scene(c, defaults: true));
    expect(find.byType(DiagramPortHandle<void, String>), findsNWidgets(3));
    final g = await tester.startGesture(const Offset(198, 100));
    await g.moveBy(const Offset(28, 1));
    await tester.pump();
    await g.moveTo(const Offset(280, 110));
    await tester.pump();
    await g.up();
    await tester.pump();
    final edge = c.links.values.single;
    expect((edge.sourcePort, edge.targetPort), ('out', 'in'));
    expect(edge.linkPoints.first, const Offset(180, 100));
    expect(edge.linkPoints.last, const Offset(300, 110));
    expect(c.getComponent('source').position, const Offset(80, 60));
  });

  testWidgets(
    'port builder resolves bindings and exposes hover and drag states',
    (tester) async {
      final c = graph();
      await tester.pumpWidget(
        scene(
          c,
          ports: (_, node, name) => DiagramPortHandle<void, String>(
            canStart: name == 'out',
            data: 'typed',
            routing: LinkRouting.orthogonal,
            builder: (_, state) => Text('${node.id}-$name-${state.name}'),
          ),
        ),
      );
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: const Offset(10, 10));
      await mouse.moveTo(const Offset(180, 100));
      await tester.pump();
      expect(find.text('source-out-hovered'), findsOneWidget);
      await mouse.down(const Offset(180, 100));
      await mouse.moveTo(const Offset(220, 100));
      await tester.pump();
      expect(find.text('source-out-dragging'), findsOneWidget);
      await mouse.moveTo(const Offset(400, 110));
      await tester.pump();
      expect(find.text('target-bad-rejected'), findsOneWidget);
      await mouse.moveTo(const Offset(300, 110));
      await tester.pump();
      expect(find.text('target-in-accepted'), findsOneWidget);
      await mouse.up();
      await mouse.removePointer();
      await tester.pump();
      expect(c.links.values.single.data, 'typed');
      expect(c.links.values.single.routing, LinkRouting.orthogonal);
    },
  );

  testWidgets('fully exterior port survives culling, zoom, resize and pan', (
    tester,
  ) async {
    final c = graph()
      ..addComponent(
        ComponentData(
          id: 'offscreen',
          position: const Offset(-160, 30),
          size: const Size(100, 50),
          ports: const {'out': Alignment(3, 0)},
        ),
      );
    const key = ValueKey('offscreen.out');
    await tester.pumpWidget(
      scene(
        c,
        cull: true,
        ports: (_, node, port) {
          if (node.id != 'offscreen') return null;
          return const DiagramPortHandle<void, String>(key: key);
        },
      ),
    );
    expect(tester.getCenter(find.byKey(key)), const Offset(40, 55));
    expect(tester.getSize(find.byKey(key)), const Size(44, 44));
    c.setViewport(position: const Offset(15, 9), scale: 2);
    await tester.pump();
    expect(tester.getCenter(find.byKey(key)), const Offset(95, 119));
    expect(tester.getSize(find.byKey(key)), const Size(44, 44));
    c.setComponentSize('offscreen', const Size(110, 50));
    await tester.pump();
    expect(tester.getCenter(find.byKey(key)), const Offset(135, 119));
  });

  testWidgets('custom and built-in glyphs keep their scale through a pinch', (
    tester,
  ) async {
    final c = graph()
      ..connect(
        id: 'edge',
        sourceComponentId: 'source',
        sourcePort: 'out',
        targetComponentId: 'target',
        targetPort: 'in',
        routing: LinkRouting.smooth,
        linkStyle: const LinkStyle(arrowType: ArrowType.chevron),
      );
    const custom = ValueKey('custom-glyph');
    const control = ValueKey('built-in');
    await tester.pumpWidget(
      scene(
        c,
        ports: (_, node, name) {
          if (name == 'bad') return null;
          if (name == 'in') {
            return const DiagramPortHandle<void, String>(
              key: control,
              canStart: false,
            );
          }
          return const Center(
            child: SizedBox(key: custom, width: 18, height: 12),
          );
        },
      ),
    );
    final standard = find.descendant(
      of: find.byKey(control),
      matching: find.byWidgetPredicate(
        (w) => w is SizedBox && w.width == 14 && w.height == 14,
      ),
    );
    void check() {
      final card = tester.getRect(find.byKey(const ValueKey('source')));
      final target = tester.getRect(find.byKey(const ValueKey('target')));
      final scale = card.width / 100;
      final output = tester.getRect(find.byKey(custom));
      final input = tester.getRect(standard);
      expect(output.width, closeTo(18 * scale, 1e-6));
      expect(output.height, closeTo(12 * scale, 1e-6));
      expect(input.width, closeTo(14 * scale, 1e-6));
      expect((output.center - card.centerRight).distance, lessThan(1e-6));
      expect((input.center - target.centerLeft).distance, lessThan(1e-6));
      final tip =
          c.diagramToViewport(c.getLink('edge').pointAt(1)) * c.transformScale +
          c.transformPosition;
      expect((input.center - tip).distance, lessThan(1e-4));
    }

    check();
    final first = await tester.startGesture(const Offset(300, 360));
    final second = await tester.startGesture(const Offset(500, 360));
    await first.moveTo(const Offset(350, 360));
    await second.moveTo(const Offset(450, 360));
    await first.moveTo(const Offset(370, 360));
    await tester.pump();
    expect(c.transformScale, lessThan(.9));
    check();
    final before = tester.getRect(standard);
    await second.up();
    await first.up();
    await tester.pump();
    check();
    expect(
      (tester.getRect(standard).center - before.center).distance,
      lessThan(1e-6),
    );
    expect(tester.getRect(standard).width, closeTo(before.width, 1e-6));
    c.setViewport(position: Offset.zero, scale: 2);
    await tester.pump();
    check();
  });

  testWidgets('a zoomed-out port still has a generous transparent touch area', (
    tester,
  ) async {
    final c = graph()..setViewport(position: Offset.zero, scale: .5);
    await tester.pumpWidget(scene(c, defaults: true));
    final gesture = await tester.startGesture(const Offset(90, 32));
    await gesture.moveBy(const Offset(20, 0));
    await tester.pump();
    await gesture.moveTo(const Offset(150, 73));
    await tester.pump();
    await gesture.up();
    await tester.pump();
    expect(c.links.values.single.targetPort, 'in');
  });

  testWidgets(
    'a magnified exterior glyph remains visible at the viewport edge',
    (tester) async {
      final c = graph()
        ..addComponent(
          ComponentData(
            id: 'outside',
            size: const Size(40, 40),
            position: const Offset(-136, 20),
            ports: const {'out': Alignment(5, 0)},
          ),
        )
        ..setViewport(position: Offset.zero, scale: 2);
      const key = ValueKey('exterior-glyph');
      await tester.pumpWidget(
        scene(
          c,
          cull: true,
          ports: (_, node, name) => node.id == 'outside'
              ? const ColoredBox(key: key, color: Color(0xff223344))
              : null,
        ),
      );
      expect(find.byKey(key), findsOneWidget);
      expect(tester.getRect(find.byKey(key)).right, closeTo(12, 1e-6));
    },
  );

  testWidgets('idle input ring leaves the exact connection point transparent', (
    tester,
  ) async {
    final c = graph();
    const key = ValueKey('input-handle');
    await tester.pumpWidget(
      scene(
        c,
        ports: (_, node, name) => name == 'in'
            ? const DiagramPortHandle<void, String>(key: key, canStart: false)
            : null,
      ),
    );
    final ring =
        tester
                .widget<DecoratedBox>(
                  find.descendant(
                    of: find.byKey(key),
                    matching: find.byType(DecoratedBox),
                  ),
                )
                .decoration
            as BoxDecoration;
    expect(ring.border, isNotNull);
    expect(ring.color?.a ?? 0, 0);
    expect(ring.boxShadow ?? [], isEmpty);
  });

  testWidgets(
    'the arrowhead is painted inside an idle input ring at every zoom',
    (tester) async {
      final c = graph()
        ..connect(
          sourceComponentId: 'source',
          sourcePort: 'out',
          targetComponentId: 'target',
          targetPort: 'in',
          routing: LinkRouting.smooth,
          linkStyle: const LinkStyle(
            color: Color(0xffff0000),
            arrowType: ArrowType.chevron,
          ),
        );
      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: scene(
            c,
            ports: (_, node, name) =>
                DiagramPortHandle<void, String>(canStart: name == 'out'),
          ),
        ),
      );
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      for (final scale in [.5, 1.0, 2.0]) {
        // Keep the input centered in the image. Sample the red arrowhead just
        // inside its last three diagram units, well inside the ring's border.
        c.setViewport(
          position: const Offset(100, 100) - const Offset(300, 110) * scale,
          scale: scale,
        );
        await tester.pump();
        final rgba = await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 2);
          try {
            final data = (await image.toByteData())!;
            final x = ((100 - 3 * scale) * 2).floor();
            final offset = (200 * image.width + x) * 4;
            return [
              data.getUint8(offset),
              data.getUint8(offset + 1),
              data.getUint8(offset + 2),
            ];
          } finally {
            image.dispose();
          }
        });
        expect(
          rgba![0] - rgba[1],
          greaterThan(100),
          reason: 'at scale $scale, pixel was $rgba',
        );
      }
    },
  );

  testWidgets('existing edge endpoints yield hits to a new port drag', (
    tester,
  ) async {
    final c = graph()
      ..connect(
        sourceComponentId: 'source',
        sourcePort: 'out',
        targetComponentId: 'target',
        targetPort: 'in',
      );
    await tester.pumpWidget(scene(c, defaults: true));
    final g = await tester.startGesture(const Offset(181, 100));
    await g.moveBy(const Offset(30, 0));
    await tester.pump();
    await g.moveTo(const Offset(299, 110));
    await tester.pump();
    await g.up();
    await tester.pump();
    expect(c.links.length, 2);
  });
  testWidgets('replacing ports refreshes both views and existing endpoints', (
    tester,
  ) async {
    final c = graph()
      ..connect(
        id: 'edge',
        sourceComponentId: 'source',
        sourcePort: 'out',
        targetComponentId: 'target',
        targetPort: 'in',
      );
    final view = DiagramController<void, String>.viewOf(c);
    await tester.pumpWidget(
      scene(
        c,
        ports: (_, n, port) =>
            DiagramPortHandle<void, String>(key: ValueKey('${n.id}.$port')),
      ),
    );
    var changes = 0;
    c.documentChanges.addListener(() => changes++);
    view.setComponentPorts('source', const {
      'out': Alignment(1.4, 0),
      'second': Alignment.topCenter,
    });
    await tester.pump();
    expect(changes, 1);
    expect(
      tester.getCenter(find.byKey(const ValueKey('source.out'))),
      const Offset(200, 100),
    );
    expect(
      tester.getCenter(find.byKey(const ValueKey('source.second'))),
      const Offset(130, 60),
    );
    expect(c.getLink('edge').linkPoints.first, const Offset(200, 100));
    final json = c.serialize();
    expect(() => c.setComponentPorts('source', const {}), throwsStateError);
    expect(
      () => c.setComponentPorts('source', const {
        'out': Alignment.center,
        '': Alignment.center,
      }),
      throwsArgumentError,
    );
    expect(changes, 1);
    expect(c.serialize(), json);
    view.setComponentPorts('source', const {'out': Alignment(1.4, 0)});
    await tester.pump();
    expect(find.byKey(const ValueKey('source.second')), findsNothing);
    expect(c.getComponent('source').ports, {'out': const Alignment(1.4, 0)});
    view.dispose();
  });

  testWidgets(
    'cancelling a drag removes the preview and leaves the graph untouched',
    (tester) async {
      final c = graph();
      await tester.pumpWidget(scene(c, defaults: true));
      final g = await tester.startGesture(const Offset(198, 100));
      await g.moveBy(const Offset(48, 24));
      await tester.pump();
      final painted = paints
        ..path(color: const Color(0xff3469a8).withValues(alpha: .8));
      expect(find.byKey(c.canvasGlobalKey), painted);
      await g.cancel();
      await tester.pump();
      expect(find.byKey(c.canvasGlobalKey), isNot(painted));
      expect(c.links, isEmpty);
    },
  );

  testWidgets('drop ignores a source replaced with an identical ID mid-drag', (
    tester,
  ) async {
    final c = graph();
    await tester.pumpWidget(scene(c, defaults: true));
    final g = await tester.startGesture(const Offset(198, 100));
    await g.moveBy(const Offset(40, 0));
    await tester.pump();
    await g.moveTo(const Offset(290, 110));
    await tester.pump();
    c.batch(() {
      c
        ..removeComponent('source')
        ..addComponent(
          ComponentData(
            id: 'source',
            ports: const {'out': Alignment.centerRight},
          ),
        );
    });
    await tester.pump();
    await g.up();
    await tester.pump();
    expect(c.links, isEmpty);
  });

  testWidgets(
    'overlapping ports use the front node and respect reordered nodes',
    (tester) async {
      final c = graph()
        ..addComponent(
          ComponentData(
            id: 'front',
            position: const Offset(80, 60),
            size: const Size(100, 80),
            ports: const {'out': Alignment.centerRight},
          ),
        )
        ..bringToFront('front');
      await tester.pumpWidget(scene(c, defaults: true));
      Future<void> connect() async {
        final g = await tester.startGesture(const Offset(198, 100));
        await g.moveBy(const Offset(33, 0));
        await tester.pump();
        await g.moveTo(const Offset(285, 110));
        await tester.pump();
        await g.up();
        await tester.pump();
      }

      await connect();
      expect(c.links.values.single.sourceComponentId, 'front');
      c.bringToFront('source');
      await tester.pump();
      await connect();
      expect(c.links.values.last.sourceComponentId, 'source');
    },
  );
}
