import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../controllers/editor_controller.dart';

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
    required this.onMeasureTap,
    required this.onCellTap,
    required this.onCellContext,
    required this.onMeasureContext,
    this.onHoverInstrumentChanged,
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
  final ValueChanged<String> onMeasureTap;
  final ValueChanged<NotationCell> onCellTap;
  final void Function(NotationCell cell, Offset globalPosition) onCellContext;
  final void Function(String measureId, Offset globalPosition) onMeasureContext;
  final ValueChanged<String?>? onHoverInstrumentChanged;

  @override
  ConsumerState<NotationCanvas> createState() => _NotationCanvasState();
}

class _NotationCanvasState extends ConsumerState<NotationCanvas> {
  final FocusNode _keyboardFocusNode = FocusNode(debugLabel: 'step-sequencer');
  NotationCell? _hoveredCell;
  int? _hoveredRulerTick;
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

  @override
  void dispose() {
    _noteMoveController?.endNoteMoveGesture();
    _keyboardFocusNode.dispose();
    super.dispose();
  }

  bool _beginNoteDrag(Offset position) {
    final NotationCell? cell = _cellFor(position);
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
    _noteMoveController!.beginNoteMoveGesture();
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
    ref
        .read(editorControllerProvider.notifier)
        .beginRangeSelection(SelectionOrigin.grid);
    setState(() {
      _selectionStart = position;
      _selectionCurrent = position;
    });
  }

  Set<NoteSelection> _notesInFreeRect(Rect rect) {
    return <NoteSelection>{
      for (final MeasureLayout layout in widget.geometry.measures)
        for (final DrumNote note in layout.measure.notes)
          if (widget.geometry.rowIndexById.containsKey(note.instrumentId))
            if (rect.contains(
              Offset(
                layout.centerXForTick(note.musicalPosition.approximateTicks),
                widget.geometry.gridTop +
                    widget.geometry.rowIndexById[note.instrumentId]! *
                        widget.geometry.rowHeight +
                    widget.geometry.rowHeight / 2,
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
    for (final measure in widget.pattern.measures) {
      for (final note in measure.notes) {
        final double absoluteTick =
            measureStartTick + note.musicalPosition.approximateTicks;
        if (absoluteTick >= startTick && absoluteTick <= endTick) {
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
    if (range == null) return null;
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
        .selectNotes(
          notes,
          origin: createLoop ? SelectionOrigin.grid : SelectionOrigin.objects,
          range: range,
        );
    setState(() {
      _selectionStart = null;
      _selectionCurrent = null;
      _rulerSelection = false;
    });
  }

  void _cancelRangeSelection() {
    if (_selectionStart == null) return;
    setState(() {
      _selectionStart = null;
      _selectionCurrent = null;
      _rulerSelection = false;
    });
    ref.read(editorControllerProvider.notifier).clearSelection();
  }

  void _finishPointerGesture() {
    _finishMeasureDrag();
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

  /// Сначала ищет близкую реальную головку, затем ячейку: старые ноты доступны и на более грубой сетке.
  NotationCell? _cellFor(Offset position) {
    final cell = widget.geometry.cellAt(position);
    if (cell == null) return null;
    final layout = widget.geometry.measures[cell.measureIndex];
    DrumNote? closest;
    var distance = double.infinity;
    for (final n in cell.measure.notes.where(
      (n) => n.instrumentId == cell.instrument.id,
    )) {
      final d =
          (layout.centerXForTick(n.musicalPosition.approximateTicks) -
                  position.dx)
              .abs();
      final width = widget.geometry
          .cellRectFor(
            measureIndex: cell.measureIndex,
            rowIndex: cell.rowIndex,
            tick: n.tick,
          )
          .width;
      final radius = math.min(widget.geometry.rowHeight * .36, width * .4);
      if (d < distance && d <= math.max(12, radius)) {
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
    );
  }

  void _handleHover(PointerHoverEvent event) {
    final NotationCell? cell = _cellFor(event.localPosition);
    final int? rulerTick = _rulerTickAt(event.localPosition);
    if (cell == _hoveredCell && rulerTick == _hoveredRulerTick) {
      return;
    }
    if (_hoveredCell?.instrument.id != cell?.instrument.id) {
      widget.onHoverInstrumentChanged?.call(cell?.instrument.id);
    }
    setState(() {
      _hoveredCell = cell;
      _hoveredRulerTick = rulerTick;
    });
  }

  int? _rulerTickAt(Offset position) {
    if (!_isRulerPosition(position)) return null;
    final MeasureLayout? layout = widget.geometry.measureAtX(position.dx);
    if (layout == null) return null;
    int cellIndex = 0;
    double nearestDistance = double.infinity;
    for (var index = 0; index < layout.stepCount; index++) {
      final int tick = index * widget.geometry.grid.tickStep;
      final double distance = (position.dx - layout.centerXForTick(tick)).abs();
      if (distance < nearestDistance) {
        nearestDistance = distance;
        cellIndex = index;
      }
    }
    final int localTick = cellIndex * widget.geometry.grid.tickStep;
    final double markerX = layout.centerXForTick(localTick);
    const double midpointDeadZoneHalfWidth = 2;
    final double leftBoundary = cellIndex == 0
        ? layout.left
        : (layout.centerXForTick(
                        (cellIndex - 1) * widget.geometry.grid.tickStep,
                      ) +
                      markerX) /
                  2 +
              midpointDeadZoneHalfWidth;
    final double rightBoundary = cellIndex == layout.stepCount - 1
        ? layout.right
        : (markerX +
                      layout.centerXForTick(
                        (cellIndex + 1) * widget.geometry.grid.tickStep,
                      )) /
                  2 -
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
    return measureStartTick + localTick;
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
      if (widget.selectionOrigin != null &&
          !_isInsideRangeSelection(position)) {
        ref.read(editorControllerProvider.notifier).clearSelection();
      }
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
      controller.setGridInsertionCursor(
        measureId: layout.measure.id,
        tick: timelineTick - measureStartTick,
      );
      return;
    }

    final NotationCell? cell = _cellFor(position);
    if (cell != null && cell.measure.id != widget.selectedMeasureId) {
      widget.onMeasureTap(cell.measure.id);
    }
    final DrumNote? note = cell?.existingNote;
    if (cell != null &&
        note != null &&
        HardwareKeyboard.instance.isControlPressed) {
      _lastTappedCell = null;
      _lastCellTapTime = null;
      ref
          .read(editorControllerProvider.notifier)
          .toggleNoteSelection(measureId: cell.measure.id, noteId: note.id);
      return;
    }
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

  void _handleSecondaryTap(TapUpDetails details) {
    final NotationCell? cell = _cellFor(details.localPosition);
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

  void _handleMiddleTap(TapUpDetails details) {
    final NotationCell? cell = _cellFor(details.localPosition);
    if (cell == null) return;
    final DrumNote? note = cell.existingNote;
    if (note == null) return;
    ref
        .read(editorControllerProvider.notifier)
        .selectNote(measureId: cell.measure.id, noteId: note.id);
  }

  void _handleLongPress(LongPressStartDetails details) {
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
    if (_hasNoteAt(details.localPosition)) {
      _beginNoteDrag(details.localPosition);
    } else {
      _beginFreeSelection(details.localPosition);
    }
  }

  void _handlePanUpdate(DragUpdateDetails details) {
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
    _moveDraggedNote(details.localPosition);
  }

  void _handlePanEnd() {
    if (_selectionStart != null) {
      _finishFreeSelection();
    } else {
      _finishNoteDrag();
    }
  }

  bool _hasNoteAt(Offset position) {
    final NotationCell? cell = _cellFor(position);
    return cell?.existingNote != null;
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final StudioPalette palette = theme.extension<StudioPalette>()!;
    final playback = ref.watch(playbackProvider);
    final String semantics = _semanticsLabel();

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.arrowUp): () => ref
            .read(editorControllerProvider.notifier)
            .moveSelectedNoteGridRow(-1),
        const SingleActivator(LogicalKeyboardKey.arrowDown): () => ref
            .read(editorControllerProvider.notifier)
            .moveSelectedNoteGridRow(1),
      },
      child: Focus(
        focusNode: _keyboardFocusNode,
        child: Listener(
          onPointerDown: (_) => _keyboardFocusNode.requestFocus(),
          child: Semantics(
            label: semantics,
            hint: 'Click the ruler to position the paste cursor. Click an empty grid cell to add a hit. Click an existing hit to remove it.',
            container: true,
            child: ExcludeSemantics(
              child: MouseRegion(
                cursor: _draggedMeasureId != null || _draggedNoteId != null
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
                          ),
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
                                  insertionCursorTick: playback.playing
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
  _NoteDragPanGestureRecognizer({required this.canStart});

  final bool Function(Offset position) canStart;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    if ((event.buttons & kPrimaryButton) != 0 &&
        canStart(event.localPosition)) {
      super.addAllowedPointer(event);
    }
  }
}
