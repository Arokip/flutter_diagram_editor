import 'dart:convert' show jsonDecode, jsonEncode;
import 'dart:io';

import 'package:diagram_editor/diagram_editor.dart';
// Material is bundled with the minimum supported Flutter SDK.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  DiagramController<String, String> graph() {
    const codec = JsonCodec<String>(encode: _encode, decode: _decode);
    return DiagramController<String, String>(
        componentDataCodec: codec,
        linkDataCodec: codec,
      )
      ..addComponent(
        ComponentData(id: 'a', ports: const {'out': Alignment.centerRight}),
      )
      ..addComponent(
        ComponentData(
          id: 'b',
          position: const Offset(200, 200),
          ports: const {'in': Alignment.centerLeft},
        ),
      );
  }

  test(
    'moving multiple roots translates shared joints once and validates first',
    () {
      final c = graph()
        ..connect(id: 'l', sourceComponentId: 'a', targetComponentId: 'b')
        ..insertLinkJoint('l', const Offset(170, 20), 1);
      var edits = 0;
      c.documentChanges.addListener(() => edits++);
      c.moveComponentsWithChildren(['a', 'b', 'a'], const Offset(10, 30));
      expect(c.getLink('l').linkPoints[1], const Offset(180, 50));
      expect(edits, 1);
      final before = c.serialize();
      expect(
        () =>
            c.moveComponentsWithChildren(['a', 'missing'], const Offset(30, 0)),
        throwsArgumentError,
      );
      expect(c.serialize(), before);
    },
  );

  test('attached nodes protect relationships and belong to one graph', () {
    final c = graph();
    final a = c.getComponent('a');
    final other = DiagramController<String, String>();
    expect(() => other.addComponent(a), throwsStateError);
    expect(() => a.addChild('a'), throwsStateError);
    expect(() => a.setParent('ghost'), throwsStateError);
    expect(a.childrenIds, isEmpty);
    expect(other.components, isEmpty);
    c.removeComponent('a');
    other.addComponent(a);
    expect(other.getComponent('a'), same(a));
  });

  test(
    'self-links have a visible and hittable loop that travels with the node',
    () {
      final c = graph()
        ..connect(id: 'loop', sourceComponentId: 'a', targetComponentId: 'a');
      final link = c.getLink('loop');
      final before = link.routedPoints;
      expect(before.length, greaterThan(2));
      expect(before.any((p) => p.dx > 80 || p.dy < 0), isTrue);
      expect(c.determineLinkSegmentIndex('loop', before[1]), 1);
      c.moveComponent('a', const Offset(20, 40));
      expect(
        link.routedPoints,
        before.map((p) => p + const Offset(20, 40)).toList(),
      );
      final copy = graph()
        ..deserialize(c.serialize(), mode: DiagramImportMode.replace);
      expect(copy.getLink('loop').routedPoints, link.routedPoints);
    },
  );

  test('opposing ports leave both node bodies clear on a backwards edge', () {
    final c = DiagramController<void, void>()
      ..addComponent(
        ComponentData(
          id: 's',
          position: const Offset(50, 0),
          size: const Size(100, 50),
          ports: const {'out': Alignment.centerRight},
        ),
      )
      ..addComponent(
        ComponentData(
          id: 't',
          position: const Offset(0, 100),
          size: const Size(100, 50),
          ports: const {'in': Alignment.centerLeft},
        ),
      )
      ..connect(
        id: 'e',
        sourceComponentId: 's',
        targetComponentId: 't',
        sourcePort: 'out',
        targetPort: 'in',
        routing: LinkRouting.orthogonal,
      );
    final route = c.getLink('e').routedPoints;
    expect(route[1].dx, greaterThan(150));
    expect(route[route.length - 2].dx, lessThan(0));
    for (var i = 1; i < route.length; i++) {
      final mid = (route[i - 1] + route[i]) / 2;
      expect(c.determineLinkSegmentIndex('e', mid), 1);
      expect(
        route[i].dx == route[i - 1].dx || route[i].dy == route[i - 1].dy,
        isTrue,
      );
    }
    c.deserialize(c.serialize(), mode: DiagramImportMode.replace);
    expect(c.getLink('e').routedPoints, route);
    c.dispose();
  });

  test('direct joint edits realign border anchors before observers run', () {
    final c = graph()
      ..connect(id: 'l', sourceComponentId: 'a', targetComponentId: 'b');
    final link = c.getLink('l');
    final states = <Offset>[];
    c.documentChanges.addListener(() => states.add(link.linkPoints.first));
    link.insertMiddlePoint(const Offset(40, -50), 1);
    expect(states, [const Offset(40, 0)]);
    link.setMiddlePointPosition(const Offset(-30, 40), 1);
    expect(states.last, const Offset(0, 40));
  });

  test('invalid sizes, geometry, cycles and styles reject atomic imports', () {
    final c = graph()
      ..connect(id: 'l', sourceComponentId: 'a', targetComponentId: 'b');
    final before = c.serialize();
    void rejects(
      void Function(Map<String, dynamic> a, Map<String, dynamic> edge) corrupt,
    ) {
      final doc = jsonDecode(before) as Map<String, dynamic>;
      corrupt(
        (doc['components'] as List).first as Map<String, dynamic>,
        (doc['links'] as List).first as Map<String, dynamic>,
      );
      expect(
        () => c.deserialize(jsonEncode(doc), mode: DiagramImportMode.replace),
        throwsFormatException,
      );
      expect(c.serialize(), before);
    }

    rejects((a, edge) => a['size'] = [-1, 15]);
    rejects((a, edge) => a['parent_id'] = 'a');
    rejects(
      (a, edge) => edge['link_points'] = [
        [0, 0],
      ],
    );
    rejects((a, edge) => edge['source_port'] = 'missing');
    rejects((a, edge) => (edge['link_style'] as Map)['line_width'] = 0);
  });

  test('interactive and imported connections apply the same app rule', () {
    final restricted =
        DiagramController<String, String>(
            connectionValidator: (source, sourcePort, target, targetPort) =>
                source.type == 'producer' &&
                target.connections.whereType<IncomingConnection>().isEmpty,
          )
          ..addComponent(ComponentData(id: 'a', type: 'producer'))
          ..addComponent(ComponentData(id: 'b'));
    expect(
      restricted.canConnect(sourceComponentId: 'a', targetComponentId: 'b'),
      isTrue,
    );
    restricted.connect(sourceComponentId: 'a', targetComponentId: 'b');
    expect(
      restricted.canConnect(sourceComponentId: 'a', targetComponentId: 'b'),
      isFalse,
    );
    final before = restricted.serialize();
    restricted.deserialize(before, mode: DiagramImportMode.replace);
    expect(
      () => restricted.connect(sourceComponentId: 'a', targetComponentId: 'b'),
      throwsArgumentError,
    );
    final invalid = graph()
      ..connect(sourceComponentId: 'a', targetComponentId: 'b');
    expect(
      () => restricted.deserialize(
        invalid.serialize(),
        mode: DiagramImportMode.replace,
      ),
      throwsFormatException,
    );
    expect(restricted.serialize(), before);
  });

  test('missing payload codecs do not silently discard application data', () {
    final missing = DiagramController<String, String>()
      ..addComponent(ComponentData(id: 'unsafe', data: 'payload'));
    expect(missing.serialize, throwsStateError);
    expect(missing.components.values.single.toJson, throwsStateError);
    final encoded = graph()
      ..setComponentData('a', 'saved')
      ..connect(sourceComponentId: 'a', targetComponentId: 'b', data: 'edge');
    expect(
      () => missing.deserialize(
        encoded.serialize(),
        mode: DiagramImportMode.replace,
      ),
      throwsFormatException,
    );
    final value = encoded.getComponent('a').toJson(encodeData: _encode);
    expect(() => ComponentData<String>.fromJson(value), throwsFormatException);
  });

  test(
    'model mutations publish document geometry and rebuild derived indexes',
    () {
      final c = graph()
        ..connect(id: 'l', sourceComponentId: 'a', targetComponentId: 'b');
      final before = c.getLink('l').linkPoints.first;
      var edits = 0;
      c.documentChanges.addListener(() => edits++);
      c.getComponent('a').position = const Offset(50, 0);
      expect(c.getLink('l').linkPoints.first, isNot(before));
      c.getLink('l').data = 'edited';
      c.showLinkJoints('l');
      expect(edits, 2);
      final json = (jsonDecode(c.serialize()) as Map<String, dynamic>)
        ..remove('schema_version');
      for (final node
          in (json['components'] as List).cast<Map<String, dynamic>>()) {
        node['connections'] = <Object>[];
        node['children_ids'] = ['stale'];
      }
      c.deserialize(jsonEncode(json), mode: DiagramImportMode.replace);
      expect(c.getComponent('a').connections.single.linkId, 'l');
      expect(c.getComponent('a').childrenIds, isEmpty);
    },
  );

  test('named anchors resize and orthogonal routes retain editable joints', () {
    final c = graph()
      ..connect(
        id: 'edge',
        sourceComponentId: 'a',
        sourcePort: 'out',
        targetComponentId: 'b',
        targetPort: 'in',
        routing: LinkRouting.orthogonal,
      )
      ..insertLinkJoint('edge', const Offset(120, 110), 1)
      ..setComponentSize('a', const Size(100, 60));
    final link = c.getLink('edge');
    expect(link.linkPoints, [
      const Offset(100, 30),
      const Offset(120, 110),
      const Offset(200, 240),
    ]);
    final route = link.routedPoints;
    for (var i = 1; i < route.length; i++) {
      expect(
        route[i].dx == route[i - 1].dx || route[i].dy == route[i - 1].dy,
        isTrue,
      );
    }
    expect(c.determineLinkSegmentIndex('edge', const Offset(120, 70)), 1);
    expect(c.determineLinkSegmentIndex('edge', const Offset(200, 150)), 2);
    final copy = graph()
      ..deserialize(c.serialize(), mode: DiagramImportMode.replace);
    expect(copy.getLink('edge').routedPoints, route);
    expect(copy.getLink('edge').sourcePort, 'out');
  });

  test('rejected IDs, ports and cycles preserve prior graph', () {
    final c = graph()
      ..addComponent(ComponentData(id: 'child'))
      ..setComponentParent('b', 'a')
      ..setComponentParent('child', 'b')
      ..setComponentParent('b', 'child');
    expect(c.getComponent('b').parentId, 'a');
    final before = c.serialize();
    expect(() => c.addComponent(ComponentData(id: 'a')), throwsArgumentError);
    expect(
      () => c.connect(
        sourceComponentId: 'a',
        sourcePort: 'unknown',
        targetComponentId: 'b',
      ),
      throwsArgumentError,
    );
    expect(c.serialize(), before);
  });

  test('coincident and self endpoints stay finite across shape aligners', () {
    for (final aligner in [
      LinkAttachment.rectangular(),
      LinkAttachment.oval(),
      LinkAttachment.crystal(),
    ]) {
      final c = graph()
        ..linkEndpointAligner = aligner
        ..setComponentPosition('b', Offset.zero)
        ..connect(id: 'overlap', sourceComponentId: 'a', targetComponentId: 'b')
        ..connect(id: 'self', sourceComponentId: 'a', targetComponentId: 'a');
      expect(c.serialize, returnsNormally);
      c.removeComponent('a');
      expect(c.links, isEmpty);
      expect(c.getComponent('b').connections, isEmpty);
    }
  });

  test('each import validates full input before touching the document', () {
    final c = graph()
      ..connect(id: 'l', sourceComponentId: 'a', targetComponentId: 'b');
    final before = c.serialize();
    final corrupt = jsonDecode(before) as Map<String, dynamic>;
    (corrupt['links'] as List)
            .cast<Map<String, dynamic>>()
            .first['target_component_id'] =
        'missing';
    for (final doc in [
      jsonEncode(corrupt),
      '{"components":[false],"links":[]}',
      '{"schema_version":99,"components":[],"links":[]}',
    ]) {
      expect(
        () => c.deserialize(doc, mode: DiagramImportMode.replace),
        throwsFormatException,
      );
      expect(c.serialize(), before);
    }
    expect(() => c.deserialize(before), throwsFormatException);
    expect(c.serialize(), before);
  });

  test('reads a 1.0 export with hierarchy, typed data, style and a joint', () {
    final c = graph()
      ..deserialize(
        File('test/fixtures/diagram_1_0_0.json').readAsStringSync(),
        mode: DiagramImportMode.replace,
      );
    expect(c.getComponent('extract').childrenIds, ['load']);
    expect(c.getComponent('load').data, 'Sink');
    final edge = c.links.values.single;
    expect(edge.data, 'events');
    expect(edge.linkStyle.lineType, LineType.dashed);
    expect(edge.linkStyle.arrowType, ArrowType.arrow);
    expect(edge.linkPoints[1], const Offset(135, 60));
    expect(edge.routing, LinkRouting.direct);
  });

  test('reads unversioned 0.2.3 export and canonicalizes its links', () {
    final c = graph()
      ..deserialize(
        File('test/fixtures/diagram_0_2_3.json').readAsStringSync(),
        mode: DiagramImportMode.replace,
      );
    expect(c.getComponent('a').connections.single, isA<OutgoingConnection>());
    expect(c.links.values.single.linkStyle.lineType, LineType.solid);
    expect((jsonDecode(c.serialize()) as Map)['schema_version'], 2);
  });

  test('shared views observe complete edits after original is disposed', () {
    final c = graph();
    final v = DiagramController<String, String>.viewOf(c);
    final states = <String>[];
    v.documentChanges.addListener(() => states.add(v.serialize()));
    c
      ..connect(id: 'l', sourceComponentId: 'a', targetComponentId: 'b')
      ..setComponentData('a', 'hello')
      ..setLinkData('l', 'edge')
      ..setLinkStyle('l', const LinkStyle(lineWidth: 3))
      ..setComponentParent('b', 'a')
      ..moveComponentWithChildren('a', const Offset(2, 3));
    expect(states, hasLength(6));
    expect(states.last, v.serialize());
    c.dispose();
    v.setComponentData('b', 'other');
    expect(states, hasLength(7));
    v.dispose();
  });
}

Map<String, dynamic> _encode(String value) => {'value': value};
String _decode(Map<String, dynamic> json) => json['value'] as String;
