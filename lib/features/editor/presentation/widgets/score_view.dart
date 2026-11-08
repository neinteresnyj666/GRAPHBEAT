import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../playback/presentation/playback_controller.dart';
import '../../domain/entities/instrument.dart';
import '../../domain/entities/note.dart';
import '../controllers/editor_controller.dart';
import '../controllers/editor_state.dart';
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
  int? _secondaryPointer;
  Offset? _secondaryDownPosition;
  Offset? _secondaryCurrentPosition;
  bool _secondaryRangeActive = false;
  bool _suppressSecondaryTap = false;

  @override
  void dispose() {
    _durationNoticeTimer?.cancel();
    super.dispose();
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
                        final double rangeRight = math.max(
                          start.dx,
                          current.dx,
                        );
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
                      final bool insideSelection = painter
                          .isInsideRangeSelection(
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
                          state.selectionOrigin != null &&
                          !preserveRangeSelection;
                      if (dismissRangeSelection) {
                        ref
                            .read(editorControllerProvider.notifier)
                            .clearSelection();
                      }
                    },
                    onDoubleTapDown: (details) {
                      final measureId = painter.measureAt(
                        details.localPosition,
                      );
                      if (measureId != null) {
                        widget.onMeasureTimeRequest(
                          measureId,
                          details.globalPosition,
                        );
                      }
                    },
                    onTapUp: (details) {
                      final bool insideSelection = painter
                          .isInsideRangeSelection(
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
