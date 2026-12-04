import 'package:diagram_editor/diagram_editor.dart';
import 'package:flutter/gestures.dart' show PointerScrollEvent;
// Material is bundled with the minimum supported Flutter SDK.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget host(Widget child) => MaterialApp(home: Scaffold(body: child));

  DiagramController<void, void> scene() => DiagramController<void, void>()
    ..addComponent(ComponentData(id: 'a', position: const Offset(50, 50)))
    ..addComponent(ComponentData(id: 'b', position: const Offset(250, 50)));

  testWidgets('viewport setters immediately update a mounted editor', (
    tester,
  ) async {
    final c = scene();
    await tester.pumpWidget(
      host(
        DiagramEditor(
          controller: c,
          componentBuilder: (_, node) => Text(node.id),
        ),
      ),
    );
    c.setCanvasPosition(const Offset(10, 30));
    await tester.pump();
    expect(tester.getTopLeft(find.text('a')), const Offset(60, 80));
    c.zoomCanvas(2);
    await tester.pump();
    expect(tester.getTopLeft(find.text('a')), const Offset(110, 130));
    c.panCanvas(const Offset(5, -5));
    await tester.pump();
    expect(tester.getTopLeft(find.text('a')), const Offset(115, 125));
    c.canvasScale = 1;
    await tester.pump();
    expect(tester.getTopLeft(find.text('a')), const Offset(65, 75));
  });

  test('viewport and gesture commits publish one coherent local change', () {
    final c = scene();
    final events = <(Offset, double)>[];
    var documents = 0;
    c.documentChanges.addListener(() => documents++);
    c
      ..addListener(() => events.add((c.canvasPosition, c.canvasScale)))
      ..setViewport(position: const Offset(10, 5), scale: 2);
    expect(events, [(const Offset(10, 5), 2)]);
    c.setViewport(position: const Offset(10, 5), scale: 2);
    for (final invalid in [0.0, -1.0, double.nan, double.infinity]) {
      expect(() => c.canvasScale = invalid, throwsArgumentError);
    }
    expect(
      () => c.setViewport(position: Offset.infinite, scale: 4),
      throwsArgumentError,
    );
    expect(events, hasLength(1));
    c.handleCanvasPointerSignal(
      const PointerScrollEvent(
        position: Offset(120, 20),
        scrollDelta: Offset(0, -1),
      ),
    );
    expect(events, hasLength(2));
    c
      ..handleCanvasScaleStart(
        ScaleStartDetails(localFocalPoint: const Offset(50, 50)),
      )
      ..handleCanvasScaleUpdate(
        ScaleUpdateDetails(localFocalPoint: const Offset(60, 60), scale: 1.2),
      )
      ..handleCanvasScaleEnd(ScaleEndDetails());
    expect(events, hasLength(3));
    expect(events.last, (c.canvasPosition, c.canvasScale));
    expect(documents, 0);
  });

  testWidgets(
    'pan previews reuse the component subtree and commit on release',
    (tester) async {
      final c = scene();
      var builds = 0;
      await tester.pumpWidget(
        host(
          DiagramEditor(
            controller: c,
            componentBuilder: (_, node) {
              builds++;
              return Text(node.id);
            },
          ),
        ),
      );
      final initial = builds;
      final gesture = await tester.startGesture(const Offset(380, 240));
      await gesture.moveBy(const Offset(40, 0));
      await tester.pump();
      await gesture.moveBy(const Offset(60, 25));
      await tester.pump();
      expect(builds, initial);
      expect(c.canvasPosition, Offset.zero);
      final preview = c.transformPosition;
      expect(preview.dx, greaterThan(0));
      expect(tester.getTopLeft(find.text('a')), const Offset(50, 50) + preview);
      await gesture.up();
      await tester.pump();
      expect(c.canvasPosition, preview);
      expect(c.transformPosition, Offset.zero);
      expect(tester.getTopLeft(find.text('a')), const Offset(50, 50) + preview);
    },
  );

  test(
    'independent pan and zoom flags keep the initial focal point anchored',
    () {
      for (final pan in [true, false]) {
        for (final zoom in [true, false]) {
          final c = DiagramController<void, void>(
            canvasConfig: CanvasConfig(enablePan: pan, enableZoom: zoom),
          );
          const start = Offset(100, 50);
          const end = Offset(130, 55);
          c
            ..handleCanvasScaleStart(ScaleStartDetails(localFocalPoint: start))
            ..handleCanvasScaleUpdate(
              ScaleUpdateDetails(localFocalPoint: end, scale: 2),
            )
            ..handleCanvasScaleEnd(ScaleEndDetails());
          expect(c.canvasScale, zoom ? 2 : 1);
          expect(c.diagramToViewport(start), pan ? end : start);
          expect(c.viewportToDiagram(c.diagramToViewport(start)), start);
          c.dispose();
        }
      }
    },
  );

  testWidgets(
    'outside overlay handles receive taps without dragging the node',
    (tester) async {
      final c = scene();
      String? tapped;
      await tester.pumpWidget(
        host(
          DiagramEditor(
            controller: c,
            componentBuilder: (_, node) => Text(node.id),
            componentOverlayBuilder: (_, node) => Positioned(
              top: -25,
              width: 44,
              height: 24,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => tapped = node.id,
              ),
            ),
          ),
        ),
      );
      await tester.tapAt(const Offset(62, 36));
      expect(tapped, 'a');
      expect(c.getComponent('a').position, const Offset(50, 50));
    },
  );

  testWidgets('selection changes redraw node content that reads selected IDs', (
    tester,
  ) async {
    final c = scene();
    final editing = DiagramEditing(c);
    await tester.pumpWidget(
      host(
        DiagramEditor(
          controller: c,
          editing: editing,
          componentBuilder: (_, node) => Text(
            editing.selectedIds.contains(node.id)
                ? 'selected ${node.id}'
                : node.id,
          ),
        ),
      ),
    );
    await tester.tapAt(const Offset(70, 70));
    await tester.pump();
    expect(find.text('selected a'), findsOneWidget);
    await tester.tapAt(const Offset(500, 300));
    await tester.pump();
    expect(find.text('selected a'), findsNothing);
  });

  testWidgets('reordering preserves local node state', (tester) async {
    final c = scene();
    await tester.pumpWidget(
      host(
        DiagramEditor(
          controller: c,
          componentBuilder: (_, node) => _Node(node.id),
        ),
      ),
    );
    c.bringToFront('a');
    await tester.pump();
    expect(find.text('a/a'), findsOneWidget);
    expect(find.text('b/b'), findsOneWidget);
  });

  testWidgets('controller reuse, swap and independent view are safe', (
    tester,
  ) async {
    final c = scene();
    final other = DiagramController<void, void>.viewOf(c);
    Widget editor(DiagramController<void, void> view) => Expanded(
      child: DiagramEditor(
        controller: view,
        componentBuilder: (_, node) => Text(node.id),
      ),
    );
    await tester.pumpWidget(host(Row(children: [editor(c), editor(c)])));
    expect(find.text('a'), findsNWidgets(2));
    await tester.pumpWidget(host(Row(children: [editor(c), editor(other)])));
    other.panCanvas(const Offset(70, 0));
    await tester.pump();
    expect(tester.getTopLeft(find.text('a').last).dx, 520);
    expect(c.canvasPosition, Offset.zero);
    await tester.pumpWidget(const SizedBox());
    c.dispose();
    other.dispose();
  });

  testWidgets('editing drags the selected group as one undoable change', (
    tester,
  ) async {
    final c = scene();
    final editing = DiagramEditing(c)..selectAll();
    await tester.pumpWidget(
      host(
        DiagramEditor(
          controller: c,
          editing: editing,
          componentBuilder: (_, node) => Text(node.id),
        ),
      ),
    );
    final gesture = await tester.startGesture(const Offset(80, 80));
    await gesture.moveBy(const Offset(40, 0));
    await tester.pump();
    await gesture.moveBy(const Offset(30, 0));
    await tester.pump();
    await gesture.up();
    await tester.pump();
    final delta = c.getComponent('a').position - const Offset(50, 50);
    expect(delta.dx, greaterThan(0));
    expect(c.getComponent('b').position, const Offset(250, 50) + delta);
    expect(editing.selectedIds, {'a', 'b'});
    editing.undo();
    expect(c.getComponent('a').position, const Offset(50, 50));
    expect(c.getComponent('b').position, const Offset(250, 50));
    expect(editing.canUndo, isFalse);
    await tester.pump();
    await tester.tapAt(const Offset(60, 60));
    expect(editing.selectedIds, {'a'});
    await tester.tapAt(const Offset(400, 200));
    expect(editing.selectedIds, isEmpty);
  });

  testWidgets('releasing a culled drag keeps node movement undoable', (
    tester,
  ) async {
    final c = scene();
    final editing = DiagramEditing(c);
    await tester.pumpWidget(
      host(
        DiagramEditor(
          controller: c,
          editing: editing,
          cullOffscreen: true,
          cullMargin: 0,
          componentBuilder: (_, node) => Text(node.id),
        ),
      ),
    );
    final gesture = await tester.startGesture(const Offset(80, 80));
    await gesture.moveBy(const Offset(40, 0));
    await gesture.moveBy(const Offset(1000, 0));
    await tester.pump();
    expect(find.text('a'), findsNothing);
    await gesture.up();
    editing.undo();
    expect(c.getComponent('a').position, const Offset(50, 50));
  });

  testWidgets('cancel after removing a dragged joint closes its undo step', (
    tester,
  ) async {
    final c = scene();
    final edge = c.connect(sourceComponentId: 'a', targetComponentId: 'b');
    const joint = Offset(180, 90);
    c
      ..insertLinkJoint(edge, joint, 1)
      ..showLinkJoints(edge);
    final editing = DiagramEditing(c);
    await tester.pumpWidget(
      host(
        DiagramEditor(
          controller: c,
          editing: editing,
          componentBuilder: (_, node) => Text(node.id),
        ),
      ),
    );
    final gesture = await tester.startGesture(joint);
    await gesture.moveBy(const Offset(0, 40));
    await gesture.moveBy(const Offset(0, 30));
    await tester.pump();
    expect(c.getLink(edge).linkPoints[1], isNot(joint));
    c.removeLinkJoint(edge, 1);
    await tester.pump();
    await gesture.cancel();
    editing.undo();
    expect(c.getLink(edge).linkPoints[1], joint);
  });

  testWidgets('offscreen nodes and links enter the viewport when panned', (
    tester,
  ) async {
    final c = scene()
      ..setComponentPosition('b', const Offset(2400, 0))
      ..addComponent(ComponentData(id: 'c', position: const Offset(2700, 0)))
      ..connect(sourceComponentId: 'b', targetComponentId: 'c');
    await tester.pumpWidget(
      host(
        DiagramEditor(
          controller: c,
          cullOffscreen: true,
          cullMargin: 20,
          componentBuilder: (_, node) => Text(node.id),
          linkWidgetBuilder: (_, link) => const Text('edge'),
        ),
      ),
    );
    expect(find.text('b'), findsNothing);
    expect(find.text('edge'), findsNothing);
    c.panCanvas(const Offset(-2300, 0));
    await tester.pump();
    expect(find.text('b'), findsOneWidget);
    expect(find.text('edge'), findsOneWidget);
    c.setComponentPosition('a', const Offset(2500, 300));
    await tester.pump();
    expect(find.text('a'), findsOneWidget);
  });

  testWidgets(
    'culled scenes keep unaffected nodes built and reveal content mid-pan',
    (tester) async {
      final c = scene()
        ..addComponent(
          ComponentData(id: 'far', position: const Offset(950, 100)),
        );
      final builds = <String, int>{};
      await tester.pumpWidget(
        host(
          DiagramEditor(
            controller: c,
            cullOffscreen: true,
            cullMargin: 20,
            componentBuilder: (_, node) {
              builds.update(node.id, (count) => count + 1, ifAbsent: () => 1);
              return Text(node.id);
            },
          ),
        ),
      );
      c.setComponentPosition('a', const Offset(70, 50));
      await tester.pump();
      expect(builds['a'], 2);
      expect(builds['b'], 1);
      expect(builds['far'], isNull);
      final gesture = await tester.startGesture(const Offset(700, 300));
      await gesture.moveBy(const Offset(-40, 0));
      await gesture.moveBy(const Offset(-400, 0));
      await tester.pump();
      expect(c.canvasPosition, Offset.zero);
      expect(find.text('far'), findsOneWidget);
      expect(tester.getTopLeft(find.text('far')).dx, lessThan(800));
      await gesture.up();
      await tester.pump();
    },
  );

  testWidgets(
    'a custom scale update owns dragging and a plain editor drags by default',
    (tester) async {
      final c = scene();
      var updates = 0;
      Widget editor({bool custom = false}) => host(
        DiagramEditor(
          controller: c,
          onComponentScaleUpdate: custom ? (_, _) => updates++ : null,
          componentBuilder: (_, node) => Text(node.id),
        ),
      );
      await tester.pumpWidget(editor(custom: true));
      await tester.dragFrom(const Offset(80, 80), const Offset(60, 25));
      expect(updates, greaterThan(0));
      expect(c.getComponent('a').position, const Offset(50, 50));
      await tester.pumpWidget(editor());
      await tester.dragFrom(const Offset(80, 80), const Offset(60, 25));
      expect(c.getComponent('a').position.dx, greaterThan(50));
    },
  );

  testWidgets(
    'unmounting during a pan settles its preview for the next editor',
    (tester) async {
      final c = scene();
      Widget editor() => host(
        DiagramEditor(
          controller: c,
          componentBuilder: (_, node) => Text(node.id),
        ),
      );
      await tester.pumpWidget(editor());
      final gesture = await tester.startGesture(const Offset(300, 240));
      await gesture.moveBy(const Offset(40, 0));
      await gesture.moveBy(const Offset(65, 20));
      await tester.pump();
      final offset = c.transformPosition;
      expect(offset.dx, greaterThan(0));
      await tester.pumpWidget(const SizedBox());
      await gesture.up();
      expect(c.canvasPosition, offset);
      await tester.pumpWidget(editor());
      expect(tester.getTopLeft(find.text('a')), const Offset(50, 50) + offset);
    },
  );

  test('fit includes manual link bends and centers the result', () {
    final c = scene();
    final link = c.connect(sourceComponentId: 'a', targetComponentId: 'b');
    c
      ..insertLinkJoint(link, const Offset(110, 330), 1)
      ..fitToDiagram(const Size(400, 400), padding: 60);
    // The half-width of the painted stroke extends beyond the lowest bend.
    expect(c.canvasScale, closeTo(280 / 280.5, 1e-10));
    final center = c.diagramToViewport(const Offset(190, 190.25));
    expect((center - const Offset(200, 200)).distance, lessThan(1e-8));
  });

  testWidgets('segment and joint drags update the chosen anchor', (
    tester,
  ) async {
    final c = scene();
    final id = c.connect(sourceComponentId: 'a', targetComponentId: 'b');
    await tester.pumpWidget(
      host(
        DiagramEditor(
          controller: c,
          componentBuilder: (_, node) => Text(node.id),
        ),
      ),
    );
    final gesture = await tester.startGesture(const Offset(180, 90));
    await gesture.moveBy(const Offset(0, 45));
    await tester.pump();
    await gesture.moveBy(const Offset(10, 20));
    await gesture.up();
    await tester.pump();
    expect(c.getLink(id).linkPoints.length, 3);
    final joint = c.getLink(id).linkPoints[1];
    expect(joint, const Offset(190, 155));
    await tester.dragFrom(joint, const Offset(30, 24));
    await tester.pump();
    expect(c.getLink(id).linkPoints.length, 3);
    expect(c.getLink(id).linkPoints[1], joint + const Offset(30, 24));
    await tester.longPressAt(c.getLink(id).linkPoints[1]);
    await tester.pump();
    expect(c.getLink(id).linkPoints.length, 2);
  });
}

class _Node extends StatefulWidget {
  const _Node(this.id);
  final String id;

  @override
  State<_Node> createState() => _NodeState();
}

class _NodeState extends State<_Node> {
  late final initial = widget.id;
  @override
  Widget build(BuildContext context) => Text('${widget.id}/$initial');
}
