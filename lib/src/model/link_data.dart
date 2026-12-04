import 'dart:collection';

import 'package:diagram_editor/src/codec/json_codec.dart';

import 'package:diagram_editor/src/model/link_style.dart';
import 'package:flutter/widgets.dart';

/// Connects editable anchors directly or with right-angle bends.
enum LinkRouting { direct, orthogonal }

/// A directed edge. Endpoints and manual joints are stored in document space.
class LinkData<L> with ChangeNotifier {
  LinkData({
    required this.id,
    required this.sourceComponentId,
    required this.targetComponentId,
    required List<Offset> linkPoints,
    this.sourcePort,
    this.targetPort,
    this.routing = LinkRouting.direct,
    LinkStyle? linkStyle,
    L? data,
  }) : _points = List.of(linkPoints),
       _linkStyle = linkStyle ?? const LinkStyle(),
       _data = data {
    if (id.trim().isEmpty) throw ArgumentError.value(id, 'id');
    if (_points.length < 2 || _points.any((p) => !p.isFinite)) {
      throw ArgumentError.value(
        linkPoints,
        'linkPoints',
        'Expected at least two finite points',
      );
    }
    _linkStyle.validate();
  }

  factory LinkData.fromJson(
    Map<String, dynamic> json, {
    L Function(Map<String, dynamic> json)? decodeData,
  }) => LinkData<L>(
    id: json['id'] as String,
    sourceComponentId: json['source_component_id'] as String,
    targetComponentId: json['target_component_id'] as String,
    sourcePort: json['source_port'] as String?,
    targetPort: json['target_port'] as String?,
    routing: LinkRouting.values.byName(json['routing'] as String? ?? 'direct'),
    linkStyle: LinkStyle.fromJson(json['link_style'] as Map<String, dynamic>),
    linkPoints: (json['link_points'] as List).map((value) {
      if (value is! List || value.length != 2) {
        throw const FormatException('Expected a link coordinate pair');
      }
      return Offset((value[0] as num).toDouble(), (value[1] as num).toDouble());
    }).toList(),
    data: JsonCodec.decodeValue<L>(
      json['dynamic_data'],
      decodeData,
      'linkDataCodec',
    ),
  );

  final String id;
  final String sourceComponentId;
  final String targetComponentId;
  final String? sourcePort;
  final String? targetPort;
  final LinkRouting routing;
  final List<Offset> _points;

  /// Endpoint and user-placed joint coordinates, excluding automatic bends.
  late final List<Offset> linkPoints = UnmodifiableListView(_points);

  Offset? _elbow(Offset a, Offset b) =>
      routing == LinkRouting.orthogonal && a.dx != b.dx && a.dy != b.dy
      ? Offset(b.dx, a.dy)
      : null;

  (Rect, Rect)? _portBounds;
  List<Offset>? _portRoute;

  // Orient the two opposite faces along one horizontal axis, route between
  // their rectangles, then transform the bends back into diagram coordinates.
  List<Offset>? _routePorts(Offset start, Offset end) {
    final bounds = _portBounds;
    if (bounds == null) return null;
    final (source, target) = bounds;
    final vertical =
        (start.dy == source.bottom && end.dy == target.top) ||
        (start.dy == source.top && end.dy == target.bottom);
    if (!vertical &&
        !(start.dx == source.right && end.dx == target.left) &&
        !(start.dx == source.left && end.dx == target.right)) {
      return null;
    }
    final forward = vertical
        ? start.dy == source.bottom
        : start.dx == source.right;
    final sign = forward ? 1.0 : -1.0;
    Offset project(Offset p) =>
        vertical ? Offset(sign * p.dy, p.dx) : Offset(sign * p.dx, p.dy);
    Offset unproject(Offset p) =>
        vertical ? Offset(p.dy, sign * p.dx) : Offset(sign * p.dx, p.dy);
    final a = project(start);
    final b = project(end);
    final bends = <Offset>[];
    if (a.dx < b.dx) {
      if (a.dy == b.dy) return [start, end];
      final x = (a.dx + b.dx) / 2;
      bends.addAll([Offset(x, a.dy), Offset(x, b.dy)]);
    } else {
      const gap = 16.0;
      final s = Rect.fromPoints(
        project(source.topLeft),
        project(source.bottomRight),
      );
      final t = Rect.fromPoints(
        project(target.topLeft),
        project(target.bottomRight),
      );
      final top = s.expandToInclude(t).top - gap;
      final bottom = s.expandToInclude(t).bottom + gap;
      final double y;
      if (s.bottom < t.top) {
        y = (s.bottom + t.top) / 2;
      } else if (t.bottom < s.top) {
        y = (t.bottom + s.top) / 2;
      } else {
        y = (a.dy - top) + (b.dy - top) < (bottom - a.dy) + (bottom - b.dy)
            ? top
            : bottom;
      }
      bends.addAll([
        Offset(a.dx + gap, a.dy),
        Offset(a.dx + gap, y),
        Offset(b.dx - gap, y),
        Offset(b.dx - gap, b.dy),
      ]);
    }
    return [start, ...bends.map(unproject), end];
  }

  Rect? _loopBounds;
  List<Offset>? get _loopRoute {
    final bounds = _loopBounds;
    if (bounds == null || _points.length != 2) return null;
    final start = _points.first;
    final end = _points.last;
    final outer = bounds.inflate(24);
    // Clockwise order starting on the top edge.
    int side(Offset p) {
      final delta = p - bounds.center;
      if (delta.dx.abs() * bounds.height >= delta.dy.abs() * bounds.width) {
        return delta.dx >= 0 ? 1 : 3;
      }
      return delta.dy >= 0 ? 2 : 0;
    }

    Offset project(int side, Offset p) => switch (side) {
      0 => Offset(p.dx, outer.top),
      1 => Offset(outer.right, p.dy),
      2 => Offset(p.dx, outer.bottom),
      _ => Offset(outer.left, p.dy),
    };
    final from = side(start);
    final to = side(end);
    final departure = project(from, start);
    final arrival = project(to, end);
    if (start == end) {
      final tangent = from.isEven ? const Offset(24, 0) : const Offset(0, -24);
      return [start, departure, departure + tangent, end + tangent, end];
    }
    final corners = [
      outer.topRight,
      outer.bottomRight,
      outer.bottomLeft,
      outer.topLeft,
    ];
    final steps = (to - from) % 4;
    return [
      start,
      departure,
      if (steps == 3)
        corners[to]
      else
        for (var i = 0; i < steps; i++) corners[(from + i) % 4],
      arrival,
      end,
    ];
  }

  /// The polyline to draw, including any bends generated by orthogonal routing.
  List<Offset> get routedPoints {
    final loop = _loopRoute ?? (_points.length == 2 ? _portRoute : null);
    if (loop != null) return loop;
    if (routing == LinkRouting.direct) return linkPoints;
    return [
      _points.first,
      for (var i = 1; i < _points.length; i++) ...[
        if (_elbow(_points[i - 1], _points[i]) case final bend?) bend,
        _points[i],
      ],
    ];
  }

  LinkStyle _linkStyle;
  LinkStyle get linkStyle => _linkStyle;
  set linkStyle(LinkStyle value) {
    value.validate();
    if (_linkStyle == value) return;
    _linkStyle = value;
    updateLink();
  }

  L? _data;
  L? get data => _data;
  set data(L? value) {
    _data = value;
    updateLink();
  }

  bool _areJointsVisible = false;
  bool get areJointsVisible => _areJointsVisible;

  /// Changes only for persistent edits, excluding joint-handle visibility.
  int get revision => _revision;
  int _revision = 0;

  /// Tracks edits that require the document to realign border anchors.
  int get jointRevision => _jointRevision;
  int _jointRevision = 0;

  void _jointsChanged() {
    _jointRevision++;
    updateLink();
  }

  void updateLink() {
    _revision++;
    notifyListeners();
  }

  void _requireFinite(Offset point) {
    if (!point.isFinite) throw ArgumentError.value(point, 'point');
  }

  void setStart(Offset start) => setEndpoints(start, _points.last);
  void setEnd(Offset end) => setEndpoints(_points.first, end);

  void setEndpoints(
    Offset start,
    Offset end, {
    Rect? loopBounds,
    (Rect, Rect)? portBounds,
  }) {
    _requireFinite(start);
    _requireFinite(end);
    final bounds = loopBounds ?? _loopBounds;
    final ports = portBounds ?? _portBounds;
    if (_portBounds == ports &&
        _points.first == start &&
        _points.last == end &&
        _loopBounds == bounds) {
      return;
    }
    _loopBounds = bounds;
    _portBounds = ports;
    final route = _routePorts(start, end);
    _portRoute = route == null ? null : List.unmodifiable(route);
    _points[0] = start;
    _points[_points.length - 1] = end;
    updateLink();
  }

  List<Offset> getLinkPoints() => List.unmodifiable(_points);

  /// Inserts at a one-based segment index. Automatic bends are not joints.
  void insertMiddlePoint(Offset position, int index) {
    RangeError.checkValueInInterval(index, 1, _points.length - 1, 'index');
    _requireFinite(position);
    _points.insert(index, position);
    _jointsChanged();
  }

  void _checkJointIndex(int index) =>
      RangeError.checkValueInInterval(index, 1, _points.length - 2, 'index');

  void setMiddlePointPosition(Offset position, int index) {
    _checkJointIndex(index);
    _requireFinite(position);
    _points[index] = position;
    _jointsChanged();
  }

  void moveMiddlePoint(Offset offset, int index) {
    _checkJointIndex(index);
    setMiddlePointPosition(_points[index] + offset, index);
  }

  void removeMiddlePoint(int index) {
    _checkJointIndex(index);
    _points.removeAt(index);
    _jointsChanged();
  }

  void moveAllMiddlePoints(Offset offset) {
    if (_points.length == 2) return;
    final moved =
        _points.skip(1).take(_points.length - 2).map((p) => p + offset).toList()
          ..forEach(_requireFinite);
    _points.setAll(1, moved);
    _jointsChanged();
  }

  /// Finds the editable segment beneath a viewport point, including its bend.
  int? determineLinkSegmentIndex(
    Offset position,
    Offset canvasPosition,
    double canvasScale,
  ) {
    final local = (position - canvasPosition) / canvasScale;
    final tolerance = linkStyle.lineWidth + 5;
    bool hits(Offset a, Offset b) {
      final delta = b - a;
      final length2 = delta.distanceSquared;
      if (length2 == 0) return (local - a).distance <= tolerance;
      final fromStart = local - a;
      final fraction =
          ((fromStart.dx * delta.dx + fromStart.dy * delta.dy) / length2).clamp(
            0,
            1,
          );
      return (local - (a + delta * fraction.toDouble())).distance <= tolerance;
    }

    final loop = _loopRoute ?? (_points.length == 2 ? _portRoute : null);
    if (loop != null) {
      for (var i = 1; i < loop.length; i++) {
        if (hits(loop[i - 1], loop[i])) return 1;
      }
      return null;
    }
    for (var i = 1; i < _points.length; i++) {
      final a = _points[i - 1];
      final b = _points[i];
      final bend = _elbow(a, b);
      if (hits(a, bend ?? b) || (bend != null && hits(bend, b))) return i;
    }
    return null;
  }

  void showJoints() {
    if (_areJointsVisible) return;
    _areJointsVisible = true;
    notifyListeners();
  }

  void hideJoints() {
    if (!_areJointsVisible) return;
    _areJointsVisible = false;
    notifyListeners();
  }

  Map<String, dynamic> toJson({
    Map<String, dynamic> Function(L value)? encodeData,
  }) => {
    'id': id,
    'source_component_id': sourceComponentId,
    'target_component_id': targetComponentId,
    'source_port': sourcePort,
    'target_port': targetPort,
    'routing': routing.name,
    'link_style': linkStyle.toJson(),
    'link_points': _points.map((point) => [point.dx, point.dy]).toList(),
    'dynamic_data': JsonCodec.encodeValue<L>(data, encodeData, 'linkDataCodec'),
  };
}
