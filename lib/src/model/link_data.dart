import 'dart:collection';
import 'dart:math' as math;
import 'dart:ui' show PathMetric;

import 'package:diagram_editor/src/codec/json_codec.dart';
import 'package:diagram_editor/src/model/link_style.dart';
import 'package:flutter/widgets.dart';
import 'package:meta/meta.dart' show internal;

part 'link_geometry.dart';

/// Connects editable anchors directly or with right-angle bends.
enum LinkRouting {
  /// Straight segments through the editable waypoints.
  direct,

  /// Right-angle segments with generated turns between editable waypoints.
  orthogonal,

  /// A cubic spline through each editable waypoint.
  smooth,
}

/// A directed edge. Endpoints and manual joints are stored in document space.
class LinkData<L> with ChangeNotifier {
  LinkData({
    required this.id,
    required this.sourceComponentId,
    required this.targetComponentId,
    required List<Offset> linkPoints,
    this.sourcePort,
    this.targetPort,
    LinkRouting routing = LinkRouting.direct,
    LinkStyle? linkStyle,
    L? data,
  }) : _routing = routing,
       _points = List.of(linkPoints),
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
  LinkRouting _routing;

  /// The routing strategy for this connection.
  LinkRouting get routing => _routing;
  set routing(LinkRouting value) {
    if (_routing == value) return;
    _routing = value;
    updateLink();
  }

  final List<Offset> _points;

  /// Endpoint and user-placed joint coordinates, excluding automatic bends.
  late final List<Offset> linkPoints = UnmodifiableListView(_points);

  Offset? _elbow(Offset a, Offset b) =>
      routing == LinkRouting.orthogonal && a.dx != b.dx && a.dy != b.dy
      ? Offset(b.dx, a.dy)
      : null;

  (Rect, Rect)? _portBounds;

  // Orient the two opposite faces along one horizontal axis, route between
  // their rectangles, then transform the bends back into diagram coordinates.
  List<Offset>? _routePorts(Offset start, Offset end) {
    final bounds = _portBounds;
    if (bounds == null) return null;
    final (source, target) = bounds;
    final out = _normal(start, source);
    final into = _normal(end, target);
    if (out == null || into == null) return null;
    if (out != -into) {
      return _sideRoute(start, end, out, into, source, target);
    }
    final vertical = out.dy != 0;
    final forward = vertical ? out.dy > 0 : out.dx > 0;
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

  // Same-side and perpendicular ports can need a channel around the two
  // endpoint boxes. Prefer the shortest candidate that clears both interiors.
  List<Offset> _sideRoute(
    Offset start,
    Offset end,
    Offset out,
    Offset into,
    Rect source,
    Rect target,
  ) {
    const gap = 16.0;
    final a = start + out * gap;
    final b = end + into * gap;
    final hull = source.expandToInclude(target).inflate(gap);
    final xs = [a.dx, b.dx, (a.dx + b.dx) / 2, hull.left, hull.right];
    final ys = [a.dy, b.dy, (a.dy + b.dy) / 2, hull.top, hull.bottom];
    Iterable<List<Offset>> channels() sync* {
      yield [Offset(a.dx, b.dy)];
      yield [Offset(b.dx, a.dy)];
      for (final x in xs) {
        yield [Offset(x, a.dy), Offset(x, b.dy)];
      }
      for (final y in ys) {
        yield [Offset(a.dx, y), Offset(b.dx, y)];
      }
      for (final x in xs) {
        for (final y in ys) {
          yield [Offset(x, a.dy), Offset(x, y), Offset(b.dx, y)];
          yield [Offset(a.dx, y), Offset(x, y), Offset(x, b.dy)];
        }
      }
    }

    List<Offset>? best;
    var bestCrossings = 1 << 30;
    var bestLength = double.infinity;
    for (final channel in channels()) {
      // Simplify runs in the same direction. Keep reversals for scoring.
      final path = <Offset>[];
      for (final p in [start, a, ...channel, b, end]) {
        if (path.isNotEmpty && path.last == p) continue;
        if (path.length > 1) {
          final first = path.last - path[path.length - 2];
          final next = p - path.last;
          if ((first.dx == 0 && next.dx == 0 && first.dy * next.dy > 0) ||
              (first.dy == 0 && next.dy == 0 && first.dx * next.dx > 0)) {
            path.removeLast();
          }
        }
        path.add(p);
      }
      var crossings = 0;
      var length = 0.0;
      for (var i = 1; i < path.length; i++) {
        final segment = Rect.fromPoints(path[i - 1], path[i]);
        if (source.overlaps(segment)) crossings++;
        if (target.overlaps(segment)) crossings++;
        length += (path[i] - path[i - 1]).distance;
      }
      // A tiny cost prefers fewer bends on equally long routes.
      length += .001 * path.length;
      if (crossings < bestCrossings ||
          (crossings == bestCrossings && length < bestLength)) {
        best = path;
        bestLength = length;
        bestCrossings = crossings;
      }
    }
    return best!;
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

  static Offset? _normal(Offset anchor, Rect bounds) {
    final delta = anchor - bounds.center;
    if (delta == Offset.zero) return null;
    return delta.dx.abs() * bounds.height >= delta.dy.abs() * bounds.width
        ? Offset(delta.dx.sign, 0)
        : Offset(0, delta.dy.sign);
  }

  _LinkGeometry? _cached;
  _LinkGeometry get _geometry => _cached ??= _buildGeometry();

  _LinkGeometry _buildGeometry() {
    final bounds = _portBounds;
    final startNormal = bounds == null
        ? null
        : _normal(_points.first, bounds.$1);
    final endNormal = bounds == null ? null : _normal(_points.last, bounds.$2);
    final delta = _points.last - _points.first;
    double towards(Offset? normal) =>
        normal == null ? 0 : normal.dx * delta.dx + normal.dy * delta.dy;
    // A backwards cubic needs an exterior turn to leave and approach each
    // port from the correct side. Forward cubics use just the two anchors.
    final detour =
        routing == LinkRouting.smooth &&
        (towards(startNormal) < 0 || towards(endNormal) > 0);
    final routed =
        _loopRoute ??
        (_points.length == 2 &&
                sourcePort != null &&
                targetPort != null &&
                (routing == LinkRouting.orthogonal || detour)
            ? _routePorts(_points.first, _points.last)
            : null);
    final anchors = [_points.first];
    final owners = <int>[];
    if (routed != null) {
      anchors.addAll(routed.skip(1));
      owners.addAll(List.filled(routed.length - 1, 1));
    } else {
      for (var i = 1; i < _points.length; i++) {
        if (_elbow(_points[i - 1], _points[i]) case final bend?) {
          anchors.add(bend);
          owners.add(i);
        }
        anchors.add(_points[i]);
        owners.add(i);
      }
    }
    return _LinkGeometry.build(
      anchors,
      owners,
      linkStyle,
      smooth: routing == LinkRouting.smooth,
      departure: startNormal,
      arrival: endNormal == null ? null : -endNormal,
    );
  }

  /// A read-only polyline sampling the drawn centerline in diagram coordinates.
  /// Use [linkPoints] when an operation should only affect editable anchors.
  List<Offset> get routedPoints => _geometry.points;

  /// Returns a copy of the exact document-space centerline.
  Path createPath() => Path.from(_geometry.path);

  /// Centerline with dash patterns and the two marker insets applied.
  /// Use a round stroke cap and join when painting this path.
  Path createStrokePath() => Path.from(_geometry.stroke);

  /// Returns a filled marker path, oriented along the tangent at its endpoint.
  Path createMarkerPath({bool source = false}) =>
      Path.from(source ? _geometry.sourceMarker : _geometry.targetMarker);

  /// Conservative document-space bounds of the stroke and both markers.
  Rect get paintBounds => _geometry.bounds;

  /// Whether this connector can paint inside [area] in diagram coordinates.
  /// Includes the two markers and the stroke width.
  bool intersectsRect(Rect area) => _geometry.intersects(area);

  /// Position at a fraction of the path length, useful for placing labels.
  /// Fractions outside 0–1 are clamped to the nearest endpoint.
  Offset pointAt(double fraction) {
    if (!fraction.isFinite) throw ArgumentError.value(fraction, 'fraction');
    if (fraction <= 0) return routedPoints.first;
    if (fraction >= 1) return routedPoints.last;
    final metric = _geometry.metric;
    return metric?.getTangentForOffset(metric.length * fraction)?.position ??
        routedPoints.first;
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
    _cached = null;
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
    _points[0] = start;
    _points[_points.length - 1] = end;
    updateLink();
  }

  List<Offset> getLinkPoints() => List.unmodifiable(_points);

  // Runtime identities let recognizers follow a waypoint across peer edits.
  // Kept lazy so ordinary two-endpoint edges need no identity list.
  late final List<Object> _jointIds = List.generate(
    _points.length - 2,
    (_) => Object(),
  );

  @internal
  Object jointIdentityAt(int index) => _jointIds[index - 1];

  @internal
  int? indexOfJoint(Object token) {
    final i = _jointIds.indexOf(token);
    return i < 0 ? null : i + 1;
  }

  /// Inserts at a one-based segment index. Automatic bends are not joints.
  void insertMiddlePoint(Offset position, int index) {
    insertTrackedJoint(position, index);
  }

  @internal
  Object insertTrackedJoint(Offset position, int index) {
    RangeError.checkValueInInterval(index, 1, _points.length - 1, 'index');
    _requireFinite(position);
    final token = Object();
    _jointIds.insert(index - 1, token);
    _points.insert(index, position);
    _jointsChanged();
    return token;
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
    _jointIds.removeAt(index - 1);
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
    final geometry = _geometry;
    if (linkStyle.arrowType != ArrowType.none &&
        geometry.targetMarker.contains(local)) {
      return _points.length - 1;
    }
    if (linkStyle.backArrowType != ArrowType.none &&
        geometry.sourceMarker.contains(local)) {
      return 1;
    }
    return geometry.hit(local, linkStyle.lineWidth / 2 + 5 / canvasScale);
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
