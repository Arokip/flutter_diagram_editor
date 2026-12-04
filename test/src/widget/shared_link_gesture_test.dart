import 'package:diagram_editor/diagram_editor.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final input in ['stroke', 'handle', 'long press']) {
    for (final change in ['remove', 'insert', 'replace']) {
      testWidgets('held $input tracks its waypoint through a peer $change', (
        tester,
      ) async {
        final diagram = DiagramController<void, void>()
          ..addComponent(
            ComponentData(
              id: 'a',
              position: const Offset(20, 40),
              size: const Size(40, 40),
              ports: const {'p': Alignment.centerRight},
            ),
          )
          ..addComponent(
            ComponentData(
              id: 'b',
              position: const Offset(250, 160),
              size: const Size(40, 40),
              ports: const {'p': Alignment.centerLeft},
            ),
          )
          ..connect(
            id: 'l',
            sourceComponentId: 'a',
            targetComponentId: 'b',
            sourcePort: 'p',
            targetPort: 'p',
            routing: LinkRouting.smooth,
          )
          ..setViewport(position: const Offset(8, 12), scale: 1.6);
        final pickup = diagram.diagramToViewport(
          diagram.getLink('l').pointAt(.3),
        );
        if (input == 'handle') {
          diagram
            ..insertLinkJoint('l', pickup, 1)
            ..showLinkJoints('l');
        }
        final editing = DiagramEditing(diagram);
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: DiagramEditor(
              controller: diagram,
              editing: editing,
              componentBuilder: (_, node) => const SizedBox.expand(),
            ),
          ),
        );
        final gesture = await tester.startGesture(pickup);
        if (input == 'long press') {
          await tester.pump(const Duration(milliseconds: 600));
        }
        await gesture.moveBy(const Offset(20, 0));
        await gesture.moveBy(const Offset(-15, 50));
        await tester.pump();
        final peer = DiagramController<void, void>.viewOf(diagram);
        expect(diagram.getLink('l').linkPoints, hasLength(3));
        const inserted = Offset(128, 128);
        final original = diagram.getLink('l');
        switch (change) {
          case 'remove':
            peer.removeLinkJoint('l', 1);
          case 'insert':
            peer.insertLinkJoint('l', inserted, 1);
          case 'replace':
            peer.deserialize(peer.serialize(), mode: DiagramImportMode.replace);
        }
        final before = diagram.getLink('l').getLinkPoints();
        await tester.pump();
        await gesture.moveBy(const Offset(20, 10));
        await tester.pump();
        expect(tester.takeException(), isNull);
        final edge = diagram.getLink('l');
        if (change == 'insert') {
          expect(edge.linkPoints[1], before[1]);
          expect(edge.linkPoints[2], isNot(before[2]));
        } else {
          expect(edge.linkPoints, before);
          if (change == 'replace') expect(identical(edge, original), isFalse);
        }
        await gesture.up();
        await tester.pump();
        final position = diagram.getComponent('a').position;
        diagram.setComponentPosition('a', position + const Offset(4, 4));
        editing.undo();
        expect(diagram.getComponent('a').position, position);
        await tester.pumpWidget(const SizedBox.shrink());
        editing.dispose();
        peer.dispose();
        diagram.dispose();
      });
    }
  }
}
