import '../../../../core/utilities/edit_drag_devices.dart';
import '../../../../core/utilities/studio_commands.dart';

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../core/widgets/attached_popup_menu.dart';
import '../../domain/entities/note.dart';
import '../../domain/entities/pattern.dart';
import '../controllers/editor_state.dart';
import '../controllers/sticking_assignment.dart';
import '../painters/staff_painter.dart';

const stickingScoreScale = .8;

Future<Map<NoteSelection, StickingHand?>?> showStickingAssignmentDialog(
  BuildContext context,
  EditorState state,
) {
  final selection = StickingAssignment(
    state,
    measureId: state.selectedMeasureId,
  );
  if (selection.targets.isEmpty) return Future.value(null);
  return showDialog<Map<NoteSelection, StickingHand?>>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: .54),
    builder: (_) =>
        StickingAssignmentDialog(state: state, assignment: selection),
  );
}

enum _Mode { alternate, right, left, custom }

class StickingAssignmentDialog extends StatefulWidget {
  const StickingAssignmentDialog({
    super.key,
    required this.state,
    required this.assignment,
  });
  final EditorState state;
  final StickingAssignment assignment;
  @override
  State<StickingAssignmentDialog> createState() =>
      _StickingAssignmentDialogState();
}

class _StickingAssignmentDialogState extends State<StickingAssignmentDialog> {
  late Map<NoteSelection, StickingHand?> _draft;
  late DrumPattern _score;
  final Set<NoteSelection> _selected = {};
  NoteSelection? _anchor;
  NoteSelection? _focusedNote;
  final _pattern = TextEditingController(text: 'RL');
  _Mode _mode = _Mode.alternate;
  StickingHand _start = StickingHand.right;
  bool _reverse = false;
  StudioPalette get p => Theme.of(context).extension<StudioPalette>()!;
  int get count => _selected.length;
  @override
  void initState() {
    super.initState();
    _draft = widget.assignment.current;
    if (_draft.values.any((v) => v != null)) {
      _mode = _Mode.custom;
    }
    final first = widget.assignment.targets.first.measureIndex;
    final last = widget.assignment.targets.last.measureIndex;
    // Keep full measure context and shared engraving. Sticking badges are a
    // separate draft overlay, so changing hands never reruns rhythmic analysis.
    _score = widget.state.pattern.copyWith(
      measures: [
        for (final m in widget.state.pattern.measures.sublist(first, last + 1))
          m.copyWith(
            notes: [for (final n in m.notes) n.copyWith(clearSticking: true)],
          ),
      ],
      tempoRegions: [],
      variations: [],
      clearActiveVariationId: true,
    );
  }

  @override
  void dispose() {
    _pattern.dispose();
    super.dispose();
  }

  void _generate() {
    final hands = switch (_mode) {
      _Mode.right => [StickingHand.right],
      _Mode.left => [StickingHand.left],
      _ =>
        _pattern.text
            .toUpperCase()
            .split('')
            .where((c) => c == 'R' || c == 'L')
            .map((c) => c == 'R' ? StickingHand.right : StickingHand.left)
            .toList(),
    };
    if (hands.isNotEmpty) {
      _draft.addAll(
        widget.assignment.repeating(
          hands,
          reverse: _reverse,
          selected: _selected,
        ),
      );
    }
  }

  void _preset(String text) {
    setState(() {
      _pattern.text = text;
      _start = text.startsWith('R') ? StickingHand.right : StickingHand.left;
      _mode = _Mode.alternate;
      _generate();
    });
  }

  void _starting(StickingHand hand) {
    setState(() {
      _start = hand;
      _mode = _Mode.alternate;
      final text = _pattern.text.toUpperCase();
      if (text.isNotEmpty && (text[0] == 'R') != (hand == StickingHand.right)) {
        _pattern.text = text.split('').map((c) => c == 'R' ? 'L' : 'R').join();
      }
      _generate();
    });
  }

  void _select(NoteSelection ref) {
    setState(() {
      _focusedNote = null;
      final keys = HardwareKeyboard.instance;
      final additive = StudioCommands.primaryModifierPressed(keys);
      if (keys.isShiftPressed && _anchor != null) {
        final refs = widget.assignment.targets.map((t) => t.ref).toList();
        final a = refs.indexOf(_anchor!);
        final b = refs.indexOf(ref);
        if (!additive) _selected.clear();
        _selected.addAll(refs.sublist(math.min(a, b), math.max(a, b) + 1));
      } else {
        if (!additive) _selected.clear();
        if (additive && _selected.contains(ref)) {
          _selected.remove(ref);
        } else {
          _selected.add(ref);
        }
        _anchor = ref;
      }
    });
  }

  void _boxSelect(Set<NoteSelection> refs) => setState(() {
    if (refs.isEmpty) {
      _selected.clear();
      _focusedNote = null;
      _anchor = null;
      return;
    }
    _focusedNote = null;
    if (!StudioCommands.primaryModifierPressed(HardwareKeyboard.instance) &&
        !HardwareKeyboard.instance.isShiftPressed) {
      _selected.clear();
    }
    _selected.addAll(refs);
    if (refs.isNotEmpty) _anchor = refs.first;
  });

  void _editNote(NoteSelection ref) {
    final target = widget.assignment.targets.firstWhere((t) => t.ref == ref);
    final pedal = StickingAssignment.pedalMark(target.note.instrumentId);
    setState(() {
      _mode = _Mode.custom;
      _focusedNote = ref;
      _draft[ref] =
          pedal ??
          switch (_draft[ref]) {
            StickingHand.right => StickingHand.left,
            StickingHand.left => StickingHand.right,
            _ => StickingHand.right,
          };
    });
  }

  void _clearNote(NoteSelection ref) {
    setState(() {
      _mode = _Mode.custom;
      _focusedNote = ref;
      _draft[ref] = null;
    });
  }

  void _clear(bool all) => setState(() {
    _mode = _Mode.custom;
    for (final ref in all ? _draft.keys : _selected) {
      _draft[ref] = null;
    }
  });

  Widget _label(String text) => Text(
    text,
    style: TextStyle(
      fontFamily: 'Inter',
      fontSize: 10,
      letterSpacing: .8,
      color: p.textSecondary,
    ),
  );
  Widget _rule() =>
      Divider(height: 1, color: p.borderStrong.withValues(alpha: .6));
  Widget _button(
    String label,
    VoidCallback action, {
    bool selected = false,
    Key? key,
  }) => OutlinedButton(
    key: key,
    onPressed: action,
    style: OutlinedButton.styleFrom(
      minimumSize: const Size(0, 32),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      backgroundColor: selected ? p.textPrimary : p.canvas,
      foregroundColor: selected ? p.canvas : p.textPrimary,
      side: BorderSide(color: selected ? p.textPrimary : p.borderStrong),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
      textStyle: const TextStyle(
        fontFamily: 'Inter',
        fontSize: 11,
        fontWeight: FontWeight.w500,
      ),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    ),
    child: Text(label),
  );
  @override
  Widget build(BuildContext context) {
    final viewport = MediaQuery.sizeOf(context);
    return Dialog(
      backgroundColor: p.canvas,
      surfaceTintColor: Colors.transparent,
      elevation: 24,
      insetPadding: const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: p.textSecondary.withValues(alpha: .7)),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 1100,
          maxHeight: math.max(100, viewport.height - 48),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 20, 20, 17),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CustomPaint(
                    size: const Size(32, 36),
                    painter: _SticksIcon(p.textPrimary),
                  ),
                  const SizedBox(width: 20),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'STICKING',
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                            letterSpacing: 1.6,
                            color: p.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 7),
                        Text(
                          'Assign hands to selected notes',
                          style: TextStyle(
                            fontSize: 12,
                            color: p.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close sticking',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded, size: 20),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(
                      width: 24,
                      height: 24,
                    ),
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _rule(),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      child: Wrap(
                        spacing: 20,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Icon(
                            Icons.diamond_outlined,
                            size: 14,
                            color: p.textSecondary,
                          ),
                          _label(
                            'MEASURE ${widget.assignment.targets.first.measureIndex + 1}',
                          ),
                          Container(
                            width: 1,
                            height: 16,
                            color: p.borderStrong,
                          ),
                          _label(
                            '$count ${count == 1 ? 'NOTE' : 'NOTES'} SELECTED',
                          ),
                        ],
                      ),
                    ),
                    _rule(),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _button(
                            'Select all',
                            () => setState(() => _selected.addAll(_draft.keys)),
                          ),
                          _button(
                            'Deselect',
                            () => setState(() {
                              _selected.clear();
                              _anchor = null;
                            }),
                          ),
                          AttachedPopupMenuButton<String>(
                            tooltip: 'Select instrument',
                            onSelected: (id) => setState(() {
                              _selected.clear();
                              _selected.addAll(
                                widget.assignment.targets
                                    .where((t) => t.note.instrumentId == id)
                                    .map((t) => t.ref),
                              );
                            }),
                            itemBuilder: (_) => [
                              for (final id
                                  in widget.assignment.targets
                                      .map((t) => t.note.instrumentId)
                                      .toSet())
                                PopupMenuItem(
                                  value: id,
                                  child: Text(
                                    widget.assignment.targets
                                        .firstWhere(
                                          (t) => t.note.instrumentId == id,
                                        )
                                        .instrumentName,
                                  ),
                                ),
                            ],
                            child: Container(
                              height: 32,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                              ),
                              decoration: BoxDecoration(
                                border: Border.all(color: p.borderStrong),
                                borderRadius: BorderRadius.circular(7),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    'Select instrument',
                                    style: TextStyle(fontSize: 11),
                                  ),
                                  SizedBox(width: 8),
                                  Icon(
                                    Icons.keyboard_arrow_down_rounded,
                                    size: 15,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          _button('Clear selected', () => _clear(false)),
                          _button('Clear all', () => _clear(true)),
                          const Tooltip(
                            message: 'Select notes on the staff or with a drag to apply patterns. Click a letter cell to toggle R/L; right-click it to clear. K = kick, F = hi-hat pedal. Changes stay in this draft until Apply.',
                            child: Padding(
                              padding: EdgeInsets.all(7),
                              child: Icon(Icons.info_outline_rounded, size: 17),
                            ),
                          ),
                        ],
                      ),
                    ),
                    _StickingScore(
                      key: const ValueKey('sticking-edit-score'),
                      score: _score,
                      state: widget.state,
                      assignment: widget.assignment,
                      draft: _draft,
                      selected: _selected,
                      focusedNote: _focusedNote,
                      onSelect: _select,
                      onBoxSelect: _boxSelect,
                      onCycle: _editNote,
                      onClearNote: _clearNote,
                      factor: stickingScoreScale,
                    ),
                    const SizedBox(height: 12),
                    LayoutBuilder(
                      builder: (context, c) => Wrap(
                        spacing: 5,
                        runSpacing: 6,
                        children: [
                          for (final entry in [
                            (_Mode.alternate, 'ALTERNATE'),
                            (_Mode.right, 'ALL RIGHT'),
                            (_Mode.left, 'ALL LEFT'),
                            (_Mode.custom, 'CUSTOM'),
                          ])
                            SizedBox(
                              width: c.maxWidth >= 480
                                  ? (c.maxWidth - 15) / 4
                                  : (c.maxWidth - 5) / 2,
                              child: _button(
                                entry.$2,
                                () => setState(() {
                                  _mode = entry.$1;
                                  if (_mode == _Mode.right) {
                                    _start = StickingHand.right;
                                  }
                                  if (_mode == _Mode.left) {
                                    _start = StickingHand.left;
                                  }
                                  if (_mode == _Mode.alternate &&
                                      _pattern.text.isNotEmpty) {
                                    _start = _pattern.text.startsWith('R')
                                        ? StickingHand.right
                                        : StickingHand.left;
                                  }
                                  if (_mode != _Mode.custom) _generate();
                                }),
                                selected: _mode == entry.$1,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    Wrap(
                      spacing: 22,
                      runSpacing: 16,
                      crossAxisAlignment: WrapCrossAlignment.start,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _label('STARTING HAND'),
                            const SizedBox(height: 8),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _button(
                                  'R',
                                  () => _starting(StickingHand.right),
                                  key: const ValueKey('sticking-start-right'),
                                  selected: _start == StickingHand.right,
                                ),
                                const SizedBox(width: 5),
                                _button(
                                  'L',
                                  () => _starting(StickingHand.left),
                                  key: const ValueKey('sticking-start-left'),
                                  selected: _start == StickingHand.left,
                                ),
                              ],
                            ),
                          ],
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _label('PATTERN'),
                            const SizedBox(height: 8),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                for (final text in ['RL', 'RRL', 'LRL']) ...[
                                  _button(
                                    text.split('').join(' '),
                                    () => _preset(text),
                                    selected:
                                        _mode == _Mode.alternate &&
                                        _pattern.text == text,
                                  ),
                                  const SizedBox(width: 5),
                                ],
                                SizedBox(
                                  width: 58,
                                  height: 32,
                                  child: TextField(
                                    key: const ValueKey('sticking-pattern'),
                                    controller: _pattern,
                                    textCapitalization:
                                        TextCapitalization.characters,
                                    inputFormatters: [
                                      FilteringTextInputFormatter.allow(
                                        RegExp('[RrLl]'),
                                      ),
                                      TextInputFormatter.withFunction(
                                        (oldValue, newValue) =>
                                            newValue.copyWith(
                                              text: newValue.text.toUpperCase(),
                                            ),
                                      ),
                                      LengthLimitingTextInputFormatter(32),
                                    ],
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: p.textPrimary,
                                    ),
                                    decoration: const InputDecoration(
                                      hintText: 'R/L',
                                      isDense: true,
                                      contentPadding: EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 9,
                                      ),
                                      counterText: '',
                                    ),
                                    onChanged: (text) => setState(() {
                                      _mode = _Mode.alternate;
                                      if (text.isNotEmpty) {
                                        _start = text[0].toUpperCase() == 'R'
                                            ? StickingHand.right
                                            : StickingHand.left;
                                      }
                                    }),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            _button(
                              'Apply pattern',
                              () => setState(() {
                                _mode = _Mode.alternate;
                                _generate();
                              }),
                            ),
                          ],
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _label('DIRECTION'),
                            const SizedBox(height: 8),
                            AttachedPopupMenuButton<bool>(
                              tooltip: 'Sticking direction',
                              onSelected: (v) => setState(() {
                                _reverse = v;
                                if (_mode != _Mode.custom) _generate();
                              }),
                              itemBuilder: (_) => [
                                CheckedPopupMenuItem(
                                  value: false,
                                  checked: !_reverse,
                                  child: const Text('→ Right'),
                                ),
                                CheckedPopupMenuItem(
                                  value: true,
                                  checked: _reverse,
                                  child: const Text('← Left'),
                                ),
                              ],
                              child: Container(
                                width: 116,
                                height: 32,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                ),
                                decoration: BoxDecoration(
                                  border: Border.all(color: p.borderStrong),
                                  borderRadius: BorderRadius.circular(7),
                                ),
                                child: Row(
                                  children: [
                                    Text(
                                      _reverse ? '← Left' : '→ Right',
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                    const Spacer(),
                                    const Icon(
                                      Icons.keyboard_arrow_down_rounded,
                                      size: 15,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _rule(),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 12, 28, 22),
              child: Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 16,
                runSpacing: 8,
                children: [
                  SizedBox(
                    height: 36,
                    child: _button('Cancel', () => Navigator.pop(context)),
                  ),
                  SizedBox(
                    height: 36,
                    child: FilledButton(
                      onPressed: () => Navigator.pop(
                        context,
                        Map<NoteSelection, StickingHand?>.of(_draft),
                      ),
                      style: FilledButton.styleFrom(
                        backgroundColor: p.textPrimary,
                        foregroundColor: p.canvas,
                        minimumSize: const Size(142, 36),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(7),
                        ),
                        textStyle: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      child: const Text('Apply changes'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StickingScore extends StatefulWidget {
  const _StickingScore({
    super.key,
    required this.score,
    required this.state,
    required this.assignment,
    required this.draft,
    required this.factor,
    required this.selected,
    required this.focusedNote,
    required this.onSelect,
    required this.onBoxSelect,
    this.onCycle,
    this.onClearNote,
  });
  final DrumPattern score;
  final EditorState state;
  final StickingAssignment assignment;
  final Map<NoteSelection, StickingHand?> draft;
  final double factor;
  final Set<NoteSelection> selected;
  final NoteSelection? focusedNote;
  final ValueChanged<NoteSelection> onSelect;
  final ValueChanged<Set<NoteSelection>> onBoxSelect;
  final ValueChanged<NoteSelection>? onCycle;
  final ValueChanged<NoteSelection>? onClearNote;
  @override
  State<_StickingScore> createState() => _StickingScoreState();
}

class _StickingScoreState extends State<_StickingScore> {
  final _scroll = ScrollController();
  Offset? _dragStart;
  Rect? _dragRect;
  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) =>
        _buildStrip(context, constraints.maxWidth),
  );

  Widget _buildStrip(BuildContext context, double availableWidth) {
    final p = Theme.of(context).extension<StudioPalette>()!;
    StaffPainter makePainter({double? barWidth}) => StaffPainter(
      pattern: widget.score,
      singleMeasureWidth: barWidth,
      devicePixelRatio: MediaQuery.devicePixelRatioOf(context) * widget.factor,
      tieContext: widget.state.pattern,
      palette: p,
      voicing: widget.state.voicing,
      showHeaderAnnotations: false,
      showTempoMarks: false,
      showTempoAtStart: false,
      measureNumberOffset: widget.assignment.targets.first.measureIndex,
      selection: widget.focusedNote,
      // Keep the painter's previous selection immutable so shouldRepaint can
      // detect mutations made by the dialog's selection set.
      selectedNotes: Set<NoteSelection>.unmodifiable(widget.selected),
    );
    var painter = makePainter();
    if (widget.score.measureCount == 1 &&
        painter.width * widget.factor < availableWidth) {
      painter = makePainter(
        barWidth: availableWidth / (widget.factor * StaffPainter.scale) - 72,
      );
    }
    final scale = widget.factor;
    final pictureHeight = painter.renderedHeight * scale;
    final rows = <String, int>{};
    final anchors =
        <({StickingTarget target, Offset center, int row, int index})>[];
    var maxRows = 1;
    final centers = painter.noteCentersFor(widget.draft.keys.toSet());
    for (final (index, t) in widget.assignment.targets.indexed) {
      final center = centers[t.ref];
      if (center == null) continue;
      final key = t.position.toString();
      final row = rows[key] ?? 0;
      rows[key] = row + 1;
      maxRows = math.max(maxRows, row + 1);
      anchors.add((target: t, center: center * scale, row: row, index: index));
    }
    return SizedBox(
      height: pictureHeight + maxRows * 27 + 8,
      child: Scrollbar(
        controller: _scroll,
        thumbVisibility: true,
        child: SingleChildScrollView(
          controller: _scroll,
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: painter.width * scale,
            height: pictureHeight + maxRows * 27 + 8,
            child: Stack(
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  dragStartBehavior: DragStartBehavior.down,
                  onTapUp: (d) {
                    final ref = painter.noteAt(d.localPosition / scale);
                    if (ref != null && widget.draft.containsKey(ref)) {
                      widget.onSelect(ref);
                    } else {
                      widget.onBoxSelect({});
                    }
                  },
                  supportedDevices: editDragDevices,
                  onPanStart: (d) => setState(() {
                    _dragStart = d.localPosition;
                    _dragRect = Rect.fromPoints(
                      d.localPosition,
                      d.localPosition,
                    );
                  }),
                  onPanUpdate: (d) => setState(
                    () => _dragRect = Rect.fromPoints(
                      _dragStart!,
                      d.localPosition,
                    ),
                  ),
                  onPanEnd: (_) {
                    final rect = _dragRect;
                    if (rect != null) {
                      widget.onBoxSelect({
                        for (final e in centers.entries)
                          if (rect.contains(e.value * scale)) e.key,
                      });
                    }
                    setState(() {
                      _dragStart = null;
                      _dragRect = null;
                    });
                  },
                  onPanCancel: () => setState(() {
                    _dragStart = null;
                    _dragRect = null;
                  }),
                  child: RepaintBoundary(
                    child: CustomPaint(
                      size: Size(painter.width * scale, pictureHeight),
                      painter: _MiniStaff(painter, scale),
                    ),
                  ),
                ),
                if (_dragRect != null)
                  Positioned.fromRect(
                    rect: _dragRect!,
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: p.textPrimary.withValues(alpha: .12),
                          border: Border.all(color: p.textSecondary),
                        ),
                      ),
                    ),
                  ),
                for (final a in anchors)
                  Positioned(
                    left: a.center.dx - 10,
                    top: a.center.dy - 10,
                    width: 20,
                    height: 20,
                    child: Semantics(
                      label: '${a.target.instrumentName}, note ${a.index + 1}',
                      button: true,
                      selected:
                          widget.selected.contains(a.target.ref) ||
                          widget.focusedNote == a.target.ref,
                      onTap: () => widget.onSelect(a.target.ref),
                      child: const SizedBox.expand(),
                    ),
                  ),
                for (final a in anchors)
                  Positioned(
                    left: a.center.dx - 13,
                    top: pictureHeight + a.row * 27,
                    width: 26,
                    height: 23,
                    child: Tooltip(
                      message:
                          '${a.target.instrumentName} · note ${a.index + 1} · Left click: ${StickingAssignment.pedalMark(a.target.note.instrumentId)?.label ?? 'R / L'} · right click: clear',
                      child: GestureDetector(
                        onSecondaryTap: widget.onClearNote == null
                            ? null
                            : () => widget.onClearNote!(a.target.ref),
                        child: OutlinedButton(
                          key: widget.onCycle == null
                              ? null
                              : ValueKey(
                                  'sticking-note-${a.target.ref.measureId}-${a.target.ref.noteId}',
                                ),
                          onPressed: widget.onCycle == null
                              ? null
                              : () => widget.onCycle!(a.target.ref),
                          style: OutlinedButton.styleFrom(
                            padding: EdgeInsets.zero,
                            minimumSize: Size.zero,
                            foregroundColor: p.textPrimary,
                            disabledForegroundColor: p.textPrimary,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            side: BorderSide(
                              color:
                                  widget.selected.contains(a.target.ref) ||
                                      widget.focusedNote == a.target.ref
                                  ? p.textPrimary
                                  : p.borderStrong,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(5),
                            ),
                            textStyle: const TextStyle(fontSize: 11),
                          ),
                          child: Text(widget.draft[a.target.ref]?.label ?? '–'),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MiniStaff extends CustomPainter {
  const _MiniStaff(this.staff, this.factor);
  final StaffPainter staff;
  final double factor;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(factor);
    staff.paint(canvas, Size(staff.width, staff.renderedHeight));
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _MiniStaff old) =>
      factor != old.factor || staff.shouldRepaint(old.staff);
}

class _SticksIcon extends CustomPainter {
  const _SticksIcon(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final ink = Paint()
      ..color = color
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(3, 3), const Offset(29, 32), ink);
    canvas.drawLine(const Offset(29, 3), const Offset(3, 32), ink);
    canvas.drawCircle(const Offset(3, 3), 1.7, ink);
    canvas.drawCircle(const Offset(29, 3), 1.7, ink);
  }

  @override
  bool shouldRepaint(covariant _SticksIcon old) => color != old.color;
}
