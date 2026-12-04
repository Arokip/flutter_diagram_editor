import 'package:diagram_editor/diagram_editor.dart';
// Material is bundled with the minimum supported Flutter SDK.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'shortcuts delete selection, but an active text editor owns deletion',
    (tester) async {
      final c = DiagramController<void, void>()
        ..addComponent(ComponentData(id: 'one'));
      final e = DiagramEditing(c)..select('one');
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DiagramShortcuts(
              editing: e,
              autofocus: true,
              child: const TextField(),
            ),
          ),
        ),
      );
      await tester.tap(find.byType(TextField));
      await tester.pump();
      await tester.enterText(find.byType(TextField), 'abc');
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      expect(c.componentExists('one'), isTrue);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DiagramShortcuts(
              key: const ValueKey('canvas'),
              editing: e,
              autofocus: true,
              child: const ColoredBox(color: Colors.blue),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      expect(c.components, isEmpty);
      await tester.pumpWidget(const SizedBox());
      e.dispose();
      c.dispose();
    },
  );
  testWidgets('minimap centers the main viewport on a tapped world point', (
    tester,
  ) async {
    final c = DiagramController<void, void>()
      ..addComponent(ComponentData(id: 'one', size: const Size(100, 100)));
    final drawn = <String>[];
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: DiagramMinimap(
            controller: c,
            viewportSize: const Size(400, 200),
            nodePainter: (canvas, bounds, node) => drawn.add(node.id),
          ),
        ),
      ),
    );
    expect(drawn, contains('one'));
    await tester.tap(find.byType(DiagramMinimap<void, void>));
    expect(c.diagramToViewport(const Offset(50, 50)), const Offset(200, 100));
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });
}
