import 'dart:collection';

import 'package:diagram_editor/src/codec/json_codec.dart';
import 'package:diagram_editor/src/model/connection.dart';
import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/widgets.dart';
import 'package:meta/meta.dart' show internal;
import 'package:uuid/uuid.dart';

/// Optional application rule applied to prospective connections.
typedef ConnectionValidator<C> =
    bool Function(
      ComponentData<C> source,
      String? sourcePort,
      ComponentData<C> target,
      String? targetPort,
    );

/// A diagram node in document coordinates, with optional named anchors.
class ComponentData<C> with ChangeNotifier {
  /// Creates a node at [position]. Omit [id] to generate a UUID.
  /// Port alignments may extend beyond the node.
  ComponentData({
    String? id,
    Offset position = Offset.zero,
    Size size = const Size(80, 80),
    this.minSize = const Size(4, 4),
    this.type,
    C? data,
    Map<String, Alignment> ports = const {},
  }) : id = id ?? const Uuid().v4(),
       _position = position,
       _size = size,
       _data = data,
       _ports = Map.unmodifiable(ports) {
    if (this.id.trim().isEmpty) throw ArgumentError.value(this.id, 'id');
    if (!position.isFinite) throw ArgumentError.value(position, 'position');
    if (!minSize.isFinite || minSize.width < 0 || minSize.height < 0) {
      throw ArgumentError.value(minSize, 'minSize');
    }
    _checkSize(size);
    _checkPorts(ports);
  }

  /// Reads one serialized node, using [decodeData] for an application payload.
  /// Use the controller to import and validate a complete diagram.
  factory ComponentData.fromJson(
    Map<String, dynamic> json, {
    C Function(Map<String, dynamic> json)? decodeData,
  }) {
    final position = _pair(json['position']);
    final size = _pair(json['size']);
    final minimum = _pair(json['min_size']);
    final rawPorts = json['ports'] as Map<String, dynamic>? ?? {};
    final result =
        ComponentData<C>(
            id: json['id'] as String,
            position: Offset(position.$1, position.$2),
            size: Size(size.$1, size.$2),
            minSize: Size(minimum.$1, minimum.$2),
            type: json['type'] as String?,
            ports: rawPorts.map((name, value) {
              final xy = _pair(value);
              return MapEntry(name, Alignment(xy.$1, xy.$2));
            }),
            data: JsonCodec.decodeValue<C>(
              json['dynamic_data'],
              decodeData,
              'componentDataCodec',
            ),
          )
          .._zOrder = json['z_order'] as int
          .._index.parentId = json['parent_id'] as String?;
    result._index.children.addAll(
      (json['children_ids'] as List? ?? []).cast<String>(),
    );
    for (final value in json['connections'] as List? ?? []) {
      result.addConnection(Connection.fromJson(value as Map<String, dynamic>));
    }
    return result;
  }

  static void _checkPorts(Map<String, Alignment> ports) {
    for (final entry in ports.entries) {
      if (entry.key.trim().isEmpty ||
          !entry.value.x.isFinite ||
          !entry.value.y.isFinite) {
        throw ArgumentError.value(entry, 'ports');
      }
    }
  }

  static (double, double) _pair(Object? value) {
    if (value is! List || value.length != 2) {
      throw const FormatException('Expected a coordinate pair');
    }
    return ((value[0] as num).toDouble(), (value[1] as num).toDouble());
  }

  /// Stable document identifier used by links and parent relationships.
  final String id;

  /// Smallest allowed node dimensions in diagram units.
  final Size minSize;

  /// Optional application-defined node kind, preserved during serialization.
  final String? type;

  /// Named anchors in Flutter alignment coordinates, relative to the node.
  Map<String, Alignment> get ports => _ports;
  Map<String, Alignment> _ports;

  /// Changes anchors after the owning document has checked references.
  @internal
  void replacePorts(Map<String, Alignment> value, ComponentIndex owner) {
    if (!identical(owner, _index)) throw StateError('Component owner mismatch');
    _checkPorts(value);
    if (mapEquals(_ports, value)) return;
    _ports = Map.unmodifiable(value);
    notifyListeners();
  }

  Offset _position;

  /// Top-left corner in diagram coordinates.
  Offset get position => _position;
  set position(Offset value) {
    if (!value.isFinite) throw ArgumentError.value(value, 'position');
    if (_position == value) return;
    _position = value;
    notifyListeners();
  }

  Size _size;

  /// Node dimensions in diagram units.
  Size get size => _size;
  set size(Size value) {
    _checkSize(value);
    if (_size == value) return;
    _size = value;
    notifyListeners();
  }

  void _checkSize(Size value) {
    if (!value.isFinite ||
        value.width < minSize.width ||
        value.height < minSize.height) {
      throw ArgumentError.value(value, 'size', 'Must be finite and >= minSize');
    }
  }

  int _zOrder = 0;

  /// Stacking order within the diagram. Higher values paint above lower values.
  int get zOrder => _zOrder;
  set zOrder(int value) {
    if (_zOrder == value) return;
    _zOrder = value;
    notifyListeners();
  }

  C? _data;

  /// Application payload to display and persist using the component codec.
  C? get data => _data;
  set data(C? value) {
    _data = value;
    notifyListeners();
  }

  ComponentIndex _index = ComponentIndex();
  bool _attached = false;

  /// Parent component identifier, or null for a top-level component.
  String? get parentId => _index.parentId;

  /// Read-only identifiers of the immediate children.
  List<String> get childrenIds => UnmodifiableListView(_index.children);

  /// Read-only index of incoming and outgoing links on this node.
  List<Connection> get connections => UnmodifiableListView(_index.connections);

  ComponentIndex get _detachedIndex {
    if (_attached) {
      throw StateError(
        'Use the diagram controller to edit attached relationships',
      );
    }
    return _index;
  }

  /// Transfers exclusive ownership of the relationship indexes to a document.
  @internal
  ComponentIndex attachToDocument() {
    final index = _detachedIndex;
    _attached = true;
    return index;
  }

  @internal
  void detachFromDocument(ComponentIndex index) {
    if (!identical(index, _index)) throw StateError('Component owner mismatch');
    _attached = false;
    _index = ComponentIndex();
  }

  /// Signals a mutation made inside an application-owned payload.
  void updateComponent() => notifyListeners();

  /// Translates this node by [offset] in diagram units.
  void move(Offset offset) => position += offset;

  /// Sets the top-left position in diagram coordinates.
  // ignore: use_setters_to_change_properties
  void setPosition(Offset position) => this.position = position;

  /// Applies a size change in diagram units and clamps each axis to [minSize].
  void resizeDelta(Offset deltaSize) {
    if (!deltaSize.isFinite) throw ArgumentError.value(deltaSize, 'deltaSize');
    size = Size(
      (size.width + deltaSize.dx).clamp(minSize.width, double.infinity),
      (size.height + deltaSize.dy).clamp(minSize.height, double.infinity),
    );
  }

  /// Sets the dimensions in diagram units, subject to [minSize].
  // ignore: use_setters_to_change_properties
  void setSize(Size size) => this.size = size;

  /// Resolves an alignment to an offset relative to the top-left of this node.
  Offset getPointOnComponent(Alignment alignment) => alignment.alongSize(size);

  /// Standalone index helpers. For attached nodes use the controller so both
  /// endpoints and parent/child indexes stay consistent.
  void addConnection(Connection connection) =>
      _detachedIndex.connections.add(connection);

  /// Removes a link reference on a detached node.
  void removeConnection(String linkId) =>
      _detachedIndex.removeConnection(linkId);

  /// Records a parent on a detached node. To move an attached node into a
  /// group, change its parent through the owning controller.
  // ignore: use_setters_to_change_properties
  void setParent(String parentId) => _detachedIndex.parentId = parentId;

  /// Clears the parent reference on a detached node.
  void removeParent() => _detachedIndex.parentId = null;

  /// Indexes a child on a detached node.
  void addChild(String childId) => _detachedIndex.children.add(childId);

  /// Removes a child reference on a detached node.
  void removeChild(String childId) => _detachedIndex.children.remove(childId);

  @internal
  void clearRelationshipIndexes() {
    _detachedIndex.children.clear();
    _detachedIndex.connections.clear();
  }

  @override
  String toString() => 'ComponentData($id), position: $position';

  /// Encodes this node, its port alignments and its relationships.
  Map<String, dynamic> toJson({
    Map<String, dynamic> Function(C value)? encodeData,
  }) => {
    'id': id,
    'position': [position.dx, position.dy],
    'size': [size.width, size.height],
    'min_size': [minSize.width, minSize.height],
    'type': type,
    'z_order': zOrder,
    'parent_id': parentId,
    'children_ids': childrenIds,
    'connections': connections.map((c) => c.toJson()).toList(),
    'ports': ports.map((key, value) => MapEntry(key, [value.x, value.y])),
    'dynamic_data': JsonCodec.encodeValue<C>(
      data,
      encodeData,
      'componentDataCodec',
    ),
  };
}

/// Writable relationship indexes exclusively held by the owning document.
@internal
class ComponentIndex {
  String? parentId;
  final List<String> children = [];
  final List<Connection> connections = [];
  void removeConnection(String linkId) =>
      connections.removeWhere((connection) => connection.linkId == linkId);
}
