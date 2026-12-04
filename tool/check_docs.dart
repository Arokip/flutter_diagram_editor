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
    final test = File('${directory.path}/docs_test.dart');
    final code = StringBuffer()
      ..writeln("import 'package:flutter_test/flutter_test.dart';")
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
    code.writeln('}');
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
