import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utilities/browser_wheel_event.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_typography.dart';
import '../../domain/entities/measure.dart';
import '../../domain/entities/musical_position.dart';
import '../../domain/entities/pattern.dart';
import '../../domain/entities/tempo_region.dart';
import '../../domain/services/staff_rhythm.dart';
import '../../../playback/presentation/playback_controller.dart';
import '../controllers/editor_controller.dart';
import '../controllers/editor_state.dart';
import '../painters/staff_painter.dart';

/// Multi-system score overview. It uses the same engraving painter and pattern
/// snapshot as the editor, while measure selection/editing stays in the shared
/// editor controller.
class NotationSheetView extends ConsumerStatefulWidget {
  const NotationSheetView({
    super.key,
    this.active = true,
    required this.pattern,
    required this.zoom,
    required this.selectedMeasureId,
    required this.onMeasureSelected,
    required this.onClearSelection,
    required this.onEditMeasure,
    required this.onMeasureContext,
    required this.onZoomStep,
  });

  final DrumPattern pattern;
  final bool active;
  final double zoom;
  final String selectedMeasureId;
  final ValueChanged<String> onMeasureSelected;
  final VoidCallback onClearSelection;
  final ValueChanged<String> onEditMeasure;
  final void Function(String measureId, Offset globalPosition) onMeasureContext;

  /// Positive values zoom in; negative values zoom out by one UI step.
  final ValueChanged<int> onZoomStep;

  @override
  ConsumerState<NotationSheetView> createState() => _NotationSheetViewState();
}

class _NotationSheetViewState extends ConsumerState<NotationSheetView> {
  final GlobalKey _sheetKey = GlobalKey();
  String? _hoveredMeasureId;
  String? _doubleTapMeasureId;
  VoidCallback? _removeWheelListener;
  double _wheelRemainder = 0;
  bool _measureSelectionCleared = false;
  Offset? _selectionStart;
  Offset? _selectionCurrent;
  int? _selectionSystemIndex;

  Rect? get _selectionRect {
    final Offset? start = _selectionStart;
    final Offset? current = _selectionCurrent;
    if (start == null || current == null) return null;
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

  void _clearSheetSelection() {
    setState(() {
      _measureSelectionCleared = true;
      _selectionStart = null;
      _selectionCurrent = null;
      _selectionSystemIndex = null;
    });
    widget.onClearSelection();
  }

  @override
  void initState() {
    super.initState();
    _removeWheelListener = BrowserWheelEvent.listen(_handleDomWheel);
  }

  void _handleDomWheel(BrowserWheelEvent wheel) {
    if (!mounted ||
        !widget.active ||
        ModalRoute.of(context)?.isCurrent == false) {
      return;
    }
    if (!wheel.alt || wheel.control || wheel.shift) return;
    final RenderObject? object = _sheetKey.currentContext?.findRenderObject();
    if (object is! RenderBox) return;
    final Offset local = object.globalToLocal(wheel.position);
    if (!(Offset.zero & object.size).contains(local)) return;

    final double delta = wheel.pixels(object.size.height);
    if (delta == 0) return;

    wheel.consume();
    _wheelRemainder += delta;
    const double deltaPerStep = 80;
    final int steps = (_wheelRemainder / deltaPerStep).truncate();
    if (steps == 0) return;
    _wheelRemainder -= steps * deltaPerStep;
    // Keep high-resolution trackpads smooth while preventing one event from
    // jumping across the complete zoom range.
    widget.onZoomStep(-steps.clamp(-4, 4));
  }

  @override
  void didUpdateWidget(covariant NotationSheetView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedMeasureId != widget.selectedMeasureId) {
      _measureSelectionCleared = false;
    }
  }

  @override
  void dispose() {
    _removeWheelListener?.call();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final StudioPalette palette = context.studio;
    final EditorState editorState = ref.watch(editorControllerProvider);
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool compact = constraints.maxWidth < 700;
        final double horizontalPadding = compact ? 12 : 28;
        final double contentInset = compact ? 8 : 18;
        final double devicePixelRatio = MediaQuery.devicePixelRatioOf(context);
        final double rawStaffHeight = StaffPainter.height * StaffPainter.scale;
        final double staffHeight =
            (rawStaffHeight * devicePixelRatio).ceil() / devicePixelRatio;
        final double preferredSystemGap = compact ? 14 : 24;
        final double systemPitch =
            ((rawStaffHeight + preferredSystemGap) * devicePixelRatio).round() /
            devicePixelRatio;
        final double systemGap = systemPitch - staffHeight;
        final double availableWidth = math.max(
          1,
          constraints.maxWidth - horizontalPadding * 2 - contentInset * 2,
        );
        final StaffPainter measureMetrics = StaffPainter(
          pattern: widget.pattern,
          palette: palette,
          zoom: widget.zoom,
          devicePixelRatio: devicePixelRatio,
          voicing: editorState.voicing,
        );
        final List<_SheetSystem> systems = _layoutSystems(
          widget.pattern,
          measureMetrics,
          availableWidth,
        );
        final displayTempoMarks = _displayTempoMarks(widget.pattern);

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _clearSheetSelection,
          child: Container(
            key: _sheetKey,
            margin: EdgeInsets.fromLTRB(
              horizontalPadding,
              compact ? 8 : 14,
              horizontalPadding,
              compact ? 8 : 14,
            ),
            decoration: BoxDecoration(
              color: palette.canvas,
              border: Border.all(
                color: palette.borderStrong.withValues(alpha: .7),
              ),
              borderRadius: BorderRadius.circular(14),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(13),
              child: ListView.builder(
                key: PageStorageKey<String>(
                  'notation-sheet-${widget.pattern.id}',
                ),
                padding: EdgeInsets.symmetric(
                  horizontal: contentInset,
                  vertical: compact ? 12 : 18,
                ),
                itemExtent: staffHeight + systemGap,
                itemCount: systems.length,
                itemBuilder: (context, index) => Padding(
                  padding: EdgeInsets.only(bottom: systemGap),
                  child: _buildSystem(
                    context,
                    systems[index],
                    palette,
                    displayTempoMarks,
                    staffHeight,
                    editorState,
                    availableWidth,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildSystem(
    BuildContext context,
    _SheetSystem system,
    StudioPalette palette,
    Map<int, int> displayTempoMarks,
    double staffHeight,
    EditorState editorState,
    double availableWidth,
  ) {
    final DrumPattern fragment = _fragmentFor(
      system,
      widget.pattern,
      displayTempoMarks,
    );
    final bool showTempoAtStart =
        system.startTick == 0 ||
        displayTempoMarks.containsKey(system.startTick);
    final StaffPainter painter = StaffPainter(
      pattern: fragment,
      palette: palette,
      grid: widget.pattern.grid,
      zoom: widget.zoom,
      devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
      voicing: editorState.voicing,
      highlightedMeasureId: _measureSelectionCleared
          ? null
          : widget.selectedMeasureId,
      hoveredMeasureId: _hoveredMeasureId,
      measureNumberOffset: system.firstMeasureIndex,
      showTempoAtStart: showTempoAtStart,
      firstMeasureContinuesSection: system.continuesSection,
    );
    final Set<NoteSelection> selectedNotes =
        <NoteSelection>{
              ...editorState.selectedNotes,
              if (editorState.selection != null) editorState.selection!,
            }
            .where(
              (NoteSelection selection) => system.measures.any(
                (Measure measure) => measure.id == selection.measureId,
              ),
            )
            .toSet();
    final Rect? dragRect = _selectionSystemIndex == system.firstMeasureIndex
        ? _selectionRect
        : null;
    final Rect? selectionRect =
        dragRect ?? painter.boundsForNotes(selectedNotes);
    final double painterWidth = math.max(painter.width, 180);
    final score = SizedBox(
      width: math.max(painterWidth, 1),
      height: staffHeight,
      child: MouseRegion(
        onHover: (PointerHoverEvent event) {
          final String? measureId = painter.measureAtStaff(event.localPosition);
          if (measureId != _hoveredMeasureId) {
            setState(() => _hoveredMeasureId = measureId);
          }
        },
        onExit: (_) {
          if (_hoveredMeasureId != null) {
            setState(() => _hoveredMeasureId = null);
          }
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanStart: (DragStartDetails details) {
            final Offset point = Offset(
              details.localPosition.dx.clamp(0.0, painterWidth).toDouble(),
              details.localPosition.dy.clamp(0.0, staffHeight).toDouble(),
            );
            if (painter.measureAtStaff(point) == null) {
              setState(() {
                _selectionStart = null;
                _selectionCurrent = null;
                _selectionSystemIndex = null;
              });
              return;
            }
            ref
                .read(editorControllerProvider.notifier)
                .beginRangeSelection(SelectionOrigin.score);
            setState(() {
              _selectionStart = point;
              _selectionCurrent = point;
              _selectionSystemIndex = system.firstMeasureIndex;
            });
          },
          onPanUpdate: (DragUpdateDetails details) {
            if (_selectionSystemIndex != system.firstMeasureIndex) return;
            setState(() {
              _selectionCurrent = Offset(
                details.localPosition.dx.clamp(0.0, painterWidth).toDouble(),
                details.localPosition.dy.clamp(0.0, staffHeight).toDouble(),
              );
            });
          },
          onPanEnd: (_) => _finishSystemSelection(
            painter: painter,
            state: editorState,
            system: system,
          ),
          onPanCancel: () {
            setState(() {
              _selectionStart = null;
              _selectionCurrent = null;
              _selectionSystemIndex = null;
            });
            ref.read(editorControllerProvider.notifier).clearSelection();
          },
          onTapUp: (TapUpDetails details) {
            final String? measureId = painter.measureAtStaff(
              details.localPosition,
            );
            if (measureId != null) {
              if (_measureSelectionCleared) {
                setState(() => _measureSelectionCleared = false);
              }
              widget.onMeasureSelected(measureId);
            } else {
              _clearSheetSelection();
            }
          },
          onDoubleTapDown: (TapDownDetails details) {
            _doubleTapMeasureId = painter.measureAtStaff(details.localPosition);
            if (_doubleTapMeasureId != null) {
              if (_measureSelectionCleared) {
                setState(() => _measureSelectionCleared = false);
              }
              widget.onMeasureSelected(_doubleTapMeasureId!);
            }
          },
          onDoubleTap: () {
            final String? measureId = _doubleTapMeasureId;
            _doubleTapMeasureId = null;
            if (measureId != null) widget.onEditMeasure(measureId);
          },
          onSecondaryTapUp: (TapUpDetails details) {
            final String? measureId = painter.measureAtStaff(
              details.localPosition,
            );
            if (measureId != null) {
              widget.onMeasureContext(measureId, details.globalPosition);
            }
          },
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              RepaintBoundary(
                child: CustomPaint(
                  painter: StaffPainter(
                    pattern: fragment,
                    palette: palette,
                    grid: widget.pattern.grid,
                    zoom: widget.zoom,
                    devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
                    voicing: editorState.voicing,
                    selectedNotes: selectedNotes,
                    selectionRect: selectionRect,
                    highlightedMeasureId: _measureSelectionCleared
                        ? null
                        : widget.selectedMeasureId,
                    hoveredMeasureId: _hoveredMeasureId,
                    measureNumberOffset: system.firstMeasureIndex,
                    showTempoAtStart: showTempoAtStart,
                    firstMeasureContinuesSection: system.continuesSection,
                  ),
                ),
              ),
              _SheetPlayhead(
                system: system,
                metrics: painter,
                color: palette.textPrimary,
              ),
              CustomPaint(
                painter: _MeasureFocusPainter(
                  measureMetrics: painter,
                  selectedMeasureId: _measureSelectionCleared
                      ? ''
                      : widget.selectedMeasureId,
                  hoveredMeasureId: _hoveredMeasureId,
                  palette: palette,
                ),
              ),
              ..._measureKeyboardTargets(system, painter, palette),
            ],
          ),
        ),
      ),
    );
    if (painterWidth + .01 > availableWidth) {
      return _ScrollableSheetSystem(
        key: ValueKey(system.measures.first.id),
        child: score,
      );
    }
    return Center(child: score);
  }

  List<Widget> _measureKeyboardTargets(
    _SheetSystem system,
    StaffPainter painter,
    StudioPalette palette,
  ) {
    var left = 60 * StaffPainter.scale;
    final targets = <Widget>[];
    for (final (index, measure) in system.measures.indexed) {
      final width = painter.barWidth(index) * StaffPainter.scale;
      targets.add(
        _measureKeyboardTarget(system, index, measure, left, width, palette),
      );
      left += width;
    }
    return targets;
  }

  Widget _measureKeyboardTarget(
    _SheetSystem system,
    int index,
    Measure measure,
    double left,
    double width,
    StudioPalette palette,
  ) {
    final number = system.firstMeasureIndex + index + 1;
    void edit() => widget.onEditMeasure(measure.id);
    return Positioned(
      key: ValueKey('sheet-measure-${number - 1}'),
      left: left,
      top: 38 * StaffPainter.scale,
      width: width,
      height: 147 * StaffPainter.scale,
      child: _MeasureKeyboardTarget(
        label: 'Edit measure $number',
        selected:
            !_measureSelectionCleared && widget.selectedMeasureId == measure.id,
        onActivate: edit,
        color: palette.textPrimary,
      ),
    );
  }

  void _finishSystemSelection({
    required StaffPainter painter,
    required EditorState state,
    required _SheetSystem system,
  }) {
    final Rect? rect = _selectionRect;
    if (rect == null) return;
    final Set<NoteSelection> selected = painter.notesInRect(rect);
    final List<double> instrumentY = state.visibleInstrumentIds
        .map(
          (String id) =>
              (StaffPainter.staffLinesTop + StaffRhythm.position(id) * 5) *
              StaffPainter.scale,
        )
        .toList(growable: false);
    final bool coversAllRows =
        selected.isNotEmpty &&
        instrumentY.isNotEmpty &&
        rect.top <= instrumentY.reduce(math.min) &&
        rect.bottom >= instrumentY.reduce(math.max);
    final bool createsLoop = coversAllRows;
    final TimelineRangeSelection? selectionRange = _rangeForSelectedNotes(
      selected,
    );
    final TimelineRangeSelection? loopRange = createsLoop
        ? _loopRangeForSelectedNotes(selected, state)
        : null;
    ref
        .read(editorControllerProvider.notifier)
        .selectNotes(
          selected,
          origin: createsLoop
              ? SelectionOrigin.score
              : SelectionOrigin.scoreObjects,
          range: selectionRange,
          loopRange: loopRange,
        );
    setState(() {
      _selectionStart = null;
      _selectionCurrent = null;
      _selectionSystemIndex = null;
    });
  }

  TimelineRangeSelection? _rangeForSelectedNotes(Set<NoteSelection> selected) {
    double? firstTick;
    double? lastTick;
    var measureStart = 0;
    for (final Measure measure in widget.pattern.measures) {
      for (final note in measure.notes) {
        if (!selected.contains(
          NoteSelection(measureId: measure.id, noteId: note.id),
        )) {
          continue;
        }
        final double tick =
            measureStart + note.musicalPosition.approximateTicks;
        firstTick = firstTick == null ? tick : math.min(firstTick, tick);
        lastTick = lastTick == null ? tick : math.max(lastTick, tick);
      }
      measureStart += measure.lengthTicks;
    }
    if (firstTick == null || lastTick == null) return null;
    return TimelineRangeSelection(startTick: firstTick, endTick: lastTick);
  }

  TimelineRangeSelection? _loopRangeForSelectedNotes(
    Set<NoteSelection> selected,
    EditorState state,
  ) {
    double? firstTick;
    double? lastEndTick;
    var measureStart = 0;
    for (final Measure measure in widget.pattern.measures) {
      final Map<String, MusicalPosition> engravedEnds =
          StaffRhythm.engravedNoteEndPositions(
            measure,
            state.voicing,
            state.grid,
          );
      for (final note in measure.notes) {
        if (!selected.contains(
          NoteSelection(measureId: measure.id, noteId: note.id),
        )) {
          continue;
        }
        final double onset =
            measureStart + note.musicalPosition.approximateTicks;
        final MusicalPosition? noteEnd = engravedEnds[note.id];
        if (noteEnd == null) continue;
        final double end = measureStart + noteEnd.approximateTicks;
        firstTick = firstTick == null ? onset : math.min(firstTick, onset);
        lastEndTick = lastEndTick == null ? end : math.max(lastEndTick, end);
      }
      measureStart += measure.lengthTicks;
    }
    if (firstTick == null || lastEndTick == null) return null;
    return TimelineRangeSelection(startTick: firstTick, endTick: lastEndTick);
  }

  List<_SheetSystem> _layoutSystems(
    DrumPattern pattern,
    StaffPainter metrics,
    double availableWidth,
  ) {
    final List<_SheetSystem> systems = <_SheetSystem>[];
    int firstIndex = 0;
    int startTick = 0;
    while (firstIndex < pattern.measureCount) {
      int endIndex = firstIndex;
      double usedWidth = 72 * StaffPainter.scale;
      while (endIndex < pattern.measureCount) {
        final double nextWidth =
            metrics.barWidth(endIndex) * StaffPainter.scale;
        if (endIndex > firstIndex && usedWidth + nextWidth > availableWidth) {
          break;
        }
        usedWidth += nextWidth;
        endIndex++;
      }
      endIndex = math.max(endIndex, firstIndex + 1);
      final List<Measure> measures = pattern.measures.sublist(
        firstIndex,
        endIndex,
      );
      final int endTick =
          startTick +
          measures.fold<int>(
            0,
            (int sum, Measure measure) => sum + measure.lengthTicks,
          );
      final String? firstSection = measures.first.sectionName;
      final bool continuesSection =
          firstIndex > 0 &&
          firstSection != null &&
          pattern.measures[firstIndex - 1].sectionName == firstSection;
      systems.add(
        _SheetSystem(
          firstMeasureIndex: firstIndex,
          startTick: startTick,
          endTick: endTick,
          measures: measures,
          continuesSection: continuesSection,
        ),
      );
      startTick = endTick;
      firstIndex = endIndex;
    }
    return systems;
  }

  /// BPM changes take effect at their exact tick in playback. In sheet
  /// notation, a change made inside a measure is announced at the next barline
  /// so the marking remains aligned with the measure it governs visually.
  Map<int, int> _displayTempoMarks(DrumPattern source) {
    final Map<int, int> marks = <int, int>{};
    for (final TempoMark mark in source.tempoMarks) {
      if (mark.tick == 0) continue;
      var measureStart = 0;
      var displayTick = mark.tick;
      for (final Measure measure in source.measures) {
        final int measureEnd = measureStart + measure.lengthTicks;
        if (mark.tick == measureStart) {
          displayTick = measureStart;
          break;
        }
        if (mark.tick < measureEnd) {
          displayTick = measureEnd;
          break;
        }
        measureStart = measureEnd;
      }
      if (displayTick < source.totalTicks) {
        marks[displayTick] = source.tempoAtTick(displayTick);
      }
    }
    // Several changes inside one measure collapse to its final tempo at the
    // following barline. Drop labels that would merely repeat the prior BPM.
    final List<int> ticks = marks.keys.toList()..sort();
    final Map<int, int> visibleMarks = <int, int>{};
    var activeTempo = source.tempoAtTick(0);
    for (final int tick in ticks) {
      final int bpm = marks[tick]!;
      if (bpm == activeTempo) continue;
      visibleMarks[tick] = bpm;
      activeTempo = bpm;
    }
    return visibleMarks;
  }

  DrumPattern _fragmentFor(
    _SheetSystem system,
    DrumPattern source,
    Map<int, int> displayTempoMarks,
  ) {
    final int startTick = system.startTick;
    final int endTick = system.endTick;
    final List<MapEntry<int, int>> systemTempoMarks =
        displayTempoMarks.entries
            .where(
              (MapEntry<int, int> entry) =>
                  entry.key > startTick && entry.key < endTick,
            )
            .toList(growable: false)
          ..sort((a, b) => a.key.compareTo(b.key));
    final List<TempoRegion> regions = <TempoRegion>[
      for (var index = 0; index < systemTempoMarks.length; index++)
        TempoRegion(
          startTick: systemTempoMarks[index].key - startTick,
          endTick: index + 1 < systemTempoMarks.length
              ? systemTempoMarks[index + 1].key - startTick
              : endTick - startTick,
          bpm: systemTempoMarks[index].value,
        ),
    ];
    return DrumPattern(
      id: source.id,
      name: source.name,
      tempo: source.tempoAtTick(startTick),
      grid: source.grid,
      tempoRegions: regions,
      kitInstrumentIds: source.effectiveKitInstrumentIds,
      instrumentMix: source.instrumentMix,
      instrumentSamples: source.instrumentSamples,
      measures: system.measures,
      createdAt: source.createdAt,
      modifiedAt: source.modifiedAt,
    );
  }
}

final class _SheetSystem {
  const _SheetSystem({
    required this.firstMeasureIndex,
    required this.startTick,
    required this.endTick,
    required this.measures,
    required this.continuesSection,
  });

  final int firstMeasureIndex;
  final int startTick;
  final int endTick;
  final List<Measure> measures;
  final bool continuesSection;
}

class _ScrollableSheetSystem extends StatefulWidget {
  const _ScrollableSheetSystem({super.key, required this.child});

  final Widget child;

  @override
  State<_ScrollableSheetSystem> createState() => _ScrollableSheetSystemState();
}

class _ScrollableSheetSystemState extends State<_ScrollableSheetSystem> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ScrollConfiguration(
    behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
    child: Scrollbar(
      controller: _scroll,
      thumbVisibility: true,
      child: SingleChildScrollView(
        controller: _scroll,
        scrollDirection: Axis.horizontal,
        child: widget.child,
      ),
    ),
  );
}

class _MeasureKeyboardTarget extends StatefulWidget {
  const _MeasureKeyboardTarget({
    required this.label,
    required this.selected,
    required this.onActivate,
    required this.color,
  });

  final String label;
  final bool selected;
  final VoidCallback onActivate;
  final Color color;

  @override
  State<_MeasureKeyboardTarget> createState() => _MeasureKeyboardTargetState();
}

class _MeasureKeyboardTargetState extends State<_MeasureKeyboardTarget> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) => FocusableActionDetector(
    actions: {
      ActivateIntent: CallbackAction<ActivateIntent>(
        onInvoke: (_) {
          widget.onActivate();
          return null;
        },
      ),
    },
    onFocusChange: (focused) {
      setState(() => _focused = focused);
      if (focused) Scrollable.ensureVisible(context);
    },
    child: Semantics(
      button: true,
      focusable: true,
      focused: _focused,
      selected: widget.selected,
      label: widget.label,
      onTap: widget.onActivate,
      child: IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            border: _focused ? Border.all(color: widget.color, width: 2) : null,
          ),
        ),
      ),
    ),
  );
}

class _SheetPlayhead extends ConsumerWidget {
  const _SheetPlayhead({
    required this.system,
    required this.metrics,
    required this.color,
  });

  final _SheetSystem system;
  final StaffPainter metrics;
  final Color color;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final x = ref.watch(
      playbackProvider.select((state) {
        final tick = state.tick;
        if (!state.playing ||
            tick < system.startTick ||
            tick >= system.endTick) {
          return null;
        }
        return metrics.xForTimelineTick(tick - system.startTick);
      }),
    );
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(painter: _SheetPlayheadPainter(x, color)),
      ),
    );
  }
}

class _SheetPlayheadPainter extends CustomPainter {
  const _SheetPlayheadPainter(this.x, this.color);

  final double? x;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (x case final double position) {
      final start = Offset(position, 38 * StaffPainter.scale);
      final end = Offset(position, 185 * StaffPainter.scale);
      canvas.drawLine(
        start,
        end,
        Paint()
          ..color = color.withValues(alpha: .32)
          ..strokeWidth = 6 * StaffPainter.scale
          ..strokeCap = StrokeCap.round
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
      );
      canvas.drawLine(
        start,
        end,
        Paint()
          ..color = color
          ..strokeWidth = StaffPainter.scale
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(_SheetPlayheadPainter old) =>
      x != old.x || color != old.color;
}

class _MeasureFocusPainter extends CustomPainter {
  const _MeasureFocusPainter({
    required this.measureMetrics,
    required this.selectedMeasureId,
    required this.hoveredMeasureId,
    required this.palette,
  });

  final StaffPainter measureMetrics;
  final String selectedMeasureId;
  final String? hoveredMeasureId;
  final StudioPalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(StaffPainter.scale);
    double left = 60;
    for (int index = 0; index < measureMetrics.pattern.measureCount; index++) {
      final Measure measure = measureMetrics.pattern.measures[index];
      final double width = measureMetrics.barWidth(index);
      if (measure.id == selectedMeasureId || measure.id == hoveredMeasureId) {
        final bool selected = measure.id == selectedMeasureId;
        final bool hovered = measure.id == hoveredMeasureId;
        final TextPainter number = TextPainter(
          text: TextSpan(
            text: '${measureMetrics.measureNumberOffset + index + 1}',
            style:
                StudioTypography.figure(
                  palette,
                  size: 12,
                  color: hovered
                      ? Colors.transparent
                      : palette.textPrimary.withValues(
                          alpha: selected ? .96 : .84,
                        ),
                ).copyWith(
                  shadows: hovered
                      ? <Shadow>[
                          Shadow(
                            color: palette.textPrimary.withValues(alpha: .28),
                            blurRadius: 3,
                          ),
                          Shadow(
                            color: palette.textPrimary.withValues(alpha: .32),
                            blurRadius: 1.3,
                          ),
                        ]
                      : <Shadow>[
                          Shadow(
                            color: palette.textPrimary.withValues(
                              alpha: selected ? .22 : .14,
                            ),
                            blurRadius: selected ? 4 : 3,
                          ),
                          Shadow(
                            color: palette.textPrimary.withValues(
                              alpha: selected ? .18 : .1,
                            ),
                            blurRadius: 1.5,
                          ),
                        ],
                ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        number.paint(
          canvas,
          Offset(left - 5 - number.width / 2, 76 - number.height / 2),
        );
      }
      left += width;
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _MeasureFocusPainter oldDelegate) =>
      measureMetrics.pattern != oldDelegate.measureMetrics.pattern ||
      selectedMeasureId != oldDelegate.selectedMeasureId ||
      hoveredMeasureId != oldDelegate.hoveredMeasureId ||
      palette != oldDelegate.palette;
}
