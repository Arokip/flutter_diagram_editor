part of 'diagram_controller.dart';

class _Signal extends ChangeNotifier {
  void emit() => notifyListeners();
}

/// State shared by every viewport of the same document. Item notifications
/// repaint individual nodes/links. Document events are coalesced until all
/// indexes and derived endpoints have been updated.
class _DiagramDocument<C, L> {
  _DiagramDocument(this.serializer, this.aligner);

  final DiagramSerializer<C, L> serializer;
  LinkEndpointAligner aligner;
  final components = <String, ComponentData<C>>{};
  final links = <String, LinkData<L>>{};
  final changes = _Signal();
  final structure = _Signal();
  final indexes = <String, ComponentIndex>{};
  final _nodeListeners = <String, VoidCallback>{};
  final _edgeListeners = <String, VoidCallback>{};
  List<ComponentData<C>>? sorted;
  int _depth = 0;
  bool _dirty = false;
  bool _structureDirty = false;
  int views = 0;

  T batch<T>(T Function() edit) {
    _depth++;
    try {
      return edit();
    } finally {
      _depth--;
      _flush();
    }
  }

  void changed({bool structural = false}) {
    _dirty = true;
    if (structural) {
      sorted = null;
      _structureDirty = true;
    }
    _flush();
  }

  void _flush() {
    if (_depth != 0 || !_dirty) return;
    final emitStructure = _structureDirty;
    _dirty = false;
    _structureDirty = false;
    if (emitStructure) structure.emit();
    changes.emit();
  }

  void attachNode(ComponentData<C> node) {
    indexes[node.id] = node.attachToDocument();
    components[node.id] = node;
    var bounds = node.position & node.size;
    var ports = node.ports;
    var z = node.zOrder;
    void onNode() {
      batch(() {
        final next = node.position & node.size;
        final portsChanged = !identical(ports, node.ports);
        if (next != bounds || portsChanged) {
          ports = node.ports;
          bounds = next;
          updateLinks(node);
        }
        final reordered = z != node.zOrder;
        z = node.zOrder;
        changed(structural: reordered || portsChanged);
      });
    }

    node.addListener(onNode);
    _nodeListeners[node.id] = onNode;
  }

  (Rect, Rect)? _portBounds(LinkData<L> edge) {
    if (edge.sourceComponentId == edge.targetComponentId) {
      return null;
    }
    final source = components[edge.sourceComponentId]!;
    final target = components[edge.targetComponentId]!;
    return (source.position & source.size, target.position & target.size);
  }

  void attachLink(LinkData<L> edge) {
    if (edge.sourceComponentId == edge.targetComponentId) {
      final node = components[edge.sourceComponentId]!;
      edge.setEndpoints(
        edge.linkPoints.first,
        edge.linkPoints.last,
        loopBounds: node.position & node.size,
      );
    }
    if (_portBounds(edge) case final bounds?) {
      edge.setEndpoints(
        edge.linkPoints.first,
        edge.linkPoints.last,
        portBounds: bounds,
      );
    }
    links[edge.id] = edge;
    var revision = edge.revision;
    var jointRevision = edge.jointRevision;
    void onLink() {
      if (revision == edge.revision) return;
      revision = edge.revision;
      batch(() {
        if (jointRevision != edge.jointRevision) {
          jointRevision = edge.jointRevision;
          updateEndpoints(edge);
        }
        changed();
      });
    }

    edge.addListener(onLink);
    _edgeListeners[edge.id] = onLink;
  }

  void detachNode(String id) {
    components.remove(id)!
      ..removeListener(_nodeListeners.remove(id)!)
      ..detachFromDocument(indexes.remove(id)!);
  }

  void detachLink(String id) =>
      links.remove(id)!.removeListener(_edgeListeners.remove(id)!);

  void clear() {
    for (final id in links.keys.toList()) {
      detachLink(id);
    }
    for (final id in components.keys.toList()) {
      detachNode(id);
    }
    sorted = null;
  }

  void updateLinks(ComponentData<C> node) {
    for (final id in node.connections.map((c) => c.linkId).toSet()) {
      updateEndpoints(links[id]!);
    }
  }

  void updateEndpoints(LinkData<L> edge) {
    final source = components[edge.sourceComponentId]!;
    final target = components[edge.targetComponentId]!;
    final points = edge.linkPoints;
    final loop = source == target;
    final sourceAimDefault = loop ? Alignment.centerRight : Alignment.center;
    final targetAimDefault = loop ? Alignment.topCenter : Alignment.center;
    final sourceAim = points.length > 2
        ? points[1]
        : target.position +
              target.getPointOnComponent(
                target.ports[edge.targetPort] ?? sourceAimDefault,
              );
    final targetAim = points.length > 2
        ? points[points.length - 2]
        : source.position +
              source.getPointOnComponent(
                source.ports[edge.sourcePort] ?? targetAimDefault,
              );
    Offset endpoint(ComponentData<C> node, String? port, Offset aim) {
      final anchor = node.ports[port] ?? aligner(node, aim);
      final point = node.position + node.getPointOnComponent(anchor);
      if (!point.isFinite) {
        throw ArgumentError('Non-finite endpoint on ${node.id}');
      }
      return point;
    }

    edge.setEndpoints(
      endpoint(source, edge.sourcePort, sourceAim),
      endpoint(target, edge.targetPort, targetAim),
      portBounds: _portBounds(edge),
      loopBounds: loop ? source.position & source.size : null,
    );
  }

  void release() {
    if (--views != 0) return;
    clear();
    changes.dispose();
    structure.dispose();
  }
}
