import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../controllers/editor_controller.dart';

import 'package:flutter/foundation.dart';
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
    required this.onMeasureTap,
    required this.onCellTap,
    required this.onCellContext,
  });

  final NotationGeometry geometry;
  final DrumPattern pattern;
  final String selectedMeasureId;
  final NoteSelection? selection;
  final ValueChanged<String> onMeasureTap;
  final ValueChanged<NotationCell> onCellTap;
  final void Function(NotationCell cell, Offset globalPosition) onCellContext;

  @override
  ConsumerState<NotationCanvas> createState() => _NotationCanvasState();
}

class _NotationCanvasState extends ConsumerState<NotationCanvas> {
  NotationCell? _hoveredCell;
  bool _hoveringHeader = false;
  bool _erasing = false;
  EditorController? _eraseController;
  String? _draggedNoteId;
  EditorController? _noteMoveController;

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
    if (cell == _hoveredCell && header == _hoveringHeader) return;
    setState(() {
      _hoveredCell = cell;
      _hoveringHeader = header;
    });
  }

  void _clearHover(PointerExitEvent event) {
    if (_hoveredCell == null && !_hoveringHeader) return;
    setState(() {
      _hoveredCell = null;
      _hoveringHeader = false;
    });
  }

  /// Selects a measure header, adds a note to an empty cell, or removes a hit.
  void _handleTapUp(TapUpDetails details) {
    final MeasureLayout? header = widget.geometry.measureHeaderAt(
      details.localPosition,
    );
    if (header != null) {
      widget.onMeasureTap(header.measure.id);
      return;
    }
    final NotationCell? cell = _cellFor(details.localPosition);
    if (cell == null) return;
    final DrumNote? note = cell.measure.noteAt(cell.instrument.id, cell.tick);
    if (note != null) {
      ref
          .read(editorControllerProvider.notifier)
          .removeNote(measureId: cell.measure.id, noteId: note.id);
    } else {
      widget.onCellTap(cell);
    }
  }

  void _handleSecondaryTap(TapDownDetails details) {
    final NotationCell? cell = _cellFor(details.localPosition);
    if (cell == null) return;
    final DrumNote? note = cell.measure.noteAt(cell.instrument.id, cell.tick);
    if (note == null) return;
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
    _beginNoteDrag(details.localPosition);
  }

  void _handlePanUpdate(DragUpdateDetails details) {
    if (_erasing) return;
    _moveDraggedNote(details.localPosition);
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
      hint: 'Tap an empty grid cell to write a note. Tap an existing note to remove it.',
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
                    () => _NoteDragPanGestureRecognizer(canStart: _hasNoteAt),
                    (recognizer) => recognizer
                      ..onStart = _handlePanStart
                      ..onUpdate = _handlePanUpdate
                      ..onEnd = (_) {
                        _finishNoteDrag();
                      }
                      ..onCancel = _finishNoteDrag,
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
            child: GestureDetector(
              key: const Key('notation-canvas'),
              behavior: HitTestBehavior.opaque,
              onTapUp: _handleTapUp,
              onSecondaryTapDown: _handleSecondaryTap,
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
    if (canStart(event.localPosition)) super.addAllowedPointer(event);
  }
}
