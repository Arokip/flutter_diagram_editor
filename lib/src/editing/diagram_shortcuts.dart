import 'package:diagram_editor/src/editing/diagram_editing.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Optional keyboard controls scoped to the focused editor.
/// Native text-editing commands stay with the focused text field.
class DiagramShortcuts<C, L> extends StatefulWidget {
  const DiagramShortcuts({
    required this.editing,
    required this.child,
    this.autofocus = false,
    this.nudge = 1,
    super.key,
  });

  final DiagramEditing<C, L> editing;
  final Widget child;
  final bool autofocus;

  /// Arrow key step in diagram units. Shift multiplies it by ten.
  final double nudge;

  @override
  State<DiagramShortcuts<C, L>> createState() => _DiagramShortcutsState<C, L>();
}

class _DiagramShortcutsState<C, L> extends State<DiagramShortcuts<C, L>> {
  final focus = FocusNode(debugLabel: 'Diagram keyboard shortcuts');

  @override
  void dispose() {
    focus.dispose();
    super.dispose();
  }

  KeyEventResult handle(FocusNode _, KeyEvent event) {
    final context = FocusManager.instance.primaryFocus?.context;
    if (event is KeyUpEvent ||
        context?.findAncestorWidgetOfExactType<EditableText>() != null) {
      return KeyEventResult.ignored;
    }
    final keys = HardwareKeyboard.instance;
    final primary = keys.isMetaPressed || keys.isControlPressed;
    final key = event.logicalKey;
    final editing = widget.editing;
    if (primary && key == LogicalKeyboardKey.keyZ) {
      if (keys.isShiftPressed) {
        editing.redo();
      } else {
        editing.undo();
      }
    } else if (primary && key == LogicalKeyboardKey.keyY) {
      editing.redo();
    } else if (primary && key == LogicalKeyboardKey.keyA) {
      editing.selectAll();
    } else if (primary && key == LogicalKeyboardKey.keyC) {
      editing.copySelection();
    } else if (primary && key == LogicalKeyboardKey.keyV) {
      editing.paste();
    } else if (primary && key == LogicalKeyboardKey.keyX) {
      if (editing.copySelection() != null) editing.deleteSelection();
    } else if (key == LogicalKeyboardKey.escape) {
      editing.clearSelection();
    } else if (key == LogicalKeyboardKey.delete ||
        key == LogicalKeyboardKey.backspace) {
      editing.deleteSelection();
    } else {
      final direction = <LogicalKeyboardKey, Offset>{
        LogicalKeyboardKey.arrowLeft: const Offset(-1, 0),
        LogicalKeyboardKey.arrowRight: const Offset(1, 0),
        LogicalKeyboardKey.arrowUp: const Offset(0, -1),
        LogicalKeyboardKey.arrowDown: const Offset(0, 1),
      }[key];
      if (direction == null || editing.selectedIds.isEmpty || primary) {
        return KeyEventResult.ignored;
      }
      editing.moveSelection(
        direction *
            widget.nudge *
            editing.controller.canvasScale *
            (keys.isShiftPressed ? 10 : 1),
      );
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => Focus(
    focusNode: focus,
    autofocus: widget.autofocus,
    onKeyEvent: handle,
    child: Listener(
      onPointerDown: (event) {
        if (!focus.hasFocus) {
          focus.requestFocus();
          return;
        }
        final field = FocusManager.instance.primaryFocus?.context
            ?.findAncestorStateOfType<EditableTextState>()
            ?.renderEditable;
        if (field != null &&
            !field.size.contains(field.globalToLocal(event.position))) {
          focus.requestFocus();
        }
      },
      child: widget.child,
    ),
  );
}
