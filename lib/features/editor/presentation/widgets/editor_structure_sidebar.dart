import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_spacing.dart';
import '../../../../core/widgets/app_context_menu.dart';
import '../../../../core/widgets/app_dialog.dart';
import '../../domain/entities/pattern.dart';
import '../controllers/editor_controller.dart';
import 'editor_section_actions.dart';
import 'editor_structure_dialog.dart';
import 'studio_menu.dart';

/// A second view of the project's existing sections, never a separate structure.
class EditorStructureSidebar extends ConsumerStatefulWidget {
  const EditorStructureSidebar({
    super.key,
    required this.focusedMeasureId,
    required this.onNavigate,
  });
  final String focusedMeasureId;
  final ValueChanged<String> onNavigate;
  @override
  ConsumerState<EditorStructureSidebar> createState() =>
      _EditorStructureSidebarState();
}

class _EditorStructureSidebarState
    extends ConsumerState<EditorStructureSidebar> {
  String? _browsedSectionId;
  String? _contextMenuMeasureId;
  final _sectionsScroll = ScrollController();
  final _measuresScroll = ScrollController();
  @override
  void dispose() {
    _sectionsScroll.dispose();
    _measuresScroll.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant EditorStructureSidebar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusedMeasureId != widget.focusedMeasureId) {
      _browsedSectionId = null;
    }
  }

  EditorController get editor => ref.read(editorControllerProvider.notifier);

  Future<void> _add(MeasureSection section) async {
    final pattern = ref.read(editorControllerProvider).pattern;
    final last = pattern.measures[section.endIndex - 1];
    final result = await showAddPartDialog(
      context: context,
      meter: last.timeSignature,
    );
    if (!mounted || result == null) return;
    final current = ref.read(editorControllerProvider).pattern;
    if (current.sections.any((s) => s.name == result.name)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('A section with this name already exists.'),
        ),
      );
      return;
    }
    editor.createSectionAfter(
      afterMeasureId: last.id,
      name: result.name,
      measureCount: result.bars,
      timeSignature: result.meter,
    );
  }

  Future<void> _openFullEditor() async {
    final target = await showEditorStructureDialog(
      context,
      ref.read(editorControllerProvider),
      editor,
      addOnOpen: false,
    );
    if (!mounted) return;
    if (target != null) {
      widget.onNavigate(target);
    } else {
      _repairFocus();
    }
  }

  void _repairFocus() {
    final state = ref.read(editorControllerProvider);
    final target = state.pattern.indexOfMeasure(widget.focusedMeasureId) >= 0
        ? widget.focusedMeasureId
        : state.selectedMeasureId;
    if (state.selectedMeasureId != target ||
        target != widget.focusedMeasureId) {
      widget.onNavigate(target);
    }
  }

  Future<void> _menu(MeasureSection section, Offset position) async {
    final action = await showAppContextMenu<String>(
      closeOnPointerExit: false,
      context: context,
      globalPosition: position,
      skin: AppContextMenuSkin(
        menu: studioMenuStyle(
          context.studio,
          alignment: AlignmentDirectional.topStart,
        ),
        item: studioMenuButtonStyle(context.studio),
      ),
      items: [
        const AppMenuItem(
          value: 'rename',
          label: 'Rename section',
          icon: Icons.edit_outlined,
        ),
        if (section.name != null)
          const AppMenuItem(
            value: 'clear-name',
            label: 'Clear section name',
            icon: Icons.label_off_outlined,
          ),
        const AppMenuItem(
          value: 'duplicate',
          label: 'Duplicate section',
          icon: Icons.copy_all_rounded,
        ),
        AppMenuItem(
          value: 'merge',
          label: 'Remove section boundary',
          icon: Icons.merge_rounded,
          enabled:
              ref.read(editorControllerProvider).pattern.sections.length > 1,
        ),
        const AppMenuItem(
          value: 'delete',
          label: 'Delete section and measures',
          icon: Icons.delete_outline_rounded,
          destructive: true,
        ),
      ],
    );
    if (!mounted) return;
    switch (action) {
      case 'rename':
        await renameStructureSection(context, editor, section);
      case 'clear-name':
        clearStructureSectionName(editor, section);
      case 'duplicate':
        editor.duplicateSection(section.firstMeasureId);
      case 'merge':
        editor.removeSectionBoundary(section.firstMeasureId);
      case 'delete':
        await deleteStructureSection(
          context,
          editor,
          ref.read(editorControllerProvider).pattern,
          section,
        );
        _repairFocus();
    }
  }

  Future<void> _measureMenu(String measureId, Offset position) async {
    final pattern = ref.read(editorControllerProvider).pattern;
    final target = pattern.measureById(measureId);
    if (target == null) return;
    setState(() => _contextMenuMeasureId = measureId);
    final action = await showAppContextMenu<String>(
      context: context,
      globalPosition: position,
      menuAtPointer: true,
      skin: AppContextMenuSkin(
        menu: studioMenuStyle(
          context.studio,
          alignment: AlignmentDirectional.topStart,
          minimumSize: const Size(38, 0),
        ),
        item: studioMenuButtonStyle(context.studio),
      ),
      items: [
        AppMenuItem(
          value: 'duplicate',
          label: 'Duplicate measure',
          icon: Icons.content_copy_rounded,
          accent: studioMenuAccent,
        ),
        AppMenuItem(
          value: 'delete',
          label: 'Delete measure',
          iconOnly: true,
          icon: Icons.delete_outline_rounded,
          destructive: true,
          destructiveOnHoverOnly: true,
          enabled: pattern.measureCount > 1,
        ),
      ],
    );
    if (mounted && _contextMenuMeasureId == measureId) {
      setState(() => _contextMenuMeasureId = null);
    }
    if (!mounted) return;
    if (action == 'duplicate') {
      if (ref.read(editorControllerProvider).pattern.measureById(measureId) ==
          null) {
        return;
      }
      editor.duplicateMeasure(measureId);
      widget.onNavigate(ref.read(editorControllerProvider).selectedMeasureId);
      return;
    }
    if (action == 'delete') {
      final current = ref.read(editorControllerProvider).pattern;
      if (current.measureCount <= 1 || current.measureById(measureId) == null) {
        return;
      }
      final hasNotes =
          current.measureById(measureId)!.notes.isNotEmpty ||
          current.variations.any(
            (v) => (v.notesByMeasureId[measureId] ?? []).isNotEmpty,
          );
      if (hasNotes) {
        final confirmed = await showAppConfirmation(
          context: context,
          title: 'Delete measure?',
          description: 'This removes the measure and its notes. You can undo this action.',
          confirmLabel: 'Delete measure',
          destructive: true,
        );
        if (!mounted || !confirmed) return;
      }
      editor.deleteMeasure(measureId);
      _repairFocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(editorControllerProvider);
    final pattern = state.pattern, sections = pattern.sections;
    final index = pattern.indexOfMeasure(widget.focusedMeasureId);
    final current =
        sections
            .where((s) => index >= s.startIndex && index < s.endIndex)
            .firstOrNull ??
        sections.first;
    final section =
        sections
            .where((s) => s.firstMeasureId == _browsedSectionId)
            .firstOrNull ??
        current;
    final colors = context.studio;
    final muted = TextStyle(
      fontSize: 10,
      color: colors.textSecondary,
      letterSpacing: 1,
      fontWeight: FontWeight.w600,
    );
    final inSection = index >= section.startIndex && index < section.endIndex;
    return DecoratedBox(
      // The workspace supplies the canvas and the same grid-panel shadow
      // on both sides. An opaque fill here would hide that shared shadow.
      decoration: BoxDecoration(
        border: Border(
          left: BorderSide(color: colors.borderStrong.withValues(alpha: .55)),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 10, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 24,
              child: Row(
                children: [
                  Expanded(
                    child: Tooltip(
                      message: 'Open structure editor',
                      child: InkWell(
                        onTap: _openFullEditor,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text('STRUCTURE', style: muted),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 24,
                    child: IconButton(
                      tooltip: 'Add section',
                      onPressed: () => _add(section),
                      padding: EdgeInsets.zero,
                      iconSize: 17,
                      icon: const Icon(Icons.add_rounded),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              flex: 6,
              child: Scrollbar(
                controller: _sectionsScroll,
                child: ListView.builder(
                  controller: _sectionsScroll,
                  padding: const EdgeInsets.only(top: 4),
                  itemCount: sections.length,
                  itemBuilder: (context, i) {
                    final item = sections[i];
                    final row = _sectionRow(
                      item,
                      item.firstMeasureId == section.firstMeasureId,
                    );
                    return DragTarget<MeasureSection>(
                      onWillAcceptWithDetails: (d) =>
                          d.data.firstMeasureId != item.firstMeasureId,
                      onAcceptWithDetails: (d) {
                        editor.moveSection(d.data.firstMeasureId, i);
                      },
                      builder: (context, candidates, _) => DecoratedBox(
                        decoration: BoxDecoration(
                          border: Border(
                            top: BorderSide(
                              color: candidates.isEmpty
                                  ? Colors.transparent
                                  : colors.textPrimary,
                            ),
                          ),
                        ),
                        child: Draggable<MeasureSection>(
                          data: item,
                          affinity: Axis.vertical,
                          maxSimultaneousDrags: 1,
                          feedback: Material(
                            color: colors.canvas,
                            child: SizedBox(
                              width: 196,
                              child: _sectionRow(item, true),
                            ),
                          ),
                          childWhenDragging: Opacity(opacity: .3, child: row),
                          child: row,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            const SizedBox(height: 4),
            _SidebarButton(label: '+  Add section', onTap: () => _add(section)),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Divider(
                height: 1,
                color: colors.borderStrong.withValues(alpha: .55),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: LayoutBuilder(
                builder: (BuildContext context, BoxConstraints constraints) {
                  final bool showAddMeasure = constraints.maxWidth >= 176;
                  return Row(
                    children: [
                      Text('MEASURE', style: muted),
                      const Spacer(),
                      Text(
                        '${(index + 1).toString().padLeft(2, '0')} / ${pattern.measureCount.toString().padLeft(2, '0')}',
                        style: TextStyle(
                          fontSize: 11,
                          color: colors.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (showAddMeasure) const SizedBox(width: 8),
                      if (showAddMeasure)
                        SizedBox(
                          width: 27,
                          height: 26,
                          child: IconButton(
                            tooltip: 'Add measure after selection',
                            onPressed: editor.addMeasureAfterSelection,
                            padding: EdgeInsets.zero,
                            iconSize: 17,
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.add_rounded),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              flex: 3,
              child: Scrollbar(
                controller: _measuresScroll,
                child: GridView.builder(
                  controller: _measuresScroll,
                  padding: EdgeInsets.zero,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 4,
                    crossAxisSpacing: 5,
                    mainAxisSpacing: 5,
                    mainAxisExtent: 30,
                  ),
                  itemCount: section.measureCount,
                  itemBuilder: (context, i) {
                    final n = section.startIndex + i;
                    final measure = pattern.measures[n];
                    final tile = _SidebarButton(
                      label: '${n + 1}'.padLeft(2, '0'),
                      forceHovered: _contextMenuMeasureId == measure.id,
                      onSecondaryTapUp: (d) =>
                          _measureMenu(measure.id, d.globalPosition),
                      selected: n == index,
                      onTap: () => widget.onNavigate(measure.id),
                    );
                    return DragTarget<String>(
                      onWillAcceptWithDetails: (details) =>
                          details.data != measure.id,
                      onAcceptWithDetails: (details) {
                        editor.moveMeasure(details.data, measure.id);
                        widget.onNavigate(details.data);
                      },
                      builder: (context, candidates, rejected) => DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(7),
                          border: candidates.isEmpty
                              ? null
                              : Border.all(
                                  color: colors.textPrimary.withValues(
                                    alpha: .8,
                                  ),
                                  width: 1.5,
                                ),
                        ),
                        child: Draggable<String>(
                          data: measure.id,
                          affinity: Axis.vertical,
                          maxSimultaneousDrags: 1,
                          feedback: Material(
                            color: Colors.transparent,
                            child: SizedBox(
                              width: 52,
                              child: _SidebarButton(
                                label: '${n + 1}'.padLeft(2, '0'),
                                selected: true,
                              ),
                            ),
                          ),
                          childWhenDragging: Opacity(opacity: .35, child: tile),
                          child: tile,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _SidebarButton(
                    label: 'Previous',
                    icon: Icons.chevron_left_rounded,
                    onTap: inSection && index > section.startIndex
                        ? () =>
                              widget.onNavigate(pattern.measures[index - 1].id)
                        : null,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _SidebarButton(
                    label: 'Next',
                    icon: Icons.chevron_right_rounded,
                    trailingIcon: true,
                    onTap: inSection && index + 1 < section.endIndex
                        ? () =>
                              widget.onNavigate(pattern.measures[index + 1].id)
                        : null,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionRow(MeasureSection section, bool active) {
    final colors = context.studio;
    return Material(
      color: active ? colors.surfaceInteractive : Colors.transparent,
      borderRadius: BorderRadius.circular(7),
      child: InkWell(
        borderRadius: BorderRadius.circular(7),
        onTap: () {
          setState(() => _browsedSectionId = section.firstMeasureId);
          if (_measuresScroll.hasClients) _measuresScroll.jumpTo(0);
        },
        onDoubleTap: () => renameStructureSection(context, editor, section),
        onSecondaryTapUp: (d) => _menu(section, d.globalPosition),
        child: SizedBox(
          height: 43,
          child: Stack(
            children: [
              if (active)
                Positioned(
                  left: 0,
                  top: 7,
                  bottom: 7,
                  child: Container(
                    width: 3,
                    decoration: BoxDecoration(
                      color: colors.textPrimary,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 5, 10, 5),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            section.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: colors.textPrimary,
                            ),
                          ),
                          Text(
                            '${(section.startIndex + 1).toString().padLeft(2, '0')}–${section.endIndex.toString().padLeft(2, '0')}',
                            style: TextStyle(
                              fontSize: 9,
                              color: colors.textSecondary,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      '${section.measureCount} ${section.measureCount == 1 ? 'bar' : 'bars'}',
                      style: TextStyle(fontSize: 10, color: colors.textPrimary),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SidebarButton extends StatefulWidget {
  const _SidebarButton({
    required this.label,
    this.onTap,
    this.selected = false,
    this.forceHovered = false,
    this.icon,
    this.trailingIcon = false,
    this.onSecondaryTapUp,
  });
  final String label;
  final VoidCallback? onTap;
  final bool selected, trailingIcon, forceHovered;
  final IconData? icon;
  final GestureTapUpCallback? onSecondaryTapUp;
  @override
  State<_SidebarButton> createState() => _SidebarButtonState();
}

class _SidebarButtonState extends State<_SidebarButton> {
  bool _hovered = false;
  @override
  Widget build(BuildContext context) {
    final colors = context.studio;
    final bool hovered = _hovered || widget.forceHovered;
    final ink = widget.selected ? const Color(0xff171717) : colors.textPrimary;
    final text = Text(
      widget.label,
      style: TextStyle(
        fontSize: 10,
        fontWeight: widget.selected ? FontWeight.w700 : FontWeight.w500,
        color: ink,
      ),
    );
    return Opacity(
      opacity: widget.onTap == null ? .35 : 1,
      child: Material(
        color: widget.selected
            ? (hovered ? const Color(0xfff6f5f1) : const Color(0xffe4e3df))
            : (hovered ? colors.surfaceInteractive : colors.canvas),
        borderRadius: BorderRadius.circular(7),
        child: InkWell(
          onTap: widget.onTap,
          onSecondaryTapUp: widget.onSecondaryTapUp,
          onHover: (value) => setState(() => _hovered = value),
          borderRadius: BorderRadius.circular(7),
          child: Container(
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(7),
              border: Border.all(
                color: hovered
                    ? colors.textPrimary
                    : widget.selected
                    ? const Color(0xffeeede8)
                    : colors.borderStrong,
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (widget.icon != null && !widget.trailingIcon)
                  Icon(widget.icon, size: 14, color: ink),
                Flexible(child: text),
                if (widget.icon != null && widget.trailingIcon)
                  Icon(widget.icon, size: 14, color: ink),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
