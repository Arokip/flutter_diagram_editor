import 'package:diagram_editor/diagram_editor.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

class _Canvas extends Fake implements Canvas {
  final lines = <(Offset, Offset)>[];
  final boxes = <Rect>[];
  int paths = 0;
  @override
  void drawLine(Offset a, Offset b, Paint paint) => lines.add((a, b));
  @override
  void drawRect(Rect rect, Paint paint) => boxes.add(rect);
  @override
  void drawPath(Path path, Paint paint) => paths++;
}

void main() {
  test('a cell larger than its viewport still shows its grid origin', () {
    final canvas = _Canvas();
    GridPainter(
      horizontalGap: 128,
      verticalGap: 128,
      offset: const Offset(4, 6),
    ).paint(canvas, const Size(10, 10));
    expect(
      canvas.lines.where((line) => line.$1.dy == 6 && line.$2.dy == 6),
      hasLength(1),
    );
    expect(
      canvas.lines.where((line) => line.$1.dx == 4 && line.$2.dx == 4),
      hasLength(1),
    );
  });
  test('negative pan preserves grid phase at fractional zoom', () {
    final canvas = _Canvas();
    GridPainter(
      horizontalGap: 10,
      verticalGap: 20,
      offset: const Offset(-6, -2),
      scale: .5,
    ).paint(canvas, const Size(40, 40));
    expect(
      canvas.lines.any(
        (line) =>
            line.$1 == const Offset(7, 0) && line.$2 == const Offset(7, 40),
      ),
      isTrue,
    );
    expect(
      canvas.lines.any(
        (line) =>
            line.$1 == const Offset(0, 4) && line.$2 == const Offset(40, 4),
      ),
      isTrue,
    );
  });
  test('very dense grid subdivisions have a bounded paint cost', () {
    final canvas = _Canvas();
    GridPainter(
      horizontalGap: 1e-150,
      verticalGap: 1e-150,
      scale: 1e-20,
    ).paint(canvas, const Size(800, 600));
    expect(canvas.lines.length, inInclusiveRange(2, 1402));
  });
  test('subpixel dashes use a single outline on very large components', () {
    final canvas = _Canvas();
    ComponentHighlightPainter(
      width: 1000000000,
      height: 100,
      dashWidth: .01,
      dashSpace: .01,
    ).paint(canvas, const Size(800, 600));
    expect(canvas.boxes, hasLength(1));
  });
  test('a hidden grid emits no strokes', () {
    final canvas = _Canvas();
    GridPainter(
      showHorizontal: false,
      showVertical: false,
    ).paint(canvas, const Size(64, 64));
    expect(canvas.lines, isEmpty);
  });
  for (final (label, painter) in <(String, GridPainter Function())>[
    ('zero gap', () => GridPainter(verticalGap: 0)),
    ('invalid scale', () => GridPainter(scale: double.nan)),
    ('infinite offset', () => GridPainter(offset: Offset.infinite)),
    ('negative stroke', () => GridPainter(lineWidth: -1)),
  ]) {
    test(
      'grid rejects $label before painting',
      () => expect(painter, throwsArgumentError),
    );
  }
  test('disabled highlight dashes paint one solid outline', () {
    final canvas = _Canvas();
    ComponentHighlightPainter(
      width: 50,
      height: 25,
      dashSpace: 0,
    ).paint(canvas, const Size(50, 25));
    expect(canvas.boxes, [const Rect.fromLTWH(0, 0, 50, 25)]);
  });
  test('identical painter styles avoid a repaint', () {
    expect(GridPainter().shouldRepaint(GridPainter()), isFalse);
    expect(GridPainter(scale: 2).shouldRepaint(GridPainter()), isTrue);
    final painter = ComponentHighlightPainter(width: 40, height: 30);
    expect(
      painter.shouldRepaint(ComponentHighlightPainter(width: 40, height: 30)),
      isFalse,
    );
  });
  test('delete icon only consumes pointers within its circle', () {
    final icon = DeleteIconPainter(
      location: const Offset(20, 30),
      radius: 12,
      color: const Color(0xffcc0000),
    );
    expect(icon.hitTest(const Offset(20, 30)), isTrue);
    expect(icon.hitTest(const Offset(31, 41)), isFalse);
  });
}
