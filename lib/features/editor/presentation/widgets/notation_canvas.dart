import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../controllers/editor_controller.dart';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_typography.dart';
import '../../domain/entities/note.dart';
import '../../domain/entities/pattern.dart';
import '../controllers/editor_state.dart';
import '../layout/notation_geometry.dart';
import '../painters/notation_painter.dart';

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

  @override
  ConsumerState<NotationCanvas> createState() => _NotationCanvasState();
}

class _NotationCanvasState extends ConsumerState<NotationCanvas> {
  NotationCell? _hoveredCell;
  bool _hoveringHeader = false;
  int? _hoveredRulerTick;
  bool _erasing = false;
  EditorController? _eraseController;
  String? _draggedNoteId;
  EditorController? _noteMoveController;
  double? _rangeStartX;
  double? _rangeCurrentX;
  int? _secondaryPointer;
  Offset? _secondaryDownPosition;
  Offset? _secondaryCurrentPosition;
  bool _secondaryRangeActive = false;
  bool _suppressSecondaryTap = false;
  NotationCell? _lastTappedCell;
  DateTime? _lastCellTapTime;

  @override
  void dispose() {
    _eraseController?.endEraseGesture();
    _noteMoveController?.endNoteMoveGesture();
    super.dispose();
  }

  Offset? _lastErase;

  void _eraseAt(Offset point) {
    final from = _lastErase ?? point;
    final steps = math.max(1, ((point - from).distance / 4).ceil());
    for (var step = 0; step <= steps; step++) {
      final cell = _cellFor(Offset.lerp(from, point, step / steps)!);
      if (cell == null) continue;
      final note = cell.measure.noteAt(cell.instrument.id, cell.tick);
      if (note != null) {
        ref
            .read(editorControllerProvider.notifier)
            .removeNote(measureId: cell.measure.id, noteId: note.id);
      }
    }
    _lastErase = point;
  }

  void _finishErase() {
    if (!_erasing) return;
    ref.read(editorControllerProvider.notifier).endEraseGesture();
    setState(() {
      _erasing = false;
      _lastErase = null;
    });
  }

  bool _beginNoteDrag(Offset position) {
    final NotationCell? cell = _cellFor(position);
    if (cell == null) return false;
    final DrumNote? note = cell.measure.noteAt(cell.instrument.id, cell.tick);
    if (note == null) return false;
    _noteMoveController = ref.read(editorControllerProvider.notifier);
    _noteMoveController!.beginNoteMoveGesture();
    _draggedNoteId = note.id;
    _noteMoveController!.selectNote(
      measureId: cell.measure.id,
      noteId: note.id,
    );
    setState(() {});
    return true;
  }

  bool _isRulerPosition(Offset position) =>
      position.dy >= widget.geometry.measureHeaderHeight &&
      position.dy < widget.geometry.gridTop;

  bool _canStartPan(Offset position) =>
      _hasNoteAt(position) || _isRulerPosition(position);

  void _beginRangeSelection(Offset position) {
    final double x = _snapSelectionX(position.dx);
    ref
        .read(editorControllerProvider.notifier)
        .beginRangeSelection(SelectionOrigin.grid);
    setState(() {
      _rangeStartX = x;
      _rangeCurrentX = x;
    });
  }

  double _snapSelectionX(double x) {
    final double boundedX = x.clamp(0.0, widget.geometry.contentWidth);
    double closestX = 0;
    double closestDistance = double.infinity;
    for (final MeasureLayout layout in widget.geometry.measures) {
      final int cell = boundedX <= layout.left
          ? 0
          : boundedX >= layout.right
          ? layout.stepCount - 1
          : layout.cellIndexForX(boundedX, widget.geometry.grid) ?? 0;
      final double candidate = layout.centerXForTick(
        cell * widget.geometry.grid.tickStep,
      );
      final double distance = (candidate - boundedX).abs();
      if (distance < closestDistance) {
        closestDistance = distance;
        closestX = candidate;
      }
    }
    return closestX;
  }

  Set<NoteSelection> _notesInRange(double startX, double endX) {
    final double left = math.min(startX, endX);
    final double right = math.max(startX, endX);
    return <NoteSelection>{
      for (final MeasureLayout layout in widget.geometry.measures)
        for (final DrumNote note in layout.measure.notes)
          if (widget.geometry.rowIndexById.containsKey(note.instrumentId) &&
              layout.centerXForTick(note.tick) >= left &&
              layout.centerXForTick(note.tick) <= right)
            NoteSelection(measureId: layout.measure.id, noteId: note.id),
    };
  }

  Set<NoteSelection> _notesInFreeRect(Rect rect) {
    return <NoteSelection>{
      for (final MeasureLayout layout in widget.geometry.measures)
        for (final DrumNote note in layout.measure.notes)
          if (widget.geometry.rowIndexById.containsKey(note.instrumentId))
            if (rect.contains(
              Offset(
                layout.centerXForTick(note.tick),
                widget.geometry.gridTop +
                    widget.geometry.rowIndexById[note.instrumentId]! *
                        widget.geometry.rowHeight +
                    widget.geometry.rowHeight / 2,
              ),
            ))
              NoteSelection(measureId: layout.measure.id, noteId: note.id),
    };
  }

  Rect? get _rangeSelectionRect {
    final Offset? freeStart = _secondaryDownPosition;
    final Offset? freeCurrent = _secondaryCurrentPosition;
    if (_secondaryRangeActive && freeStart != null && freeCurrent != null) {
      final double left = math.min(freeStart.dx, freeCurrent.dx);
      final double top = math.min(freeStart.dy, freeCurrent.dy);
      final double right = math.max(freeStart.dx, freeCurrent.dx);
      final double bottom = math.max(freeStart.dy, freeCurrent.dy);
      return Rect.fromLTRB(
        left,
        top,
        math.max(right, left + 1),
        math.max(bottom, top + 1),
      );
    }
    final double? start = _rangeStartX;
    final double? current = _rangeCurrentX;
    if (start != null && current != null) {
      final double left = math.min(start, current);
      final double right = math.max(start, current);
      return Rect.fromLTRB(
        left,
        widget.geometry.measureHeaderHeight,
        math.max(right, left + 1),
        widget.geometry.contentHeight,
      );
    }
    final bool noteMarquee =
        widget.selectionOrigin == SelectionOrigin.gridMarquee ||
        widget.selectionOrigin == SelectionOrigin.scoreMarquee;
    final TimelineRangeSelection? range = noteMarquee
        ? widget.loopRange
        : widget.selectionRange;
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
    final double? start = _rangeStartX;
    final double? current = _rangeCurrentX;
    return start == null || current == null
        ? widget.selectedNotes
        : _notesInRange(start, current);
  }

  void _moveDraggedNote(Offset position) {
    final String? noteId = _draggedNoteId;
    if (noteId == null) return;
    final NotationCell? target = widget.geometry.cellAt(position);
    if (target == null) return;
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
    _noteMoveController = null;
    setState(() {});
  }

  void _finishRangeSelection() {
    final double? start = _rangeStartX;
    final double? current = _rangeCurrentX;
    if (start == null || current == null) return;
    final double startTick = widget.geometry.timelineTickForX(start);
    final double endTick = widget.geometry.timelineTickForX(current);
    ref
        .read(editorControllerProvider.notifier)
        .selectNotes(
          _notesInRange(start, current),
          origin: SelectionOrigin.grid,
          range: TimelineRangeSelection(startTick: startTick, endTick: endTick),
        );
    setState(() {
      _rangeStartX = null;
      _rangeCurrentX = null;
    });
  }

  void _finishFreeRangeSelection() {
    final Offset? start = _secondaryDownPosition;
    final Offset? current = _secondaryCurrentPosition;
    if (start == null || current == null) return;
    final Rect rect = Rect.fromLTRB(
      math.min(start.dx, current.dx),
      math.min(start.dy, current.dy),
      math.max(start.dx, current.dx),
      math.max(start.dy, current.dy),
    );
    ref
        .read(editorControllerProvider.notifier)
        .selectNotes(
          _notesInFreeRect(rect),
          origin: SelectionOrigin.gridMarquee,
          range: TimelineRangeSelection(
            startTick: widget.geometry.continuousTimelineTickForX(start.dx),
            endTick: widget.geometry.continuousTimelineTickForX(current.dx),
          ),
        );
  }

  void _handlePointerDown(PointerDownEvent event) {
    if (event.kind != PointerDeviceKind.mouse ||
        (event.buttons & kSecondaryMouseButton) == 0) {
      return;
    }
    _secondaryPointer = event.pointer;
    _secondaryDownPosition = event.localPosition;
    _secondaryRangeActive = false;
    _suppressSecondaryTap = false;
  }

  void _handlePointerMove(PointerMoveEvent event) {
    if (event.pointer != _secondaryPointer ||
        (event.buttons & kSecondaryMouseButton) == 0) {
      return;
    }
    final origin = _secondaryDownPosition;
    if (origin == null) return;
    if (!_secondaryRangeActive &&
        (event.localPosition - origin).distance >= 3) {
      ref
          .read(editorControllerProvider.notifier)
          .beginRangeSelection(SelectionOrigin.gridMarquee);
      _secondaryRangeActive = true;
      _suppressSecondaryTap = true;
      setState(() {
        _secondaryCurrentPosition = origin;
      });
    }
    if (_secondaryRangeActive) {
      setState(() {
        _secondaryCurrentPosition = Offset(
          event.localPosition.dx.clamp(0.0, widget.geometry.contentWidth),
          event.localPosition.dy.clamp(0.0, widget.geometry.contentHeight),
        );
      });
    }
  }

  void _handlePointerUp(PointerEvent event) {
    if (event.pointer != _secondaryPointer) return;
    if (_secondaryRangeActive) _finishFreeRangeSelection();
    _secondaryPointer = null;
    _secondaryDownPosition = null;
    _secondaryCurrentPosition = null;
    _secondaryRangeActive = false;
  }

  void _handlePointerCancel(PointerCancelEvent event) {
    if (event.pointer != _secondaryPointer) return;
    if (_secondaryRangeActive) {
      _cancelRangeSelection();
      ref.read(editorControllerProvider.notifier).clearSelection();
    }
    _secondaryPointer = null;
    _secondaryDownPosition = null;
    _secondaryCurrentPosition = null;
    _secondaryRangeActive = false;
  }

  void _cancelRangeSelection() {
    if (_rangeStartX == null) return;
    setState(() {
      _rangeStartX = null;
      _rangeCurrentX = null;
    });
  }

  void _finishPointerGesture() {
    if (_erasing) {
      _finishErase();
    } else {
      _finishNoteDrag();
    }
  }

  @override
  void didUpdateWidget(covariant NotationCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.geometry != widget.geometry) {
      // A zoom or grid change invalidates the pixel position under the cursor.
      _hoveredCell = null;
      _hoveringHeader = false;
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
      final d = (layout.centerXForTick(n.tick) - position.dx).abs();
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
    );
  }

  void _handleHover(PointerHoverEvent event) {
    final NotationCell? cell = _cellFor(event.localPosition);
    final bool header =
        widget.geometry.measureHeaderAt(event.localPosition) != null;
    final int? rulerTick = _rulerTickAt(event.localPosition);
    if (cell == _hoveredCell &&
        header == _hoveringHeader &&
        rulerTick == _hoveredRulerTick) {
      return;
    }
    setState(() {
      _hoveredCell = cell;
      _hoveringHeader = header;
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
    if (_hoveredCell == null && !_hoveringHeader && _hoveredRulerTick == null) {
      return;
    }
    setState(() {
      _hoveredCell = null;
      _hoveringHeader = false;
      _hoveredRulerTick = null;
    });
  }

  /// Selects a header, positions the paste cursor on the ruler, or edits a hit.
  void _handleTapUp(TapUpDetails details) {
    final Offset position = details.localPosition;
    final MeasureLayout? header = widget.geometry.measureHeaderAt(position);
    if (header != null) {
      _lastTappedCell = null;
      _lastCellTapTime = null;
      ref.read(editorControllerProvider.notifier).clearGridInsertionCursor();
      widget.onMeasureTap(header.measure.id);
      return;
    }

    if (_isRulerPosition(position)) {
      _lastTappedCell = null;
      _lastCellTapTime = null;
      final int? timelineTick = _rulerTickAt(position);
      final MeasureLayout? layout = widget.geometry.measureAtX(position.dx);
      if (layout == null || timelineTick == null) return;
      var measureStartTick = 0;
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
    final DrumNote? note = cell?.measure.noteAt(cell.instrument.id, cell.tick);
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
    if (_suppressSecondaryTap) {
      _suppressSecondaryTap = false;
      return;
    }
    final NotationCell? cell = _cellFor(details.localPosition);
    final DrumNote? note = cell?.measure.noteAt(cell.instrument.id, cell.tick);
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
    if (cell == null || note == null) return;
    widget.onCellContext(cell, details.globalPosition);
  }

  void _handleLongPress(LongPressStartDetails details) {
    final NotationCell? cell = _cellFor(details.localPosition);
    if (cell == null) return;
    final DrumNote? note = cell.measure.noteAt(cell.instrument.id, cell.tick);
    if (note != null) {
      _beginNoteDrag(details.localPosition);
      return;
    }
    _eraseController = ref.read(editorControllerProvider.notifier);
    _eraseController!.beginEraseGesture();
    setState(() {
      _erasing = true;
      _lastErase = details.localPosition;
    });
  }

  void _handlePanStart(DragStartDetails details) {
    if (_erasing) return;
    if (_hasNoteAt(details.localPosition)) {
      _beginNoteDrag(details.localPosition);
    } else if (_isRulerPosition(details.localPosition)) {
      _beginRangeSelection(details.localPosition);
    }
  }

  void _handlePanUpdate(DragUpdateDetails details) {
    if (_erasing) return;
    if (_rangeStartX != null) {
      setState(() {
        _rangeCurrentX = _snapSelectionX(details.localPosition.dx);
      });
      return;
    }
    _moveDraggedNote(details.localPosition);
  }

  void _handlePanEnd() {
    if (_rangeStartX != null) {
      _finishRangeSelection();
    } else {
      _finishNoteDrag();
    }
  }

  bool _hasNoteAt(Offset position) {
    final NotationCell? cell = _cellFor(position);
    return cell?.measure.noteAt(cell.instrument.id, cell.tick) != null;
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final StudioPalette palette = theme.extension<StudioPalette>()!;
    final String semantics = _semanticsLabel();

    return Semantics(
      label: semantics,
      hint: 'Click the ruler to position the paste cursor. Click an empty grid cell to add a hit. Click an existing hit to remove it.',
      container: true,
      child: ExcludeSemantics(
        child: MouseRegion(
          cursor: _erasing
              ? SystemMouseCursors.precise
              : _draggedNoteId != null
              ? SystemMouseCursors.grabbing
              : (_hoveredCell != null || _hoveringHeader)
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
                    () => _NoteDragPanGestureRecognizer(canStart: _canStartPan),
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
                        if (_erasing) {
                          _eraseAt(details.localPosition);
                        } else {
                          _moveDraggedNote(details.localPosition);
                        }
                      })
                      ..onLongPressEnd = ((_) => _finishPointerGesture())
                      ..onLongPressCancel = _finishPointerGesture,
                  ),
            },
            child: Listener(
              behavior: HitTestBehavior.translucent,
              onPointerDown: _handlePointerDown,
              onPointerMove: _handlePointerMove,
              onPointerUp: _handlePointerUp,
              onPointerCancel: _handlePointerCancel,
              child: GestureDetector(
                key: const Key('notation-canvas'),
                behavior: HitTestBehavior.opaque,
                onTapUp: _handleTapUp,
                onSecondaryTapUp: _handleSecondaryTap,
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
                              devicePixelRatio: MediaQuery.devicePixelRatioOf(
                                context,
                              ),
                              selectedMeasureId: widget.selectedMeasureId,
                              measureNumberStyle:
                                  StudioTypography.figure(
                                    palette,
                                    size: 14,
                                  ).copyWith(
                                    letterSpacing: 0.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                              timeSignatureStyle:
                                  StudioTypography.figure(
                                    palette,
                                    size: 12,
                                  ).copyWith(
                                    height: 0.95,
                                    fontWeight: FontWeight.w600,
                                  ),
                              beatStyle: StudioTypography.figure(
                                palette,
                                size: 19,
                              ).copyWith(height: 1.1, letterSpacing: 0.2),
                              subdivisionStyle: StudioTypography.figure(
                                palette,
                                size: 17,
                              ).copyWith(height: 1.1, letterSpacing: 0.1),
                              insertionCursorTick: widget.insertionCursorTick,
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
                      ],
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
