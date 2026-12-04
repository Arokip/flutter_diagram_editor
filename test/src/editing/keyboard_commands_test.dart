import 'package:diagram_editor/diagram_editor.dart';
// Material accompanies the minimum supported Flutter SDK.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'a touch on the canvas returns editing focus from a text field',
    (tester) async {
      final graph = DiagramController<void, void>()
        ..addComponent(ComponentData(id: 'one'));
      final editing = DiagramEditing(graph)..select('one');
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DiagramShortcuts(
              editing: editing,
              child: const Column(
                children: [
                  TextField(),
                  Expanded(
                    child: ColoredBox(
                      key: ValueKey('canvas'),
                      color: Colors.white,
                      child: SizedBox.expand(),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.enterText(find.byType(TextField), 'Title');
      await tester.tap(find.byType(TextField));
      await tester.pump();
      expect(
        FocusManager.instance.primaryFocus?.context
            ?.findAncestorWidgetOfExactType<EditableText>(),
        isNotNull,
      );
      await tester.tap(find.byKey(const ValueKey('canvas')));
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      expect(graph.components, isEmpty);
      await tester.pumpWidget(const SizedBox());
      editing.dispose();
      graph.dispose();
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );
  for (final primary in [
    LogicalKeyboardKey.controlLeft,
    LogicalKeyboardKey.metaLeft,
  ]) {
    testWidgets('selection, copy, paste and undo with ${primary.keyLabel}', (
      tester,
    ) async {
      final graph = DiagramController<void, void>()
        ..addComponent(ComponentData(id: 'node'));
      final editing = DiagramEditing(graph);
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: DiagramShortcuts(
            editing: editing,
            autofocus: true,
            child: const SizedBox.expand(),
          ),
        ),
      );
      await tester.pump();
      await tester.sendKeyDownEvent(primary);
      for (final key in [
        LogicalKeyboardKey.keyA,
        LogicalKeyboardKey.keyC,
        LogicalKeyboardKey.keyV,
      ]) {
        await tester.sendKeyEvent(key);
      }
      expect(graph.components, hasLength(2));
      await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
      expect(graph.components, hasLength(1));
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyUpEvent(primary);
      expect(graph.components, hasLength(2));
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      expect(editing.selectedIds, isEmpty);
      await tester.pumpWidget(const SizedBox());
      editing.dispose();
      graph.dispose();
    });
  }
  testWidgets('shift-arrow nudges by ten diagram units at any zoom', (
    tester,
  ) async {
    final graph = DiagramController<void, void>()
      ..addComponent(ComponentData(id: 'a'))
      ..zoomCanvas(3);
    final edit = DiagramEditing(graph)..select('a');
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: DiagramShortcuts(
          editing: edit,
          autofocus: true,
          child: const SizedBox.expand(),
        ),
      ),
    );
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    expect(graph.getComponent('a').position, const Offset(10, 0));
    await tester.pumpWidget(const SizedBox());
    edit.dispose();
    graph.dispose();
  });
}
