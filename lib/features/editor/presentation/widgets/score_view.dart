import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_spacing.dart';
import '../../../playback/presentation/playback_controller.dart';
import '../controllers/editor_controller.dart';
import '../controllers/editor_state.dart';
import '../painters/staff_painter.dart';

/// Нотное представление всей партии; выбор головки передаётся общему controller.
class ScoreView extends ConsumerStatefulWidget {
  const ScoreView({super.key, required this.onMeasureTimeRequest});
  final void Function(String measureId, Offset globalPosition)
  onMeasureTimeRequest;

  @override
  ConsumerState<ScoreView> createState() => _ScoreViewState();
}

class _ScoreViewState extends ConsumerState<ScoreView> {
  String? _hoveredTimeSignatureMeasureId;
  Offset? _selectionStart;
  Offset? _selectionCurrent;
  int? _secondaryPointer;
  Offset? _secondaryDownPosition;
  Offset? _secondaryCurrentPosition;
  bool _secondaryRangeActive = false;
  bool _suppressSecondaryTap = false;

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

  void _handlePointerMove(PointerMoveEvent event, StaffPainter painter) {
    if (event.pointer != _secondaryPointer ||
        (event.buttons & kSecondaryMouseButton) == 0) {
      return;
    }
    final origin = _secondaryDownPosition;
    if (origin == null) return;
    if (!_secondaryRangeActive &&
        (event.localPosition - origin).distance >= 3) {
      final Offset freeStart = Offset(
        origin.dx.clamp(0.0, painter.width),
        origin.dy.clamp(0.0, StaffPainter.height),
      );
      ref
          .read(editorControllerProvider.notifier)
          .beginRangeSelection(SelectionOrigin.scoreMarquee);
      _secondaryRangeActive = true;
      _suppressSecondaryTap = true;
      setState(() {
        _secondaryCurrentPosition = freeStart;
      });
    }
    if (_secondaryRangeActive) {
      setState(
        () => _secondaryCurrentPosition = Offset(
          event.localPosition.dx.clamp(0.0, painter.width).toDouble(),
          event.localPosition.dy.clamp(0.0, StaffPainter.height).toDouble(),
        ),
      );
    }
  }

  void _handlePointerUp(PointerEvent event, StaffPainter painter) {
    if (event.pointer != _secondaryPointer) return;
    final Offset? start = _secondaryDownPosition;
    final Offset? current = _secondaryCurrentPosition;
    if (_secondaryRangeActive && start != null && current != null) {
      final double rangeLeft = math.min(start.dx, current.dx);
      final double rangeRight = math.max(start.dx, current.dx);
      final double rangeTop = math.min(start.dy, current.dy);
      final double rangeBottom = math.max(start.dy, current.dy);
      ref
          .read(editorControllerProvider.notifier)
          .selectNotes(
            painter.notesInRect(
              Rect.fromLTRB(
                rangeLeft,
                rangeTop,
                rangeRight > rangeLeft ? rangeRight : rangeLeft + 1,
                rangeBottom > rangeTop ? rangeBottom : rangeTop + 1,
              ),
            ),
            origin: SelectionOrigin.scoreMarquee,
            range: TimelineRangeSelection(
              startTick: painter.continuousTimelineTickForX(start.dx),
              endTick: painter.continuousTimelineTickForX(current.dx),
            ),
          );
    }
    setState(() {
      _secondaryPointer = null;
      _secondaryDownPosition = null;
      _secondaryCurrentPosition = null;
      _secondaryRangeActive = false;
    });
  }

  void _handlePointerCancel(PointerCancelEvent event) {
    if (event.pointer != _secondaryPointer) return;
    if (_secondaryRangeActive) {
      ref.read(editorControllerProvider.notifier).clearSelection();
    }
    setState(() {
      _selectionStart = null;
      _selectionCurrent = null;
      _secondaryPointer = null;
      _secondaryDownPosition = null;
      _secondaryCurrentPosition = null;
      _secondaryRangeActive = false;
    });
  }

  Rect? _activeSelectionRect() {
    if (_secondaryRangeActive) {
      final start = _secondaryDownPosition;
      final current = _secondaryCurrentPosition;
      if (start != null && current != null) {
        final left = math.min(start.dx, current.dx);
        final top = math.min(start.dy, current.dy);
        final right = math.max(start.dx, current.dx);
        final bottom = math.max(start.dy, current.dy);
        return Rect.fromLTRB(
          left,
          top,
          math.max(right, left + 1),
          math.max(bottom, top + 1),
        );
      }
    }
    final Offset? start = _selectionStart;
    final Offset? current = _selectionCurrent;
    if (start == null || current == null) return null;
    final double left = math.min(start.dx, current.dx);
    final double right = math.max(start.dx, current.dx);
    return Rect.fromLTRB(
      left,
      2,
      right > left ? right : left + 1,
      StaffPainter.height - 26,
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(editorControllerProvider);
    final playback = ref.watch(playbackProvider);
    final painter = StaffPainter(
      pattern: state.scorePattern,
      palette: context.studio,
      grid: state.grid,
      selection: state.selection,
      selectedNotes: state.selectedNotes,
      selectionRect: _activeSelectionRect(),
      selectionRange:
          state.selectionOrigin == SelectionOrigin.gridMarquee ||
              state.selectionOrigin == SelectionOrigin.scoreMarquee
          ? state.loopRange
          : state.selectionRange,
      zoom: state.zoom,
      voicing: state.voicing,
      hoveredTimeSignatureMeasureId: _hoveredTimeSignatureMeasureId,
      playTick: playback.playing ? playback.tick : null,
    );
    return Semantics(
      label:
          'Drum score. ${state.voicing.description}. Instruments selected in Kit are included.',
      child: Padding(
        padding: EdgeInsets.only(
          left: context.isCompact ? 0 : 120,
          right: context.isCompact ? 0 : 24,
        ),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: MouseRegion(
            onHover: (event) {
              final measureId = painter.timeSignatureMeasureAt(
                event.localPosition,
              );
              if (measureId != _hoveredTimeSignatureMeasureId) {
                setState(() => _hoveredTimeSignatureMeasureId = measureId);
              }
            },
            onExit: (_) {
              if (_hoveredTimeSignatureMeasureId != null) {
                setState(() => _hoveredTimeSignatureMeasureId = null);
              }
            },
            child: Listener(
              behavior: HitTestBehavior.translucent,
              onPointerDown: _handlePointerDown,
              onPointerMove: (event) => _handlePointerMove(event, painter),
              onPointerUp: (event) => _handlePointerUp(event, painter),
              onPointerCancel: _handlePointerCancel,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onPanStart: (details) {
                  ref
                      .read(editorControllerProvider.notifier)
                      .beginRangeSelection(SelectionOrigin.score);
                  final double snappedX = painter.snapXToNearestNote(
                    details.localPosition.dx,
                  );
                  setState(() {
                    _selectionStart = Offset(
                      snappedX,
                      details.localPosition.dy,
                    );
                    _selectionCurrent = _selectionStart;
                  });
                },
                onPanUpdate: (details) {
                  setState(
                    () => _selectionCurrent = Offset(
                      painter.snapXToNearestNote(details.localPosition.dx),
                      details.localPosition.dy,
                    ),
                  );
                },
                onPanEnd: (_) {
                  final Offset? start = _selectionStart;
                  final Offset? current = _selectionCurrent;
                  if (start != null && current != null) {
                    final double rangeLeft = math.min(start.dx, current.dx);
                    final double rangeRight = math.max(start.dx, current.dx);
                    ref
                        .read(editorControllerProvider.notifier)
                        .selectNotes(
                          painter.notesInRect(
                            Rect.fromLTRB(
                              rangeLeft,
                              0,
                              rangeRight > rangeLeft
                                  ? rangeRight
                                  : rangeLeft + 1,
                              StaffPainter.height,
                            ),
                          ),
                          origin: SelectionOrigin.score,
                          range: TimelineRangeSelection(
                            startTick: painter.timelineTickForX(start.dx),
                            endTick: painter.timelineTickForX(current.dx),
                          ),
                        );
                  }
                  setState(() {
                    _selectionStart = null;
                    _selectionCurrent = null;
                  });
                },
                onPanCancel: () {
                  setState(() {
                    _selectionStart = null;
                    _selectionCurrent = null;
                  });
                },
                onSecondaryTapUp: (details) {
                  if (_suppressSecondaryTap) {
                    _suppressSecondaryTap = false;
                    return;
                  }
                  final bool insideSelection = painter.isInsideRangeSelection(
                    details.localPosition,
                    state.selectionRange,
                  );
                  final NoteSelection? note = painter.noteAt(
                    details.localPosition,
                  );
                  final String? measureId = painter.measureAt(
                    details.localPosition,
                  );
                  final bool preserveRangeSelection = note != null
                      ? state.selectedNotes.contains(note) ||
                            insideSelection ||
                            note.measureId != state.selectedMeasureId
                      : measureId != null &&
                            measureId != state.selectedMeasureId;
                  final bool dismissRangeSelection =
                      state.selectionOrigin != null && !preserveRangeSelection;
                  if (dismissRangeSelection) {
                    ref
                        .read(editorControllerProvider.notifier)
                        .clearSelection();
                  }
                },
                onDoubleTapDown: (details) {
                  final measureId = painter.measureAt(details.localPosition);
                  if (measureId != null) {
                    widget.onMeasureTimeRequest(
                      measureId,
                      details.globalPosition,
                    );
                  }
                },
                onTapUp: (details) {
                  final bool insideSelection = painter.isInsideRangeSelection(
                    details.localPosition,
                    state.selectionRange,
                  );
                  final String? timeSignatureMeasureId = painter
                      .timeSignatureMeasureAt(details.localPosition);
                  final NoteSelection? note = painter.noteAt(
                    details.localPosition,
                  );
                  final String? measureId = painter.measureAt(
                    details.localPosition,
                  );
                  final bool preserveRangeSelection = note != null
                      ? state.selectedNotes.contains(note) ||
                            insideSelection ||
                            note.measureId != state.selectedMeasureId
                      : (timeSignatureMeasureId != null &&
                                timeSignatureMeasureId !=
                                    state.selectedMeasureId) ||
                            (measureId != null &&
                                measureId != state.selectedMeasureId);
                  final bool dismissRangeSelection =
                      state.selectionOrigin != null && !preserveRangeSelection;
                  if (dismissRangeSelection) {
                    ref
                        .read(editorControllerProvider.notifier)
                        .clearSelection();
                  }
                  if (timeSignatureMeasureId != null) {
                    widget.onMeasureTimeRequest(
                      timeSignatureMeasureId,
                      details.globalPosition,
                    );
                    return;
                  }
                  if (note != null) {
                    ref
                        .read(editorControllerProvider.notifier)
                        .selectNote(
                          measureId: note.measureId,
                          noteId: note.noteId,
                        );
                  } else {
                    if (measureId != null) {
                      ref
                          .read(editorControllerProvider.notifier)
                          .selectMeasure(
                            measureId,
                            preserveRangeSelection:
                                measureId != state.selectedMeasureId,
                          );
                    }
                  }
                },
                child: CustomPaint(
                  key: const Key('staff-score'),
                  painter: painter,
                  size: Size(painter.width, StaffPainter.height),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
