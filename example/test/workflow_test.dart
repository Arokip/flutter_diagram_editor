import 'package:diagram_editor_example/main.dart' as app;
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('add, select, delete, undo and restore a saved workflow', (
    tester,
  ) async {
    app.main();
    await tester.pumpAndSettle();
    expect(find.text('Step 1'), findsOneWidget);
    expect(find.text('Step 2'), findsOneWidget);
    await tester.tap(find.byTooltip('Save in memory'));
    await tester.tapAt(const Offset(540, 430));
    await tester.pumpAndSettle();
    expect(find.text('Step 3'), findsOneWidget);
    await tester.tap(find.text('Step 3'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Delete selected'));
    await tester.pumpAndSettle();
    expect(find.text('Step 3'), findsNothing);
    await tester.tap(find.byTooltip('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Step 3'), findsOneWidget);
    await tester.tap(find.byTooltip('Restore saved diagram'));
    await tester.pumpAndSettle();
    expect(find.text('Step 1'), findsOneWidget);
    expect(find.text('Step 2'), findsOneWidget);
    expect(find.text('Step 3'), findsNothing);
  });
}
