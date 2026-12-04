/// Interactive graph editing with Flutter widgets as nodes.
///
/// Own a `DiagramController` for the lifetime of a document, add nodes with
/// `ComponentData`, and supply their widgets through `DiagramEditor`.
/// Use `DiagramPortHandle` to connect named anchors and `LinkStyle` to
/// customize the resulting edges. Add `DiagramEditing` for selection,
/// clipboard and undo, or `DiagramMinimap` for an overview.
library;

export 'src/codec/json_codec.dart';
export 'src/controller/canvas_config.dart';
export 'src/controller/default_behaviors.dart';
export 'src/controller/diagram_controller.dart';
export 'src/editing/diagram_editing.dart';
export 'src/editing/diagram_layout.dart';
export 'src/editing/diagram_minimap.dart';
export 'src/editing/diagram_shortcuts.dart';
export 'src/editing/diagram_snap.dart';
export 'src/model/component_data.dart' show ComponentData, ConnectionValidator;
export 'src/model/connection.dart';
export 'src/model/diagram_data.dart';
export 'src/model/link_data.dart';
export 'src/model/link_style.dart';
export 'src/painter/component_highlight_painter.dart';
export 'src/painter/delete_icon_painter.dart';
export 'src/painter/grid_painter.dart';
export 'src/util/link_attachment.dart';
export 'src/util/vector_utils.dart';
export 'src/widget/diagram_editor.dart';
export 'src/widget/diagram_port_handle.dart'
    show DiagramPortBuilder, DiagramPortHandle, DiagramPortState;
