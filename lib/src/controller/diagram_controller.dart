import 'dart:collection';
import 'dart:math' as math;

import 'package:diagram_editor/src/codec/diagram_serializer.dart';
import 'package:diagram_editor/src/codec/json_codec.dart';
import 'package:diagram_editor/src/controller/canvas_config.dart';
import 'package:diagram_editor/src/model/component_data.dart';
import 'package:diagram_editor/src/model/connection.dart';
import 'package:diagram_editor/src/model/diagram_data.dart';
import 'package:diagram_editor/src/model/link_data.dart';
import 'package:diagram_editor/src/model/link_style.dart';
import 'package:diagram_editor/src/util/link_attachment.dart';
import 'package:flutter/foundation.dart' show mergeSort;
import 'package:flutter/widgets.dart';
import 'package:uuid/uuid.dart';

part 'diagram_document.dart';

/// Controls whether a successfully validated import clears the existing graph.
enum DiagramImportMode { merge, replace }

/// Central class that manages all diagram state: components, links,
/// canvas position/scale, and serialization.
///
/// Replaces the old PolicySet + Reader/Writer + Context architecture.
///
/// The type parameter [C] is the type of custom data on components.
/// The type parameter [L] is the type of custom data on links.
/// Use `void` for either if no custom data is needed.
class DiagramController<C, L> with ChangeNotifier {
  /// Creates a [DiagramController].
  ///
  /// Provide [componentDataCodec] and/or [linkDataCodec] to enable
  /// serialization of custom data.
  DiagramController({
    this.canvasConfig = const CanvasConfig(),
    JsonCodec<C>? componentDataCodec,
    JsonCodec<L>? linkDataCodec,
    LinkEndpointAligner? linkEndpointAligner,
    ConnectionValidator<C>? connectionValidator,
  }) : _document = _DiagramDocument<C, L>(
         DiagramSerializer(
           componentDataCodec: componentDataCodec,
           linkDataCodec: linkDataCodec,
           connectionValidator: connectionValidator,
         ),
         linkEndpointAligner ?? LinkAttachment.rectangular(),
       ),
       _position = canvasConfig.initialPosition,
       _scale = canvasConfig.initialScale,
       _canvasColor = canvasConfig.backgroundColor {
    _attach();
  }

  /// Opens a viewport onto the same document, with its own pan and zoom.
  DiagramController.viewOf(
    DiagramController<C, L> other, {
    this.canvasConfig = const CanvasConfig(),
  }) : _document = other._document,
       _position = canvasConfig.initialPosition,
       _scale = canvasConfig.initialScale,
       _canvasColor = canvasConfig.backgroundColor {
    _attach();
  }

  void _attach() {
    canvasConfig.validate();
    _document.views++;
    _document.structure.addListener(notifyListeners);
  }

  final _DiagramDocument<C, L> _document;

  /// Initial camera, scale limits and interaction preferences for this view.
  final CanvasConfig canvasConfig;
  Map<String, ComponentData<C>> get _components => _document.components;
  Map<String, LinkData<L>> get _links => _document.links;

  /// Fires once after each logical document edit, including item-only changes.
  Listenable get documentChanges => _document.changes;

  /// Groups synchronous edits into one document notification.
  ///
  /// Applied edits remain if [edit] throws. Import validates before applying.
  T batch<T>(T Function() edit) => _document.batch(edit);

  // ---------------------------------------------------------------------------
  // Canvas state
  // ---------------------------------------------------------------------------

  Offset _position;

  /// Current canvas scale (zoom level).
  double get canvasScale => _scale;
  double _scale;
  set canvasScale(double value) =>
      setViewport(position: _position, scale: value);

  Color _canvasColor;
  final GlobalKey _canvasGlobalKey = GlobalKey();
  final _mountedCanvases = <GlobalKey>{};

  /// Whether pointer events should be absorbed.
  bool shouldAbsorbPointer = false;

  /// Function that computes link endpoint alignment on a component.
  LinkEndpointAligner get linkEndpointAligner => _document.aligner;
  set linkEndpointAligner(LinkEndpointAligner value) {
    _document.aligner = value;
    batch(() {
      for (final link in _links.values) {
        _document.updateEndpoints(link);
      }
    });
  }

  // ---------------------------------------------------------------------------
  // Animation state (used by default canvas behaviors and the widget layer)
  // ---------------------------------------------------------------------------

  /// Transform from the committed viewport to the live gesture preview.
  final viewportTransform = ValueNotifier<Matrix4>(Matrix4.identity());

  /// Viewport and local focal point captured at gesture start.
  double baseScale = 1;
  Offset basePosition = Offset.zero;
  Offset startFocalPoint = Offset.zero;

  /// Scale and translation relative to the committed viewport.
  Offset transformPosition = Offset.zero;
  double transformScale = 1;

  // ===========================================================================
  // Canvas state — read
  // ===========================================================================

  /// Current canvas position (pan offset).
  Offset get canvasPosition => _position;

  /// Current canvas background color.
  Color get canvasColor => _canvasColor;

  /// Minimum allowed scale.
  double get minScale => canvasConfig.minScale;

  /// Maximum allowed scale.
  double get maxScale => canvasConfig.maxScale;

  /// Mouse scroll zoom speed.
  double get mouseScrollSpeed => canvasConfig.mouseScrollSpeed;

  /// Global key for the canvas [RepaintBoundary].
  GlobalKey get canvasGlobalKey =>
      _mountedCanvases.isEmpty ? _canvasGlobalKey : _mountedCanvases.first;

  /// Reserves a repaint boundary key for a mounted editor.
  GlobalKey attachCanvas() {
    final key = _mountedCanvases.contains(_canvasGlobalKey)
        ? GlobalKey()
        : _canvasGlobalKey;
    _mountedCanvases.add(key);
    return key;
  }

  /// Releases the repaint boundary key of an editor.
  void detachCanvas(GlobalKey key) => _mountedCanvases.remove(key);

  // ===========================================================================
  // Canvas state — write
  // ===========================================================================

  /// Commits pan and scale together and notifies this view once. Positive
  /// scales are clamped to the configured zoom range.
  void setViewport({required Offset position, required double scale}) {
    if (!position.isFinite) throw ArgumentError.value(position, 'position');
    if (!scale.isFinite || scale <= 0) {
      throw ArgumentError.value(scale, 'scale');
    }
    final bounded = scale.clamp(minScale, maxScale);
    if (_position == position && _scale == bounded) return;
    _position = position;
    _scale = bounded;
    notifyListeners();
  }

  /// Sets the editor-local pan offset and updates mounted views.
  void setCanvasPosition(Offset position) =>
      setViewport(position: position, scale: canvasScale);

  /// Pans the canvas by [offset] in viewport pixels.
  void panCanvas(Offset offset) => setCanvasPosition(_position + offset);

  /// Multiplies the scale by a positive finite [factor] within the zoom range.
  void zoomCanvas(double factor) {
    if (!factor.isFinite || factor <= 0) {
      throw ArgumentError.value(factor, 'factor');
    }
    canvasScale = (canvasScale * factor).clamp(minScale, maxScale);
  }

  /// Resets pan to the origin and uses the configured zoom nearest to 1.
  void resetCanvasView() => setViewport(position: Offset.zero, scale: 1);

  /// Sets the canvas background color.
  set canvasColor(Color color) {
    _canvasColor = color;
    notifyListeners();
  }

  /// Converts an editor-local position into diagram units.
  Offset viewportToDiagram(Offset position) =>
      (position - _position) / canvasScale;

  /// Converts diagram units into a position local to this editor.
  Offset diagramToViewport(Offset position) =>
      position * canvasScale + _position;

  /// Converts an editor-local position into diagram units.
  Offset fromCanvasCoordinates(Offset position) => viewportToDiagram(position);

  /// Converts diagram units into an editor-local position.
  Offset toCanvasCoordinates(Offset position) => diagramToViewport(position);

  /// Centers the diagram in [viewportSize], allowing [padding] on each side.
  ///
  /// The fitted scale respects the configured minimum and maximum. Empty
  /// diagrams and viewports without drawable space keep their current view.
  void fitToDiagram(Size viewportSize, {double padding = 24}) {
    if (!viewportSize.isFinite || !padding.isFinite || padding < 0) {
      throw ArgumentError(
        'Viewport size and padding must be finite, with nonnegative padding.',
      );
    }
    final width = viewportSize.width - 2 * padding;
    final height = viewportSize.height - 2 * padding;
    if (width <= 0 || height <= 0 || components.isEmpty) return;
    Rect? bounds;
    for (final component in components.values) {
      var rect = component.position & component.size;
      for (final anchor in component.ports.values) {
        final point =
            component.position + component.getPointOnComponent(anchor);
        rect = rect.expandToInclude(Rect.fromPoints(point, point));
      }
      bounds = bounds?.expandToInclude(rect) ?? rect;
    }
    var extent = bounds!;
    for (final link in links.values) {
      extent = extent.expandToInclude(link.paintBounds);
    }
    final scale = math
        .min(width / extent.width, height / extent.height)
        .clamp(minScale, maxScale);
    setViewport(
      position: viewportSize.center(Offset.zero) - extent.center * scale,
      scale: scale,
    );
  }

  /// Notifies listeners of canvas state changes.
  void updateCanvas() {
    notifyListeners();
  }

  // ===========================================================================
  // Component methods
  // ===========================================================================

  /// All components as an unmodifiable, insertion-ordered map.
  Map<String, ComponentData<C>> get components =>
      UnmodifiableMapView(_components);

  /// Z order, with insertion order breaking ties.
  List<ComponentData<C>> get componentsSorted {
    if (_document.sorted == null) {
      final result = _components.values.toList();
      mergeSort(result, compare: (a, b) => a.zOrder.compareTo(b.zOrder));
      _document.sorted = List.unmodifiable(result);
    }
    return _document.sorted!;
  }

  /// Whether a component with this exact case-sensitive ID is present.
  bool componentExists(String id) => _components.containsKey(id);

  /// Looks up a live component by ID. Throws [ArgumentError] for an unknown
  /// ID.
  ComponentData<C> getComponent(String id) =>
      _components[id] ??
      (throw ArgumentError.value(id, 'id', 'Unknown component'));

  /// Attaches a standalone component and returns its stable ID. Register
  /// parents and links after both endpoints have been added.
  String addComponent(ComponentData<C> component) {
    if (componentExists(component.id)) {
      throw ArgumentError('Duplicate component ID: ${component.id}');
    }
    if (component.parentId != null ||
        component.childrenIds.isNotEmpty ||
        component.connections.isNotEmpty) {
      throw ArgumentError(
        'Add a detached component, then create its relationships',
      );
    }
    _document.attachNode(component);
    _document.changed(structural: true);
    return component.id;
  }

  /// Deletes one component and its incident links. Direct children become
  /// roots and keep their document positions.
  void removeComponent(String componentId) {
    final node = getComponent(componentId);
    batch(() {
      removeComponentParent(componentId);
      for (final id in node.childrenIds.toList()) {
        removeComponentParent(id);
      }
      removeComponentLinks(componentId);
      _document.detachNode(componentId);
      _document.changed(structural: true);
    });
  }

  /// Parent-first traversal with each selected descendant visited once.
  Set<String> _subtrees(Iterable<String> roots) {
    final result = <String>{};
    final pending = roots.toList().reversed.toList();
    while (pending.isNotEmpty) {
      final id = pending.removeLast();
      if (result.add(id)) pending.addAll(getComponent(id).childrenIds.reversed);
    }
    return result;
  }

  /// Deletes the subtree rooted at [componentId] and every incident link.
  void removeComponentWithChildren(String componentId) => batch(() {
    for (final id in _subtrees([componentId]).toList().reversed) {
      removeComponent(id);
    }
  });

  /// Clears the shared graph in one document notification.
  void removeAllComponents() {
    if (_components.isEmpty) return;
    _document.clear();
    _document.changed(structural: true);
  }

  /// Moves a component by an editor-local drag delta.
  void moveComponent(String componentId, Offset offset) =>
      getComponent(componentId).move(offset / canvasScale);

  /// Moves a subtree and translates the joints of its internal links once.
  void moveComponentWithChildren(String componentId, Offset offset) =>
      moveComponentsWithChildren([componentId], offset);

  /// Moves selected subtrees by an editor-local drag delta. Validates all IDs
  /// and destination coordinates before changing any node or manual joint.
  void moveComponentsWithChildren(
    Iterable<String> componentIds,
    Offset offset,
  ) {
    final nodes = _subtrees(componentIds);
    final delta = offset / canvasScale;
    final edges = <LinkData<L>>{};
    for (final id in nodes) {
      final node = getComponent(id);
      if (!(node.position + delta).isFinite) {
        throw ArgumentError.value(offset, 'offset', 'Non-finite destination');
      }
      for (final connection
          in node.connections.whereType<OutgoingConnection>()) {
        if (nodes.contains(connection.otherComponentId)) {
          edges.add(getLink(connection.linkId));
        }
      }
    }
    for (final link in edges) {
      for (var i = 1; i < link.linkPoints.length - 1; i++) {
        if (!(link.linkPoints[i] + delta).isFinite) {
          throw ArgumentError.value(
            offset,
            'offset',
            'Non-finite joint destination',
          );
        }
      }
    }
    batch(() {
      for (final id in nodes) {
        getComponent(id).move(delta);
      }
      for (final link in edges) {
        link.moveAllMiddlePoints(delta);
      }
    });
  }

  /// Sets an absolute top-left position in diagram units and realigns
  /// connected links. See [moveComponentWithChildren] to move a subtree.
  void setComponentPosition(String componentId, Offset position) =>
      getComponent(componentId).setPosition(position);

  /// Resizes by a delta in diagram units.
  void resizeComponent(String componentId, Offset deltaSize) =>
      getComponent(componentId).resizeDelta(deltaSize);

  /// Sets the size in diagram units. The new size must meet the node minimum.
  void setComponentSize(String componentId, Size size) =>
      getComponent(componentId).setSize(size);

  /// Replaces the named anchors on a node and repositions attached edges.
  ///
  /// Removing an anchor with incident edges throws [StateError]. Remove the
  /// corresponding links first, or keep that name in the replacement map.
  void setComponentPorts(String componentId, Map<String, Alignment> ports) {
    final node = getComponent(componentId);
    for (final connection in node.connections) {
      final edge = getLink(connection.linkId);
      final port = connection is OutgoingConnection
          ? edge.sourcePort
          : edge.targetPort;
      if (port != null && !ports.containsKey(port)) {
        throw StateError('Port "$port" is still used by link "${edge.id}"');
      }
    }
    node.replacePorts(ports, _document.indexes[componentId]!);
  }

  /// Replaces the typed payload and notifies the node and document listeners.
  void setComponentData(String componentId, C? data) =>
      getComponent(componentId).data = data;

  /// Signals an in-place payload edit so node widgets and autosave update.
  void updateComponent(String? componentId) {
    if (componentId != null) getComponent(componentId).updateComponent();
  }

  /// Disconnects all incoming and outgoing links, including self-links.
  void removeComponentLinks(String componentId) => batch(() {
    final ids = getComponent(
      componentId,
    ).connections.map((c) => c.linkId).toSet();
    for (final id in ids) {
      removeLink(id);
    }
  });

  /// Sets the stacking index. Equal indices retain insertion order.
  void setComponentZOrder(String componentId, int zOrder) =>
      getComponent(componentId).zOrder = zOrder;

  /// Moves one node above all other nodes and returns its new stacking index.
  int bringToFront(String componentId) {
    final node = getComponent(componentId);
    return node.zOrder =
        _components.values.map((c) => c.zOrder).reduce(math.max) + 1;
  }

  /// Moves one node behind all other nodes and returns its new stacking
  /// index.
  int sendToBack(String componentId) {
    final node = getComponent(componentId);
    return node.zOrder =
        _components.values.map((c) => c.zOrder).reduce(math.min) - 1;
  }

  /// Raises an entire subtree, parent first. Returns the new parent index.
  int bringToFrontWithChildren(String componentId) => batch(() {
    final nodes = _subtrees([componentId]).toList();
    final base = bringToFront(componentId);
    for (var i = 1; i < nodes.length; i++) {
      setComponentZOrder(nodes[i], base + i);
    }
    return base;
  });

  /// Lowers an entire subtree, parent first. Returns the new parent index.
  int sendToBackWithChildren(String componentId) => batch(() {
    final nodes = _subtrees([componentId]).toList();
    final base =
        _components.values.map((c) => c.zOrder).reduce(math.min) - nodes.length;
    for (var i = 0; i < nodes.length; i++) {
      setComponentZOrder(nodes[i], base + i);
    }
    return base;
  });

  /// A cycle or unchanged parent leaves the current hierarchy intact.
  void setComponentParent(String componentId, String parentId) {
    final node = getComponent(componentId);
    final parent = getComponent(parentId);
    if (node.parentId == parentId) return;
    ComponentData<C>? ancestor = parent;
    while (ancestor != null) {
      if (ancestor.id == componentId) return;
      ancestor = _components[ancestor.parentId];
    }
    batch(() {
      removeComponentParent(componentId);
      _document.indexes[componentId]!.parentId = parentId;
      _document.indexes[parentId]!.children.add(componentId);
      parent.updateComponent();
      node.updateComponent();
    });
  }

  /// Detaches a child from its parent without moving or deleting either node.
  void removeComponentParent(String componentId) {
    final node = getComponent(componentId);
    final parent = _components[node.parentId];
    if (parent == null) return;
    batch(() {
      _document.indexes[componentId]!.parentId = null;
      _document.indexes[parent.id]!.children.remove(componentId);
      node.updateComponent();
      parent.updateComponent();
    });
  }

  Map<String, LinkData<L>> get links => UnmodifiableMapView(_links);

  /// Whether the document contains the given directed edge ID.
  bool linkExists(String id) => _links.containsKey(id);

  /// Looks up a live edge. Throws [ArgumentError] for an unknown ID.
  LinkData<L> getLink(String id) =>
      _links[id] ?? (throw ArgumentError.value(id, 'id', 'Unknown link'));

  /// Tests endpoint existence, named anchors and the application's rule.
  bool canConnect({
    required String sourceComponentId,
    required String targetComponentId,
    String? sourcePort,
    String? targetPort,
  }) {
    final source = _components[sourceComponentId];
    final target = _components[targetComponentId];
    return source != null &&
        target != null &&
        (sourcePort == null || source.ports.containsKey(sourcePort)) &&
        (targetPort == null || target.ports.containsKey(targetPort)) &&
        (_document.serializer.connectionValidator?.call(
              source,
              sourcePort,
              target,
              targetPort,
            ) ??
            true);
  }

  String connect({
    required String sourceComponentId,
    required String targetComponentId,
    String? id,
    String? sourcePort,
    String? targetPort,
    LinkRouting routing = LinkRouting.direct,
    LinkStyle? linkStyle,
    L? data,
  }) {
    final linkId = id ?? const Uuid().v4();
    if (linkExists(linkId)) throw ArgumentError('Duplicate link ID: $linkId');
    if (!canConnect(
      sourceComponentId: sourceComponentId,
      targetComponentId: targetComponentId,
      sourcePort: sourcePort,
      targetPort: targetPort,
    )) {
      throw ArgumentError(
        'Invalid connection from $sourceComponentId/$sourcePort to $targetComponentId/$targetPort',
      );
    }
    final source = getComponent(sourceComponentId);
    final target = getComponent(targetComponentId);
    final link = LinkData<L>(
      id: linkId,
      sourceComponentId: sourceComponentId,
      targetComponentId: targetComponentId,
      sourcePort: sourcePort,
      targetPort: targetPort,
      routing: routing,
      linkPoints: [Offset.zero, Offset.zero],
      linkStyle: linkStyle,
      data: data,
    );
    _document.updateEndpoints(link);
    batch(() {
      _document.indexes[source.id]!.connections.add(
        OutgoingConnection(linkId: linkId, otherComponentId: target.id),
      );
      _document.indexes[target.id]!.connections.add(
        IncomingConnection(linkId: linkId, otherComponentId: source.id),
      );
      _document.attachLink(link);
      source.updateComponent();
      if (source != target) target.updateComponent();
      _document.changed(structural: true);
    });
    return linkId;
  }

  /// Removes an edge and its incoming and outgoing connection records.
  void removeLink(String linkId) {
    final link = getLink(linkId);
    batch(() {
      final source = getComponent(link.sourceComponentId);
      final target = getComponent(link.targetComponentId);
      _document.indexes[source.id]!.removeConnection(linkId);
      _document.indexes[target.id]!.removeConnection(linkId);
      _document.detachLink(linkId);
      source.updateComponent();
      if (source != target) target.updateComponent();
      _document.changed(structural: true);
    });
  }

  /// Disconnects every edge while retaining components and hierarchy.
  void removeAllLinks() {
    if (_links.isEmpty) return;
    batch(() {
      for (final id in _links.keys.toList()) {
        _document.detachLink(id);
      }
      for (final node in _components.values) {
        final index = _document.indexes[node.id]!;
        if (index.connections.isEmpty) continue;
        index.connections.clear();
        node.updateComponent();
      }
      _document.changed(structural: true);
    });
  }

  /// Replaces the typed edge payload and notifies document listeners.
  void setLinkData(String linkId, L? data) => getLink(linkId).data = data;

  /// Replaces the appearance of an existing edge in every attached view.
  void setLinkStyle(String linkId, LinkStyle style) =>
      getLink(linkId).linkStyle = style;

  /// Changes the route while preserving link identity and editable waypoints.
  void setLinkRouting(String linkId, LinkRouting routing) =>
      getLink(linkId).routing = routing;

  /// Inserts a manual joint on the given segment at an editor-local position.
  void insertLinkJoint(String linkId, Offset position, int index) =>
      getLink(linkId).insertMiddlePoint(fromCanvasCoordinates(position), index);

  /// Moves an existing manual joint to an absolute editor-local pixel
  /// position.
  void setLinkJointPosition(String linkId, Offset position, int index) =>
      getLink(
        linkId,
      ).setMiddlePointPosition(fromCanvasCoordinates(position), index);

  /// Moves an existing manual joint by a delta in editor-local pixels.
  void moveLinkJoint(String linkId, Offset offset, int index) =>
      getLink(linkId).moveMiddlePoint(offset / canvasScale, index);

  /// Deletes a manual joint. The two endpoints are fixed to their nodes.
  void removeLinkJoint(String linkId, int index) =>
      getLink(linkId).removeMiddlePoint(index);

  /// Translates manual joints in editor-local pixels, preserving both
  /// endpoints.
  void moveAllLinkJoints(String linkId, Offset offset) =>
      getLink(linkId).moveAllMiddlePoints(offset / canvasScale);

  /// Shows the draggable manual joint handles for this edge.
  void showLinkJoints(String linkId) => getLink(linkId).showJoints();

  /// Hides joint handles while preserving their saved positions.
  void hideLinkJoints(String linkId) => getLink(linkId).hideJoints();

  /// Hides joint controls on every edge.
  void hideAllLinkJoints() {
    for (final link in _links.values) {
      link.hideJoints();
    }
  }

  int? determineLinkSegmentIndex(String linkId, Offset tapPosition) => getLink(
    linkId,
  ).determineLinkSegmentIndex(tapPosition, _position, canvasScale);

  /// Recomputes the anchor positions for one edge using the current aligner.
  void updateLinkEndpoints(String linkId) =>
      _document.updateEndpoints(getLink(linkId));

  /// Recomputes anchors on all edges incident to the component.
  void updateLinks(String componentId) =>
      batch(() => _document.updateLinks(getComponent(componentId)));

  /// Writes a versioned document, including typed application data via codecs.
  String serialize() => _document.serializer.serialize(
    DiagramData<C, L>(
      components: _components.values.toList(),
      links: _links.values.toList(),
    ),
  );

  /// Exports the given components and links whose two endpoints are included.
  /// Descendants are included by default. Parents outside the export are
  /// detached. Codecs run only for payloads present in the exported graph.
  String serializeSubgraph(
    Iterable<String> componentIds, {
    bool includeDescendants = true,
  }) {
    final ids = includeDescendants
        ? _subtrees(componentIds)
        : componentIds.map((id) => getComponent(id).id).toSet();
    return _document.serializer.serialize(
      DiagramData<C, L>(
        components: _components.values
            .where((node) => ids.contains(node.id))
            .toList(),
        links: _links.values
            .where(
              (edge) =>
                  ids.contains(edge.sourceComponentId) &&
                  ids.contains(edge.targetComponentId),
            )
            .toList(),
      ),
      subgraph: true,
    );
  }

  /// Validates a complete document and atomically applies it to all views.
  /// Merge rejects ID collisions. Replace keeps the existing viewport.
  /// Set [validateConnections] to false to restore previously accepted edges
  /// after application rules change. Structural checks always run.
  void deserialize(
    String json, {
    DiagramImportMode mode = DiagramImportMode.merge,
    bool validateConnections = true,
  }) {
    final graph = _document.serializer.deserialize(
      json,
      validateConnections: validateConnections,
    );
    if (mode == DiagramImportMode.merge &&
        (graph.components.any((c) => componentExists(c.id)) ||
            graph.links.any((l) => linkExists(l.id)))) {
      throw const FormatException(
        'Imported IDs collide with existing document IDs',
      );
    }
    batch(() {
      if (mode == DiagramImportMode.replace) _document.clear();
      graph.components.forEach(_document.attachNode);
      graph.links.forEach(_document.attachLink);
      _document.changed(structural: true);
    });
  }

  @override
  void dispose() {
    _document.structure.removeListener(notifyListeners);
    _document.release();
    transformPosition = Offset.zero;
    transformScale = 1;
    viewportTransform.dispose();
    super.dispose();
  }
}
