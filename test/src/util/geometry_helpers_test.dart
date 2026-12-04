import 'package:diagram_editor/diagram_editor.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'perpendicular normals rotate a screen-space vector in both directions',
    () {
      const v = Offset(3, 4);
      expect(
        VectorUtils.getPerpendicularVectorToVector(v),
        const Offset(-4, 3),
      );
      expect(
        VectorUtils.getPerpendicularVectorToVector(v, clockwise: false),
        const Offset(4, -3),
      );
      expect(
        VectorUtils.getPerpendicularVector(Offset.zero, v),
        const Offset(4, -3),
      );
    },
  );
  for (final magnitude in [1.0, 1e160, 1e-160, 1e-230]) {
    test('normalizing preserves direction at magnitude $magnitude', () {
      final unit = VectorUtils.normalizeVector(
        Offset(3 * magnitude, 4 * magnitude),
      );
      expect(unit.dx, closeTo(.6, 1e-12));
      expect(unit.dy, closeTo(.8, 1e-12));
    });
  }
  test('a zero-length line stays still when shortened', () {
    const p = Offset(8, 3);
    expect(VectorUtils.getShorterLineEnd(p, p, 10), p);
    expect(VectorUtils.getShorterLineStart(p, p, 10), p);
    expect(VectorUtils.normalizeVector(Offset.zero), Offset.zero);
  });
  test('the rectangular corridor contains points adjacent to a diagonal', () {
    final path = VectorUtils.getRectAroundLine(
      Offset.zero,
      const Offset(40, 40),
      4,
    );
    expect(path.contains(const Offset(20, 22)), isTrue);
    expect(path.contains(const Offset(20, 32)), isFalse);
    expect(
      VectorUtils.getShorterLineStart(Offset.zero, const Offset(0, 40), 5),
      const Offset(0, 5),
    );
    expect(
      VectorUtils.getShorterLineEnd(Offset.zero, const Offset(0, 40), 5),
      const Offset(0, 35),
    );
  });
  final node = ComponentData<void>(
    position: const Offset(20, 30),
    size: const Size(120, 60),
  );
  for (final (label, aligner) in [
    ('ellipse', LinkAttachment.oval()),
    ('rectangle', LinkAttachment.rectangular()),
    ('diamond', LinkAttachment.crystal()),
  ]) {
    test('$label intersects the boundary along the ray through the target', () {
      final center = node.position + node.size.center(Offset.zero);
      for (final d in [
        const Offset(-8, 24),
        const Offset(12, -5),
        const Offset(20, 0),
      ]) {
        final a = aligner(node, center + d);
        final actual = node.position + node.getPointOnComponent(a) - center;
        expect(actual.dx * d.dy - actual.dy * d.dx, closeTo(0, 1e-8));
        expect(actual.dx * d.dx + actual.dy * d.dy, greaterThan(0));
        final norm = switch (label) {
          'ellipse' => a.x * a.x + a.y * a.y,
          'rectangle' => a.x.abs() > a.y.abs() ? a.x.abs() : a.y.abs(),
          _ => a.x.abs() + a.y.abs(),
        };
        expect(norm, closeTo(1, 1e-10));
      }
    });
  }
}
