import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/widgets/app_button.dart';
import '../../domain/entities/time_signature.dart';
import '../controllers/editor_controller.dart';
import '../controllers/editor_state.dart';
import '../controllers/structure_draft.dart';
import 'section_name_autocomplete_field.dart';

Future<String?> showEditorStructureDialog(
  BuildContext context,
  EditorState state,
  EditorController editor, {
  required bool addOnOpen,
}) => showDialog<String>(
  context: context,
  barrierDismissible: false,
  builder: (_) =>
      _StructureDialog(state: state, editor: editor, addOnOpen: addOnOpen),
);

Future<({String name, int bars, TimeSignature meter})?> showAddPartDialog({
  required BuildContext context,
  required TimeSignature meter,
  int barsPerSquare = 4,
}) => showDialog<({String name, int bars, TimeSignature meter})>(
  context: context,
  builder: (_) =>
      _PartForm(name: '', meter: meter, barsPerSquare: barsPerSquare),
);

class _StructureDialog extends StatefulWidget {
  const _StructureDialog({
    required this.state,
    required this.editor,
    required this.addOnOpen,
  });

  final EditorState state;
  final EditorController editor;
  final bool addOnOpen;

  @override
  State<_StructureDialog> createState() => _StructureDialogState();
}

class _StructureDialogState extends State<_StructureDialog> {
  late final _draft = StructureDraft(widget.state.pattern);
  final _timeline = ScrollController();
  final _customParts = <String>{};
  late StructureBlock _selected;
  int _barsPerSquare = 4;
  double _zoom = 1;
  bool _list = false;
  bool _snap = false;
  String? _applyError;

  @override
  void initState() {
    super.initState();
    _selectInitial();
    if (widget.addOnOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _addPart();
      });
    }
  }

  void _selectInitial() {
    _selected = _draft.blocks.firstWhere(
      (block) => block.measures.any(
        (measure) => measure.id == widget.state.selectedMeasureId,
      ),
      orElse: () => _draft.blocks.first,
    );
  }

  @override
  void dispose() {
    _timeline.dispose();
    super.dispose();
  }

  Future<void> _addPart([String? preset, int? slot]) async {
    final meter = _selected.measures.last.timeSignature;
    final result =
        await showDialog<({String name, int bars, TimeSignature meter})>(
          context: context,
          builder: (_) => _PartForm(
            name: preset ?? '',
            meter: meter,
            barsPerSquare: _barsPerSquare,
          ),
        );
    if (!mounted || result == null) return;
    _insert(
      slot ?? _draft.blocks.indexOf(_selected) + 1,
      result.name,
      result.bars,
      result.meter,
    );
  }

  void _insert(int slot, String name, int bars, TimeSignature meter) {
    setState(() {
      _applyError = null;
      if (!sectionNameSuggestions.contains(name)) _customParts.add(name);
      _selected = _draft.add(slot, name, bars, meter);
    });
    _revealSelected();
  }

  Future<void> _rename(StructureBlock block) async {
    final result =
        await showDialog<({String name, int bars, TimeSignature meter})>(
          context: context,
          builder: (_) => _PartForm(
            name: block.name ?? '',
            meter: block.measures.first.timeSignature,
            barsPerSquare: _barsPerSquare,
            rename: true,
          ),
        );
    if (!mounted || result == null) return;
    setState(() {
      final String normalized = result.name.trim();
      block.name = normalized.isEmpty ? null : normalized;
    });
  }

  void _reset() => setState(() {
    _draft.reset();
    _customParts.clear();
    _applyError = null;
    _selectInitial();
  });

  void _apply() {
    final id = _selected.measures.first.id;
    if (widget.editor.applyStructure(
      _draft.base,
      _draft.arrangement,
      selectedMeasureId: id,
    )) {
      Navigator.pop(context, id);
    } else {
      setState(
        () => _applyError =
            'The project changed. Reopen Structure to edit the latest version.',
      );
    }
  }

  void _move(StructureBlock block, int slot, {bool reveal = false}) {
    setState(() {
      _draft.move(block, slot);
      _selected = block;
    });
    if (reveal) _revealSelected();
  }

  void _revealSelected() {
    final selected = _selected;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || selected != _selected) return;
      if (_list) {
        final tile = GlobalObjectKey(selected).currentContext;
        if (tile != null) Scrollable.ensureVisible(tile, alignment: .15);
        return;
      }
      if (!_timeline.hasClients) return;
      var start = 0.0;
      for (final block in _draft.blocks) {
        if (block == selected) break;
        start += _blockWidth(block, _zoom) + 6;
      }
      final position = _timeline.position;
      final end = start + _blockWidth(selected, _zoom);
      final target = start < position.pixels
          ? start
          : math.max(start, end - position.viewportDimension);
      if (start < position.pixels ||
          end > position.pixels + position.viewportDimension) {
        _timeline.jumpTo(target.clamp(0.0, position.maxScrollExtent));
      }
    });
  }

  void _drop(Object item, int slot) {
    if (item is StructureBlock) {
      _move(item, slot);
    } else if (item is String) {
      final blocks = _draft.blocks;
      final meter = (slot > 0 ? blocks[slot - 1] : blocks.first)
          .measures
          .last
          .timeSignature;
      _insert(slot, item, _barsPerSquare, meter);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.studio;
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      constraints: const BoxConstraints(maxWidth: 1216, maxHeight: 640),
      backgroundColor: palette.surface,
      clipBehavior: Clip.antiAlias,
      elevation: 20,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: palette.borderStrong),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) =>
            _dialogContents(palette, constraints),
      ),
    );
  }

  Widget _dialogContents(StudioPalette palette, BoxConstraints constraints) {
    final narrow = constraints.maxWidth < 730;
    final short = constraints.maxHeight < 510;
    final issue = _applyError ?? _draft.issue;
    return SizedBox(
      width: constraints.maxWidth,
      height: constraints.maxHeight,
      child: Column(
        children: [
          _header(palette, narrow, short),
          Divider(height: 1, color: palette.border),
          Expanded(
            child: narrow
                ? SingleChildScrollView(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _palette(palette, horizontal: true),
                        const SizedBox(height: 18),
                        _workspace(palette),
                      ],
                    ),
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        width: 214,
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(20),
                          child: _palette(palette, horizontal: false),
                        ),
                      ),
                      VerticalDivider(width: 1, color: palette.border),
                      Expanded(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(24),
                          child: _workspace(palette),
                        ),
                      ),
                    ],
                  ),
          ),
          Divider(height: 1, color: palette.border),
          if (issue != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 9, 16, 0),
              child: Text(issue, style: TextStyle(color: palette.error)),
            ),
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: 16,
              vertical: short ? 8 : 14,
            ),
            child: Row(
              children: [
                OutlinedButton.icon(
                  onPressed: _draft.changed ? _reset : null,
                  icon: const Icon(Icons.restart_alt_rounded, size: 16),
                  label: const Text('Reset'),
                ),
                const Spacer(),
                AppButton(
                  label: 'Cancel',
                  onPressed: () => Navigator.pop(context),
                  variant: AppButtonVariant.secondary,
                  size: AppButtonSize.compact,
                ),
                const SizedBox(width: 10),
                AppButton(
                  label: 'Apply',
                  onPressed: _draft.changed && issue == null ? _apply : null,
                  variant: AppButtonVariant.primary,
                  size: AppButtonSize.compact,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _header(StudioPalette palette, bool narrow, bool short) {
    final toggle = SegmentedButton<bool>(
      showSelectedIcon: false,
      style: SegmentedButton.styleFrom(
        visualDensity: VisualDensity.compact,
        textStyle: StudioTypography.figure(palette, size: 11),
      ),
      segments: [
        ButtonSegment(
          value: false,
          icon: const Icon(Icons.grid_view_rounded, size: 16),
          label: narrow ? null : const Text('BLOCKS'),
          tooltip: 'Blocks',
        ),
        ButtonSegment(
          value: true,
          icon: const Icon(Icons.view_list_rounded, size: 18),
          label: narrow ? null : const Text('LIST'),
          tooltip: 'List',
        ),
      ],
      selected: {_list},
      onSelectionChanged: (value) {
        setState(() => _list = value.single);
        _revealSelected();
      },
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(
        narrow ? 12 : 22,
        short ? 7 : 15,
        12,
        short ? 7 : 15,
      ),
      child: Row(
        children: [
          if (!narrow) ...[
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: palette.surfaceElevated,
                borderRadius: BorderRadius.circular(9),
              ),
              child: const Icon(Icons.account_tree_rounded, size: 23),
            ),
            const SizedBox(width: 14),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'STRUCTURE EDITOR',
                  style: StudioTypography.figure(palette, size: 15),
                ),
                if (!narrow && !short)
                  Text(
                    'Organize the piece using parts and sections',
                    style: TextStyle(
                      color: palette.textSecondary,
                      fontSize: 12,
                    ),
                  ),
              ],
            ),
          ),
          toggle,
          IconButton(
            tooltip: 'Close structure editor',
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.close_rounded),
          ),
        ],
      ),
    );
  }

  Widget _palette(StudioPalette palette, {required bool horizontal}) {
    final names = {
      ...sectionNameSuggestions,
      ..._draft.base.sections.map((section) => section.name).nonNulls,
      ..._customParts,
    };
    final entries = [
      for (final name in names)
        Padding(
          padding: horizontal
              ? const EdgeInsets.only(right: 6)
              : const EdgeInsets.only(bottom: 5),
          child: SizedBox(
            width: horizontal ? 124 : null,
            child: _partTile(palette, name),
          ),
        ),
    ];
    final add = OutlinedButton.icon(
      onPressed: _addPart,
      icon: const Icon(Icons.add_rounded, size: 16),
      label: const Text('New Part'),
    );
    return Column(
      crossAxisAlignment: horizontal
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.stretch,
      children: [
        if (horizontal)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('PARTS', style: StudioTypography.overline(palette)),
              add,
            ],
          )
        else
          Text('PARTS', style: StudioTypography.overline(palette)),
        const SizedBox(height: 12),
        if (horizontal)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: entries),
          )
        else ...[
          ...entries,
          add,
        ],
      ],
    );
  }

  Widget _partTile(StudioPalette palette, String name) => Material(
    color: palette.surfaceElevated,
    borderRadius: BorderRadius.circular(7),
    child: Row(
      children: [
        Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(7),
            onTap: () => _addPart(name),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
              child: Row(
                children: [
                  Icon(
                    Icons.rectangle_rounded,
                    size: 13,
                    color: palette.textSecondary,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        _handle(name, name),
      ],
    ),
  );

  Widget _handle(Object data, String label) => Draggable<Object>(
    data: data,
    dragAnchorStrategy: pointerDragAnchorStrategy,
    maxSimultaneousDrags: 1,
    feedback: Material(
      color: context.studio.surfaceElevated,
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        child: Text(label),
      ),
    ),
    child: MouseRegion(
      cursor: SystemMouseCursors.grab,
      child: Tooltip(
        message: 'Drag $label',
        child: const SizedBox(
          width: 30,
          height: 36,
          child: Icon(Icons.drag_indicator, size: 16),
        ),
      ),
    ),
  );

  Widget _workspace(StudioPalette palette) => LayoutBuilder(
    builder: (context, constraints) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 5,
          children: [
            Text('STRUCTURE', style: StudioTypography.overline(palette)),
            _tools(palette, constraints.maxWidth),
          ],
        ),
        const SizedBox(height: 16),
        if (_list)
          for (final (index, block) in _draft.blocks.indexed)
            Padding(
              key: GlobalObjectKey(block),
              padding: const EdgeInsets.only(bottom: 6),
              child: _blockTile(palette, block, index, vertical: true),
            )
        else
          Scrollbar(
            controller: _timeline,
            child: SingleChildScrollView(
              controller: _timeline,
              padding: const EdgeInsets.only(bottom: 8),
              scrollDirection: Axis.horizontal,
              child: Row(
                spacing: 6,
                children: [
                  for (final (index, block) in _draft.blocks.indexed)
                    SizedBox(
                      width: _blockWidth(block, _zoom),
                      child: _blockTile(palette, block, index, vertical: false),
                    ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 8),
        _dropZone(palette),
        const SizedBox(height: 14),
        _inspector(palette),
        const SizedBox(height: 20),
        Row(
          children: [
            Text('SECTIONS', style: StudioTypography.overline(palette)),
            const Spacer(),
            DropdownButton<int>(
              value: _barsPerSquare,
              underline: const SizedBox.shrink(),
              isDense: true,
              borderRadius: BorderRadius.circular(8),
              items: [
                for (final value in [2, 4, 8])
                  DropdownMenuItem(
                    value: value,
                    child: Text('$value bars / square'),
                  ),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _barsPerSquare = value);
              },
            ),
          ],
        ),
        const SizedBox(height: 10),
        _sectionCards(palette, constraints.maxWidth),
      ],
    ),
  );

  static double _blockWidth(StructureBlock block, double zoom) =>
      math.max(58.0, (105 + math.min(12, block.measures.length) * 12) * zoom);

  Widget _tools(StudioPalette palette, double width) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (!_list) ...[
        _icon(
          'Zoom out structure',
          Icons.remove_rounded,
          _zoom > .4 ? () => _setZoom(_zoom - .1) : null,
        ),
        Text(
          '${(_zoom * 100).round()}%',
          style: StudioTypography.figure(palette, size: 12),
        ),
        _icon(
          'Zoom in structure',
          Icons.add_rounded,
          _zoom < 2 ? () => _setZoom(_zoom + .1) : null,
        ),
      ],
      _icon(
        'Snap boundary adjustments to squares',
        Icons.align_horizontal_center_rounded,
        () => setState(() => _snap = !_snap),
        selected: _snap,
      ),
      if (!_list)
        _icon('Fit structure in view', Icons.fit_screen_outlined, () {
          final count = _draft.blocks.length;
          final total = _draft.blocks.fold(
            0.0,
            (sum, block) => sum + _blockWidth(block, 1),
          );
          _setZoom((width - 6 * (count - 1)) / total);
        }),
    ],
  );

  void _setZoom(double value) {
    setState(() => _zoom = value.clamp(.4, 2.0));
    _revealSelected();
  }

  Widget _icon(
    String label,
    IconData icon,
    VoidCallback? onPressed, {
    bool? selected,
  }) => IconButton(
    tooltip: label,
    onPressed: onPressed,
    isSelected: selected,
    icon: Icon(icon, size: 18),
    style: IconButton.styleFrom(
      visualDensity: VisualDensity.compact,
      backgroundColor: selected == true ? context.studio.selectedOverlay : null,
    ),
  );

  Widget _blockTile(
    StudioPalette palette,
    StructureBlock block,
    int index, {
    required bool vertical,
  }) => Builder(
    builder: (targetContext) => DragTarget<Object>(
      onWillAcceptWithDetails: (details) => details.data != block,
      onAcceptWithDetails: (details) {
        final box = targetContext.findRenderObject()! as RenderBox;
        final point = box.globalToLocal(details.offset);
        final after = vertical
            ? point.dy > box.size.height / 2
            : point.dx > box.size.width / 2;
        _drop(details.data, index + (after ? 1 : 0));
      },
      builder: (context, candidates, _) {
        final active = identical(block, _selected);
        return Semantics(
          selected: active,
          child: Material(
            color: active || candidates.isNotEmpty
                ? palette.surfaceInteractive
                : palette.surfaceElevated,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
              side: BorderSide(
                color: active || candidates.isNotEmpty
                    ? palette.textPrimary
                    : palette.borderStrong,
                width: active ? 1.5 : 1,
              ),
            ),
            child: SizedBox(
              height: vertical ? 44 : 60,
              child: Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: () => setState(() => _selected = block),
                      child: Padding(
                        padding: const EdgeInsets.only(left: 9),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              block.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              _barLabel(block.measures.length),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: palette.textSecondary,
                                fontSize: 10,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  _handle(block, block.label),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );

  Widget _dropZone(StudioPalette palette) => DragTarget<Object>(
    onAcceptWithDetails: (details) => _drop(details.data, _draft.blocks.length),
    builder: (context, candidates, _) => CustomPaint(
      foregroundPainter: _DropBorder(
        candidates.isEmpty ? palette.borderStrong : palette.textPrimary,
      ),
      child: TextButton.icon(
        onPressed: () => _addPart(null, _draft.blocks.length),
        icon: const Icon(Icons.add_rounded, size: 15),
        label: const Text('Drop parts here or add a part'),
        style: TextButton.styleFrom(
          backgroundColor: candidates.isEmpty
              ? null
              : palette.surfaceInteractive,
          foregroundColor: palette.textSecondary,
          minimumSize: const Size(0, 46),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
      ),
    ),
  );

  Widget _inspector(StudioPalette palette) {
    final block = _selected;
    final index = _draft.blocks.indexOf(block);
    final step = _snap ? _barsPerSquare : 1;
    final meters = block.measures
        .map((measure) => measure.timeSignature.label)
        .toSet();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: palette.canvas,
        border: Border.all(color: palette.border),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 4,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 4),
            child: Text(
              '${block.label}  ·  ${_barLabel(block.measures.length)}  ·  ${meters.length == 1 ? meters.single : 'Mixed meter'}',
              key: const ValueKey('structure-inspector'),
              style: StudioTypography.figure(palette, size: 12),
            ),
          ),
          _icon(
            'Rename selected part',
            Icons.edit_outlined,
            () => _rename(block),
          ),
          _icon(
            'Move selected part earlier',
            Icons.arrow_back_rounded,
            index > 0 ? () => _move(block, index - 1, reveal: true) : null,
          ),
          _icon(
            'Move selected part later',
            Icons.arrow_forward_rounded,
            index + 1 < _draft.blocks.length
                ? () => _move(block, index + 2, reveal: true)
                : null,
          ),
          _icon(
            'Transfer bars out',
            Icons.remove_rounded,
            _draft.transferCapacity(block, grow: false) >= step
                ? () =>
                      setState(() => _draft.transfer(block, step, grow: false))
                : null,
          ),
          _icon(
            'Transfer bars in',
            Icons.add_rounded,
            _draft.transferCapacity(block, grow: true) >= step
                ? () => setState(() => _draft.transfer(block, step, grow: true))
                : null,
          ),
          if (_draft.canRemove(block))
            _icon('Remove section', Icons.delete_outline_rounded, () {
              setState(() {
                _draft.remove(block);
                _selected =
                    _draft.blocks[math.min(index, _draft.blocks.length - 1)];
              });
            }),
        ],
      ),
    );
  }

  Widget _sectionCards(StudioPalette palette, double width) {
    final timeline = [
      for (final block in _draft.blocks)
        for (var i = 0; i < block.measures.length; i++) block,
    ];
    final groups = (timeline.length / _barsPerSquare).ceil();
    // Use a lazy horizontal rail so large charts can still open the dialog
    // without building a separate card for every square on the first frame.
    return SizedBox(
      height: 86,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: groups,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (context, group) {
          final start = group * _barsPerSquare;
          final end = math.min(start + _barsPerSquare, timeline.length);
          final parts = timeline.getRange(start, end).toSet();
          return SizedBox(
            width: width >= 700 ? (width - 12) / 2 : math.min(width, 320),
            child: OutlinedButton(
              onPressed: () {
                setState(() => _selected = parts.first);
                _revealSelected();
              },
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.all(10),
                foregroundColor: palette.textPrimary,
                backgroundColor: palette.canvasRaised,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.bar_chart_rounded, size: 16),
                      const SizedBox(width: 7),
                      Text(
                        group < 26
                            ? String.fromCharCode(65 + group)
                            : '${group + 1}',
                      ),
                      const SizedBox(width: 12),
                      Text(
                        _barLabel(end - start),
                        style: TextStyle(color: palette.textSecondary),
                      ),
                      const Spacer(),
                      const Icon(Icons.chevron_right_rounded, size: 17),
                    ],
                  ),
                  const SizedBox(height: 9),
                  Row(
                    spacing: 4,
                    children: [
                      for (final part in parts)
                        Expanded(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: palette.surfaceElevated,
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: Text(
                                part.label,
                                textAlign: TextAlign.center,
                                style: const TextStyle(fontSize: 11),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

String _barLabel(int count) => count == 1 ? '1 bar' : '$count bars';

class _DropBorder extends CustomPainter {
  const _DropBorder(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final border = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(.5),
          const Radius.circular(8),
        ),
      );
    final ink = Paint()
      ..color = color
      ..style = PaintingStyle.stroke;
    for (final edge in border.computeMetrics()) {
      for (var start = 0.0; start < edge.length; start += 9) {
        canvas.drawPath(
          edge.extractPath(start, math.min(start + 5, edge.length)),
          ink,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_DropBorder oldDelegate) => color != oldDelegate.color;
}

class _PartForm extends StatefulWidget {
  const _PartForm({
    required this.name,
    required this.meter,
    required this.barsPerSquare,
    this.rename = false,
  });

  final String name;
  final TimeSignature meter;
  final int barsPerSquare;
  final bool rename;

  @override
  State<_PartForm> createState() => _PartFormState();
}

class _PartFormState extends State<_PartForm> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.name);
  late final _count = TextEditingController(text: '${widget.barsPerSquare}');
  late TimeSignature _meter = widget.meter;
  bool _squares = false;

  int get _bars =>
      (int.tryParse(_count.text) ?? 0) * (_squares ? widget.barsPerSquare : 1);

  @override
  void dispose() {
    _name.dispose();
    _count.dispose();
    super.dispose();
  }

  void _submit() {
    if (_form.currentState!.validate()) {
      Navigator.pop(context, (
        name: _name.text.trim(),
        bars: _bars,
        meter: _meter,
      ));
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.rename ? 'Rename part' : 'Add part'),
    scrollable: true,
    content: SizedBox(
      width: 340,
      child: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SectionNameAutocompleteField(
              controller: _name,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Part name',
                hintText: 'e.g. Verse, Chorus, Bridge',
              ),
              validator: (value) =>
                  !widget.rename && (value == null || value.trim().isEmpty)
                  ? 'Enter a part name'
                  : null,
              onFieldSubmitted: (_) => _submit(),
            ),
            if (!widget.rename) ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _count,
                      onChanged: (_) => setState(() {}),
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(3),
                      ],
                      decoration: const InputDecoration(labelText: 'Length'),
                      validator: (_) =>
                          _bars < 1 || _bars > 256 ? 'Use 1–256 bars' : null,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<bool>(
                      initialValue: _squares,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Unit'),
                      items: const [
                        DropdownMenuItem(value: false, child: Text('Bars')),
                        DropdownMenuItem(value: true, child: Text('Squares')),
                      ],
                      onChanged: (value) {
                        if (value == null || value == _squares) return;
                        final bars = _bars;
                        setState(() {
                          _squares = value;
                          if (bars > 0) {
                            _count.text = value
                                ? '${(bars / widget.barsPerSquare).ceil()}'
                                : '$bars';
                          }
                        });
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  '${_barLabel(_bars)} · ${_barLabel(widget.barsPerSquare)} per square',
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<TimeSignature>(
                initialValue: _meter,
                decoration: const InputDecoration(labelText: 'Time signature'),
                items: [
                  for (final meter in {...TimeSignature.presets, widget.meter})
                    DropdownMenuItem(value: meter, child: Text(meter.label)),
                ],
                onChanged: (meter) {
                  if (meter != null) setState(() => _meter = meter);
                },
              ),
            ],
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: _submit,
        child: Text(widget.rename ? 'Save' : 'Add'),
      ),
    ],
  );
}
