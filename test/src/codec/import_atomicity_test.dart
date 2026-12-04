import 'dart:convert' as convert;

import 'package:diagram_editor/diagram_editor.dart';
import 'package:flutter_test/flutter_test.dart';

typedef _Json = Map<String, dynamic>;

List<_Json> _records(_Json doc, String key) => (doc[key] as List).cast<_Json>();

void main() {
  final cases = <String, void Function(_Json doc)>{
    'unknown version': (d) => d['schema_version'] = 999,
    'fractional version': (d) => d['schema_version'] = 2.5,
    'map in place of a list': (d) => d['links'] = {'bad': 0},
    'blank ID': (d) => _records(d, 'components').first['id'] = ' ',
    'duplicate node': (d) =>
        _records(d, 'components').add(_records(d, 'components').first),
    'invalid position': (d) =>
        _records(d, 'components').first['position'] = ['x', 0],
    'invalid size': (d) => _records(d, 'components').first['size'] = [-1, 24],
    'missing parent': (d) =>
        _records(d, 'components').first['parent_id'] = 'gone',
    'parent cycle': (d) => _records(d, 'components').first['parent_id'] = 'a',
    'invalid port': (d) => _records(d, 'components').first['ports'] = {
      'p': [1],
    },
    'unknown endpoint': (d) =>
        _records(d, 'links').first['source_component_id'] = 'gone',
    'unknown named port': (d) =>
        _records(d, 'links').first['source_port'] = 'gone',
    'duplicate edge': (d) =>
        _records(d, 'links').add(_records(d, 'links').first),
    'edge without anchors': (d) =>
        _records(d, 'links').first['link_points'] = <Object?>[],
    'unknown route': (d) => _records(d, 'links').first['routing'] = 'typo',
    'unknown arrow': (d) =>
        (_records(d, 'links').first['link_style'] as _Json)['arrow_type'] =
            'typo',
    'missing application codec': (d) =>
        _records(d, 'links').first['dynamic_data'] = {'n': 1},
  };
  for (final entry in cases.entries) {
    test('atomic replacement rejects ${entry.key}', () {
      final g = DiagramController<void, void>()
        ..addComponent(ComponentData(id: 'a'))
        ..addComponent(ComponentData(id: 'b'))
        ..connect(id: 'l', sourceComponentId: 'a', targetComponentId: 'b');
      final view = DiagramController.viewOf(g)
        ..setCanvasPosition(const Offset(48, 20));
      final editing = DiagramEditing(g)..select('b');
      var events = 0;
      g.documentChanges.addListener(() => events++);
      final before = g.serialize();
      final bad = convert.jsonDecode(before) as _Json;
      entry.value(bad);
      expect(
        () => view.deserialize(
          convert.jsonEncode(bad),
          mode: DiagramImportMode.replace,
        ),
        throwsFormatException,
      );
      expect(events, 0);
      expect(g.serialize(), before);
      expect(view.canvasPosition, const Offset(48, 20));
      expect(editing.selectedIds, {'b'});
      expect(editing.canUndo, isFalse);
      editing.dispose();
      view.dispose();
      g.dispose();
    });
  }
}
