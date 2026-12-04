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
  DiagramEditing(this.controller, {this.historyLimit = 50}) {
    if (historyLimit < 0) {
      throw ArgumentError.value(historyLimit, 'historyLimit');
    }
    if (historyLimit > 0) _current = controller.serialize();
    controller.documentChanges.addListener(_changed);
  }

  final DiagramController<C, L> controller;
  final int historyLimit;
  final Set<String> _selection = {};
  final List<String> _past = [];
  final List<String> _future = [];
  String? _current;
  String? _clipboard;
  int _depth = 0;
  bool _dirty = false;
  bool _restoring = false;

  Set<String> get selectedIds => UnmodifiableSetView(_selection);
  bool get canUndo => _past.isNotEmpty && _depth == 0;
  bool get canRedo => _future.isNotEmpty && _depth == 0;
  bool get canPaste => _clipboard != null;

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

  void selectAll() => _replaceSelection(controller.components.keys);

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

  void beginTransaction() => _depth++;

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

  void undo() {
    if (canUndo) _restore(_past, _future);
  }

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

  Iterable<String> get _roots => _selection.where((id) {
    var parent = controller.getComponent(id).parentId;
    while (parent != null) {
      if (_selection.contains(parent)) return false;
      parent = controller.getComponent(parent).parentId;
    }
    return true;
  });

  void moveSelection(Offset viewportDelta) => transaction(() {
    controller.moveComponentsWithChildren(selectedIds, viewportDelta);
  });

  void deleteSelection() => transaction(() {
    for (final id in _roots.toList()) {
      controller.removeComponentWithChildren(id);
    }
  });

  /// Copies selected nodes, descendants and internal links into a local
  /// clipboard. The returned document can also be stored by the host.
  String? copySelection() {
    if (_selection.isEmpty) return null;
    final ids = <String>{};
    final pending = _selection.toList();
    while (pending.isNotEmpty) {
      final id = pending.removeLast();
      if (ids.add(id)) pending.addAll(controller.getComponent(id).childrenIds);
    }
    final doc = _parse(controller.serialize());
    final nodes = _records(doc, 'components')
      ..removeWhere((n) => !ids.contains(n['id']));
    final links = _records(doc, 'links')
      ..removeWhere(
        (l) =>
            !ids.contains(l['source_component_id']) ||
            !ids.contains(l['target_component_id']),
      );
    for (final node in nodes) {
      if (!ids.contains(node['parent_id'])) node['parent_id'] = null;
      // The importer derives these indexes from parent and endpoint IDs.
      node
        ..remove('children_ids')
        ..remove('connections');
    }
    doc['components'] = nodes;
    doc['links'] = links;
    _clipboard = convert.jsonEncode(doc);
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
