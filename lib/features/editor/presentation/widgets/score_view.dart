import 'dart:math' as math;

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

  Rect? _activeSelectionRect() {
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
      selectionRange: state.selectionRange,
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
                  _selectionStart = Offset(snappedX, details.localPosition.dy);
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
                            rangeRight > rangeLeft ? rangeRight : rangeLeft + 1,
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
              onSecondaryTapDown: (details) {
                final bool insideSelection = painter.isInsideRangeSelection(
                  details.localPosition,
                  state.selectionRange,
                );
                final NoteSelection? note = painter.noteAt(
                  details.localPosition,
                );
                final String? measureId =
                    painter.measureAt(details.localPosition);
                final bool preserveRangeSelection = note != null
                    ? insideSelection ||
                          note.measureId != state.selectedMeasureId
                    : measureId != null &&
                          measureId != state.selectedMeasureId;
                final bool dismissRangeSelection =
                    state.selectionOrigin != null &&
                    !preserveRangeSelection;
                if (dismissRangeSelection) {
                  ref
                      .read(editorControllerProvider.notifier)
                      .clearSelection();
                }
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
                final String? timeSignatureMeasureId =
                    painter.timeSignatureMeasureAt(details.localPosition);
                final NoteSelection? note = painter.noteAt(
                  details.localPosition,
                );
                final String? measureId =
                    painter.measureAt(details.localPosition);
                final bool preserveRangeSelection = note != null
                    ? insideSelection ||
                          note.measureId != state.selectedMeasureId
                    : (timeSignatureMeasureId != null &&
                          timeSignatureMeasureId != state.selectedMeasureId) ||
                          (measureId != null &&
                              measureId != state.selectedMeasureId);
                final bool dismissRangeSelection =
                    state.selectionOrigin != null &&
                    !preserveRangeSelection;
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
    );
  }
}
