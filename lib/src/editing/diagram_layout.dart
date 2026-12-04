import 'dart:collection';

import 'package:diagram_editor/src/controller/diagram_controller.dart';
import 'package:flutter/widgets.dart';

/// Receives the sizes and directed connections of top-level groups.
/// Return their new top-left positions in diagram coordinates.
// ignore: one_member_abstracts
abstract interface class DiagramLayout {
  Map<String, Offset> arrange(
    Map<String, Size> sizes,
    Map<String, Set<String>> targets,
  );
}

/// Simple left-to-right layout for flow diagrams. Edges between the same
/// groups count once. Cycles are broken in document order.
class LayeredDiagramLayout implements DiagramLayout {
  const LayeredDiagramLayout({
    this.columnGap = 72,
    this.rowGap = 32,
    this.origin = Offset.zero,
  });
  final double columnGap;
  final double rowGap;
  final Offset origin;

  @override
  Map<String, Offset> arrange(
    Map<String, Size> sizes,
    Map<String, Set<String>> targets,
  ) {
    final indegree = {for (final id in sizes.keys) id: 0};
    for (final children in targets.values) {
      for (final child in children) {
        indegree[child] = indegree[child]! + 1;
      }
    }
    final remaining = sizes.keys.toSet();
    final ready = Queue<String>.of(remaining.where((id) => indegree[id] == 0));
    final levels = <String, int>{};
    final columns = <int, List<String>>{};
    while (remaining.isNotEmpty) {
      if (ready.isEmpty) ready.add(remaining.first);
      final id = ready.removeFirst();
      if (!remaining.remove(id)) continue;
      final level = levels[id] ?? 0;
      (columns[level] ??= []).add(id);
      for (final next in targets[id] ?? const <String>{}) {
        if (!remaining.contains(next)) continue;
        final depth = level + 1;
        if ((levels[next] ?? 0) < depth) levels[next] = depth;
        indegree[next] = indegree[next]! - 1;
        if (indegree[next] == 0) ready.add(next);
      }
    }
    final positions = <String, Offset>{};
    var x = origin.dx;
    for (final level in columns.keys.toList()..sort()) {
      var y = origin.dy;
      var width = 0.0;
      for (final id in columns[level]!) {
        positions[id] = Offset(x, y);
        final size = sizes[id]!;
        if (size.width > width) width = size.width;
        y += size.height + rowGap;
      }
      x += width + columnGap;
    }
    return positions;
  }
}

/// Applies a layout once. Descendants keep their relative positions.
extension DiagramLayoutActions<C, L> on DiagramController<C, L> {
  void applyLayout(DiagramLayout layout) {
    final owners = <String, String>{};
    final sizes = <String, Size>{};
    final bounds = <String, Rect>{};
    for (final node in componentsSorted) {
      var root = node;
      while (root.parentId != null) {
        root = getComponent(root.parentId!);
      }
      owners[node.id] = root.id;
      final rect = node.position & node.size;
      bounds[root.id] = bounds[root.id]?.expandToInclude(rect) ?? rect;
    }
    for (final entry in bounds.entries) {
      sizes[entry.key] = entry.value.size;
    }
    final targets = <String, Set<String>>{};
    for (final link in links.values) {
      final from = owners[link.sourceComponentId]!;
      final to = owners[link.targetComponentId]!;
      if (from != to) (targets[from] ??= {}).add(to);
    }
    final positions = layout.arrange(sizes, targets);
    if (positions.entries.any(
      (e) => !bounds.containsKey(e.key) || !e.value.isFinite,
    )) {
      throw ArgumentError(
        'Layout must return finite positions for existing groups.',
      );
    }
    batch(() {
      for (final entry in positions.entries) {
        final delta = entry.value - bounds[entry.key]!.topLeft;
        if (delta != Offset.zero) {
          moveComponentWithChildren(entry.key, delta * canvasScale);
        }
      }
    });
  }
}
