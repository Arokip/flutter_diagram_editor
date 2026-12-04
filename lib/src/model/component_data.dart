import 'dart:collection';

import 'package:diagram_editor/src/codec/json_codec.dart';
import 'package:diagram_editor/src/model/connection.dart';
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
       ports = Map.unmodifiable(ports) {
    if (this.id.trim().isEmpty) throw ArgumentError.value(this.id, 'id');
    if (!position.isFinite) throw ArgumentError.value(position, 'position');
    if (!minSize.isFinite || minSize.width < 0 || minSize.height < 0) {
      throw ArgumentError.value(minSize, 'minSize');
    }
    _checkSize(size);
    for (final entry in ports.entries) {
      if (entry.key.trim().isEmpty ||
          !entry.value.x.isFinite ||
          !entry.value.y.isFinite) {
        throw ArgumentError.value(entry, 'ports');
      }
    }
  }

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

  static (double, double) _pair(Object? value) {
    if (value is! List || value.length != 2) {
      throw const FormatException('Expected a coordinate pair');
    }
    return ((value[0] as num).toDouble(), (value[1] as num).toDouble());
  }

  final String id;
  final Size minSize;
  final String? type;

  /// Named anchors in Flutter alignment coordinates, relative to the node.
  final Map<String, Alignment> ports;

  Offset _position;
  Offset get position => _position;
  set position(Offset value) {
    if (!value.isFinite) throw ArgumentError.value(value, 'position');
    if (_position == value) return;
    _position = value;
    notifyListeners();
  }

  Size _size;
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
  int get zOrder => _zOrder;
  set zOrder(int value) {
    if (_zOrder == value) return;
    _zOrder = value;
    notifyListeners();
  }

  C? _data;
  C? get data => _data;
  set data(C? value) {
    _data = value;
    notifyListeners();
  }

  ComponentIndex _index = ComponentIndex();
  bool _attached = false;
  String? get parentId => _index.parentId;
  List<String> get childrenIds => UnmodifiableListView(_index.children);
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

  void move(Offset offset) => position += offset;
  // Maintains the method form used by existing editors.
  // ignore: use_setters_to_change_properties
  void setPosition(Offset position) => this.position = position;

  void resizeDelta(Offset deltaSize) {
    if (!deltaSize.isFinite) throw ArgumentError.value(deltaSize, 'deltaSize');
    size = Size(
      (size.width + deltaSize.dx).clamp(minSize.width, double.infinity),
      (size.height + deltaSize.dy).clamp(minSize.height, double.infinity),
    );
  }

  // Maintains the method form used by existing editors.
  // ignore: use_setters_to_change_properties
  void setSize(Size size) => this.size = size;

  Offset getPointOnComponent(Alignment alignment) => alignment.alongSize(size);

  /// Standalone index helpers. For attached nodes use the controller so both
  /// endpoints and parent/child indexes stay consistent.
  void addConnection(Connection connection) =>
      _detachedIndex.connections.add(connection);
  void removeConnection(String linkId) =>
      _detachedIndex.removeConnection(linkId);
  // Retains the 1.x standalone parent helper.
  // ignore: use_setters_to_change_properties
  void setParent(String parentId) => _detachedIndex.parentId = parentId;
  void removeParent() => _detachedIndex.parentId = null;
  void addChild(String childId) => _detachedIndex.children.add(childId);
  void removeChild(String childId) => _detachedIndex.children.remove(childId);

  @internal
  void clearRelationshipIndexes() {
    _detachedIndex.children.clear();
    _detachedIndex.connections.clear();
  }

  @override
  String toString() => 'ComponentData($id), position: $position';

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
