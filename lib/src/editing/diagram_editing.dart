import 'dart:collection';
import 'dart:convert' as convert;

import 'package:diagram_editor/src/controller/diagram_controller.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:uuid/uuid.dart';

/// Optional per-view selection, clipboard and document history.
///
/// Supply codecs for custom payloads when using history or copy/paste.
/// A history limit of zero enables selection without creating any snapshots.
/// Dispose this object before its controller.
class DiagramEditing<C, L> extends ChangeNotifier {
  /// Starts observing the document as it exists now. With nonzero history,
  /// its current state becomes the first undo baseline.
  DiagramEditing(this.controller, {this.historyLimit = 50}) {
    if (historyLimit < 0) {
      throw ArgumentError.value(historyLimit, 'historyLimit');
    }
    if (historyLimit > 0) _current = controller.serialize();
    controller.documentChanges.addListener(_changed);
  }

  /// The view used to interpret pointer deltas for this selection.
  final DiagramController<C, L> controller;

  /// Maximum number of undo steps held in memory. Zero disables snapshots.
  final int historyLimit;
  final Set<String> _selection = {};
  final List<String> _past = [];
  final List<String> _future = [];
  String? _current;
  String? _clipboard;
  int _depth = 0;
  bool _dirty = false;
  bool _restoring = false;

  /// Live read-only set of selected component IDs. Listen to this session to
  /// refresh selection controls.
  Set<String> get selectedIds => UnmodifiableSetView(_selection);

  /// Whether undo is available outside an open transaction.
  bool get canUndo => _past.isNotEmpty && _depth == 0;

  /// Whether a previously undone command can be replayed.
  bool get canRedo => _future.isNotEmpty && _depth == 0;

  /// Whether this session holds a copied subgraph.
  bool get canPaste => _clipboard != null;

  /// Selects one component. With [additive], toggles its membership while
  /// preserving the other selected components.
  void select(String id, {bool additive = false}) {
    if (!controller.componentExists(id)) throw ArgumentError.value(id, 'id');
    if (additive) {
      if (!_selection.remove(id)) _selection.add(id);
    } else {
      if (_selection.length == 1 && _selection.contains(id)) return;
      _selection
        ..clear()
        ..add(id);
    }
    notifyListeners();
  }

  /// Selects every component in the shared document, including descendants.
  void selectAll() => _replaceSelection(controller.components.keys);

  /// Clears the selection while retaining history and the local clipboard.
  void clearSelection() => _replaceSelection(const []);

  /// Selects nodes intersecting [bounds], in diagram coordinates.
  void selectInRect(Rect bounds, {bool additive = false}) {
    _replaceSelection({
      if (additive) ..._selection,
      for (final node in controller.components.values)
        if (bounds.overlaps(node.position & node.size)) node.id,
    });
  }

  void _replaceSelection(Iterable<String> ids) {
    final next = ids.toSet();
    if (setEquals(_selection, next)) return;
    _selection
      ..clear()
      ..addAll(next);
    notifyListeners();
  }

  /// Starts grouping changes, for example on pointer down. Pair each call
  /// with [endTransaction], including on pointer cancellation.
  void beginTransaction() => _depth++;

  /// Records the resulting document after the outermost transaction ends.
  void endTransaction() {
    if (_depth == 0) throw StateError('No editing transaction is open.');
    _depth--;
    if (_depth == 0 && _dirty) _changed();
  }

  /// Groups document edits into one undo step.
  T transaction<T>(T Function() edit) {
    beginTransaction();
    try {
      return controller.batch(edit);
    } finally {
      endTransaction();
    }
  }

  void _changed() {
    if (_restoring) return;
    if (_depth > 0) {
      _dirty = true;
      return;
    }
    _dirty = false;
    _selection.removeWhere((id) => !controller.componentExists(id));
    if (historyLimit > 0) {
      final next = controller.serialize();
      if (next != _current) {
        _past.add(_current!);
        if (_past.length > historyLimit) _past.removeAt(0);
        _future.clear();
        _current = next;
      }
    }
    notifyListeners();
  }

  /// Restores the preceding document snapshot and preserves the viewport.
  void undo() {
    if (canUndo) _restore(_past, _future);
  }

  /// Restores the next snapshot. A new document edit clears the redo branch.
  void redo() {
    if (canRedo) _restore(_future, _past);
  }

  void _restore(List<String> from, List<String> to) {
    _restoring = true;
    try {
      controller.deserialize(
        from.last,
        mode: DiagramImportMode.replace,
        validateConnections: false,
      );
      to.add(_current!);
      _current = from.removeLast();
      _selection.removeWhere((id) => !controller.componentExists(id));
    } finally {
      _restoring = false;
    }
    notifyListeners();
  }

  Iterable<String> get _present => _selection.where(controller.componentExists);

  Iterable<String> get _roots => _present.where((id) {
    var parent = controller.getComponent(id).parentId;
    while (parent != null) {
      if (_selection.contains(parent)) return false;
      parent = controller.getComponent(parent).parentId;
    }
    return true;
  });

  /// Translates selected subtrees by [viewportDelta] logical screen pixels.
  /// Shared descendants and internal manual joints move once.
  void moveSelection(Offset viewportDelta) => transaction(() {
    controller.moveComponentsWithChildren(_present, viewportDelta);
  });

  /// Removes selected subtrees and incident links in one undo step.
  void deleteSelection() => transaction(() {
    for (final id in _roots.toList()) {
      controller.removeComponentWithChildren(id);
    }
  });

  /// Copies selected nodes, descendants and internal links into a local
  /// clipboard. The returned document can also be stored by the host.
  String? copySelection() {
    final ids = _present.toList();
    if (ids.isEmpty) return null;
    _clipboard = controller.serializeSubgraph(ids);
    notifyListeners();
    return _clipboard;
  }

  /// Pastes a local copy with fresh IDs, translating nodes and bends together.
  void paste({Offset offset = const Offset(24, 24)}) {
    final value = _clipboard;
    if (value == null) return;
    final doc = _parse(value);
    final nodes = _records(doc, 'components');
    final links = _records(doc, 'links');
    final ids = {
      for (final node in nodes) node['id'] as String: const Uuid().v4(),
    };
    final edges = {
      for (final link in links) link['id'] as String: const Uuid().v4(),
    };
    List<double> translate(List<dynamic> p) => [
      (p[0] as num).toDouble() + offset.dx,
      (p[1] as num).toDouble() + offset.dy,
    ];
    for (final node in nodes) {
      node['id'] = ids[node['id']];
      node['parent_id'] = ids[node['parent_id']];
      node['position'] = translate(node['position'] as List);
    }
    for (final link in links) {
      link['id'] = edges[link['id']];
      link['source_component_id'] = ids[link['source_component_id']];
      link['target_component_id'] = ids[link['target_component_id']];
      link['link_points'] = (link['link_points'] as List)
          .cast<List<dynamic>>()
          .map(translate)
          .toList();
    }
    transaction(() => controller.deserialize(convert.jsonEncode(doc)));
    _replaceSelection(ids.values);
  }

  static Map<String, dynamic> _parse(String json) =>
      convert.jsonDecode(json) as Map<String, dynamic>;
  static List<Map<String, dynamic>> _records(
    Map<String, dynamic> document,
    String key,
  ) => (document[key] as List).cast<Map<String, dynamic>>().toList();

  @override
  void dispose() {
    controller.documentChanges.removeListener(_changed);
    super.dispose();
  }
}
