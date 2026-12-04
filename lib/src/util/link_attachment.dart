import 'dart:math' as math;

import 'package:diagram_editor/src/model/component_data.dart';
import 'package:flutter/widgets.dart';

/// Resolves an unnamed anchor toward a point in document coordinates.
typedef LinkEndpointAligner =
    Alignment Function(
      ComponentData<dynamic> componentData,
      Offset targetPoint,
    );

/// Border intersections for common node shapes.
class LinkAttachment {
  static LinkEndpointAligner _border(double Function(Offset) magnitude) {
    return (component, target) {
      final size = component.size;
      final delta = target - (component.position + size.center(Offset.zero));
      final direction = Offset(
        size.width == 0 ? 0 : delta.dx / size.width,
        size.height == 0 ? 0 : delta.dy / size.height,
      );
      final length = magnitude(direction);
      if (length == 0 || !length.isFinite) return Alignment.centerRight;
      return Alignment(direction.dx / length, direction.dy / length);
    };
  }

  static LinkEndpointAligner rectangular() =>
      _border((d) => math.max(d.dx.abs(), d.dy.abs()));

  static LinkEndpointAligner oval() => _border((d) => d.distance);

  static LinkEndpointAligner crystal() =>
      _border((d) => d.dx.abs() + d.dy.abs());

  static LinkEndpointAligner center() =>
      (_, __) => Alignment.center;
}
