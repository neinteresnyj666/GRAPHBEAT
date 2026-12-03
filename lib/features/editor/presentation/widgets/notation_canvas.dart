import '../../../../core/utilities/edit_drag_devices.dart';

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../controllers/editor_controller.dart';
import '../../../../core/utilities/studio_commands.dart';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_typography.dart';
import '../../domain/entities/instrument.dart';
import '../../domain/entities/note.dart';
import '../../domain/entities/pattern.dart';
import '../controllers/editor_state.dart';
import '../layout/notation_geometry.dart';
import '../painters/notation_painter.dart';
import '../../../playback/presentation/playback_controller.dart';
import 'sticking_pattern_menu.dart';

/// Interactive canvas for the notation surface.
///
/// The widget owns only transient pointer/hover state. Selection and all
/// musical mutations are reported upward to the editor controller.
class NotationCanvas extends ConsumerStatefulWidget {
  const NotationCanvas({
    super.key,
    required this.geometry,
    required this.pattern,
    required this.selectedMeasureId,
    required this.selection,
    required this.selectedNotes,
    required this.selectionOrigin,
    required this.selectionRange,
    required this.loopRange,
    required this.insertionCursorTick,
    this.stickingMode = false,
    required this.onMeasureTap,
    required this.onCellTap,
    required this.onCellContext,
    required this.onMeasureContext,
    this.onHoverInstrumentChanged,
    this.onKeyboardCellChanged,
    this.onRulerContext,
    this.rulerOnly = false,
  });

  final NotationGeometry geometry;
  final DrumPattern pattern;
  final String selectedMeasureId;
  final NoteSelection? selection;
  final Set<NoteSelection> selectedNotes;
  final SelectionOrigin? selectionOrigin;
  final TimelineRangeSelection? selectionRange;
  final TimelineRangeSelection? loopRange;
  final int? insertionCursorTick;
  final bool stickingMode;
  final ValueChanged<String> onMeasureTap;
  final ValueChanged<NotationCell> onCellTap;
  final void Function(NotationCell cell, Offset globalPosition) onCellContext;
  final void Function(String measureId, Offset globalPosition) onMeasureContext;
  final ValueChanged<String?>? onHoverInstrumentChanged;
  final ValueChanged<Rect>? onKeyboardCellChanged;
  final void Function(TimelineRangeSelection area, Offset globalPosition)?
  onRulerContext;
  final bool rulerOnly;

  @override
  ConsumerState<NotationCanvas> createState() => _NotationCanvasState();
}

class _NotationCanvasState extends ConsumerState<NotationCanvas> {
  final FocusNode _keyboardFocusNode = FocusNode(debugLabel: 'step-sequencer');
  NotationCell? _hoveredCell;
  int? _hoveredRulerTick;
  _GraceHitTarget? _selectedGraceHit;
  _GraceHitTarget? _draggedGraceHit;
  String? _previewedGraceDragCellKey;
  String? _draggedMeasureId;
  String? _measureDropTargetId;
  String? _draggedNoteId;
  String? _previewedDragCellKey;
  NoteArticulation _draggedNoteArticulation = NoteArticulation.normal;
  int _draggedNoteVelocity = 96;
  EditorController? _noteMoveController;
  Offset? _selectionStart;
  Offset? _selectionCurrent;
  bool _rulerSelection = false;
  NotationCell? _lastTappedCell;
  DateTime? _lastCellTapTime;
  (int, int, int)? _keyboardCursor;

  NotationCell? _keyboardCell(int barIndex, int row, int step) {
    final geometry = widget.geometry;
    if (geometry.measures.isEmpty || geometry.instruments.isEmpty) return null;
    final index = barIndex.clamp(0, geometry.measures.length - 1);
    final instrument = row.clamp(0, geometry.instruments.length - 1);
    final bar = geometry.measures[index];
    final points = geometry.pointsForRow(bar, instrument);
    final tick = points[step.clamp(0, points.length - 1)].approximateTicks;
    return geometry.cellAt(
      Offset(bar.centerXForTick(tick), geometry.rowCenter(instrument)),
    );
  }

  NotationCell? get _activeKeyboardCell {
    final cursor = _keyboardCursor;
    return cursor == null
        ? null
        : _keyboardCell(cursor.$1, cursor.$2, cursor.$3);
  }

  void _setKeyboardCell(NotationCell cell) {
    setState(
      () => _keyboardCursor = (
        cell.measureIndex,
        cell.rowIndex,
        widget.geometry
            .pointsForRow(
              widget.geometry.measures[cell.measureIndex],
              cell.rowIndex,
            )
            .indexOf(cell.musicalPosition),
      ),
    );
    widget.onKeyboardCellChanged?.call(cell.cellRect);
  }

  void _toggleKeyboardCell(NotationCell cell, {bool deleteOnly = false}) {
    final editor = ref.read(editorControllerProvider.notifier);
    if (cell.measure.id != widget.selectedMeasureId) {
      editor.selectMeasure(cell.measure.id);
    }
    final existing = cell.existingNote;
    if (existing != null) {
      editor.removeNote(measureId: cell.measure.id, noteId: existing.id);
    } else if (!deleteOnly) {
      widget.onCellTap(cell);
    }
  }

  KeyEventResult _handleKeyboardCell(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final keyboard = HardwareKeyboard.instance;
    final key = event.logicalKey;
    if (StudioCommands.primaryModifierPressed(keyboard) &&
        !keyboard.isShiftPressed &&
        !keyboard.isAltPressed &&
        (widget.selection != null || _selectedGraceHit != null)) {
      final horizontal = key == LogicalKeyboardKey.arrowLeft
          ? -1
          : key == LogicalKeyboardKey.arrowRight
          ? 1
          : 0;
      final vertical = key == LogicalKeyboardKey.arrowUp
          ? -1
          : key == LogicalKeyboardKey.arrowDown
          ? 1
          : 0;
      if (horizontal != 0 || vertical != 0) {
        final editor = ref.read(editorControllerProvider.notifier);
        if (_selectedGraceHit != null) {
          _moveSelectedGraceHit(horizontal: horizontal, vertical: vertical);
        } else if (horizontal != 0) {
          editor.moveSelectedNote(horizontal);
        } else {
          editor.moveSelectedNoteGridRow(vertical);
        }
        return KeyEventResult.handled;
      }
    }
    if (keyboard.isControlPressed ||
        keyboard.isMetaPressed ||
        keyboard.isAltPressed ||
        keyboard.isShiftPressed) {
      return KeyEventResult.ignored;
    }
    final cell = _activeKeyboardCell;
    if (cell == null) {
      if (key != LogicalKeyboardKey.enter) return KeyEventResult.ignored;
      final index = widget.geometry.measures.indexWhere(
        (bar) => bar.measure.id == widget.selectedMeasureId,
      );
      final first = _keyboardCell(index, 0, 0);
      if (first == null) return KeyEventResult.ignored;
      _setKeyboardCell(first);
      return KeyEventResult.handled;
    }
    switch (key) {
      case LogicalKeyboardKey.enter:
      case LogicalKeyboardKey.space:
      case LogicalKeyboardKey.delete:
      case LogicalKeyboardKey.backspace:
        if (event is KeyDownEvent) {
          _toggleKeyboardCell(
            cell,
            deleteOnly:
                key == LogicalKeyboardKey.delete ||
                key == LogicalKeyboardKey.backspace,
          );
        }
      case LogicalKeyboardKey.escape:
        setState(() => _keyboardCursor = null);
      case LogicalKeyboardKey.arrowUp:
      case LogicalKeyboardKey.arrowDown:
      case LogicalKeyboardKey.arrowLeft:
      case LogicalKeyboardKey.arrowRight:
        var (bar, row, step) = _keyboardCursor!;
        if (key == LogicalKeyboardKey.arrowUp) row--;
        if (key == LogicalKeyboardKey.arrowDown) row++;
        if (key == LogicalKeyboardKey.arrowLeft) {
          step--;
          if (step < 0 && bar > 0) {
            bar--;
            step =
                widget.geometry
                    .pointsForRow(widget.geometry.measures[bar], row)
                    .length -
                1;
          }
        }
        if (key == LogicalKeyboardKey.arrowRight) {
          step++;
          if (step >=
                  widget.geometry
                      .pointsForRow(widget.geometry.measures[bar], row)
                      .length &&
              bar + 1 < widget.geometry.measures.length) {
            bar++;
            step = 0;
          }
        }
        if (_keyboardCell(bar, row, step) case final NotationCell next) {
          _setKeyboardCell(next);
        }
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  void dispose() {
    _noteMoveController?.endNoteMoveGesture();
    _noteMoveController?.endGraceMoveGesture();
    _keyboardFocusNode.dispose();
    super.dispose();
  }

  bool _beginNoteDrag(Offset position) {
    final NotationCell? cell = _cellFor(
      position,
      requireMarkerShape: true,
      markerHitScale: .72,
    );
    if (cell == null) return false;
    final DrumNote? note = cell.existingNote;
    if (note == null) return false;
    final NoteSelection target = NoteSelection(
      measureId: cell.measure.id,
      noteId: note.id,
    );
    _noteMoveController = ref.read(editorControllerProvider.notifier);
    final bool alreadySelected =
        widget.selection == target || widget.selectedNotes.contains(target);
    if (!alreadySelected) {
      _noteMoveController!.selectNote(
        measureId: cell.measure.id,
        noteId: note.id,
      );
    }
    _draggedNoteId = note.id;
    _draggedNoteArticulation = note.articulation;
    _draggedNoteVelocity = note.velocity;
    _previewedDragCellKey =
        '${cell.measure.id}:${cell.instrument.id}:${cell.tick}';
    _noteMoveController!.beginNoteMoveGesture(
      copyMode: StudioCommands.primaryModifierPressed(
        HardwareKeyboard.instance,
      ),
    );
    _auditionDrag(
      cell.instrument,
      articulation: note.articulation,
      velocity: note.velocity,
    );
    setState(() {});
    return true;
  }

  void _auditionDrag(
    DrumInstrument instrument, {
    required NoteArticulation articulation,
    required int velocity,
  }) {
    unawaited(
      ref
          .read(playbackProvider.notifier)
          .previewInstrument(
            instrument,
            articulation: articulation,
            velocity: velocity,
          ),
    );
  }

  bool _canStartPan(Offset position) =>
      position.dx >= 0 &&
      position.dx <= widget.geometry.contentWidth &&
      position.dy >= 0 &&
      position.dy <= widget.geometry.contentHeight;

  bool _isRulerPosition(Offset position) =>
      position.dy >= widget.geometry.measureHeaderHeight &&
      position.dy < widget.geometry.gridTop;

  void _beginFreeSelection(Offset position) {
    _rulerSelection = _isRulerPosition(position);
    ref.read(editorControllerProvider.notifier).clearTupletArea();
    setState(() {
      _selectionStart = position;
      _selectionCurrent = position;
    });
  }

  Set<NoteSelection> _notesInFreeRect(Rect rect) {
    return <NoteSelection>{
      for (final MeasureLayout layout in widget.geometry.measures)
        for (final DrumNote note in layout.measure.notes)
          if (widget.geometry.rowForNote(note) != null)
            if (rect.contains(
              Offset(
                layout.centerXForTick(note.musicalPosition.approximateTicks),
                widget.geometry.rowCenter(widget.geometry.rowForNote(note)!),
              ),
            ))
              NoteSelection(measureId: layout.measure.id, noteId: note.id),
    };
  }

  Set<NoteSelection> _notesInTimelineRange(TimelineRangeSelection range) {
    final double startTick = math.min(range.startTick, range.endTick);
    final double endTick = math.max(range.startTick, range.endTick);
    final Set<NoteSelection> notes = <NoteSelection>{};
    var measureStartTick = widget.geometry.timelineStartTick;
    for (final layout in widget.geometry.measures) {
      final measure = layout.measure;
      for (final note in measure.notes) {
        if (widget.geometry.rowForNote(note) == null) {
          continue;
        }
        final double absoluteTick =
            measureStartTick + note.musicalPosition.approximateTicks;
        // Ruler ranges are half-open: the note exactly at the ending tick
        // belongs to the following range, not to this loop.
        if (absoluteTick >= startTick && absoluteTick < endTick) {
          notes.add(NoteSelection(measureId: measure.id, noteId: note.id));
        }
      }
      measureStartTick += measure.lengthTicks;
    }
    return notes;
  }

  Rect? get _rangeSelectionRect {
    final Offset? start = _selectionStart;
    final Offset? current = _selectionCurrent;
    if (start != null && current != null) {
      if (_rulerSelection) {
        final double startX = widget.geometry.xForTimelineTick(
          widget.geometry.timelineTickForX(start.dx),
        );
        final double endX = widget.geometry.xForTimelineTick(
          widget.geometry.timelineTickForX(current.dx),
        );
        final double left = math.min(startX, endX);
        final double right = math.max(startX, endX);
        return Rect.fromLTRB(
          left,
          widget.geometry.measureHeaderHeight,
          math.max(right, left + 1),
          widget.geometry.contentHeight,
        );
      }
      final double left = math.min(start.dx, current.dx);
      final double top = math.min(start.dy, current.dy);
      final double right = math.max(start.dx, current.dx);
      final double bottom = math.max(start.dy, current.dy);
      return Rect.fromLTRB(
        left,
        top,
        math.max(right, left + 1),
        math.max(bottom, top + 1),
      );
    }
    final TimelineRangeSelection? range = widget.selectionRange;
    if (range == null || widget.selectionOrigin == SelectionOrigin.gridNotes) {
      return null;
    }
    final double firstX = widget.geometry.xForTimelineTick(range.startTick);
    final double lastX = widget.geometry.xForTimelineTick(range.endTick);
    final double left = math.min(firstX, lastX);
    final double right = math.max(firstX, lastX);
    return Rect.fromLTRB(
      left,
      widget.geometry.measureHeaderHeight,
      math.max(right, left + 1),
      widget.geometry.contentHeight,
    );
  }

  bool _isInsideRangeSelection(Offset point) {
    final Rect? range = _rangeSelectionRect;
    if (range == null) return false;
    final RRect shape = RRect.fromRectAndRadius(
      Rect.fromLTRB(range.left - 12, range.top, range.right + 12, range.bottom),
      const Radius.circular(11),
    );
    return shape.contains(point);
  }

  Set<NoteSelection> get _previewSelectedNotes {
    final Rect? rect = _rangeSelectionRect;
    return _selectionStart == null || rect == null
        ? widget.selectedNotes
        : _notesInFreeRect(rect);
  }

  void _moveDraggedNote(Offset position) {
    final String? noteId = _draggedNoteId;
    if (noteId == null) return;
    final NotationCell? target = widget.geometry.cellAt(position);
    if (target == null) return;
    final String cellKey =
        '${target.measure.id}:${target.instrument.id}:${target.tick}';
    if (cellKey != _previewedDragCellKey) {
      _previewedDragCellKey = cellKey;
      _auditionDrag(
        target.instrument,
        articulation: _draggedNoteArticulation,
        velocity: _draggedNoteVelocity,
      );
    }
    _noteMoveController?.moveNote(
      noteId: noteId,
      destinationMeasureId: target.measure.id,
      instrumentId: target.instrument.id,
      tick: target.tick,
      exactPosition: target.musicalPosition,
    );
  }

  void _finishNoteDrag() {
    if (_draggedNoteId == null) return;
    _noteMoveController?.endNoteMoveGesture();
    _draggedNoteId = null;
    _previewedDragCellKey = null;
    _noteMoveController = null;
    setState(() {});
  }

  void _finishFreeSelection() {
    final Rect? rect = _rangeSelectionRect;
    if (rect == null) return;
    final bool createLoop = _rulerSelection;
    final TimelineRangeSelection? range = createLoop
        ? TimelineRangeSelection(
            startTick: widget.geometry.timelineTickForX(_selectionStart!.dx),
            endTick: widget.geometry.timelineTickForX(_selectionCurrent!.dx),
          )
        : null;
    final Set<NoteSelection> notes = createLoop
        ? _notesInTimelineRange(range!)
        : _notesInFreeRect(rect);
    ref
        .read(editorControllerProvider.notifier)
        .selectNoteRange(
          notes,
          origin: createLoop ? SelectionOrigin.grid : SelectionOrigin.gridNotes,
          rulerRange: range,
        );
    if (createLoop) {
      ref
          .read(editorControllerProvider.notifier)
          .selectTupletArea(range!, const {});
    }
    setState(() {
      _selectionStart = null;
      _selectionCurrent = null;
      _rulerSelection = false;
    });
  }

  void _cancelRangeSelection() {
    _finishSecondaryPaintGesture();
    _secondaryPaintActive = false;
    _secondaryMarquee = false;
    _paintedCellKeys.clear();
    _lastPaintPosition = null;
    _finishGraceHitDrag();
    _finishNoteDrag();
    if (_selectionStart == null) return;
    setState(() {
      _selectionStart = null;
      _selectionCurrent = null;
      _rulerSelection = false;
    });
  }

  void _finishPointerGesture() {
    _finishMeasureDrag();
    _finishGraceHitDrag();
    _finishNoteDrag();
  }

  void _updateMeasureDrag(Offset position) {
    if (_draggedMeasureId == null) return;
    final MeasureLayout? target = widget.geometry.measureAtX(position.dx);
    if (target == null || target.measure.id == _measureDropTargetId) return;
    setState(() => _measureDropTargetId = target.measure.id);
  }

  void _finishMeasureDrag() {
    final String? source = _draggedMeasureId;
    final String? target = _measureDropTargetId;
    if (source == null) return;
    if (target != null && target != source) {
      ref.read(editorControllerProvider.notifier).moveMeasure(source, target);
    }
    setState(() {
      _draggedMeasureId = null;
      _measureDropTargetId = null;
    });
  }

  void _startMeasureDrag(String measureId) {
    setState(() {
      _draggedMeasureId = measureId;
      _measureDropTargetId = measureId;
    });
  }

  @override
  void didUpdateWidget(covariant NotationCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.geometry != widget.geometry) {
      // A zoom or grid change invalidates the pixel position under the cursor.
      _hoveredCell = null;
      _hoveredRulerTick = null;
    }
  }

  NotationCell? _rollCellFor(Offset position) {
    final cell = widget.geometry.cellAt(position);
    if (cell == null) return null;
    final layout = widget.geometry.measures[cell.measureIndex];
    // Roll markers are read-only projections of the parent: normal selection,
    // context actions and dragging operate on that parent event.
    for (final n in cell.measure.notes.where(
      (n) =>
          n.roll != null && widget.geometry.rowContainsNote(cell.rowIndex, n),
    )) {
      final y = widget.geometry.rowCenter(cell.rowIndex);
      for (final offset in n.roll!.strokePositions(n.musicalDuration).skip(1)) {
        final x = layout.centerXForTick(
          (n.musicalPosition + offset).approximateTicks,
        );
        final delta = position - Offset(x, y);
        if (delta.dx.abs() + delta.dy.abs() <=
            NotationMetrics.gridMarkerDiameter * .31 + 2) {
          return NotationCell(
            measure: cell.measure,
            measureIndex: cell.measureIndex,
            instrument: cell.instrument,
            rowIndex: cell.rowIndex,
            tick: n.tick,
            cellRect: cell.cellRect,
            existingNoteId: n.id,
            familyRow: cell.familyRow,
            exactPosition: n.musicalPosition,
          );
        }
      }
    }
    return null;
  }

  /// Сначала ищет близкую реальную головку, затем ячейку: старые ноты доступны и на более грубой сетке.
  NotationCell? _cellFor(
    Offset position, {
    bool requireMarkerShape = false,
    double markerHitScale = 1,
  }) {
    final cell = widget.geometry.cellAt(position);
    if (cell == null) return null;
    final layout = widget.geometry.measures[cell.measureIndex];
    final rollCell = _rollCellFor(position);
    if (rollCell != null) return rollCell;
    DrumNote? closest;
    var distance = double.infinity;
    for (final n in cell.measure.notes.where(
      (n) => widget.geometry.rowContainsNote(cell.rowIndex, n),
    )) {
      final double noteX = layout.centerXForTick(
        n.musicalPosition.approximateTicks,
      );
      final double horizontalDistance = (noteX - position.dx).abs();
      final double d = horizontalDistance;
      final width = widget.geometry
          .cellRectFor(
            measureIndex: cell.measureIndex,
            rowIndex: cell.rowIndex,
            tick: n.tick,
          )
          .width;
      // Keep the drag/tap target close to the visible marker. In particular,
      // constrain the vertical distance too: a row-wide target made empty-space
      // marquee starts feel as if they were stealing the gesture.
      final double markerRadius = NotationMetrics.gridMarkerDiameter * .5;
      final double noteY = widget.geometry.rowCenter(cell.rowIndex);
      final double verticalDistance = (position.dy - noteY).abs();
      final double hitRadius = requireMarkerShape
          ? markerRadius * markerHitScale
          : math.min(markerRadius * .88, math.max(4, width * .36));
      final bool withinTarget = requireMarkerShape
          ? horizontalDistance + verticalDistance <= hitRadius
          : d <= hitRadius && verticalDistance <= hitRadius;
      if (d < distance && withinTarget) {
        closest = n;
        distance = d;
      }
    }
    if (closest == null) return cell;
    return NotationCell(
      measure: cell.measure,
      measureIndex: cell.measureIndex,
      instrument: cell.instrument,
      rowIndex: cell.rowIndex,
      tick: closest.tick,
      cellRect: cell.cellRect,
      existingNoteId: closest.id,
      familyRow: cell.familyRow,
      exactPosition: closest.musicalPosition,
    );
  }

  _GraceHitTarget? _graceHitAt(
    Offset position, {
    bool requireMarkerShape = false,
  }) {
    final double diameter = NotationMetrics.gridMarkerDiameter * .62;
    final double hitRadius = requireMarkerShape
        ? diameter * .5
        : diameter * .5 + 5;
    for (final MeasureLayout layout in widget.geometry.measures) {
      for (final DrumNote principal in layout.measure.notes) {
        final GraceGroup? group = principal.graceGroup;
        if (group == null) continue;
        final double principalX = layout.centerXForTick(principal.tick);
        for (var index = 0; index < group.hits.length; index++) {
          final GraceHit hit = group.hits[index];
          final int? row = widget.geometry.rowIndexById[hit.instrumentId];
          if (row == null) continue;
          final Offset center = Offset(
            math.min(
              layout.centerXForTick(principal.tick - hit.delayTicksBefore),
              principalX - diameter * .8 - index * diameter,
            ),
            widget.geometry.rowCenter(row),
          );
          final Offset delta = position - center;
          final bool withinTarget = requireMarkerShape
              ? delta.dx.abs() + delta.dy.abs() <= hitRadius
              : delta.distance <= hitRadius;
          if (withinTarget) {
            return _GraceHitTarget(
              measureId: layout.measure.id,
              noteId: principal.id,
              principal: principal,
              hit: hit,
            );
          }
        }
      }
    }
    return null;
  }

  void _handleHover(PointerHoverEvent event) {
    final _GraceHitTarget? graceHit = _graceHitAt(event.localPosition);
    if (graceHit != null) _keyboardFocusNode.requestFocus();
    final NotationCell? cell = _cellFor(event.localPosition);
    final int? rulerTick = _rulerTickAt(event.localPosition);
    final bool sameGrace = graceHit?.hit.id == _selectedGraceHit?.hit.id;
    if (cell == _hoveredCell &&
        rulerTick == _hoveredRulerTick &&
        (graceHit == null || sameGrace)) {
      return;
    }
    if (_hoveredCell?.instrument.id != cell?.instrument.id) {
      widget.onHoverInstrumentChanged?.call(cell?.instrument.id);
    }
    setState(() {
      _hoveredCell = cell;
      _hoveredRulerTick = rulerTick;
      if (graceHit != null) _selectedGraceHit = graceHit;
    });
  }

  int? _rulerTickAt(Offset position) {
    if (!_isRulerPosition(position)) return null;
    final MeasureLayout? layout = widget.geometry.measureAtX(position.dx);
    if (layout == null) return null;
    final points = widget.geometry
        .pointsForRuler(layout)
        .map((p) => p.approximateTicks)
        .toList();
    if (points.isEmpty) return null;
    int cellIndex = 0;
    double nearestDistance = double.infinity;
    for (var index = 0; index < points.length; index++) {
      final double tick = points[index];
      final double distance = (position.dx - layout.centerXForTick(tick)).abs();
      if (distance < nearestDistance) {
        nearestDistance = distance;
        cellIndex = index;
      }
    }
    final double localTick = points[cellIndex];
    final double markerX = layout.centerXForTick(localTick);
    const double midpointDeadZoneHalfWidth = 2;
    final double leftBoundary = cellIndex == 0
        ? layout.left
        : (layout.centerXForTick(points[cellIndex - 1]) + markerX) / 2 +
              midpointDeadZoneHalfWidth;
    final double rightBoundary = cellIndex == points.length - 1
        ? layout.right
        : (markerX + layout.centerXForTick(points[cellIndex + 1])) / 2 -
              midpointDeadZoneHalfWidth;
    if (position.dx < leftBoundary || position.dx > rightBoundary) {
      return null;
    }
    final bool isBeat =
        localTick % layout.measure.timeSignature.pulseTicks == 0;
    final StudioPalette palette = Theme.of(context).extension<StudioPalette>()!;
    final TextPainter beatMetrics = TextPainter(
      text: TextSpan(
        text: '1',
        style: StudioTypography.figure(
          palette,
          size: 19,
        ).copyWith(height: 1.1, letterSpacing: 0.2),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final double labelTop =
        widget.geometry.measureHeaderHeight +
        (widget.geometry.beatLabelHeight - beatMetrics.height) / 2 -
        2;
    final double markerY = labelTop + beatMetrics.height / 2;
    final double verticalTolerance = isBeat ? beatMetrics.height / 2 + 6 : 10;
    if ((position.dy - markerY).abs() > verticalTolerance) {
      return null;
    }
    var measureStartTick = 0;
    for (var index = 0; index < layout.index; index++) {
      measureStartTick += widget.geometry.measures[index].measure.lengthTicks;
    }
    return measureStartTick + localTick.round();
  }

  TimelineRangeSelection? _beatRangeAt(double x) {
    final geometry = widget.geometry;
    final MeasureLayout? layout = geometry.measureAtX(x);
    if (layout == null) return null;
    final signature = layout.measure.timeSignature;
    final int measureStartTick =
        geometry.timelineStartTick +
        geometry.measures
            .take(layout.index)
            .fold<int>(0, (sum, item) => sum + item.measure.lengthTicks);
    final double measureStart = measureStartTick.toDouble();
    final double localTick =
        (geometry.continuousTimelineTickForX(x) - measureStart).clamp(
          0.0,
          layout.measure.lengthTicks.toDouble(),
        );
    final int beat = (localTick / signature.pulseTicks).floor().clamp(
      0,
      signature.pulseCount - 1,
    );
    final double start = measureStart + beat * signature.pulseTicks;
    final double end = math.min(
      start + signature.pulseTicks,
      measureStart + layout.measure.lengthTicks,
    );
    return TimelineRangeSelection(startTick: start, endTick: end);
  }

  void _clearHover(PointerExitEvent event) {
    if (_hoveredCell == null && _hoveredRulerTick == null) {
      return;
    }
    if (_hoveredCell != null) widget.onHoverInstrumentChanged?.call(null);
    setState(() {
      _hoveredCell = null;
      _hoveredRulerTick = null;
    });
  }

  /// Positions the paste cursor on the ruler or edits a hit.
  void _handleTapUp(TapUpDetails details) {
    final Offset position = details.localPosition;
    if (_isRulerPosition(position)) {
      _lastTappedCell = null;
      _lastCellTapTime = null;
      final int? timelineTick = _rulerTickAt(position);
      final MeasureLayout? layout = widget.geometry.measureAtX(position.dx);
      if (layout == null || timelineTick == null) {
        ref.read(editorControllerProvider.notifier).clearGridInsertionCursor();
        return;
      }
      if (layout.measure.id != widget.selectedMeasureId) {
        widget.onMeasureTap(layout.measure.id);
      }
      var measureStartTick = widget.geometry.timelineStartTick;
      for (var index = 0; index < layout.index; index++) {
        measureStartTick += widget.geometry.measures[index].measure.lengthTicks;
      }
      final controller = ref.read(editorControllerProvider.notifier);
      if (widget.loopRange == null) controller.clearSelection();
      controller.setGridInsertionCursor(
        measureId: layout.measure.id,
        tick: timelineTick - measureStartTick,
      );
      return;
    }

    if (widget.stickingMode) {
      _assignSticking(position, StickingHand.left);
      return;
    }

    final rollCell = _rollCellFor(position);
    final _GraceHitTarget? graceHit = _graceHitAt(position);
    final NotationCell? cell = _cellFor(position);
    if (StudioCommands.primaryModifierPressed(HardwareKeyboard.instance)) {
      final measureId =
          rollCell?.measure.id ?? graceHit?.measureId ?? cell?.measure.id;
      final noteId =
          rollCell?.existingNoteId ?? graceHit?.noteId ?? cell?.existingNoteId;
      _lastTappedCell = null;
      _lastCellTapTime = null;
      if (measureId != null && noteId != null) {
        ref
            .read(editorControllerProvider.notifier)
            .toggleNoteSelection(measureId: measureId, noteId: noteId);
      }
      return;
    }
    if (rollCell != null) {
      ref
          .read(editorControllerProvider.notifier)
          .selectNote(
            measureId: rollCell.measure.id,
            noteId: rollCell.existingNoteId!,
          );
      return;
    }
    if (graceHit != null) {
      _lastTappedCell = null;
      _lastCellTapTime = null;
      ref
          .read(editorControllerProvider.notifier)
          .removeGraceHit(
            measureId: graceHit.measureId,
            noteId: graceHit.noteId,
            graceHitId: graceHit.hit.id,
          );
      setState(() => _selectedGraceHit = null);
      return;
    }
    if (_selectedGraceHit != null) {
      setState(() => _selectedGraceHit = null);
    }

    if (cell != null && cell.measure.id != widget.selectedMeasureId) {
      widget.onMeasureTap(cell.measure.id);
    }
    final DrumNote? note = cell?.existingNote;
    final bool preserveRangeSelection =
        cell != null &&
        ((note != null &&
                widget.selectedNotes.contains(
                  NoteSelection(measureId: cell.measure.id, noteId: note.id),
                )) ||
            _isInsideRangeSelection(details.localPosition) ||
            cell.measure.id != widget.selectedMeasureId);
    final bool dismissRangeSelection =
        widget.selectionOrigin != null && !preserveRangeSelection;
    if (dismissRangeSelection) {
      ref.read(editorControllerProvider.notifier).clearSelection();
    }
    if (cell == null) {
      _lastTappedCell = null;
      _lastCellTapTime = null;
      ref.read(editorControllerProvider.notifier).clearGridInsertionCursor();
      return;
    }
    final DateTime now = DateTime.now();
    final bool duplicateTap =
        cell == _lastTappedCell &&
        now.difference(_lastCellTapTime ?? DateTime(0)) <=
            const Duration(milliseconds: 300);
    _lastTappedCell = cell;
    _lastCellTapTime = now;
    if (duplicateTap) return;
    if (note != null) {
      ref
          .read(editorControllerProvider.notifier)
          .removeNote(measureId: cell.measure.id, noteId: note.id);
    } else {
      widget.onCellTap(cell);
    }
  }

  bool _secondaryPaintActive = false;
  final Set<String> _paintedCellKeys = <String>{};
  Offset? _lastPaintPosition;

  Set<NoteSelection> get _currentNoteSelection => <NoteSelection>{
    ...widget.selectedNotes,
    if (widget.selection != null) widget.selection!,
  };

  void _paintNoteAt(Offset position) {
    if (!_secondaryPaintActive || _isRulerPosition(position)) return;
    final NotationCell? cell = _cellFor(position);
    if (cell == null || cell.existingNote != null) return;
    final String key = '${cell.measure.id}:${cell.instrument.id}:${cell.tick}';
    if (!_paintedCellKeys.add(key)) return;
    if (cell.measure.id != widget.selectedMeasureId) {
      widget.onMeasureTap(cell.measure.id);
    }
    ref
        .read(editorControllerProvider.notifier)
        .addNote(
          measureId: cell.measure.id,
          instrument: cell.instrument,
          tick: cell.tick,
        );
  }

  void _paintAlongTo(Offset position) {
    final Offset? previous = _lastPaintPosition;
    if (previous == null) {
      _paintNoteAt(position);
      _lastPaintPosition = position;
      return;
    }
    final double distance = (position - previous).distance;
    final MeasureLayout? layout =
        widget.geometry.measureAtX(position.dx) ??
        widget.geometry.measureAtX(previous.dx);
    final double stepSpacing = layout?.cellWidth ?? widget.geometry.rowHeight;
    final int samples = math.max(1, (distance / (stepSpacing * .45)).ceil());
    for (var sample = 1; sample <= samples; sample++) {
      final double progress = sample / samples;
      _paintNoteAt(Offset.lerp(previous, position, progress)!);
    }
    _lastPaintPosition = position;
  }

  Future<void> _applyStickingPreset(Offset globalPosition) async {
    final StickingPatternPreset? preset = await showStickingPatternMenu(
      context: context,
      globalPosition: globalPosition,
    );
    if (!mounted || preset == null) return;
    ref
        .read(editorControllerProvider.notifier)
        .setStickingPattern(preset.hands);
  }

  void _handleSecondaryTap(TapUpDetails details) {
    // The measure header contains the ruler labels and ticks. Consume right
    // clicks there so they cannot fall through to Add instrument.
    if (details.localPosition.dy < widget.geometry.gridTop) {
      if (_isRulerPosition(details.localPosition)) {
        final TimelineRangeSelection? beatRange = _beatRangeAt(
          details.localPosition.dx,
        );
        if (beatRange != null) {
          ref
              .read(editorControllerProvider.notifier)
              .selectInputGridArea(beatRange);
          widget.onRulerContext?.call(beatRange, details.globalPosition);
        }
      }
      // Header/ruler clicks never fall through to the empty-measure menu.
      return;
    }
    if (widget.stickingMode) {
      if (_currentNoteSelection.length > 1) {
        unawaited(_applyStickingPreset(details.globalPosition));
        return;
      }
      final NotationCell? cell = _cellFor(details.localPosition);
      final DrumNote? note = cell?.existingNote;
      if (cell != null && note != null) {
        ref
            .read(editorControllerProvider.notifier)
            .setNoteSticking(cell.measure.id, note.id, StickingHand.right);
      }
      return;
    }
    final NotationCell? cell = _cellFor(
      details.localPosition,
      requireMarkerShape: true,
    );
    final DrumNote? note = cell?.existingNote;
    final bool preserveRangeSelection =
        note != null &&
        cell != null &&
        (widget.selectedNotes.contains(
              NoteSelection(measureId: cell.measure.id, noteId: note.id),
            ) ||
            _isInsideRangeSelection(details.localPosition) ||
            cell.measure.id != widget.selectedMeasureId);
    final bool dismissRangeSelection =
        widget.selectionOrigin != null && !preserveRangeSelection;
    if (dismissRangeSelection) {
      ref.read(editorControllerProvider.notifier).clearSelection();
    }
    if (cell != null && note != null) {
      widget.onCellContext(cell, details.globalPosition);
      return;
    }
    final MeasureLayout? measure = cell == null
        ? widget.geometry.measureAtX(details.localPosition.dx)
        : widget.geometry.measures[cell.measureIndex];
    if (measure != null) {
      widget.onMeasureContext(measure.measure.id, details.globalPosition);
    }
  }

  void _assignSticking(Offset position, StickingHand hand) {
    final cell = _cellFor(position);
    final note = cell?.existingNote;
    if (cell == null || note == null) return;
    ref
        .read(editorControllerProvider.notifier)
        .setNoteSticking(cell.measure.id, note.id, hand);
  }

  void _handleMiddleTap(TapUpDetails details) {
    if (widget.stickingMode && _currentNoteSelection.length > 1) {
      ref.read(editorControllerProvider.notifier).setSticking(null);
      return;
    }
    final _GraceHitTarget? graceHit = _graceHitAt(details.localPosition);
    if (graceHit != null) {
      setState(() => _selectedGraceHit = graceHit);
      return;
    }
    final NotationCell? cell = _cellFor(details.localPosition);
    if (cell == null) return;
    final DrumNote? note = cell.existingNote;
    if (note == null) return;
    if (widget.stickingMode) {
      final controller = ref.read(editorControllerProvider.notifier);
      if (_currentNoteSelection.length > 1) {
        controller.setSticking(null);
      } else {
        controller.setNoteSticking(cell.measure.id, note.id, null);
      }
      return;
    }
    ref
        .read(editorControllerProvider.notifier)
        .selectNote(measureId: cell.measure.id, noteId: note.id);
  }

  void _handleLongPress(LongPressStartDetails details) {
    if (_beginGraceHitDrag(details.localPosition)) return;
    final NotationCell? cell = _cellFor(details.localPosition);
    if (cell == null) {
      final MeasureLayout? measure = widget.geometry.measureAtX(
        details.localPosition.dx,
      );
      if (measure != null &&
          details.localPosition.dy >= 0 &&
          details.localPosition.dy < widget.geometry.contentHeight) {
        _startMeasureDrag(measure.measure.id);
      }
      return;
    }
    final DrumNote? note = cell.existingNote;
    if (note != null) {
      _beginNoteDrag(details.localPosition);
      return;
    }
    _startMeasureDrag(cell.measure.id);
  }

  void _handlePanStart(DragStartDetails details) {
    if (_secondaryMarquee) {
      if (widget.stickingMode) return;
      ref.read(editorControllerProvider.notifier).beginGridPaintGesture();
      _secondaryPaintActive = true;
      _paintedCellKeys.clear();
      _lastPaintPosition = details.localPosition;
      _paintNoteAt(details.localPosition);
      return;
    }
    if (_beginGraceHitDrag(details.localPosition)) {
      return;
    }
    if (_hasNoteAt(details.localPosition)) {
      _beginNoteDrag(details.localPosition);
    } else {
      _beginFreeSelection(details.localPosition);
    }
  }

  bool _secondaryMarquee = false;

  void _handlePanUpdate(DragUpdateDetails details) {
    if (_secondaryPaintActive) {
      _paintAlongTo(details.localPosition);
      return;
    }
    if (_selectionStart != null) {
      setState(() {
        _selectionCurrent = Offset(
          details.localPosition.dx
              .clamp(0.0, widget.geometry.contentWidth)
              .toDouble(),
          details.localPosition.dy
              .clamp(0.0, widget.geometry.contentHeight)
              .toDouble(),
        );
      });
      return;
    }
    if (_draggedGraceHit != null) {
      _moveDraggedGraceHit(details.localPosition);
    } else {
      _moveDraggedNote(details.localPosition);
    }
  }

  void _handlePanEnd() {
    if (_secondaryPaintActive) {
      _finishSecondaryPaintGesture();
      _secondaryPaintActive = false;
      _paintedCellKeys.clear();
      _lastPaintPosition = null;
    } else if (_selectionStart != null) {
      _finishFreeSelection();
    } else if (_draggedGraceHit != null) {
      _finishGraceHitDrag();
    } else {
      _finishNoteDrag();
    }
    _secondaryMarquee = false;
  }

  void _finishSecondaryPaintGesture() {
    if (!_secondaryPaintActive) return;
    ref.read(editorControllerProvider.notifier).endGridPaintGesture();
  }

  bool _hasNoteAt(Offset position) {
    if (_graceHitAt(position, requireMarkerShape: true) != null) return true;
    final NotationCell? cell = _cellFor(
      position,
      requireMarkerShape: true,
      markerHitScale: .72,
    );
    return cell?.existingNote != null;
  }

  bool _beginGraceHitDrag(Offset position) {
    final _GraceHitTarget? target = _graceHitAt(
      position,
      requireMarkerShape: true,
    );
    if (target == null) return false;
    _noteMoveController = ref.read(editorControllerProvider.notifier);
    _noteMoveController!.beginGraceMoveGesture();
    setState(() {
      _selectedGraceHit = target;
      _draggedGraceHit = target;
      _previewedGraceDragCellKey =
          '${target.measureId}:${target.hit.instrumentId}:'
          '${target.principal.tick - target.hit.delayTicksBefore}';
    });
    _auditionDrag(
      DrumKit.requireById(target.hit.instrumentId),
      articulation: target.hit.articulation,
      velocity: target.hit.velocity,
    );
    return true;
  }

  void _moveDraggedGraceHit(Offset position) {
    final _GraceHitTarget? source = _draggedGraceHit;
    final NotationCell? destination = widget.geometry.cellAt(position);
    if (source == null || destination == null) return;
    // Preserve relative timing; a drag's two strokes move rows together.
    final int delay = source.hit.delayTicksBefore;
    final String cellKey =
        '${destination.measure.id}:${destination.instrument.id}:'
        '${source.principal.tick - delay}';
    if (cellKey == _previewedGraceDragCellKey) return;
    _previewedGraceDragCellKey = cellKey;
    _auditionDrag(
      destination.instrument,
      articulation: source.hit.articulation,
      velocity: source.hit.velocity,
    );
    _noteMoveController?.moveGraceHit(
      measureId: source.measureId,
      noteId: source.noteId,
      graceHitId: source.hit.id,
      delayTicksBefore: delay,
      instrumentId: destination.instrument.id,
    );
    final GraceHit? updated = _noteMoveController == null
        ? null
        : ref
              .read(editorControllerProvider)
              .pattern
              .measureById(source.measureId)
              ?.noteById(source.noteId)
              ?.graceGroup
              ?.hits
              .where((GraceHit hit) => hit.id == source.hit.id)
              .firstOrNull;
    if (updated != null) {
      final _GraceHitTarget moved = source.copyWith(hit: updated);
      setState(() {
        _draggedGraceHit = moved;
        _selectedGraceHit = moved;
      });
    }
  }

  void _finishGraceHitDrag() {
    if (_draggedGraceHit == null) return;
    _noteMoveController?.endGraceMoveGesture();
    _draggedGraceHit = null;
    _previewedGraceDragCellKey = null;
    _noteMoveController = null;
    setState(() {});
  }

  void _moveSelectedGraceHit({int horizontal = 0, int vertical = 0}) {
    final _GraceHitTarget? selected = _selectedGraceHit;
    if (selected == null || (horizontal == 0 && vertical == 0)) return;
    // There is a single legal horizontal slot, so keyboard movement changes
    // only the instrument row.
    if (horizontal != 0) return;
    final EditorState state = ref.read(editorControllerProvider);
    String? instrumentId = selected.hit.instrumentId;
    if (vertical != 0) {
      final int row = state.visibleInstrumentIds.indexOf(instrumentId);
      final int nextRow = row + vertical.sign;
      if (row < 0 ||
          nextRow < 0 ||
          nextRow >= state.visibleInstrumentIds.length) {
        return;
      }
      instrumentId = DrumKit.instrumentIdForRow(
        state.visibleInstrumentIds[nextRow],
      );
    }
    final int delay = selected.hit.delayTicksBefore;
    final EditorController controller = ref.read(
      editorControllerProvider.notifier,
    );
    controller.moveGraceHit(
      measureId: selected.measureId,
      noteId: selected.noteId,
      graceHitId: selected.hit.id,
      delayTicksBefore: delay,
      instrumentId: instrumentId,
    );
    final GraceHit? updated = ref
        .read(editorControllerProvider)
        .pattern
        .measureById(selected.measureId)
        ?.noteById(selected.noteId)
        ?.graceGroup
        ?.hits
        .where((GraceHit hit) => hit.id == selected.hit.id)
        .firstOrNull;
    if (updated == null) return;
    setState(() {
      _selectedGraceHit = selected.copyWith(hit: updated);
    });
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final StudioPalette palette = theme.extension<StudioPalette>()!;
    if (widget.rulerOnly) return _buildRulerOnly(palette);
    final playing = ref.watch(
      playbackProvider.select((state) => state.playing),
    );
    final String semantics = _semanticsLabel();
    final keyboardCell = _activeKeyboardCell;
    final keyboardLabel = keyboardCell == null
        ? 'Step sequencer'
        : 'Measure ${widget.pattern.indexOfMeasure(keyboardCell.measure.id) + 1}, '
              '${keyboardCell.instrument.name}, step '
              '${widget.geometry.grid.points(keyboardCell.measure.lengthTicks).indexOf(keyboardCell.tick) + 1}, '
              '${keyboardCell.existingNote == null ? 'empty' : 'hit'}';

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.arrowUp): () {
          if (_selectedGraceHit != null) {
            _moveSelectedGraceHit(vertical: -1);
          } else {
            ref
                .read(editorControllerProvider.notifier)
                .moveSelectedNoteGridRow(-1);
          }
        },
        const SingleActivator(LogicalKeyboardKey.arrowDown): () {
          if (_selectedGraceHit != null) {
            _moveSelectedGraceHit(vertical: 1);
          } else {
            ref
                .read(editorControllerProvider.notifier)
                .moveSelectedNoteGridRow(1);
          }
        },
        if (_selectedGraceHit != null) ...{
          const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
              _moveSelectedGraceHit(horizontal: -1),
          const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
              _moveSelectedGraceHit(horizontal: 1),
        },
      },
      child: Focus(
        focusNode: _keyboardFocusNode,
        onKeyEvent: _handleKeyboardCell,
        onFocusChange: (_) => setState(() {}),
        child: Listener(
          onPointerDown: (event) {
            _secondaryMarquee = (event.buttons & kSecondaryButton) != 0;
            _keyboardFocusNode.requestFocus();
            if (_keyboardCursor != null) setState(() => _keyboardCursor = null);
          },
          child: Semantics(
            label: '$keyboardLabel. $semantics',
            focusable: true,
            focused: _keyboardFocusNode.hasFocus,
            liveRegion: _keyboardFocusNode.hasFocus && keyboardCell != null,
            onTap: _keyboardFocusNode.requestFocus,
            hint: 'Enter starts keyboard editing. Arrows move. Enter or Space toggles a hit. Delete removes it. Escape exits keyboard editing.',
            container: true,
            child: ExcludeSemantics(
              child: MouseRegion(
                cursor:
                    _draggedMeasureId != null ||
                        _draggedNoteId != null ||
                        _draggedGraceHit != null
                    ? SystemMouseCursors.grabbing
                    : _hoveredCell != null
                    ? SystemMouseCursors.click
                    : SystemMouseCursors.basic,
                onHover: _handleHover,
                onExit: _clearHover,
                child: RawGestureDetector(
                  gestures: {
                    _NoteDragPanGestureRecognizer:
                        GestureRecognizerFactoryWithHandlers<
                          _NoteDragPanGestureRecognizer
                        >(
                          () => _NoteDragPanGestureRecognizer(
                            canStart: _canStartPan,
                          )..dragStartBehavior = DragStartBehavior.down,
                          (recognizer) => recognizer
                            ..onStart = _handlePanStart
                            ..onUpdate = _handlePanUpdate
                            ..onEnd = (_) {
                              _handlePanEnd();
                            }
                            ..onCancel = _cancelRangeSelection,
                        ),
                    LongPressGestureRecognizer:
                        GestureRecognizerFactoryWithHandlers<
                          LongPressGestureRecognizer
                        >(
                          () => LongPressGestureRecognizer(
                            duration: const Duration(milliseconds: 300),
                          ),
                          (recognizer) => recognizer
                            ..onLongPressStart = _handleLongPress
                            ..onLongPressMoveUpdate = ((details) {
                              if (_draggedMeasureId != null) {
                                _updateMeasureDrag(details.localPosition);
                              } else if (_draggedGraceHit != null) {
                                _moveDraggedGraceHit(details.localPosition);
                              } else {
                                _moveDraggedNote(details.localPosition);
                              }
                            })
                            ..onLongPressEnd = ((_) => _finishPointerGesture())
                            ..onLongPressCancel = _finishPointerGesture,
                        ),
                  },
                  child: GestureDetector(
                    key: const Key('notation-canvas'),
                    behavior: HitTestBehavior.opaque,
                    onTapUp: _handleTapUp,
                    onSecondaryTapUp: _handleSecondaryTap,
                    onTertiaryTapUp: _handleMiddleTap,
                    child: RepaintBoundary(
                      child: SizedBox(
                        width: widget.geometry.contentWidth,
                        height: widget.geometry.contentHeight,
                        child: Stack(
                          children: [
                            RepaintBoundary(
                              child: CustomPaint(
                                size: Size(
                                  widget.geometry.contentWidth,
                                  widget.geometry.contentHeight,
                                ),
                                painter: NotationPainter(
                                  geometry: widget.geometry,
                                  palette: palette,
                                  devicePixelRatio:
                                      MediaQuery.devicePixelRatioOf(context),
                                  selectedMeasureId: widget.selectedMeasureId,
                                  beatStyle: StudioTypography.figure(
                                    palette,
                                    size: 19,
                                  ).copyWith(height: 1.1, letterSpacing: 0.2),
                                  subdivisionStyle: StudioTypography.figure(
                                    palette,
                                    size: 17,
                                  ).copyWith(height: 1.1, letterSpacing: 0.1),
                                  insertionCursorTick: playing
                                      ? null
                                      : widget.insertionCursorTick,
                                  hoveredRulerTick: _hoveredRulerTick,
                                ),
                              ),
                            ),
                            RepaintBoundary(
                              child: CustomPaint(
                                size: Size(
                                  widget.geometry.contentWidth,
                                  widget.geometry.contentHeight,
                                ),
                                painter: NotationNotesPainter(
                                  geometry: widget.geometry,
                                  palette: palette,
                                  selection: widget.selection,
                                  selectedNotes: _previewSelectedNotes,
                                  selectedGraceHitId: _selectedGraceHit?.hit.id,
                                ),
                              ),
                            ),
                            if (keyboardCell != null &&
                                _keyboardFocusNode.hasFocus)
                              Positioned.fromRect(
                                rect: keyboardCell.cellRect.deflate(2),
                                child: IgnorePointer(
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      border: Border.all(
                                        color: palette.textPrimary,
                                        width: 2,
                                      ),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                  ),
                                ),
                              ),
                            RepaintBoundary(
                              child: CustomPaint(
                                size: Size(
                                  widget.geometry.contentWidth,
                                  widget.geometry.contentHeight,
                                ),
                                painter: NotationInteractionPainter(
                                  geometry: widget.geometry,
                                  palette: palette,
                                  hoveredCell: _hoveredCell,
                                  selection: widget.selection,
                                  selectedNotes: _previewSelectedNotes,
                                  rangeSelectionRect: _rangeSelectionRect,
                                ),
                              ),
                            ),
                            for (final MeasureLayout target
                                in widget.geometry.measures)
                              if (_draggedMeasureId != null &&
                                  target.measure.id == _measureDropTargetId)
                                Positioned(
                                  left: target.left + 3,
                                  top: widget.geometry.gridTop + 3,
                                  width: math.max(0, target.width - 6),
                                  height:
                                      widget.geometry.contentHeight -
                                      widget.geometry.gridTop -
                                      6,
                                  child: IgnorePointer(
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        color: palette.textPrimary.withValues(
                                          alpha: .045,
                                        ),
                                        border: Border.all(
                                          color: palette.textPrimary.withValues(
                                            alpha: .38,
                                          ),
                                        ),
                                        borderRadius: BorderRadius.circular(7),
                                      ),
                                    ),
                                  ),
                                ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRulerOnly(StudioPalette palette) {
    final bool playing = ref.watch(
      playbackProvider.select((state) => state.playing),
    );
    final Size size = Size(
      widget.geometry.contentWidth,
      widget.geometry.gridTop,
    );
    return Semantics(
      label: 'Sequencer ruler',
      container: true,
      child: Listener(
        onPointerDown: (event) {
          _secondaryMarquee = (event.buttons & kSecondaryButton) != 0;
        },
        onPointerUp: (_) => _secondaryMarquee = false,
        onPointerCancel: (_) => _secondaryMarquee = false,
        child: MouseRegion(
          cursor: _hoveredRulerTick == null
              ? SystemMouseCursors.basic
              : SystemMouseCursors.click,
          onHover: _handleHover,
          onExit: _clearHover,
          child: RawGestureDetector(
            gestures: {
              _NoteDragPanGestureRecognizer:
                  GestureRecognizerFactoryWithHandlers<
                    _NoteDragPanGestureRecognizer
                  >(
                    () =>
                        _NoteDragPanGestureRecognizer(canStart: _canStartPan)
                          ..dragStartBehavior = DragStartBehavior.down,
                    (recognizer) => recognizer
                      ..onStart = _handlePanStart
                      ..onUpdate = _handlePanUpdate
                      ..onEnd = (_) {
                        _handlePanEnd();
                      }
                      ..onCancel = _cancelRangeSelection,
                  ),
            },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: _handleTapUp,
              onSecondaryTapUp: _handleSecondaryTap,
              onTertiaryTapUp: _handleMiddleTap,
              child: RepaintBoundary(
                child: CustomPaint(
                  size: size,
                  painter: NotationPainter(
                    geometry: widget.geometry,
                    palette: palette,
                    devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
                    selectedMeasureId: widget.selectedMeasureId,
                    beatStyle: StudioTypography.figure(
                      palette,
                      size: 19,
                    ).copyWith(height: 1.1, letterSpacing: 0.2),
                    subdivisionStyle: StudioTypography.figure(
                      palette,
                      size: 17,
                    ).copyWith(height: 1.1, letterSpacing: 0.1),
                    insertionCursorTick: playing
                        ? null
                        : widget.insertionCursorTick,
                    hoveredRulerTick: _hoveredRulerTick,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _semanticsLabel() {
    final DrumPattern pattern = widget.pattern;
    final int measures = pattern.measureCount;
    final int notes = pattern.totalNotes;
    final int voices = widget.geometry.instruments.length;
    return 'Drum notation grid. $measures ${measures == 1 ? 'measure' : 'measures'}, '
        '$voices ${voices == 1 ? 'voice' : 'voices'}, $notes ${notes == 1 ? 'note' : 'notes'}.';
  }
}

class _NoteDragPanGestureRecognizer extends PanGestureRecognizer {
  _NoteDragPanGestureRecognizer({required this.canStart})
    : super(
        allowedButtonsFilter: _allowsButton,
        supportedDevices: editDragDevices,
      );

  final bool Function(Offset position) canStart;
  static bool _allowsButton(int buttons) =>
      buttons == kPrimaryButton || buttons == kSecondaryButton;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    if (canStart(event.localPosition)) {
      super.addAllowedPointer(event);
    }
  }
}

class _GraceHitTarget {
  const _GraceHitTarget({
    required this.measureId,
    required this.noteId,
    required this.principal,
    required this.hit,
  });

  final String measureId;
  final String noteId;
  final DrumNote principal;
  final GraceHit hit;

  _GraceHitTarget copyWith({GraceHit? hit}) => _GraceHitTarget(
    measureId: measureId,
    noteId: noteId,
    principal: principal,
    hit: hit ?? this.hit,
  );
}
