import 'package:diagram_editor/diagram_editor.dart';
// Material is bundled with the minimum supported Flutter SDK.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

void main() => runApp(const MaterialApp(home: WorkflowExample()));

class WorkflowExample extends StatefulWidget {
  const WorkflowExample({super.key});

  @override
  State<WorkflowExample> createState() => _WorkflowExampleState();
}

class _WorkflowExampleState extends State<WorkflowExample> {
  static const wire = LinkStyle(
    color: Color(0xff355e85),
    arrowType: ArrowType.chevron,
    lineWidth: 2,
    arrowSize: 8,
    sourceGap: 6,
    targetGap: 8,
  );
  final diagram = DiagramController<String, void>(
    connectionValidator: (source, from, target, to) =>
        source.id != target.id && from == 'out' && to == 'in',
    componentDataCodec: JsonCodec(
      encode: (label) => {'label': label},
      decode: (json) => json['label'] as String,
    ),
  );
  late final DiagramEditing<String, void> editing;
  String? saved;
  int next = 1;

  @override
  void initState() {
    super.initState();
    final first = addNode(const Offset(32, 64));
    final second = addNode(const Offset(208, 170));
    diagram.connect(
      sourceComponentId: first,
      targetComponentId: second,
      sourcePort: 'out',
      targetPort: 'in',
      routing: LinkRouting.smooth,
      linkStyle: wire,
    );
    editing = DiagramEditing(diagram);
  }

  String addNode(Offset position) => diagram.addComponent(
    ComponentData(
      position: position,
      size: const Size(116, 56),
      data: 'Step ${next++}',
      ports: const {'in': Alignment(-1.08, 0), 'out': Alignment(1.08, 0)},
    ),
  );

  @override
  void dispose() {
    editing.dispose();
    diagram.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Workflow')),
    body: Column(
      children: [
        ListenableBuilder(
          listenable: editing,
          builder: (context, _) => Wrap(
            children: [
              IconButton(
                tooltip: 'Undo',
                onPressed: editing.canUndo ? editing.undo : null,
                icon: const Icon(Icons.undo),
              ),
              IconButton(
                tooltip: 'Redo',
                onPressed: editing.canRedo ? editing.redo : null,
                icon: const Icon(Icons.redo),
              ),
              IconButton(
                tooltip: 'Delete selected',
                onPressed: editing.selectedIds.isEmpty
                    ? null
                    : editing.deleteSelection,
                icon: const Icon(Icons.delete_outline),
              ),
              IconButton(
                tooltip: 'Save in memory',
                onPressed: () => setState(() => saved = diagram.serialize()),
                icon: const Icon(Icons.save_outlined),
              ),
              IconButton(
                tooltip: 'Restore saved diagram',
                onPressed: saved == null
                    ? null
                    : () => diagram.deserialize(
                        saved!,
                        mode: DiagramImportMode.replace,
                      ),
                icon: const Icon(Icons.restore),
              ),
            ],
          ),
        ),
        const Padding(
          padding: EdgeInsets.all(8),
          child: Text(
            'Tap the canvas to add a step. '
            'Drag a right port to a left port to connect.',
          ),
        ),
        Expanded(
          child: DiagramShortcuts(
            editing: editing,
            child: DiagramEditor<String, void>(
              controller: diagram,
              editing: editing,
              portBuilder: (_, node, name) => DiagramPortHandle<String, void>(
                canStart: name == 'out',
                canAccept: name == 'in',
                color: name == 'out'
                    ? const Color(0xff235c8a)
                    : const Color(0xff386758),
                routing: LinkRouting.smooth,
                linkStyle: wire,
              ),
              onCanvasTapUp: (event) =>
                  addNode(diagram.viewportToDiagram(event.localPosition)),
              componentBuilder: (context, node) => DecoratedBox(
                decoration: BoxDecoration(
                  color: editing.selectedIds.contains(node.id)
                      ? const Color(0xff9ee4d2)
                      : const Color(0xffd5ecff),
                  border: Border.all(),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Center(child: Text(node.data ?? 'Step')),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}
