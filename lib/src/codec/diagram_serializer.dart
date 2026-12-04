import 'dart:convert';

import 'package:diagram_editor/src/codec/json_codec.dart';
import 'package:diagram_editor/src/model/component_data.dart';
import 'package:diagram_editor/src/model/connection.dart';
import 'package:diagram_editor/src/model/diagram_data.dart';
import 'package:diagram_editor/src/model/link_data.dart';

/// Reads unversioned 0.2.3/1.0 documents and the version 2 document format.
class DiagramSerializer<C, L> {
  const DiagramSerializer({
    this.componentDataCodec,
    this.linkDataCodec,
    this.connectionValidator,
  });

  final JsonCodec<C>? componentDataCodec;
  final JsonCodec<L>? linkDataCodec;
  final ConnectionValidator<C>? connectionValidator;

  String serialize(DiagramData<C, L> diagram, {bool subgraph = false}) {
    final ids = subgraph
        ? diagram.components.map((node) => node.id).toSet()
        : null;
    Map<String, dynamic> encodeNode(ComponentData<C> node) {
      final json = node.toJson(encodeData: componentDataCodec?.encode);
      if (ids != null) {
        if (!ids.contains(node.parentId)) json['parent_id'] = null;
        json['children_ids'] = node.childrenIds.where(ids.contains).toList();
        json['connections'] = node.connections
            .where((edge) => ids.contains(edge.otherComponentId))
            .map((edge) => edge.toJson())
            .toList();
      }
      return json;
    }

    return jsonEncode({
      'schema_version': 2,
      'components': diagram.components.map(encodeNode).toList(),
      'links': diagram.links
          .map((l) => l.toJson(encodeData: linkDataCodec?.encode))
          .toList(),
    });
  }

  /// Validates a complete graph before returning any application-visible data.
  DiagramData<C, L> deserialize(
    String json, {
    bool validateConnections = true,
  }) {
    final Object? doc;
    try {
      doc = jsonDecode(json);
    } on FormatException catch (error) {
      throw FormatException('Invalid diagram JSON: ${error.message}');
    }
    if (doc is! Map<String, dynamic>) {
      throw const FormatException('Diagram JSON must be an object');
    }
    if (doc.containsKey('schema_version') &&
        (doc['schema_version'] is! int || doc['schema_version'] != 2)) {
      throw FormatException(
        'Unsupported diagram schema_version: ${doc['schema_version']}',
      );
    }
    final nodes = doc['components'];
    final edges = doc['links'];
    if (nodes is! List || edges is! List) {
      throw const FormatException(
        'Diagram JSON must contain "components" and "links" arrays',
      );
    }
    final components = <String, ComponentData<C>>{};
    final links = <String, LinkData<L>>{};
    for (var i = 0; i < nodes.length; i++) {
      final component = _read('components[$i]', () {
        final record = nodes[i] as Map<String, dynamic>;
        return ComponentData<C>.fromJson(
          record,
          decodeData: componentDataCodec?.decode,
        );
      });
      if (components.containsKey(component.id)) {
        throw FormatException('Duplicate component ID: ${component.id}');
      }
      components[component.id] = component;
      // The parent and link records own these relationships. Older writers
      // stored duplicate indexes that may be stale.
      component.clearRelationshipIndexes();
    }
    final verified = <String>{};
    for (final component in components.values) {
      final parent = component.parentId;
      if (parent != null) {
        final owner = components[parent];
        if (owner == null) {
          throw FormatException('Missing parent $parent for ${component.id}');
        }
        owner.addChild(component.id);
      }
      final path = <String>{};
      String? cursor = component.id;
      while (cursor != null && !verified.contains(cursor)) {
        if (!path.add(cursor)) {
          throw FormatException('Hierarchy cycle at $cursor');
        }
        cursor = components[cursor]?.parentId;
      }
      verified.addAll(path);
    }
    for (var i = 0; i < edges.length; i++) {
      final link = _read('links[$i]', () {
        final record = edges[i] as Map<String, dynamic>;
        return LinkData<L>.fromJson(record, decodeData: linkDataCodec?.decode);
      });
      if (links.containsKey(link.id)) {
        throw FormatException('Duplicate link ID: ${link.id}');
      }
      final source = components[link.sourceComponentId];
      final target = components[link.targetComponentId];
      if (source == null || target == null) {
        throw FormatException('Missing endpoint for link ${link.id}');
      }
      if ((link.sourcePort != null &&
              !source.ports.containsKey(link.sourcePort)) ||
          (link.targetPort != null &&
              !target.ports.containsKey(link.targetPort))) {
        throw FormatException('Unknown port on link ${link.id}');
      }
      final validator = connectionValidator;
      if (validateConnections &&
          validator != null &&
          !_read(
            'links[$i]',
            () => validator(source, link.sourcePort, target, link.targetPort),
          )) {
        throw FormatException('Connection rule rejected link ${link.id}');
      }
      source.addConnection(
        OutgoingConnection(linkId: link.id, otherComponentId: target.id),
      );
      target.addConnection(
        IncomingConnection(linkId: link.id, otherComponentId: source.id),
      );
      links[link.id] = link;
    }
    return DiagramData(
      components: components.values.toList(),
      links: links.values.toList(),
    );
  }

  T _read<T>(String field, T Function() decode) {
    try {
      return decode();
    } on Object catch (error) {
      throw FormatException('Invalid $field: $error');
    }
  }
}
