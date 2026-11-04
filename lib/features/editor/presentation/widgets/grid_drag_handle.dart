import 'package:flutter/material.dart';

class GridDragItem {
  const GridDragItem(this.group, this.id);
  final String group, id;
}

class GridDragHandle extends StatelessWidget {
  const GridDragHandle({
    super.key,
    required this.group,
    required this.id,
    required this.label,
    required this.onMove,
    required this.child,
  });
  final String group, id, label;
  final void Function(String, String) onMove;
  final Widget child;
  @override
  Widget build(BuildContext context) => DragTarget<GridDragItem>(
    onWillAcceptWithDetails: (d) => d.data.group == group && d.data.id != id,
    onAcceptWithDetails: (d) => onMove(d.data.id, id),
    builder: (context, candidates, rejected) => DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: candidates.isEmpty
            ? null
            : Border.all(
                color: Theme.of(context).colorScheme.primary,
                width: 2,
              ),
      ),
      child: Draggable<GridDragItem>(
        data: GridDragItem(group, id),
        affinity: group == 'measure' ? Axis.horizontal : Axis.vertical,
        maxSimultaneousDrags: 1,
        feedback: Material(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(8),
          elevation: 8,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Text(label, style: Theme.of(context).textTheme.titleSmall),
          ),
        ),
        childWhenDragging: Opacity(opacity: .3, child: child),
        child: MouseRegion(cursor: SystemMouseCursors.grab, child: child),
      ),
    ),
  );
}
