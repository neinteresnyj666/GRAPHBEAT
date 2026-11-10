import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../playback/presentation/playback_controller.dart';
import '../../domain/entities/instrument.dart';
import '../../domain/entities/note.dart';
import '../../domain/entities/pattern.dart';
import '../controllers/editor_controller.dart';
import '../controllers/editor_state.dart';
import '../../domain/services/staff_rhythm.dart';
import '../painters/staff_painter.dart';
import '../painters/staff_glyphs.dart';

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
  StaffNotePreview? _notePreview;
  Offset? _lastHoverPosition;
  int? _announcedDurationTicks;
  Timer? _durationNoticeTimer;
  Offset? _selectionStart;
  Offset? _selectionCurrent;

  @override
  void dispose() {
    _durationNoticeTimer?.cancel();
    super.dispose();
  }

  Rect? _activeSelectionRect(StaffPainter painter, EditorState state) {
    final Offset? start = _selectionStart;
    final Offset? current = _selectionCurrent;
    if (start != null && current != null) {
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
    if (state.selectionRange != null && state.selectedNotes.isNotEmpty) {
      final TimelineRangeSelection displayRange =
          _rangeForNotes(state.selectedNotes, painter.pattern) ??
          state.selectionRange!;
      final Rect? range = painter.rangeSelectionRectForTimeline(displayRange);
      if (range == null) return null;
      final double startX = painter.xForTimelineTick(
        math.min(displayRange.startTick, displayRange.endTick),
      );
      final double endX = painter.xForTimelineTick(
        math.max(displayRange.startTick, displayRange.endTick),
      );
      final double leftPadding = _selectionSidePadding(
        painter,
        state,
        edgeX: startX,
        leftSide: true,
      );
      final double rightPadding = _selectionSidePadding(
        painter,
        state,
        edgeX: endX,
        leftSide: false,
      );
      return Rect.fromLTRB(
        range.left - leftPadding,
        range.top,
        range.right + rightPadding,
        range.bottom,
      );
    }
    return null;
  }

  bool _isInsideSelection(
    Offset point,
    StaffPainter painter,
    EditorState state,
  ) {
    final Rect? rect = _activeSelectionRect(painter, state);
    if (rect != null) {
      return rect.inflate(4).contains(point);
    }
    return painter.isInsideRangeSelection(point, state.selectionRange);
  }

  bool _coversAllScoreRows(
    double top,
    double bottom,
    Set<NoteSelection> selectedNotes,
    StaffPainter painter,
  ) {
    final double firstTick = painter.continuousTimelineTickForX(
      math.min(_selectionStart!.dx, _selectionCurrent!.dx),
    );
    final double lastTick = painter.continuousTimelineTickForX(
      math.max(_selectionStart!.dx, _selectionCurrent!.dx),
    );
    final double startTick = math.min(firstTick, lastTick);
    final double endTick = math.max(firstTick, lastTick);
    final List<double> noteYs = <double>[];
    var measureStartTick = 0;
    for (final measure in painter.pattern.measures) {
      for (final note in measure.notes) {
        final double absoluteTick = (measureStartTick + note.tick).toDouble();
        if (absoluteTick < startTick || absoluteTick > endTick) continue;
        final NoteSelection selection = NoteSelection(
          measureId: measure.id,
          noteId: note.id,
        );
        if (!selectedNotes.contains(selection)) return false;
        noteYs.add(
          (StaffPainter.staffLinesTop +
                  StaffRhythm.position(note.instrumentId) * 5) *
              StaffPainter.scale,
        );
      }
      measureStartTick += measure.lengthTicks;
    }
    if (noteYs.isEmpty || noteYs.toSet().length < 2) return false;
    final double firstNoteY = noteYs.reduce(math.min);
    final double lastNoteY = noteYs.reduce(math.max);
    return top <= firstNoteY && bottom >= lastNoteY;
  }

  double _selectionSidePadding(
    StaffPainter painter,
    EditorState state, {
    required double edgeX,
    required bool leftSide,
  }) {
    const double preferredPadding = 14;
    const double noteheadClearance = 10;
    double nearestOutsideNote = double.infinity;
    var measureStartTick = 0;
    for (final measure in painter.pattern.measures) {
      for (final note in measure.notes) {
        if (state.selectedNotes.contains(
          NoteSelection(measureId: measure.id, noteId: note.id),
        )) {
          continue;
        }
        final double noteX = painter.xForTimelineTick(
          (measureStartTick + note.tick).toDouble(),
        );
        final bool isOutside = leftSide ? noteX < edgeX : noteX > edgeX;
        if (isOutside) {
          nearestOutsideNote = math.min(
            nearestOutsideNote,
            (noteX - edgeX).abs(),
          );
        }
      }
      measureStartTick += measure.lengthTicks;
    }
    if (!nearestOutsideNote.isFinite) return preferredPadding;
    return math.min(
      preferredPadding,
      math.max(0.0, nearestOutsideNote - noteheadClearance),
    );
  }

  TimelineRangeSelection? _rangeForNotes(
    Set<NoteSelection> selectedNotes,
    DrumPattern pattern,
  ) {
    double? firstTick;
    double? lastTick;
    var measureStartTick = 0;
    for (final measure in pattern.measures) {
      for (final note in measure.notes) {
        if (!selectedNotes.contains(
          NoteSelection(measureId: measure.id, noteId: note.id),
        )) {
          continue;
        }
        final double absoluteTick = (measureStartTick + note.tick).toDouble();
        firstTick = firstTick == null
            ? absoluteTick
            : math.min(firstTick, absoluteTick);
        lastTick = lastTick == null
            ? absoluteTick
            : math.max(lastTick, absoluteTick);
      }
      measureStartTick += measure.lengthTicks;
    }
    if (firstTick == null || lastTick == null) return null;
    return TimelineRangeSelection(startTick: firstTick, endTick: lastTick);
  }

  TimelineRangeSelection? _loopRangeForNotes(
    Set<NoteSelection> selectedNotes,
    DrumPattern pattern,
  ) {
    double? firstTick;
    double? lastEndTick;
    var measureStartTick = 0;
    for (final measure in pattern.measures) {
      for (final note in measure.notes) {
        if (!selectedNotes.contains(
          NoteSelection(measureId: measure.id, noteId: note.id),
        )) {
          continue;
        }
        final double absoluteTick = (measureStartTick + note.tick).toDouble();
        final double absoluteEndTick = (measureStartTick + note.endTick)
            .toDouble();
        firstTick = firstTick == null
            ? absoluteTick
            : math.min(firstTick, absoluteTick);
        lastEndTick = lastEndTick == null
            ? absoluteEndTick
            : math.max(lastEndTick, absoluteEndTick);
      }
      measureStartTick += measure.lengthTicks;
    }
    if (firstTick == null || lastEndTick == null) return null;
    return TimelineRangeSelection(startTick: firstTick, endTick: lastEndTick);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(editorControllerProvider);
    final playback = ref.watch(playbackProvider);
    ref.listen<int>(
      editorControllerProvider.select(
        (editor) => editor.placementDurationRevision,
      ),
      (previous, next) {
        final int duration = ref
            .read(editorControllerProvider)
            .placementDurationTicks;
        _durationNoticeTimer?.cancel();
        setState(() => _announcedDurationTicks = duration);
        _durationNoticeTimer = Timer(const Duration(milliseconds: 1450), () {
          if (mounted) setState(() => _announcedDurationTicks = null);
        });
      },
    );
    final previewMapper = StaffPainter(
      pattern: state.scorePattern,
      palette: context.studio,
      grid: state.grid,
      zoom: state.zoom,
      voicing: state.voicing,
    );
    final StaffNotePreview? activePreview = _lastHoverPosition == null
        ? null
        : previewMapper.previewAt(
            _lastHoverPosition!,
            selectedMeasureId: state.selectedMeasureId,
            visibleInstruments: DrumKit.all,
            durationTicks: state.placementDurationTicks,
          );
    final Rect? selectionRect = _activeSelectionRect(previewMapper, state);
    final Set<NoteSelection> previewSelectedNotes = <NoteSelection>{
      ...state.selectedNotes,
      if (_selectionStart != null && selectionRect != null)
        ...previewMapper.notesInRect(selectionRect),
    };
    final painter = StaffPainter(
      pattern: state.scorePattern,
      palette: context.studio,
      grid: state.grid,
      selection: state.selection,
      selectedNotes: previewSelectedNotes,
      selectionRect: selectionRect,
      selectionRange: state.selectionRange,
      zoom: state.zoom,
      voicing: state.voicing,
      hoveredTimeSignatureMeasureId: _hoveredTimeSignatureMeasureId,
      notePreview: activePreview,
      previewDurationTicks: state.placementDurationTicks,
      playTick: playback.playing ? playback.tick : null,
    );
    return Semantics(
      label:
          'Drum score. ${state.voicing.description}. Instruments selected in Kit are included.',
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Padding(
            padding: EdgeInsets.only(
              left: context.isCompact ? 0 : 120,
              right: context.isCompact ? 0 : 24,
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: MouseRegion(
                onHover: (event) {
                  _lastHoverPosition = event.localPosition;
                  final measureId = painter.timeSignatureMeasureAt(
                    event.localPosition,
                  );
                  final preview = painter.previewAt(
                    event.localPosition,
                    selectedMeasureId: state.selectedMeasureId,
                    visibleInstruments: DrumKit.all,
                    durationTicks: state.placementDurationTicks,
                  );
                  if (measureId != _hoveredTimeSignatureMeasureId ||
                      preview != _notePreview) {
                    setState(() {
                      _hoveredTimeSignatureMeasureId = measureId;
                      _notePreview = preview;
                    });
                  }
                },
                onExit: (_) {
                  _lastHoverPosition = null;
                  if (_hoveredTimeSignatureMeasureId != null ||
                      _notePreview != null) {
                    setState(() {
                      _hoveredTimeSignatureMeasureId = null;
                      _notePreview = null;
                    });
                  }
                },
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onPanStart: (details) {
                    ref
                        .read(editorControllerProvider.notifier)
                        .beginRangeSelection(SelectionOrigin.score);
                    final Offset position = Offset(
                      details.localPosition.dx
                          .clamp(0.0, painter.width)
                          .toDouble(),
                      details.localPosition.dy
                          .clamp(0.0, StaffPainter.height * StaffPainter.scale)
                          .toDouble(),
                    );
                    setState(() {
                      _selectionStart = position;
                      _selectionCurrent = _selectionStart;
                    });
                  },
                  onPanUpdate: (details) {
                    setState(
                      () => _selectionCurrent = Offset(
                        details.localPosition.dx
                            .clamp(0.0, painter.width)
                            .toDouble(),
                        details.localPosition.dy
                            .clamp(
                              0.0,
                              StaffPainter.height * StaffPainter.scale,
                            )
                            .toDouble(),
                      ),
                    );
                  },
                  onPanEnd: (_) {
                    final Offset? start = _selectionStart;
                    final Offset? current = _selectionCurrent;
                    if (start != null && current != null) {
                      final double rangeLeft = math.min(start.dx, current.dx);
                      final double rangeRight = math.max(start.dx, current.dx);
                      final double rangeTop = math.min(start.dy, current.dy);
                      final double rangeBottom = math.max(start.dy, current.dy);
                      final Rect selectionRect = Rect.fromLTRB(
                        rangeLeft,
                        rangeTop,
                        rangeRight > rangeLeft ? rangeRight : rangeLeft + 1,
                        rangeBottom > rangeTop ? rangeBottom : rangeTop + 1,
                      );
                      final Set<NoteSelection> selectedNotes = painter
                          .notesInRect(selectionRect);
                      final bool createLoop = _coversAllScoreRows(
                        rangeTop,
                        rangeBottom,
                        selectedNotes,
                        painter,
                      );
                      final TimelineRangeSelection? range = createLoop
                          ? _rangeForNotes(selectedNotes, state.scorePattern)
                          : null;
                      final TimelineRangeSelection? loopRange = createLoop
                          ? _loopRangeForNotes(
                              selectedNotes,
                              state.scorePattern,
                            )
                          : null;
                      ref
                          .read(editorControllerProvider.notifier)
                          .selectNotes(
                            selectedNotes,
                            origin: createLoop
                                ? SelectionOrigin.score
                                : SelectionOrigin.objects,
                            range: range,
                            loopRange: loopRange,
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
                    ref
                        .read(editorControllerProvider.notifier)
                        .clearSelection();
                  },
                  onSecondaryTapUp: (details) {
                    final bool insideSelection = _isInsideSelection(
                      details.localPosition,
                      painter,
                      state,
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
                    final bool insideSelection = _isInsideSelection(
                      details.localPosition,
                      painter,
                      state,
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
                      final preview = measureId == state.selectedMeasureId
                          ? painter.previewAt(
                              details.localPosition,
                              selectedMeasureId: state.selectedMeasureId,
                              visibleInstruments: DrumKit.all,
                              durationTicks: state.placementDurationTicks,
                            )
                          : null;
                      if (preview?.existingNoteId case final noteId?) {
                        ref
                            .read(editorControllerProvider.notifier)
                            .selectNote(
                              measureId: preview!.measureId,
                              noteId: noteId,
                            );
                      } else if (preview != null) {
                        ref
                            .read(editorControllerProvider.notifier)
                            .addScoreNote(
                              measureId: preview.measureId,
                              instrument: preview.instrument,
                              tick: preview.tick,
                              durationTicks: state.placementDurationTicks,
                            );
                      } else if (measureId != null) {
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
          Positioned(
            left: 8,
            top: 8,
            child: IgnorePointer(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: Tween<Offset>(
                      begin: const Offset(-.16, 0),
                      end: Offset.zero,
                    ).animate(animation),
                    child: child,
                  ),
                ),
                child: _announcedDurationTicks == null
                    ? const SizedBox.shrink(key: ValueKey('hidden-duration'))
                    : _DurationAnnouncement(
                        key: ValueKey(_announcedDurationTicks),
                        durationTicks: _announcedDurationTicks!,
                        palette: context.studio,
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DurationAnnouncement extends StatelessWidget {
  const _DurationAnnouncement({
    super.key,
    required this.durationTicks,
    required this.palette,
  });

  final int durationTicks;
  final StudioPalette palette;

  @override
  Widget build(BuildContext context) {
    final String label = switch (durationTicks) {
      960 => 'Quarter note',
      480 => 'Eighth note',
      240 => 'Sixteenth note',
      120 => 'Thirty-second note',
      _ => 'Note',
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.surfaceElevated.withValues(alpha: .96),
        border: Border.all(color: palette.borderStrong),
        borderRadius: BorderRadius.circular(10),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: .24),
            blurRadius: 16,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 32,
              height: 34,
              child: CustomPaint(
                painter: _DurationNotePainter(
                  durationTicks: durationTicks,
                  color: palette.textPrimary,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                color: palette.textPrimary,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DurationNotePainter extends CustomPainter {
  const _DurationNotePainter({
    required this.durationTicks,
    required this.color,
  });

  final int durationTicks;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset head = Offset(9, size.height - 7);
    StaffGlyphs.head(
      canvas,
      head,
      DrumKit.snare,
      durationTicks,
      NoteArticulation.normal,
      color,
    );
    const Offset stemTip = Offset(15, 3);
    canvas.drawLine(
      Offset(head.dx + 5, head.dy - 1),
      stemTip,
      Paint()
        ..color = color
        ..strokeWidth = 1.5,
    );
    final int beams = switch (durationTicks) {
      960 => 0,
      480 => 1,
      240 => 2,
      120 => 3,
      _ => 0,
    };
    if (beams > 0) StaffGlyphs.flag(canvas, stemTip, beams, true, color);
  }

  @override
  bool shouldRepaint(covariant _DurationNotePainter oldDelegate) =>
      durationTicks != oldDelegate.durationTicks || color != oldDelegate.color;
}
