import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';

import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../playback/presentation/playback_controller.dart';
import '../../domain/entities/instrument.dart';
import '../../domain/entities/measure.dart';
import '../../domain/entities/musical_position.dart';
import '../../domain/entities/note.dart';
import '../../domain/entities/pattern.dart';
import '../../domain/entities/tempo_region.dart';
import '../../domain/entities/grid_subdivision.dart';
import '../controllers/editor_controller.dart';
import '../controllers/editor_state.dart';
import '../../domain/services/staff_rhythm.dart';
import '../painters/staff_painter.dart';
import '../painters/staff_glyphs.dart';

/// Нотное представление всей партии; выбор головки передаётся общему controller.
class ScoreView extends ConsumerStatefulWidget {
  const ScoreView({
    super.key,
    this.focusedMeasureId,
    required this.onMeasureTimeRequest,
    this.onStaffEditModeChanged,
    this.groupingPaletteKey,
  });
  final String? focusedMeasureId;
  final void Function(String measureId, Offset globalPosition)
  onMeasureTimeRequest;
  final ValueChanged<bool>? onStaffEditModeChanged;
  final GlobalKey? groupingPaletteKey;

  @override
  ConsumerState<ScoreView> createState() => _ScoreViewState();
}

class _ScoreViewState extends ConsumerState<ScoreView> {
  static const Map<String, List<String>> _instrumentSubgroups =
      <String, List<String>>{
        'kick': <String>['kick'],
        'snare': <String>['snare'],
        'hi-hat': <String>[
          'hi-hat',
          'closed-hi-hat',
          'open-hi-hat',
          'pedal-hi-hat',
        ],
        'toms': <String>['high-tom', 'mid-tom', 'low-tom'],
        'cymbals': <String>[
          'crash',
          'ride',
          'ride-bell',
          'china',
          'splash',
          'stack',
        ],
        'perc': <String>['cowbell'],
      };
  static const List<String> _verticalCategoryOrder = <String>[
    'kick',
    'snare',
    'hi-hat',
    'cymbals',
    'toms',
    'perc',
  ];

  String? _hoveredTimeSignatureMeasureId;
  StaffNotePreview? _editPreview;
  int? _announcedDurationTicks;
  GridMode? _announcedGridMode;
  String? _announcedInstrumentId;
  Timer? _durationNoticeTimer;
  Timer? _categoryNoticeTimer;
  Timer? _gridModeNoticeTimer;
  Offset? _selectionStart;
  Offset? _selectionCurrent;
  Offset? _doubleTapPosition;
  String? _editingMeasureId;
  bool _instrumentCycleModifierHeld = false;
  final GlobalKey _scoreCanvasKey = GlobalKey();
  final FocusNode _keyboardFocusNode = FocusNode(debugLabel: 'score-staff');
  StaffPainter? _currentPainter;

  @override
  void initState() {
    super.initState();
    GestureBinding.instance.pointerRouter.addGlobalRoute(
      _handleGlobalPointerDown,
    );
  }

  @override
  void dispose() {
    GestureBinding.instance.pointerRouter.removeGlobalRoute(
      _handleGlobalPointerDown,
    );
    _durationNoticeTimer?.cancel();
    _categoryNoticeTimer?.cancel();
    _gridModeNoticeTimer?.cancel();
    _keyboardFocusNode.dispose();
    super.dispose();
  }

  void _handleGlobalPointerDown(PointerEvent event) {
    final String? editingMeasureId = _editingMeasureId;
    final StaffPainter? painter = _currentPainter;
    if (event is! PointerDownEvent ||
        editingMeasureId == null ||
        painter == null) {
      return;
    }
    final RenderObject? paletteObject = widget
        .groupingPaletteKey
        ?.currentContext
        ?.findRenderObject();
    if (paletteObject is RenderBox && paletteObject.hasSize) {
      final Offset paletteLocal = paletteObject.globalToLocal(event.position);
      if ((Offset.zero & paletteObject.size).contains(paletteLocal)) return;
    }
    final RenderObject? renderObject = _scoreCanvasKey.currentContext
        ?.findRenderObject();
    if (renderObject is! RenderBox) return;
    final Offset localPosition = renderObject.globalToLocal(event.position);
    // Use the actual render box bounds. The painter's logical dimensions can
    // differ from the laid out box after scaling, which made clicks on the
    // step-sequencer header look like clicks inside the score.
    final bool insideScore = (Offset.zero & renderObject.size).contains(
      localPosition,
    );
    final String? measureId = insideScore
        ? painter.measureAt(localPosition)
        : null;
    if (measureId == editingMeasureId) return;
    ref.read(editorControllerProvider.notifier).clearGridInsertionCursor();
    setState(() {
      _editingMeasureId = null;
      _editPreview = null;
    });
    widget.onStaffEditModeChanged?.call(false);
  }

  KeyEventResult _handleScoreKeyEvent(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent && event.logicalKey == LogicalKeyboardKey.keyE) {
      _instrumentCycleModifierHeld = false;
      return KeyEventResult.handled;
    }
    final String? measureId = _editingMeasureId;
    final StaffNotePreview? preview = _editPreview;
    if (event is! KeyDownEvent || measureId == null || preview == null) {
      return KeyEventResult.ignored;
    }

    final EditorState state = ref.read(editorControllerProvider);
    final int measureIndex = state.pattern.indexOfMeasure(measureId);
    if (measureIndex < 0) return KeyEventResult.ignored;
    final measure = state.pattern.measures[measureIndex];
    var tick = preview.tick;
    var instrumentId = preview.instrument.id;

    if (HardwareKeyboard.instance.isShiftPressed &&
        !HardwareKeyboard.instance.isControlPressed &&
        !HardwareKeyboard.instance.isAltPressed &&
        !HardwareKeyboard.instance.isMetaPressed) {
      final EditorController editor = ref.read(
        editorControllerProvider.notifier,
      );
      switch (event.logicalKey) {
        case LogicalKeyboardKey.arrowUp:
        case LogicalKeyboardKey.arrowDown:
          const List<int> durations = <int>[960, 480, 240, 120];
          final int currentIndex = durations.indexOf(
            state.placementDurationTicks,
          );
          final int direction = event.logicalKey == LogicalKeyboardKey.arrowUp
              ? 1
              : -1;
          final int nextIndex = (currentIndex + direction).clamp(
            0,
            durations.length - 1,
          );
          if (nextIndex != currentIndex) {
            editor.setPlacementDuration(durations[nextIndex]);
          }
          return KeyEventResult.handled;
        case LogicalKeyboardKey.arrowLeft:
        case LogicalKeyboardKey.arrowRight:
          final GridMode nextMode = state.grid.isTriplet
              ? GridMode.straight
              : GridMode.triplet;
          editor.setGridMode(nextMode);
          _announceGridMode(nextMode);
          return KeyEventResult.handled;
        default:
          break;
      }
    }

    if (event.logicalKey == LogicalKeyboardKey.keyE &&
        !HardwareKeyboard.instance.isControlPressed &&
        !HardwareKeyboard.instance.isAltPressed &&
        !HardwareKeyboard.instance.isMetaPressed) {
      _instrumentCycleModifierHeld = true;
      return KeyEventResult.handled;
    }

    if (!HardwareKeyboard.instance.isControlPressed &&
        !HardwareKeyboard.instance.isAltPressed &&
        !HardwareKeyboard.instance.isMetaPressed &&
        (event.logicalKey == LogicalKeyboardKey.keyW ||
            event.logicalKey == LogicalKeyboardKey.keyQ)) {
      final StaffPainter? painter = _currentPainter;
      if (painter == null) return KeyEventResult.handled;
      final editor = ref.read(editorControllerProvider.notifier);
      if (event.logicalKey == LogicalKeyboardKey.keyW) {
        _auditionInstrument(preview.instrument);
        editor.addScoreNote(
          measureId: measureId,
          instrument: preview.instrument,
          tick: tick,
          durationTicks: state.placementDurationTicks,
        );
      } else {
        final int duration = state.placementDurationTicks;
        final int snappedTick = ((tick + duration ~/ 2) ~/ duration) * duration;
        final DrumNote? targetNote = measure.noteAt(
          preview.instrument.id,
          snappedTick,
        );
        final String? noteId = preview.existingNoteId ?? targetNote?.id;
        if (noteId != null) {
          editor.removeNote(measureId: measureId, noteId: noteId);
        }
      }
      setState(() {
        _editPreview = _previewForPosition(
          painter,
          ref.read(editorControllerProvider),
          measureId,
          preview.instrument.id,
          tick,
        );
      });
      return KeyEventResult.handled;
    }

    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowLeft:
        tick -= state.placementDurationTicks;
        break;
      case LogicalKeyboardKey.arrowRight:
        tick += state.placementDurationTicks;
        break;
      case LogicalKeyboardKey.arrowUp:
      case LogicalKeyboardKey.arrowDown:
        final direction = event.logicalKey == LogicalKeyboardKey.arrowUp
            ? 1
            : -1;
        if (_instrumentCycleModifierHeld) {
          final List<String>? subgroup = _instrumentSubgroupFor(instrumentId);
          if (subgroup == null || subgroup.length < 2) {
            return KeyEventResult.handled;
          }
          final int currentIndex = subgroup.indexOf(instrumentId);
          final int nextIndex =
              (currentIndex + direction + subgroup.length) % subgroup.length;
          instrumentId = subgroup[nextIndex];
        } else {
          final String? category = _categoryForInstrument(instrumentId);
          if (category == null) return KeyEventResult.handled;
          final int currentIndex = _verticalCategoryOrder.indexOf(category);
          final int nextIndex = currentIndex + direction;
          if (currentIndex < 0 ||
              nextIndex < 0 ||
              nextIndex >= _verticalCategoryOrder.length) {
            return KeyEventResult.handled;
          }
          final String nextCategory = _verticalCategoryOrder[nextIndex];
          instrumentId = _instrumentSubgroups[nextCategory]!.first;
        }
        final StaffPainter? painter = _currentPainter;
        if (painter == null) return KeyEventResult.ignored;
        setState(() {
          _editPreview = _previewForPosition(
            painter,
            state,
            measureId,
            instrumentId,
            tick,
          );
        });
        _announceInstrument(instrumentId);
        _auditionInstrument(DrumKit.requireById(instrumentId));
        return KeyEventResult.handled;
      default:
        return KeyEventResult.ignored;
    }

    final int maxTick =
        ((measure.lengthTicks - 1) ~/ state.placementDurationTicks) *
        state.placementDurationTicks;
    tick = tick.clamp(0, maxTick);
    final StaffPainter? painter = _currentPainter;
    if (painter == null) return KeyEventResult.ignored;
    setState(() {
      _editPreview = _previewForPosition(
        painter,
        state,
        measureId,
        instrumentId,
        tick,
      );
    });
    return KeyEventResult.handled;
  }

  List<String>? _instrumentSubgroupFor(String instrumentId) {
    for (final List<String> subgroup in _instrumentSubgroups.values) {
      if (subgroup.contains(instrumentId)) return subgroup;
    }
    return null;
  }

  String? _categoryForInstrument(String instrumentId) {
    for (final MapEntry<String, List<String>> entry
        in _instrumentSubgroups.entries) {
      if (entry.value.contains(instrumentId)) return entry.key;
    }
    return null;
  }

  void _announceInstrument(String instrumentId) {
    _categoryNoticeTimer?.cancel();
    _gridModeNoticeTimer?.cancel();
    setState(() => _announcedInstrumentId = instrumentId);
    _categoryNoticeTimer = Timer(const Duration(milliseconds: 1450), () {
      if (mounted) setState(() => _announcedInstrumentId = null);
    });
  }

  void _announceGridMode(GridMode mode) {
    _gridModeNoticeTimer?.cancel();
    _categoryNoticeTimer?.cancel();
    setState(() {
      _announcedInstrumentId = null;
      _announcedDurationTicks = null;
      _announcedGridMode = mode;
    });
    _gridModeNoticeTimer = Timer(const Duration(milliseconds: 1450), () {
      if (mounted) setState(() => _announcedGridMode = null);
    });
  }

  /// Audition the note that is about to be written or the instrument the
  /// keyboard just selected.
  void _auditionInstrument(DrumInstrument instrument) {
    unawaited(
      ref.read(playbackProvider.notifier).previewInstrument(instrument),
    );
  }

  StaffNotePreview? _previewForPosition(
    StaffPainter painter,
    EditorState state,
    String measureId,
    String instrumentId,
    int tick,
  ) {
    final int measureIndex = state.pattern.indexOfMeasure(measureId);
    if (measureIndex < 0) return null;
    final measure = state.pattern.measures[measureIndex];
    final instrument = DrumKit.byId(instrumentId);
    if (instrument == null) return null;
    double left = 60;
    for (var index = 0; index < measureIndex; index++) {
      left += painter.barWidth(index);
    }
    final double width = painter.barWidth(measureIndex);
    final double usable = width - 60;
    final int safeTick = tick.clamp(0, measure.lengthTicks - 1);
    return StaffNotePreview(
      measureId: measureId,
      instrument: instrument,
      tick: safeTick,
      center: Offset(
        left + 42 + safeTick / measure.lengthTicks * usable,
        88 + StaffRhythm.position(instrumentId) * 5.0,
      ),
      existingNoteId: measure.noteAt(instrumentId, safeTick)?.id,
    );
  }

  int _gridTickAtX(
    double screenX,
    String measureId,
    StaffPainter painter,
    EditorState state,
  ) {
    final int measureIndex = state.pattern.indexOfMeasure(measureId);
    if (measureIndex < 0) return 0;
    final measure = state.pattern.measures[measureIndex];
    double left = 60;
    for (var index = 0; index < measureIndex; index++) {
      left += painter.barWidth(index);
    }
    final double usableWidth = painter.barWidth(measureIndex) - 60;
    final double rawTick =
        ((screenX / StaffPainter.scale - (left + 42)) / usableWidth) *
        measure.lengthTicks;
    final int step = state.grid.tickStep;
    final int maxOnset = ((measure.lengthTicks - 1) ~/ step) * step;
    return ((rawTick / step).round() * step).clamp(0, maxOnset).toInt();
  }

  void _placeScoreCursor(
    Offset position,
    String measureId,
    NoteSelection? note,
    StaffPainter painter,
    EditorState state,
  ) {
    final int tick = note == null
        ? _gridTickAtX(position.dx, measureId, painter, state)
        : state.pattern
                  .measureById(note.measureId)
                  ?.noteById(note.noteId)
                  ?.tick ??
              _gridTickAtX(position.dx, measureId, painter, state);
    final controller = ref.read(editorControllerProvider.notifier);
    controller.selectMeasure(measureId);
    controller.setGridInsertionCursor(measureId: measureId, tick: tick);
    if (note != null) {
      controller.selectNote(measureId: note.measureId, noteId: note.noteId);
    }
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
      TimelineRangeSelection displayRange =
          _rangeForNotes(state.selectedNotes, state.scorePattern) ??
          state.selectionRange!;
      final String? focusedId = widget.focusedMeasureId;
      if (focusedId != null) {
        final int index = state.pattern.indexOfMeasure(focusedId);
        if (index < 0) return null;
        final int measureStart = state.pattern.measures
            .take(index)
            .fold<int>(0, (sum, measure) => sum + measure.lengthTicks);
        final double localStart = math.max(
          0.0,
          math.min(displayRange.startTick, displayRange.endTick) - measureStart,
        );
        final double localEnd = math.min(
          state.pattern.measures[index].lengthTicks.toDouble(),
          math.max(displayRange.startTick, displayRange.endTick) - measureStart,
        );
        if (localEnd <= localStart) return null;
        displayRange = TimelineRangeSelection(
          startTick: localStart,
          endTick: localEnd,
        );
      }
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
    EditorState state,
  ) {
    final double firstTick = painter.continuousTimelineTickForX(
      math.min(_selectionStart!.dx, _selectionCurrent!.dx),
    );
    final double lastTick = painter.continuousTimelineTickForX(
      math.max(_selectionStart!.dx, _selectionCurrent!.dx),
    );
    final double startTick = math.min(firstTick, lastTick);
    final double endTick = math.max(firstTick, lastTick);
    var measureStartTick = 0;
    for (final measure in painter.pattern.measures) {
      for (final note in measure.notes) {
        final double absoluteTick =
            measureStartTick + note.musicalPosition.approximateTicks;
        if (absoluteTick < startTick || absoluteTick > endTick) continue;
        final NoteSelection selection = NoteSelection(
          measureId: measure.id,
          noteId: note.id,
        );
        if (!selectedNotes.contains(selection)) return false;
      }
      measureStartTick += measure.lengthTicks;
    }
    if (selectedNotes.isEmpty || state.visibleInstrumentIds.isEmpty) {
      return false;
    }
    final List<double> instrumentYs = state.visibleInstrumentIds
        .map(
          (String id) =>
              (StaffPainter.staffLinesTop + StaffRhythm.position(id) * 5) *
              StaffPainter.scale,
        )
        .toList(growable: false);
    final double firstInstrumentY = instrumentYs.reduce(math.min);
    final double lastInstrumentY = instrumentYs.reduce(math.max);
    return top <= firstInstrumentY && bottom >= lastInstrumentY;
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
          measureStartTick + note.musicalPosition.approximateTicks,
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
        final double absoluteTick =
            measureStartTick + note.musicalPosition.approximateTicks;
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
    EditorState state,
  ) {
    double? firstTick;
    double? lastEndTick;
    var measureStartTick = 0;
    for (final measure in state.scorePattern.measures) {
      for (final note in measure.notes) {
        if (!selectedNotes.contains(
          NoteSelection(measureId: measure.id, noteId: note.id),
        )) {
          continue;
        }
        final double absoluteTick =
            measureStartTick + note.musicalPosition.approximateTicks;
        firstTick = firstTick == null
            ? absoluteTick
            : math.min(firstTick, absoluteTick);
      }
      final Map<String, MusicalPosition> engravedEnds =
          StaffRhythm.engravedNoteEndPositions(
            measure,
            state.voicing,
            state.grid,
          );
      for (final note in measure.notes) {
        if (!selectedNotes.contains(
          NoteSelection(measureId: measure.id, noteId: note.id),
        )) {
          continue;
        }
        final MusicalPosition? noteEnd = engravedEnds[note.id];
        if (noteEnd == null) continue;
        final double engravedEndTick =
            measureStartTick + noteEnd.approximateTicks;
        lastEndTick = lastEndTick == null
            ? engravedEndTick
            : math.max(lastEndTick, engravedEndTick);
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
        _gridModeNoticeTimer?.cancel();
        setState(() {
          _announcedGridMode = null;
          _announcedDurationTicks = duration;
        });
        _durationNoticeTimer = Timer(const Duration(milliseconds: 1450), () {
          if (mounted) setState(() => _announcedDurationTicks = null);
        });
      },
    );
    final DrumPattern fullScorePattern = state.scorePattern;
    final int focusedMeasureIndex = widget.focusedMeasureId == null
        ? -1
        : state.pattern.indexOfMeasure(widget.focusedMeasureId!);
    final int focusedStartTick = focusedMeasureIndex <= 0
        ? 0
        : state.pattern.measures
              .take(focusedMeasureIndex)
              .fold<int>(0, (sum, measure) => sum + measure.lengthTicks);
    final DrumPattern displayPattern = focusedMeasureIndex < 0
        ? fullScorePattern
        : _singleMeasurePattern(
            fullScorePattern,
            focusedMeasureIndex,
            focusedStartTick,
          );
    final double displayZoom = state.zoom;
    final double? focusedMeasureWidth = focusedMeasureIndex < 0
        ? null
        : math.max(
            240,
            (MediaQuery.sizeOf(context).width -
                        (context.isCompact ? 20 : 144)) /
                    StaffPainter.scale -
                72,
          );
    final previewMapper = StaffPainter(
      pattern: displayPattern,
      palette: context.studio,
      grid: state.grid,
      zoom: displayZoom,
      devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
      voicing: state.voicing,
      measureNumberOffset: focusedMeasureIndex < 0 ? 0 : focusedMeasureIndex,
      singleMeasureWidth: focusedMeasureWidth,
    );
    final StaffNotePreview? storedEditPreview = _editPreview;
    final StaffNotePreview? activePreview =
        _editingMeasureId != state.selectedMeasureId ||
            storedEditPreview == null
        ? null
        : _previewForPosition(
            previewMapper,
            state,
            storedEditPreview.measureId,
            storedEditPreview.instrument.id,
            storedEditPreview.tick,
          );
    final Rect? selectionRect = _activeSelectionRect(previewMapper, state);
    final Set<NoteSelection> previewSelectedNotes = <NoteSelection>{
      ...state.selectedNotes,
      if (_selectionStart != null && selectionRect != null)
        ...previewMapper.notesInRect(selectionRect),
    };
    final painter = StaffPainter(
      pattern: displayPattern,
      palette: context.studio,
      grid: state.grid,
      selection: state.selection,
      selectedNotes: previewSelectedNotes,
      selectionRect: selectionRect,
      selectionRange: state.selectionRange,
      zoom: displayZoom,
      devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
      voicing: state.voicing,
      hoveredTimeSignatureMeasureId: _hoveredTimeSignatureMeasureId,
      notePreview: activePreview,
      previewDurationTicks: state.placementDurationTicks,
      insertionCursorTick: state.loopRange == null && _editingMeasureId == null
          ? state.insertionCursorTick
          : null,
      playTick: playback.playing && focusedMeasureIndex >= 0
          ? (playback.tick >= focusedStartTick &&
                    playback.tick <
                        focusedStartTick +
                            displayPattern.measures.single.lengthTicks
                ? playback.tick - focusedStartTick
                : null)
          : playback.playing
          ? playback.tick
          : null,
      measureNumberOffset: focusedMeasureIndex < 0 ? 0 : focusedMeasureIndex,
      singleMeasureWidth: focusedMeasureWidth,
    );
    _currentPainter = painter;
    return Focus(
      focusNode: _keyboardFocusNode,
      onKeyEvent: _handleScoreKeyEvent,
      onFocusChange: (hasFocus) {
        if (!hasFocus) {
          _instrumentCycleModifierHeld = false;
        }
      },
      child: Listener(
        onPointerDown: (_) => _keyboardFocusNode.requestFocus(),
        child: Semantics(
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
                      final measureId = painter.timeSignatureMeasureAt(
                        event.localPosition,
                      );
                      final preview =
                          _editingMeasureId == state.selectedMeasureId
                          ? painter.previewAt(
                              event.localPosition,
                              selectedMeasureId: state.selectedMeasureId,
                              visibleInstruments: DrumKit.all,
                              durationTicks: state.placementDurationTicks,
                            )
                          : null;
                      if (measureId != _hoveredTimeSignatureMeasureId ||
                          (preview != null && preview != _editPreview)) {
                        setState(() {
                          _hoveredTimeSignatureMeasureId = measureId;
                          if (preview != null) _editPreview = preview;
                        });
                      }
                    },
                    onExit: (_) {
                      if (_hoveredTimeSignatureMeasureId != null) {
                        setState(() => _hoveredTimeSignatureMeasureId = null);
                      }
                    },
                    child: GestureDetector(
                      onDoubleTapDown: (details) {
                        _doubleTapPosition = details.localPosition;
                      },
                      onDoubleTap: () {
                        final Offset? position = _doubleTapPosition;
                        if (position == null ||
                            painter.timeSignatureMeasureAt(position) != null) {
                          return;
                        }
                        final String? measureId = painter.measureAt(position);
                        if (measureId == null) return;
                        ref
                            .read(editorControllerProvider.notifier)
                            .selectMeasure(measureId);
                        ref
                            .read(editorControllerProvider.notifier)
                            .clearGridInsertionCursor();
                        final StaffNotePreview? pointedPreview = painter
                            .previewAt(
                              position,
                              selectedMeasureId: measureId,
                              visibleInstruments: DrumKit.all,
                              durationTicks: state.placementDurationTicks,
                            );
                        final EditorState updatedState = ref.read(
                          editorControllerProvider,
                        );
                        setState(() {
                          _editingMeasureId = measureId;
                          _editPreview = _previewForPosition(
                            painter,
                            updatedState,
                            measureId,
                            pointedPreview?.instrument.id ?? DrumKit.hiHat.id,
                            0,
                          );
                        });
                        widget.onStaffEditModeChanged?.call(true);
                      },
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
                              .clamp(
                                0.0,
                                StaffPainter.height * StaffPainter.scale,
                              )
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
                          final double rangeLeft = math.min(
                            start.dx,
                            current.dx,
                          );
                          final double rangeRight = math.max(
                            start.dx,
                            current.dx,
                          );
                          final double rangeTop = math.min(
                            start.dy,
                            current.dy,
                          );
                          final double rangeBottom = math.max(
                            start.dy,
                            current.dy,
                          );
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
                            state,
                          );
                          final TimelineRangeSelection? range =
                              selectedNotes.isEmpty
                              ? null
                              : _rangeForNotes(
                                  selectedNotes,
                                  state.scorePattern,
                                );
                          final TimelineRangeSelection? loopRange = createLoop
                              ? _loopRangeForNotes(selectedNotes, state)
                              : null;
                          ref
                              .read(editorControllerProvider.notifier)
                              .selectNotes(
                                selectedNotes,
                                origin: createLoop
                                    ? SelectionOrigin.score
                                    : SelectionOrigin.scoreObjects,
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

                        if (_editingMeasureId != null &&
                            measureId == _editingMeasureId) {
                          final StaffNotePreview? editPreview = painter
                              .previewAt(
                                details.localPosition,
                                selectedMeasureId: _editingMeasureId!,
                                visibleInstruments: DrumKit.all,
                                durationTicks: state.placementDurationTicks,
                              );
                          if (editPreview == null) return;
                          setState(() => _editPreview = editPreview);
                          final String? existingNoteId =
                              editPreview.existingNoteId;
                          if (existingNoteId != null) {
                            ref
                                .read(editorControllerProvider.notifier)
                                .removeNote(
                                  measureId: editPreview.measureId,
                                  noteId: existingNoteId,
                                );
                          } else {
                            _auditionInstrument(editPreview.instrument);
                            ref
                                .read(editorControllerProvider.notifier)
                                .addScoreNote(
                                  measureId: editPreview.measureId,
                                  instrument: editPreview.instrument,
                                  tick: editPreview.tick,
                                  durationTicks: state.placementDurationTicks,
                                );
                          }
                          return;
                        }

                        if (measureId != null) {
                          _placeScoreCursor(
                            details.localPosition,
                            measureId,
                            note,
                            painter,
                            state,
                          );
                          return;
                        }
                        ref
                            .read(editorControllerProvider.notifier)
                            .clearGridInsertionCursor();
                      },
                      child: CustomPaint(
                        key: _scoreCanvasKey,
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
                    child: _announcedInstrumentId != null
                        ? _CategoryAnnouncement(
                            key: ValueKey('instrument-$_announcedInstrumentId'),
                            label: DrumKit.requireById(_announcedInstrumentId!)
                                .name,
                            instrument: DrumKit.requireById(
                              _announcedInstrumentId!,
                            ),
                            palette: context.studio,
                          )
                        : _announcedGridMode != null
                        ? _GridModeAnnouncement(
                            key: ValueKey('grid-mode-$_announcedGridMode'),
                            mode: _announcedGridMode!,
                            palette: context.studio,
                          )
                        : _announcedDurationTicks == null
                        ? const SizedBox.shrink(
                            key: ValueKey('hidden-duration'),
                          )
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
        ),
      ),
    );
  }

  DrumPattern _singleMeasurePattern(
    DrumPattern source,
    int measureIndex,
    int startTick,
  ) {
    final Measure measure = source.measures[measureIndex];
    final int endTick = startTick + measure.lengthTicks;
    final List<TempoRegion> regions = <TempoRegion>[
      for (final TempoRegion region in source.tempoRegions)
        if (region.startTick > startTick && region.startTick < endTick)
          TempoRegion(
            startTick: region.startTick - startTick,
            endTick: math.min(region.endTick, endTick) - startTick,
            bpm: region.bpm,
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
      measures: <Measure>[measure],
      createdAt: source.createdAt,
      modifiedAt: source.modifiedAt,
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

class _GridModeAnnouncement extends StatelessWidget {
  const _GridModeAnnouncement({
    super.key,
    required this.mode,
    required this.palette,
  });

  final GridMode mode;
  final StudioPalette palette;

  @override
  Widget build(BuildContext context) => DecoratedBox(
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
              painter: _GridModeGlyphPainter(
                mode: mode,
                color: palette.textPrimary,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            mode == GridMode.triplet ? 'Triplet' : 'Straight',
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

class _GridModeGlyphPainter extends CustomPainter {
  const _GridModeGlyphPainter({required this.mode, required this.color});

  final GridMode mode;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final List<double> headXs = mode == GridMode.triplet
        ? <double>[6, 16, 26]
        : <double>[9, 23];
    final Paint ink = Paint()
      ..color = color
      ..strokeWidth = 1.7
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.fill;
    for (final double headX in headXs) {
      canvas.save();
      canvas.translate(headX, 26);
      canvas.rotate(-.28);
      canvas.drawOval(
        Rect.fromCenter(center: Offset.zero, width: 8, height: 5),
        ink,
      );
      canvas.restore();
      canvas.drawLine(Offset(headX + 3, 25), Offset(headX + 3, 9), ink);
    }
    canvas.drawLine(
      Offset(headXs.first + 3, 9),
      Offset(headXs.last + 3, 9),
      ink..strokeWidth = 2.2,
    );
    if (mode == GridMode.triplet) {
      final TextPainter triplet = TextPainter(
        text: TextSpan(
          text: '3',
          style: TextStyle(
            color: color,
            fontSize: 8,
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      triplet.paint(canvas, Offset((size.width - triplet.width) / 2, 0));
    }
  }

  @override
  bool shouldRepaint(covariant _GridModeGlyphPainter oldDelegate) =>
      mode != oldDelegate.mode || color != oldDelegate.color;
}

class _CategoryAnnouncement extends StatelessWidget {
  const _CategoryAnnouncement({
    super.key,
    required this.label,
    required this.instrument,
    required this.palette,
  });

  final String label;
  final DrumInstrument instrument;
  final StudioPalette palette;

  @override
  Widget build(BuildContext context) => DecoratedBox(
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
              painter: _CategoryGlyphPainter(
                instrument: instrument,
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

class _CategoryGlyphPainter extends CustomPainter {
  const _CategoryGlyphPainter({required this.instrument, required this.color});

  final DrumInstrument instrument;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    StaffGlyphs.head(
      canvas,
      Offset(size.width / 2, size.height / 2),
      instrument,
      240,
      NoteArticulation.normal,
      color,
    );
  }

  @override
  bool shouldRepaint(covariant _CategoryGlyphPainter oldDelegate) =>
      instrument.id != oldDelegate.instrument.id || color != oldDelegate.color;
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
