import 'dart:math' as math;
import 'dart:ui' show PathMetric;

import 'package:diagram_editor/src/util/vector_utils.dart';
import 'package:flutter/widgets.dart';

/// The shape of a link's arrowhead.
enum ArrowType {
  none,
  arrow,
  pointedArrow,
  circle,
  centerCircle,
  semiCircle,
  chevron,
  diamond,
}

/// The style of a link's line.
enum LineType { solid, dashed, dotted }

/// Defines the visual design of a link on the canvas.
@immutable
class LinkStyle {
  const LinkStyle({
    this.lineType = LineType.solid,
    this.arrowType = ArrowType.none,
    this.backArrowType = ArrowType.none,
    this.arrowSize = 5,
    this.backArrowSize = 5,
    this.lineWidth = 1,
    this.cornerRadius = 0,
    this.curvature = .4,
    this.dashLength = 8,
    this.dashGap = 6,
    this.sourceGap = 0,
    this.targetGap = 0,
    this.color = const Color(0xff000000),
  }) : assert(lineWidth > 0, 'lineWidth must be positive'),
       assert(arrowSize > 0, 'arrowSize must be positive');

  /// Deserializes a [LinkStyle] from JSON.
  ///
  /// Uses enum name strings for forward compatibility.
  LinkStyle.fromJson(Map<String, dynamic> json)
    : lineType = _readEnum(LineType.values, json['line_type']),
      arrowType = _readEnum(ArrowType.values, json['arrow_type']),
      backArrowType = _readEnum(ArrowType.values, json['back_arrow_type']),
      arrowSize = (json['arrow_size'] as num).toDouble(),
      backArrowSize = (json['back_arrow_size'] as num).toDouble(),
      lineWidth = (json['line_width'] as num).toDouble(),
      cornerRadius = (json['corner_radius'] as num?)?.toDouble() ?? 0,
      curvature = (json['curvature'] as num?)?.toDouble() ?? .4,
      dashLength = (json['dash_length'] as num?)?.toDouble() ?? 8,
      dashGap = (json['dash_gap'] as num?)?.toDouble() ?? 6,
      sourceGap = (json['source_gap'] as num?)?.toDouble() ?? 0,
      targetGap = (json['target_gap'] as num?)?.toDouble() ?? 0,
      color = Color(_readColor(json['color'])) {
    validate();
  }

  static int _readColor(Object? value) {
    if (value is! String || !RegExp(r'^[0-9a-fA-F]{1,8}$').hasMatch(value)) {
      throw FormatException('Invalid ARGB color: $value');
    }
    return int.parse(value, radix: 16);
  }

  static T _readEnum<T extends Enum>(List<T> values, Object? value) {
    if (value is int && value >= 0 && value < values.length) {
      return values[value];
    }
    if (value is String) return values.byName(value);
    throw FormatException('Invalid link style enum: $value');
  }

  /// Requires renderable geometry for all arrowheads and strokes.
  void validate() {
    for (final extent in [
      lineWidth,
      arrowSize,
      backArrowSize,
      dashLength,
      dashGap,
    ]) {
      if (!extent.isFinite || extent <= 0) {
        throw ArgumentError.value(
          extent,
          'link style',
          'Expected a positive finite extent',
        );
      }
    }
    if (!cornerRadius.isFinite || cornerRadius < 0) {
      throw ArgumentError.value(cornerRadius, 'cornerRadius');
    }
    if (!sourceGap.isFinite || sourceGap < 0) {
      throw ArgumentError.value(sourceGap, 'sourceGap');
    }
    if (!targetGap.isFinite || targetGap < 0) {
      throw ArgumentError.value(targetGap, 'targetGap');
    }
    if (!curvature.isFinite || curvature < 0 || curvature > 1) {
      throw ArgumentError.value(curvature, 'curvature', 'Expected 0 to 1');
    }
  }

  /// Amount trimmed from each side of a polyline corner in diagram units.
  /// Adjacent short segments limit the effective radius.
  final double cornerRadius;

  /// Cubic control-handle length as a fraction of segment length (0–1).
  final double curvature;

  /// Clearance along the curve from the source anchor to the visible tip.
  final double sourceGap;

  /// Clearance along the curve from the destination anchor to the visible tip.
  final double targetGap;

  /// Length of a dash in diagram units for a dashed stroke.
  final double dashLength;

  /// Gap between dashes in diagram units for a dashed stroke.
  final double dashGap;

  /// Returns a restyled copy, preserving every omitted setting.
  LinkStyle copyWith({
    LineType? lineType,
    ArrowType? arrowType,
    ArrowType? backArrowType,
    double? arrowSize,
    double? backArrowSize,
    double? lineWidth,
    Color? color,
    double? cornerRadius,
    double? curvature,
    double? dashLength,
    double? dashGap,
    double? sourceGap,
    double? targetGap,
  }) => LinkStyle(
    lineType: lineType ?? this.lineType,
    arrowType: arrowType ?? this.arrowType,
    backArrowType: backArrowType ?? this.backArrowType,
    arrowSize: arrowSize ?? this.arrowSize,
    backArrowSize: backArrowSize ?? this.backArrowSize,
    lineWidth: lineWidth ?? this.lineWidth,
    color: color ?? this.color,
    cornerRadius: cornerRadius ?? this.cornerRadius,
    curvature: curvature ?? this.curvature,
    dashLength: dashLength ?? this.dashLength,
    dashGap: dashGap ?? this.dashGap,
    sourceGap: sourceGap ?? this.sourceGap,
    targetGap: targetGap ?? this.targetGap,
  );

  /// The line style. Defaults to [LineType.solid].
  final LineType lineType;

  /// The front arrowhead type. Defaults to [ArrowType.none].
  final ArrowType arrowType;

  /// The back arrowhead type. Defaults to [ArrowType.none].
  final ArrowType backArrowType;

  /// The front arrowhead size. Defaults to 5.
  final double arrowSize;

  /// The back arrowhead size. Defaults to 5.
  final double backArrowSize;

  /// The line width. Defaults to 1.
  final double lineWidth;

  /// The color of the line and arrowheads. Defaults to black.
  final Color color;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LinkStyle &&
          lineType == other.lineType &&
          arrowType == other.arrowType &&
          backArrowType == other.backArrowType &&
          arrowSize == other.arrowSize &&
          backArrowSize == other.backArrowSize &&
          lineWidth == other.lineWidth &&
          cornerRadius == other.cornerRadius &&
          curvature == other.curvature &&
          dashLength == other.dashLength &&
          dashGap == other.dashGap &&
          sourceGap == other.sourceGap &&
          targetGap == other.targetGap &&
          color == other.color;

  @override
  int get hashCode => Object.hash(
    lineType,
    arrowType,
    backArrowType,
    arrowSize,
    backArrowSize,
    lineWidth,
    color,
    cornerRadius,
    curvature,
    dashLength,
    dashGap,
    sourceGap,
    targetGap,
  );

  /// Returns the path for an arrowhead at the tip of a link segment.
  Path getArrowTipPath(
    ArrowType arrowType,
    double arrowSize,
    Offset point1,
    Offset point2,
    double scale,
  ) {
    return switch (arrowType) {
      ArrowType.none => Path(),
      ArrowType.chevron || ArrowType.diamond => _marker(
        arrowType,
        arrowSize * scale,
        point1,
        point2,
      ),
      ArrowType.arrow => _getArrowPath(arrowSize, point1, point2, scale, 1),
      ArrowType.pointedArrow => _getArrowPath(
        arrowSize,
        point1,
        point2,
        scale,
        2,
      ),
      ArrowType.circle => _getCirclePath(
        arrowSize,
        point1,
        point2,
        scale,
        isCenter: false,
      ),
      ArrowType.centerCircle => _getCirclePath(
        arrowSize,
        point1,
        point2,
        scale,
        isCenter: true,
      ),
      ArrowType.semiCircle => _getSemiCirclePath(
        arrowSize,
        point1,
        point2,
        scale,
      ),
    };
  }

  /// Draws a compact, filled marker using axes local to the curve's tangent.
  Path _marker(ArrowType type, double size, Offset from, Offset tip) {
    final direction = VectorUtils.normalizeVector(tip - from);
    final cross = Offset(-direction.dy, direction.dx);
    final rear = tip - direction * (2 * size);
    final sides =
        tip - direction * (type == ArrowType.diamond ? size : 2 * size);
    return Path()..addPolygon([
      tip,
      sides + cross * (.8 * size),
      if (type == ArrowType.diamond) rear else tip - direction * (1.3 * size),
      sides - cross * (.8 * size),
    ], true);
  }

  /// Returns the styled path for a single straight segment.
  Path getLinePath(Offset point1, Offset point2, double scale) {
    final path = Path()
      ..moveTo(point1.dx, point1.dy)
      ..lineTo(point2.dx, point2.dy);
    if (lineType == LineType.solid) return path;
    final metric = path.computeMetrics().firstOrNull;
    return metric == null
        ? Path()
        : strokePath(metric, 0, metric.length, scale: scale);
  }

  /// Extracts the centerline between [start] and [end], advancing the dash
  /// phase along the entire curve. Dotted strokes use round stroke caps.
  Path strokePath(
    PathMetric metric,
    double start,
    double end, {
    double scale = 1,
  }) {
    if (end <= start) return Path();
    if (lineType == LineType.solid) return metric.extractPath(start, end);
    final dash =
        (lineType == LineType.dotted ? lineWidth * .1 : dashLength) * scale;
    final gap = (lineType == LineType.dotted ? lineWidth * 3 : dashGap) * scale;
    final step = dash + gap;
    if (!step.isFinite || step <= 0 || (end - start) / step > 8192) {
      return metric.extractPath(start, end);
    }
    final result = Path();
    final count = ((end - start) / step).ceil();
    for (var i = 0; i < count; i++) {
      final distance = start + i * step;
      result.addPath(
        metric.extractPath(distance, math.min(end, distance + dash)),
        Offset.zero,
      );
    }
    return result;
  }

  /// Centerline inset in diagram units needed by the chosen marker.
  /// Pass the source marker's own [size] when trimming its end.
  double getEndShortening(ArrowType arrowType, {double? size}) {
    final extent = size ?? arrowSize;
    return switch (arrowType) {
      ArrowType.none || ArrowType.centerCircle => 0,
      ArrowType.arrow || ArrowType.circle || ArrowType.semiCircle => extent,
      ArrowType.pointedArrow || ArrowType.diamond => extent * 2,
      ArrowType.chevron => extent * 1.3,
    };
  }

  Path _getArrowPath(
    double arrowSize,
    Offset point1,
    Offset point2,
    double scale,
    double pointed,
  ) {
    final perpendicular = VectorUtils.normalizeVector(
      VectorUtils.getPerpendicularVector(point1, point2),
    );
    final direction = VectorUtils.normalizeVector(
      VectorUtils.getDirectionVector(point1, point2),
    );

    final left =
        point2 +
        perpendicular * arrowSize * scale -
        direction * pointed * arrowSize * scale;
    final right =
        point2 -
        perpendicular * arrowSize * scale -
        direction * pointed * arrowSize * scale;

    return Path()
      ..moveTo(point2.dx, point2.dy)
      ..lineTo(left.dx, left.dy)
      ..lineTo(right.dx, right.dy)
      ..close();
  }

  Path _getCirclePath(
    double arrowSize,
    Offset point1,
    Offset point2,
    double scale, {
    required bool isCenter,
  }) {
    final center = isCenter
        ? point2
        : point2 -
              VectorUtils.normalizeVector(
                    VectorUtils.getDirectionVector(point1, point2),
                  ) *
                  arrowSize *
                  scale;
    return Path()
      ..addOval(Rect.fromCircle(center: center, radius: scale * arrowSize));
  }

  Path _getSemiCirclePath(
    double arrowSize,
    Offset point1,
    Offset point2,
    double scale,
  ) {
    final circleCenter =
        point2 -
        VectorUtils.normalizeVector(
              VectorUtils.getDirectionVector(point1, point2),
            ) *
            arrowSize *
            scale;
    return Path()..addArc(
      Rect.fromCircle(center: circleCenter, radius: scale * arrowSize),
      math.pi - math.atan2(point2.dx - point1.dx, point2.dy - point1.dy),
      -math.pi,
    );
  }

  /// Serializes this [LinkStyle] to JSON.
  Map<String, dynamic> toJson() => {
    'line_type': lineType.name,
    'arrow_type': arrowType.name,
    'back_arrow_type': backArrowType.name,
    'arrow_size': arrowSize,
    'back_arrow_size': backArrowSize,
    'line_width': lineWidth,
    'corner_radius': cornerRadius,
    'curvature': curvature,
    'dash_length': dashLength,
    'dash_gap': dashGap,
    'source_gap': sourceGap,
    'target_gap': targetGap,
    'color': color.toARGB32().toRadixString(16),
  };
}
