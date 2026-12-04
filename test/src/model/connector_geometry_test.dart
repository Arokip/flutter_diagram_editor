import 'package:diagram_editor/diagram_editor.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  LinkData<void> edge(
    List<Offset> points, {
    LinkStyle? style,
    LinkRouting routing = LinkRouting.direct,
  }) => LinkData(
    id: 'e',
    sourceComponentId: 's',
    targetComponentId: 't',
    linkPoints: points,
    linkStyle: style,
    routing: routing,
  );
  test('fillet hit targets belong to the adjacent editable segments', () {
    final e = edge([
      Offset.zero,
      const Offset(100, 0),
      const Offset(100, 100),
    ], style: const LinkStyle(cornerRadius: 40));
    final samples = e.routedPoints;
    expect(samples, isNot(contains(const Offset(100, 0))));
    expect(
      e.determineLinkSegmentIndex(const Offset(100, 0), Offset.zero, 1),
      isNull,
    );
    expect(e.determineLinkSegmentIndex(const Offset(76, 2), Offset.zero, 1), 1);
    expect(
      e.determineLinkSegmentIndex(const Offset(98, 24), Offset.zero, 1),
      2,
    );
    expect(e.pointAt(.5).dx, closeTo(90, 1));
  });
  test('smooth two-point link bows away from the straight chord', () {
    final e = edge([
      Offset.zero,
      const Offset(200, 100),
    ], routing: LinkRouting.smooth);
    expect(e.routedPoints.length, greaterThan(8));
    final p = e.pointAt(.2);
    expect((p.dy - p.dx / 2).abs(), greaterThan(7));
    expect(
      e.determineLinkSegmentIndex(
        p * 2 + const Offset(5, 9),
        const Offset(5, 9),
        2,
      ),
      1,
    );
  });
  test('port clearance shifts the stroke, markers, and picking together', () {
    final e = edge(
      [Offset.zero, const Offset(100, 0)],
      style: const LinkStyle(
        sourceGap: 16,
        targetGap: 12,
        arrowType: ArrowType.chevron,
        arrowSize: 6,
      ),
    );
    expect(e.linkPoints.first, Offset.zero);
    expect(e.pointAt(0), const Offset(16, 0));
    expect(e.pointAt(1), const Offset(88, 0));
    expect(e.createMarkerPath().getBounds().right, 88);
    expect(e.createStrokePath().getBounds().left, 16);
    expect(
      e.determineLinkSegmentIndex(const Offset(2, 0), Offset.zero, 1),
      isNull,
    );
    expect(
      e.determineLinkSegmentIndex(const Offset(98, 0), Offset.zero, 1),
      isNull,
    );
    expect(e.determineLinkSegmentIndex(const Offset(80, 0), Offset.zero, 1), 1);
    expect(LinkStyle.fromJson(e.linkStyle.toJson()), e.linkStyle);
    e.linkStyle = e.linkStyle.copyWith(sourceGap: 90, targetGap: 30);
    expect(e.routedPoints, hasLength(1));
    expect(e.pointAt(.5), e.routedPoints.first);
    expect(e.createStrokePath().computeMetrics(), isEmpty);
    expect(e.createMarkerPath().computeMetrics(), isEmpty);
    expect(e.determineLinkSegmentIndex(e.pointAt(.5), Offset.zero, 1), isNull);
  });
  test(
    'cropping across a waypoint preserves the remaining insertion index',
    () {
      final e = edge([
        Offset.zero,
        const Offset(20, 0),
        const Offset(100, 0),
      ], style: const LinkStyle(sourceGap: 40));
      expect(e.routedPoints, [const Offset(40, 0), const Offset(100, 0)]);
      expect(
        e.determineLinkSegmentIndex(const Offset(45, 0), Offset.zero, 1),
        2,
      );
    },
  );

  test('stroke and marker paths are defensive copies', () {
    final e = edge([
      Offset.zero,
      const Offset(100, 0),
    ], style: const LinkStyle(arrowType: ArrowType.chevron));
    e.createPath().reset();
    e.createStrokePath().reset();
    e.createMarkerPath().reset();
    expect(e.createPath().computeMetrics().single.length, 100);
    expect(e.createStrokePath().computeMetrics().single.length, lessThan(100));
    expect(e.createMarkerPath().computeMetrics(), isNotEmpty);
    expect(() => e.routedPoints.clear(), throwsUnsupportedError);
  });

  test('changing a control point drops the old curve and keeps indices', () {
    final e = edge([
      Offset.zero,
      const Offset(70, 40),
      const Offset(160, 0),
    ], routing: LinkRouting.smooth);
    final old = e.routedPoints;
    e.setMiddlePointPosition(const Offset(90, 130), 1);
    expect(old, contains(const Offset(70, 40)));
    expect(e.routedPoints, contains(const Offset(90, 130)));
    expect(e.determineLinkSegmentIndex(e.pointAt(.2), Offset.zero, 1), 1);
    expect(e.determineLinkSegmentIndex(e.pointAt(.8), Offset.zero, 1), 2);
    e.removeMiddlePoint(1);
    expect(e.routedPoints.every((p) => p.dy == 0), isTrue);
  });

  test('each marker clips its own length and can be hit away from shaft', () {
    final e = edge(
      [Offset.zero, const Offset(100, 0)],
      style: const LinkStyle(
        arrowSize: 15,
        backArrowSize: 3,
        arrowType: ArrowType.pointedArrow,
        backArrowType: ArrowType.diamond,
      ),
    );
    final stroke = e.createStrokePath().getBounds();
    expect(stroke.left, closeTo(6, .05));
    expect(stroke.right, closeTo(70, .05));
    expect(e.createMarkerPath(source: true).getBounds().right, closeTo(6, .05));
    expect(e.createMarkerPath().contains(const Offset(74, 9)), isTrue);
    expect(e.determineLinkSegmentIndex(const Offset(74, 9), Offset.zero, 1), 1);
    expect(e.paintBounds.contains(const Offset(74, 9)), isTrue);
  });

  for (final routing in LinkRouting.values) {
    test('$routing copes with coincident anchors and short edges', () {
      final e = edge(
        [Offset.zero, Offset.zero, Offset.zero],
        routing: routing,
        style: const LinkStyle(
          arrowType: ArrowType.chevron,
          backArrowType: ArrowType.diamond,
          cornerRadius: 50,
        ),
      );
      expect(e.pointAt(.5), Offset.zero);
      expect(e.determineLinkSegmentIndex(Offset.zero, Offset.zero, 1), 1);
      expect(e.createStrokePath().computeMetrics(), isEmpty);
      e.setEnd(const Offset(1, 0));
      expect(e.paintBounds.isFinite, isTrue);
      expect(e.routedPoints.every((p) => p.isFinite), isTrue);
      expect(e.pointAt(-2), Offset.zero);
      expect(e.pointAt(2), const Offset(1, 0));
      expect(() => e.pointAt(double.nan), throwsArgumentError);
    });
  }

  test('stroke dashes continue through a corner in one contour', () {
    final e = edge(
      [Offset.zero, const Offset(20, 0), const Offset(20, 20)],
      style: const LinkStyle(
        lineType: LineType.dashed,
        dashLength: 16,
        dashGap: 8,
      ),
    );
    final runs = e.createStrokePath().computeMetrics().toList();
    expect(runs, hasLength(2));
    expect(runs.first.length, closeTo(16, .05));
    expect(runs.last.getTangentForOffset(0)!.position.dy, closeTo(4, .05));
    expect(runs.last.length, closeTo(16, .05));
  });

  test('copyWith persists new style fields and old JSON supplies defaults', () {
    const original = LinkStyle();
    final s = original.copyWith(
      arrowType: ArrowType.chevron,
      backArrowType: ArrowType.diamond,
      lineType: LineType.dotted,
      cornerRadius: 22,
      curvature: .68,
      dashLength: 5,
      dashGap: 3,
    );
    expect(LinkStyle.fromJson(s.toJson()), s);
    expect(s, isNot(original));
    expect(s.copyWith(), s);
    final json = original.toJson()
      ..remove('corner_radius')
      ..remove('curvature')
      ..remove('dash_length')
      ..remove('dash_gap');
    expect(LinkStyle.fromJson(json), original);
  });

  test('invalid geometry edits keep the previous style', () {
    final e = edge([Offset.zero, const Offset(100, 0)]);
    for (final s in [
      const LinkStyle(cornerRadius: -1),
      const LinkStyle(curvature: 2),
      const LinkStyle(curvature: double.nan),
      const LinkStyle(dashGap: 0),
      const LinkStyle(dashLength: double.infinity),
    ]) {
      expect(() => e.linkStyle = s, throwsArgumentError);
      expect(e.linkStyle, const LinkStyle());
    }
  });

  for (final direction in const [
    ('right to left', Alignment(1.2, 0), Alignment(-1.2, 0)),
    ('bottom to top', Alignment(0, 1.3), Alignment(0, -1.3)),
    ('right to top', Alignment(1.2, 0), Alignment(0, -1.3)),
    ('right to right', Alignment(1.2, 0), Alignment(1.2, 0)),
  ]) {
    for (final routing in [LinkRouting.smooth, LinkRouting.orthogonal]) {
      test('$routing respects both exterior normals ${direction.$1}', () {
        final c = DiagramController<void, void>()
          ..addComponent(
            ComponentData(
              id: 'a',
              size: const Size(100, 60),
              ports: {'out': direction.$2},
            ),
          )
          ..addComponent(
            ComponentData(
              id: 'b',
              size: const Size(100, 60),
              position: const Offset(220, 160),
              ports: {'in': direction.$3},
            ),
          )
          ..connect(
            id: 'l',
            sourceComponentId: 'a',
            targetComponentId: 'b',
            sourcePort: 'out',
            targetPort: 'in',
            routing: routing,
            linkStyle: const LinkStyle(cornerRadius: 12),
          );
        final e = c.getLink('l');
        Offset unit(Offset o) => o / o.distance;
        Offset axis(Alignment a) => unit(Offset(a.x, a.y));
        final path = e.createPath().computeMetrics().single;
        final tangentA = path.getTangentForOffset(0)!.vector;
        final tangentB = path.getTangentForOffset(path.length)!.vector;
        expect((unit(tangentA) - axis(direction.$2)).distance, lessThan(.05));
        expect((unit(tangentB) + axis(direction.$3)).distance, lessThan(.05));
        final before = e.routedPoints;
        c.deserialize(c.serialize(), mode: DiagramImportMode.replace);
        expect(c.getLink('l').routedPoints, before);
        c.dispose();
      });
    }
  }

  test('camera movement reuses the geometry of a thousand direct links', () {
    final diagram = DiagramController<void, void>();
    diagram.batch(() {
      for (var i = 0; i <= 1000; i++) {
        diagram.addComponent(
          ComponentData(
            id: 'n$i',
            position: Offset((i % 40) * 100.0, (i ~/ 40) * 80.0),
          ),
        );
        if (i > 0) {
          diagram.connect(
            id: 'e$i',
            sourceComponentId: 'n${i - 1}',
            targetComponentId: 'n$i',
          );
        }
      }
    });
    final cached = {for (final e in diagram.links.values) e.id: e.routedPoints};
    diagram.setViewport(position: const Offset(-240, -180), scale: 1.75);
    for (final e in diagram.links.values) {
      expect(identical(cached[e.id], e.routedPoints), isTrue);
      expect(e.createStrokePath().computeMetrics().isNotEmpty, isTrue);
    }
    diagram.moveComponent('n500', const Offset(24, 16));
    final changed = diagram.links.values.where(
      (e) => !identical(cached[e.id], e.routedPoints),
    );
    expect(changed.map((e) => e.id), unorderedEquals(['e500', 'e501']));
    diagram.dispose();
  });

  test('backward smooth link skirts the two endpoint cards', () {
    final c = DiagramController<void, void>()
      ..addComponent(
        ComponentData(
          id: 's',
          size: const Size(80, 40),
          position: const Offset(260, 30),
          ports: const {'p': Alignment.centerRight},
        ),
      )
      ..addComponent(
        ComponentData(
          id: 't',
          size: const Size(100, 40),
          ports: const {'p': Alignment.centerLeft},
        ),
      )
      ..connect(
        id: 'e',
        sourceComponentId: 's',
        targetComponentId: 't',
        sourcePort: 'p',
        targetPort: 'p',
        routing: LinkRouting.smooth,
      );
    final points = c.getLink('e').routedPoints;
    for (final node in c.components.values) {
      final interior = (node.position & node.size).deflate(.01);
      expect(points.any(interior.contains), isFalse);
    }
    c.dispose();
  });

  test('undo and redo restore routing and style as a single edit', () {
    final c = DiagramController<void, void>()
      ..addComponent(ComponentData(id: 's'))
      ..addComponent(ComponentData(id: 't', position: const Offset(200, 40)))
      ..connect(id: 'e', sourceComponentId: 's', targetComponentId: 't');
    final editing = DiagramEditing(c)
      ..transaction(() {
        c
          ..setLinkRouting('e', LinkRouting.smooth)
          ..setLinkStyle('e', const LinkStyle(arrowType: ArrowType.chevron));
      });
    final updated = c.getLink('e').routedPoints;
    editing.undo();
    expect(c.getLink('e').routing, LinkRouting.direct);
    expect(c.getLink('e').linkStyle.arrowType, ArrowType.none);
    editing.redo();
    expect(c.getLink('e').routedPoints, updated);
    expect(c.getLink('e').linkStyle.arrowType, ArrowType.chevron);
    editing.dispose();
    c.dispose();
  });
}
