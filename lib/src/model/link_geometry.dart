part of 'link_data.dart';

/// One cached document-space curve with a sampled hit target. Each sample
/// remembers which editable segment owns it, including generated turns.
class _LinkGeometry {
  _LinkGeometry(Offset start, this.style)
    : _samples = [start],
      path = Path()..moveTo(start.dx, start.dy);

  factory _LinkGeometry.build(
    List<Offset> anchors,
    List<int> segments,
    LinkStyle style, {
    required bool smooth,
    Offset? departure,
    Offset? arrival,
  }) {
    // Drop coincident waypoints before calculating tangents. Keep the
    // original insertion indices even when a collapsed segment disappears.
    final vertices = [anchors.first];
    final owners = <int>[];
    for (var i = 1; i < anchors.length; i++) {
      if (vertices.last != anchors[i]) {
        vertices.add(anchors[i]);
        owners.add(segments[i - 1]);
      }
    }
    final result = _LinkGeometry(vertices.first, style);
    if (vertices.length == 1) {
      result._hiddenByGaps = style.sourceGap > 0 || style.targetGap > 0;
      return result;
    }
    if (smooth && style.curvature > 0) {
      final delta = vertices.last - vertices.first;
      final axis = delta.dx.abs() >= delta.dy.abs()
          ? Offset(delta.dx.sign, 0)
          : Offset(0, delta.dy.sign);
      for (var i = 1; i < vertices.length; i++) {
        final a = vertices[i - 1];
        final b = vertices[i];
        final tangentA = i == 1
            ? departure ?? (vertices.length == 2 ? axis : _unit(b - a))
            : _unit(b - vertices[i - 2]);
        final tangentB = i == vertices.length - 1
            ? arrival ?? (vertices.length == 2 ? axis : _unit(b - a))
            : _unit(vertices[i + 1] - a);
        final length = (b - a).distance;
        final before = i == 1 ? length : (a - vertices[i - 2]).distance;
        final after = i == vertices.length - 1
            ? length
            : (vertices[i + 1] - b).distance;
        result._cubic(
          a,
          a + tangentA * (style.curvature * math.min(length, before)),
          b - tangentB * (style.curvature * math.min(length, after)),
          b,
          owners[i - 1],
          owners[i - 1],
        );
      }
    } else {
      for (var i = 1; i < vertices.length - 1; i++) {
        final pivot = vertices[i];
        final incoming = vertices[i - 1] - pivot;
        final outgoing = vertices[i + 1] - pivot;
        final trim = math.min(
          smooth ? 0.0 : style.cornerRadius,
          math.min(incoming.distance, outgoing.distance) / 2,
        );
        if (trim == 0) {
          result._line(pivot, owners[i - 1]);
          continue;
        }
        final a = pivot + _unit(incoming) * trim;
        final b = pivot + _unit(outgoing) * trim;
        result
          .._line(a, owners[i - 1])
          // Exact cubic representation of the quadratic (a, pivot, b).
          .._cubic(
            a,
            a + (pivot - a) * (2 / 3),
            b + (pivot - b) * (2 / 3),
            b,
            owners[i - 1],
            owners[i],
          );
      }
      result._line(vertices.last, owners.last);
    }
    if (style.sourceGap > 0 || style.targetGap > 0) result._trimGaps();
    return result;
  }

  Path path;
  final List<Offset> _samples;
  final List<int> _segments = [];
  late final List<Offset> points = UnmodifiableListView(_samples);
  late final PathMetric? metric = path.computeMetrics().firstOrNull;

  final LinkStyle style;
  late final double _insetStart = style.getEndShortening(
    style.backArrowType,
    size: style.backArrowSize,
  );
  late final double _insetEnd = style.getEndShortening(style.arrowType);
  late final double _markerScale = _insetStart + _insetEnd > 0
      ? math.min(1, (metric?.length ?? 0) / (_insetStart + _insetEnd))
      : 1;
  late final Path stroke = _strokePath();
  late final Path sourceMarker = _marker(true);
  late final Path targetMarker = _marker(false);

  Path _strokePath() {
    if (style.lineType == LineType.solid &&
        _insetStart == 0 &&
        _insetEnd == 0) {
      return path;
    }
    final m = metric;
    if (m == null) return Path();
    return style.strokePath(
      m,
      _insetStart * _markerScale,
      m.length - _insetEnd * _markerScale,
    );
  }

  Path _marker(bool source) {
    final type = source ? style.backArrowType : style.arrowType;
    if (type == ArrowType.none) return Path();
    final m = metric;
    final t = m?.getTangentForOffset(source ? 0 : m.length);
    if (t == null) return Path();
    final tip = source ? points.first : points.last;
    return style.getArrowTipPath(
      type,
      (source ? style.backArrowSize : style.arrowSize) * _markerScale,
      tip + t.vector * (source ? 1 : -1),
      tip,
      1,
    );
  }

  late final Rect bounds = _paintBounds();
  Rect _paintBounds() {
    if (_samples.length == 1) {
      return Rect.fromPoints(_samples.first, _samples.first);
    }
    var extent = path.getBounds().inflate(style.lineWidth / 2);
    if (style.backArrowType != ArrowType.none) {
      final marker = sourceMarker.getBounds();
      if (!marker.isEmpty) extent = extent.expandToInclude(marker);
    }
    if (style.arrowType != ArrowType.none) {
      final marker = targetMarker.getBounds();
      if (!marker.isEmpty) extent = extent.expandToInclude(marker);
    }
    return extent;
  }

  bool _hiddenByGaps = false;

  // Clip once in document coordinates, so paint, labels, hit testing and the
  // minimap all see the same visible endpoints. Keep the original joint IDs.
  void _trimGaps() {
    final raw = path.computeMetrics().firstOrNull;
    if (raw == null) return;
    final start = style.sourceGap;
    final end = raw.length - style.targetGap;
    if (end <= start) {
      final fraction = start / (start + style.targetGap);
      final collapsed = raw
          .getTangentForOffset(raw.length * fraction)!
          .position;
      path = Path()..moveTo(collapsed.dx, collapsed.dy);
      _samples
        ..clear()
        ..add(collapsed);
      _segments.clear();
      _hiddenByGaps = true;
      return;
    }
    final original = List.of(_samples);
    final owners = List.of(_segments);
    var total = 0.0;
    for (var i = 1; i < original.length; i++) {
      total += (original[i] - original[i - 1]).distance;
    }
    // PathMetric and adaptive subdivision measure the same arc to slightly
    // different precision. Convert distances into the sampled coordinate.
    final from = total * (start / raw.length);
    final to = total * (end / raw.length);
    final a = start == 0
        ? original.first
        : raw.getTangentForOffset(start)!.position;
    final b = end == raw.length
        ? original.last
        : raw.getTangentForOffset(end)!.position;
    path = raw.extractPath(start, end);
    _samples
      ..clear()
      ..add(a);
    _segments.clear();
    var distance = 0.0;
    for (var i = 1; i < original.length; i++) {
      distance += (original[i] - original[i - 1]).distance;
      if (distance <= from) continue;
      if (distance >= to || i == original.length - 1) {
        _sample(b, owners[i - 1]);
        break;
      }
      _sample(original[i], owners[i - 1]);
    }
  }

  static Offset _unit(Offset delta) =>
      delta == Offset.zero ? Offset.zero : delta / delta.distance;

  void _line(Offset end, int owner) {
    path.lineTo(end.dx, end.dy);
    _sample(end, owner);
  }

  void _sample(Offset end, int owner) {
    if (_samples.last == end) return;
    _samples.add(end);
    _segments.add(owner);
  }

  void _cubic(Offset a, Offset b, Offset c, Offset d, int first, int last) {
    path.cubicTo(b.dx, b.dy, c.dx, c.dy, d.dx, d.dy);
    // Subdivision also handles backtracking or a closed curve with a short
    // endpoint chord. Split once unconditionally to map both corner halves.
    void flatten(Offset p, Offset q, Offset r, Offset s, int depth, int owner) {
      final flat =
          _distanceSquared(q, p, s) < .0225 &&
          _distanceSquared(r, p, s) < .0225;
      if (depth > 0 && (depth >= 10 || flat)) {
        _sample(s, owner);
        return;
      }
      final pq = (p + q) / 2;
      final qr = (q + r) / 2;
      final rs = (r + s) / 2;
      final left = (pq + qr) / 2;
      final right = (qr + rs) / 2;
      final mid = (left + right) / 2;
      flatten(p, pq, left, mid, depth + 1, depth == 0 ? first : owner);
      flatten(mid, right, rs, s, depth + 1, depth == 0 ? last : owner);
    }

    flatten(a, b, c, d, 0, first);
  }

  static double _distanceSquared(Offset p, Offset a, Offset b) {
    final delta = b - a;
    if (delta == Offset.zero) return (p - a).distanceSquared;
    final from = p - a;
    final t =
        ((from.dx * delta.dx + from.dy * delta.dy) / delta.distanceSquared)
            .clamp(0.0, 1.0);
    return (p - (a + delta * t)).distanceSquared;
  }

  bool intersects(Rect area) {
    if (_hiddenByGaps || !area.overlaps(bounds)) return false;
    if (style.arrowType != ArrowType.none &&
        area.overlaps(targetMarker.getBounds())) {
      return true;
    }
    if (style.backArrowType != ArrowType.none &&
        area.overlaps(sourceMarker.getBounds())) {
      return true;
    }
    // The curve-to-polyline tolerance is .15 diagram units.
    final clip = area.inflate(style.lineWidth / 2 + .15);
    for (var i = 1; i < _samples.length; i++) {
      final a = _samples[i - 1];
      final b = _samples[i];
      if (!clip.overlaps(Rect.fromPoints(a, b))) continue;
      if (clip.contains(a) || clip.contains(b)) return true;
      // The segment and the box already overlap on X and Y. The one
      // remaining separating axis is perpendicular to the segment.
      final d = b - a;
      final center = clip.center - a;
      final distance = (d.dx * center.dy - d.dy * center.dx).abs();
      final extent = d.dx.abs() * clip.height / 2 + d.dy.abs() * clip.width / 2;
      if (distance <= extent) return true;
    }
    return false;
  }

  int? hit(Offset p, double tolerance) {
    if (_hiddenByGaps) return null;
    var best = tolerance * tolerance;
    int? index;
    for (var i = 1; i < _samples.length; i++) {
      final distance = _distanceSquared(p, _samples[i - 1], _samples[i]);
      if (distance <= best) {
        best = distance;
        index = _segments[i - 1];
      }
    }
    if (_samples.length == 1 && (p - _samples.first).distance <= tolerance) {
      return 1;
    }
    return index;
  }
}
