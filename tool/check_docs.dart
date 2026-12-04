import 'dart:io';

/// Compile and run the actual Markdown examples against the checkout.
Future<void> main() async {
  final snippets = RegExp(r'```dart\n([\s\S]*?)\n```');
  List<String> examples(String path) => snippets
      .allMatches(File(path).readAsStringSync())
      .map((match) => match[1]!)
      .toList();
  final readme = examples('README.md');
  final migration = examples('MIGRATION.md');
  final directory = Directory('.dart_tool').createTempSync('diagram-docs-');
  try {
    final fixture = File('test/fixtures/diagram_0_2_3.json');
    File(
      '${directory.path}/cable_example.dart',
    ).writeAsStringSync(examples('doc/connectors.md').join('\n'));
    final test = File('${directory.path}/docs_test.dart');
    final code = StringBuffer()
      ..writeln("import 'package:flutter_test/flutter_test.dart';")
      ..writeln("import 'cable_example.dart';")
      ..writeln(readme.removeAt(0))
      ..writeln('void main() {')
      ..writeln(
        "testWidgets('Quick start builds and connects two nodes', "
        '(tester) async {',
      )
      ..writeln(
        'await tester.pumpWidget(const Directionality( '
        'textDirection: TextDirection.ltr, child: Flow()));',
      )
      ..writeln("expect(find.text('Input'), findsOneWidget);")
      ..writeln("expect(find.text('Output'), findsOneWidget); });");
    var i = 0;
    for (final snippet in readme) {
      code
        ..writeln("test('README example ${++i}', () {")
        ..writeln(snippet)
        ..writeln('});');
    }
    for (final snippet in migration) {
      code
        ..writeln("test('Migration example ${++i}', () {")
        ..writeln("const oldJson = r'''${fixture.readAsStringSync()}''';")
        ..writeln(snippet)
        ..writeln('expect(migratedJson, contains("schema_version")); });');
    }
    code
      ..writeln("test('Connector examples preserve the edited route', () {")
      ..writeln('final diagram = createCable();')
      ..writeln('final editing = DiagramEditing(diagram);')
      ..writeln("roundCable(editing, 'aux');")
      ..writeln(
        "expect(diagram.getLink('aux').routing, LinkRouting.orthogonal);",
      )
      ..writeln('editing.undo();')
      ..writeln("expect(diagram.getLink('aux').routing, LinkRouting.smooth);")
      ..writeln('editing.dispose(); diagram.dispose(); });')
      ..writeln("testWidgets('Named ports and runtime anchor edits',")
      ..writeln('(tester) async {')
      ..writeln(examples('doc/ports.md').join('\n'))
      ..writeln('await tester.pumpWidget(Directionality(')
      ..writeln('textDirection: TextDirection.ltr, child: editor));')
      ..writeln('expect(custom.canStart, isFalse);')
      ..writeln(
        "expect(diagram.getComponent('Scan').ports, contains('retry'));",
      )
      ..writeln('await tester.pumpWidget(const SizedBox.shrink());')
      ..writeln('diagram.dispose(); });')
      ..writeln('}');
    test.writeAsStringSync(code.toString());
    final process = await Process.start('flutter', [
      'test',
      '--no-pub',
      test.path,
    ], mode: ProcessStartMode.inheritStdio);
    exitCode = await process.exitCode;
  } finally {
    directory.deleteSync(recursive: true);
  }
}
