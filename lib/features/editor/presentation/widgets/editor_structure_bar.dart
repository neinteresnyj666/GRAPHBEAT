import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_context_menu.dart';
import '../../../../core/widgets/app_dialog.dart';
import '../../../../core/widgets/horizontal_drag_scroll.dart';
import '../../domain/entities/pattern.dart';
import '../controllers/editor_controller.dart';
import '../controllers/editor_state.dart';
import 'editor_structure_dialog.dart';
import 'studio_menu.dart';

class EditorStructureBar extends ConsumerStatefulWidget {
  const EditorStructureBar({super.key, required this.onNavigate});

  final ValueChanged<String> onNavigate;

  @override
  ConsumerState<EditorStructureBar> createState() => _EditorStructureBarState();
}

class _EditorStructureBarState extends ConsumerState<EditorStructureBar> {
  bool _addHovered = false;

  @override
  Widget build(BuildContext context) {
    final EditorState state = ref.watch(editorControllerProvider);
    final StudioPalette palette = context.studio;
    final DrumPattern pattern = state.pattern;
    final String? activeSectionId = pattern.sections
        .where(
          (MeasureSection section) =>
              state.selectedMeasureIndex >= section.startIndex &&
              state.selectedMeasureIndex < section.endIndex,
        )
        .firstOrNull
        ?.firstMeasureId;
    final EditorController editor = ref.read(editorControllerProvider.notifier);
    return Container(
      width: double.infinity,
      margin: EdgeInsets.symmetric(horizontal: context.isCompact ? 10 : 22),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: palette.surface,
        border: Border.all(color: palette.border),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: <Widget>[
          Text('STRUCTURE', style: StudioTypography.overline(palette)),
          const SizedBox(width: 10),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: <Widget>[
                  for (var index = 0; index < pattern.sections.length; index++)
                    _SectionDragTarget(
                      key: ValueKey(pattern.sections[index].firstMeasureId),
                      section: pattern.sections[index],
                      active:
                          pattern.sections[index].firstMeasureId ==
                          activeSectionId,
                      palette: palette,
                      onNavigate: () => widget.onNavigate(
                        pattern.sections[index].firstMeasureId,
                      ),
                      onRename: () => _renameSection(
                        context,
                        editor,
                        pattern.sections[index],
                      ),
                      onDuplicate: () => editor.duplicateSection(
                        pattern.sections[index].firstMeasureId,
                      ),
                      onDelete: () => _deleteSection(
                        context,
                        editor,
                        pattern,
                        pattern.sections[index],
                      ),
                      onMove: (MeasureSection dragged, bool after) {
                        final int source = pattern.sections.indexWhere(
                          (item) =>
                              item.firstMeasureId == dragged.firstMeasureId,
                        );
                        var destination = index + (after ? 1 : 0);
                        if (source >= 0 && source < destination) destination--;
                        editor.moveSection(dragged.firstMeasureId, destination);
                      },
                    ),
                  _addSectionButton(context, pattern, editor),
                ],
              ),
            ),
          ),
          const SizedBox(width: 4),
          GestureDetector(
            onSecondaryTapUp: (details) async {
              final current = ref.read(editorControllerProvider);
              final action = await showAppContextMenu<String>(
                context: context,
                globalPosition: details.globalPosition,
                skin: AppContextMenuSkin(
                  menu: studioMenuStyle(
                    palette,
                    alignment: AlignmentDirectional.topStart,
                  ),
                  item: studioMenuButtonStyle(palette),
                ),
                items: <AppMenuItem<String>>[
                  AppMenuItem<String>(
                    value: 'section-from-selection',
                    label: 'Create section from selection…',
                    icon: Icons.segment_rounded,
                    enabled: current.selectionRange != null,
                  ),
                ],
              );
              if (action == 'section-from-selection' && context.mounted) {
                await _createSectionFromSelection(context, current, editor);
              }
            },
            child: AppButton(
              label: 'Structure',
              onPressed: () => _open(context, ref),
              size: AppButtonSize.compact,
              variant: AppButtonVariant.secondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _addSectionButton(
    BuildContext context,
    DrumPattern pattern,
    EditorController editor,
  ) => MouseRegion(
    onEnter: (_) => setState(() => _addHovered = true),
    onExit: (_) => setState(() => _addHovered = false),
    child: SizedBox(
      width: 30,
      height: 30,
      child: IgnorePointer(
        ignoring: !_addHovered,
        child: AnimatedOpacity(
          opacity: _addHovered ? 1 : 0,
          duration: const Duration(milliseconds: 140),
          child: IconButton(
            tooltip: 'Add section',
            onPressed: () => _addSection(context, pattern, editor),
            icon: const Icon(Icons.add_rounded, size: 18),
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
          ),
        ),
      ),
    ),
  );

  Future<void> _addSection(
    BuildContext context,
    DrumPattern pattern,
    EditorController editor,
  ) async {
    final result = await showAddPartDialog(
      context: context,
      meter: pattern.measures.last.timeSignature,
    );
    if (!mounted || !context.mounted || result == null) return;
    final bool duplicate = pattern.sections.any(
      (MeasureSection section) => section.name == result.name,
    );
    if (duplicate) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text('A section named “${result.name}” already exists.'),
        ),
      );
      return;
    }
    editor.createSectionAfter(
      afterMeasureId: pattern.measures.last.id,
      name: result.name,
      measureCount: result.bars,
      timeSignature: result.meter,
    );
  }

  Future<void> _open(
    BuildContext context,
    WidgetRef ref, {
    bool addOnOpen = false,
  }) async {
    final state = ref.read(editorControllerProvider);
    final editor = ref.read(editorControllerProvider.notifier);
    final measureId = await showEditorStructureDialog(
      context,
      state,
      editor,
      addOnOpen: addOnOpen,
    );
    if (context.mounted && measureId != null) widget.onNavigate(measureId);
  }

  Future<void> _createSectionFromSelection(
    BuildContext context,
    EditorState state,
    EditorController editor,
  ) async {
    final TimelineRangeSelection? range = state.selectionRange;
    if (range == null) return;
    final int start = math.min(range.startTick, range.endTick).floor();
    final int end = math.max(range.startTick, range.endTick).ceil();
    var cursor = 0;
    var first = -1;
    var last = -1;
    for (var index = 0; index < state.pattern.measureCount; index++) {
      final int next = cursor + state.pattern.measures[index].lengthTicks;
      if (next > start && cursor < end) {
        first = first < 0 ? index : first;
        last = index;
      }
      cursor = next;
    }
    if (first < 0) return;
    final String? name = await showDialog<String>(
      context: context,
      builder: (_) => _RenameSectionDialog(
        initialName: '',
        rangeDescription:
            'The selected range covers measures ${first + 1}–${last + 1}. '
            'The section will include these ${last - first + 1} whole measures.',
      ),
    );
    if (name != null && name.trim().isNotEmpty && context.mounted) {
      editor.createSectionFromRange(name, range);
    }
  }
}

class _SectionDragTarget extends StatefulWidget {
  const _SectionDragTarget({
    super.key,
    required this.section,
    required this.active,
    required this.palette,
    required this.onNavigate,
    required this.onRename,
    required this.onDuplicate,
    required this.onDelete,
    required this.onMove,
  });

  final MeasureSection section;
  final bool active;
  final StudioPalette palette;
  final VoidCallback onNavigate;
  final VoidCallback onRename;
  final VoidCallback onDuplicate;
  final VoidCallback onDelete;
  final void Function(MeasureSection, bool after) onMove;

  @override
  State<_SectionDragTarget> createState() => _SectionDragTargetState();
}

class _SectionDragTargetState extends State<_SectionDragTarget> {
  bool _hoverAfter = false;
  final _dragScroll = HorizontalDragScroll();

  @override
  void dispose() {
    _dragScroll.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => DragTarget<MeasureSection>(
    onWillAcceptWithDetails: (details) =>
        details.data.firstMeasureId != widget.section.firstMeasureId,
    onAcceptWithDetails: (details) {
      final RenderBox box = context.findRenderObject()! as RenderBox;
      final bool after =
          details.offset.dx >=
          box.localToGlobal(Offset.zero).dx + box.size.width / 2;
      widget.onMove(details.data, after);
    },
    onMove: (details) {
      final RenderBox box = context.findRenderObject()! as RenderBox;
      final bool after =
          details.offset.dx >=
          box.localToGlobal(Offset.zero).dx + box.size.width / 2;
      if (_hoverAfter != after) setState(() => _hoverAfter = after);
    },
    onLeave: (_) => setState(() => _hoverAfter = false),
    builder: (context, candidates, rejected) => Padding(
      padding: const EdgeInsets.only(right: 5),
      child: Draggable<MeasureSection>(
        data: widget.section,
        affinity: Axis.horizontal,
        maxSimultaneousDrags: 1,
        dragAnchorStrategy: pointerDragAnchorStrategy,
        onDragUpdate: (details) =>
            _dragScroll.update(context, details.globalPosition),
        onDragEnd: (_) => _dragScroll.stop(),
        feedback: Material(
          color: Colors.transparent,
          child: _SectionChip(
            section: widget.section,
            active: true,
            palette: widget.palette,
          ),
        ),
        childWhenDragging: Opacity(
          opacity: .28,
          child: _SectionChip(
            section: widget.section,
            active: false,
            palette: widget.palette,
          ),
        ),
        child: GestureDetector(
          onSecondaryTapUp: (details) =>
              _showMenu(context, details.globalPosition),
          child: _SectionChip(
            section: widget.section,
            active: widget.active,
            palette: widget.palette,
            onPressed: widget.onNavigate,
            onDoubleTap: widget.onRename,
            dropBefore: candidates.isNotEmpty && !_hoverAfter,
            dropAfter: candidates.isNotEmpty && _hoverAfter,
          ),
        ),
      ),
    ),
  );

  Future<void> _showMenu(BuildContext context, Offset position) async {
    final StudioPalette colors = context.studio;
    final action = await showAppContextMenu<String>(
      context: context,
      globalPosition: position,
      skin: AppContextMenuSkin(
        menu: studioMenuStyle(colors, alignment: AlignmentDirectional.topStart),
        item: studioMenuButtonStyle(colors),
      ),
      items: const <AppMenuItem<String>>[
        AppMenuItem<String>(
          value: 'rename',
          label: 'Rename section',
          icon: Icons.edit_outlined,
        ),
        AppMenuItem<String>(
          value: 'duplicate',
          label: 'Duplicate section',
          icon: Icons.copy_all_rounded,
        ),
        AppMenuItem<String>(
          value: 'delete',
          label: 'Delete section',
          icon: Icons.delete_outline_rounded,
          destructive: true,
        ),
      ],
    );
    if (!context.mounted) return;
    switch (action) {
      case 'rename':
        widget.onRename();
        break;
      case 'duplicate':
        widget.onDuplicate();
        break;
      case 'delete':
        widget.onDelete();
        break;
    }
  }
}

Future<void> _renameSection(
  BuildContext context,
  EditorController editor,
  MeasureSection section,
) async {
  final String? name = await showDialog<String>(
    context: context,
    builder: (_) => _RenameSectionDialog(initialName: section.name ?? ''),
  );
  if (name != null && name.trim().isNotEmpty) {
    editor.renameSection(section.firstMeasureId, name.trim());
  }
}

class _RenameSectionDialog extends StatefulWidget {
  const _RenameSectionDialog({
    required this.initialName,
    this.rangeDescription,
  });

  final String initialName;
  final String? rangeDescription;

  @override
  State<_RenameSectionDialog> createState() => _RenameSectionDialogState();
}

class _RenameSectionDialogState extends State<_RenameSectionDialog> {
  late final TextEditingController input = TextEditingController(
    text: widget.initialName,
  );

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppDialog(
    eyebrow: 'Structure',
    title: widget.rangeDescription == null
        ? 'Rename section'
        : 'Create section from selection',
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.rangeDescription case final description?) ...[
          Text(description),
          const SizedBox(height: 14),
        ],
        TextField(
          controller: input,
          autofocus: true,
          maxLength: 32,
          onSubmitted: (value) => Navigator.of(context).pop(value),
          decoration: const InputDecoration(labelText: 'Section name'),
        ),
      ],
    ),
    actions: <Widget>[
      AppButton(
        label: 'Cancel',
        variant: AppButtonVariant.ghost,
        onPressed: () => Navigator.of(context).pop(),
      ),
      AppButton(
        label: widget.rangeDescription == null ? 'Save' : 'Create section',
        variant: AppButtonVariant.primary,
        onPressed: () => Navigator.of(context).pop(input.text),
      ),
    ],
  );
}

Future<void> _deleteSection(
  BuildContext context,
  EditorController editor,
  DrumPattern pattern,
  MeasureSection section,
) async {
  if (pattern.measureCount <= section.measureCount) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      const SnackBar(
        content: Text('A project must contain at least one measure.'),
      ),
    );
    return;
  }
  final Set<String> ids = pattern.measures
      .skip(section.startIndex)
      .take(section.measureCount)
      .map((measure) => measure.id)
      .toSet();
  final bool hasNotes =
      pattern.measures
          .skip(section.startIndex)
          .take(section.measureCount)
          .any((measure) => measure.notes.isNotEmpty) ||
      pattern.variations.any(
        (variation) => variation.notesByMeasureId.entries.any(
          (entry) => ids.contains(entry.key) && entry.value.isNotEmpty,
        ),
      );
  if (hasNotes) {
    final bool confirmed = await showAppConfirmation(
      context: context,
      title: 'Delete ${section.displayName}?',
      description:
          'This removes ${section.measureCount} ${section.measureCount == 1 ? 'measure' : 'measures'} and their notes from the project. You can undo this action.',
      confirmLabel: 'Delete section',
      destructive: true,
    );
    if (!confirmed || !context.mounted) return;
  }
  editor.deleteSection(section.firstMeasureId);
}

class _SectionChip extends StatefulWidget {
  const _SectionChip({
    required this.section,
    required this.active,
    required this.palette,
    this.onPressed,
    this.onDoubleTap,
    this.dropBefore = false,
    this.dropAfter = false,
  });
  final MeasureSection section;
  final bool active;
  final StudioPalette palette;
  final VoidCallback? onPressed;
  final VoidCallback? onDoubleTap;
  final bool dropBefore;
  final bool dropAfter;

  @override
  State<_SectionChip> createState() => _SectionChipState();
}

class _SectionChipState extends State<_SectionChip> {
  bool hovered = false;
  Timer? _tapTimer;

  @override
  void dispose() {
    _tapTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => setState(() => hovered = true),
    onExit: (_) => setState(() => hovered = false),
    child: Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        InkWell(
          onTap: widget.onPressed == null
              ? null
              : () {
                  _tapTimer?.cancel();
                  _tapTimer = Timer(const Duration(milliseconds: 320), () {
                    if (mounted) widget.onPressed?.call();
                  });
                },
          onDoubleTap: widget.onDoubleTap == null
              ? null
              : () {
                  _tapTimer?.cancel();
                  widget.onDoubleTap?.call();
                },
          borderRadius: BorderRadius.circular(6),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: widget.active || hovered
                  ? widget.palette.surfaceInteractive
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: widget.active
                    ? widget.palette.borderStrong
                    : Colors.transparent,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  widget.section.displayName,
                  style: StudioTypography.figure(widget.palette, size: 11),
                ),
                const SizedBox(width: 7),
                Text(
                  '${widget.section.measureCount} bars',
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ],
            ),
          ),
        ),
        if (widget.dropBefore || widget.dropAfter)
          Positioned(
            top: 4,
            bottom: 4,
            left: widget.dropBefore ? -3 : null,
            right: widget.dropAfter ? -3 : null,
            child: Container(
              width: 2,
              decoration: BoxDecoration(
                color: widget.palette.textPrimary,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
      ],
    ),
  );
}
