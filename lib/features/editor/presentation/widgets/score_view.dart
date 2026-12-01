import '../../../../core/utilities/studio_commands.dart';
import '../../domain/services/tuplet_grid.dart';
import '../../domain/entities/musical_position.dart';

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
import '../../domain/entities/note.dart';
import '../../domain/entities/note_duration.dart';
import '../../domain/entities/pattern.dart';
import '../../domain/entities/tempo_region.dart';
import '../../domain/entities/grid_subdivision.dart';
import '../controllers/editor_controller.dart';
import '../controllers/editor_state.dart';
import '../../domain/services/staff_rhythm.dart';
import '../painters/staff_painter.dart';
import '../painters/staff_glyphs.dart';
import 'staff_playhead.dart';
import 'sticking_pattern_menu.dart';

/// Нотное представление всей партии; выбор головки передаётся общему controller.
class ScoreView extends ConsumerStatefulWidget {
  const ScoreView({
    super.key,
    this.focusedMeasureId,
    this.stickingMode = false,
    this.onNoteContext,
    required this.onMeasureTimeRequest,
    this.active = true,
    this.showTempoMarks = true,
  });
  final String? focusedMeasureId;
  final bool stickingMode;
  final void Function(NoteSelection, Offset)? onNoteContext;
  final void Function(String measureId, Offset globalPosition)
  onMeasureTimeRequest;
  final bool active;
  final bool showTempoMarks;

  @override
  ConsumerState<ScoreView> createState() => _ScoreViewState();
}

class _ScoreViewState extends ConsumerState<ScoreView> {
  static const List<String> _staffInstrumentOrder = <String>[
    'crash',
    'china',
    'splash',
    'stack',
    'hi-hat',
    'cowbell',
    'ride',
    'high-tom',
    'mid-tom',
    'snare',
    'low-tom',
    'kick',
    'pedal-hi-hat',
  ];
  static const List<int> _durationChoices = <int>[
    3840,
    1920,
    960,
    480,
    240,
    120,
    60,
  ];

  String? _hoveredTimeSignatureMeasureId;
  String? _hoveredRestId;
  StaffNotePreview? _editPreview;
  int? _announcedDurationTicks;
  GridMode? _announcedGridMode;
  String? _announcedInstrumentId;
  Timer? _durationNoticeTimer;
  Timer? _categoryNoticeTimer;
  Timer? _gridModeNoticeTimer;
  Offset? _selectionStart;
  Offset? _selectionCurrent;
  bool _instrumentCycleModifierHeld = false;
  bool _staffPreviewActive = false;
  final FocusNode _keyboardFocusNode = FocusNode(debugLabel: 'score-staff');
  StaffPainter? _currentPainter;
  (DrumPattern, int)? _focusedScoreKey;
  DrumPattern? _focusedScore;

  DrumPattern _displayPattern(DrumPattern pattern, int index, int startTick) {
    if (index < 0) return pattern;
    final key = (pattern, index);
    if (_focusedScoreKey != key) {
      _focusedScoreKey = key;
      _focusedScore = _singleMeasurePattern(pattern, index, startTick);
    }
    return _focusedScore!;
  }

  @override
  void initState() {
    super.initState();
    GestureBinding.instance.pointerRouter.addGlobalRoute(
      _handleGlobalPointerEvent,
    );
  }

  @override
  void dispose() {
    GestureBinding.instance.pointerRouter.removeGlobalRoute(
      _handleGlobalPointerEvent,
    );
    _durationNoticeTimer?.cancel();
    _categoryNoticeTimer?.cancel();
    _gridModeNoticeTimer?.cancel();
    _keyboardFocusNode.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant ScoreView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((!widget.active && oldWidget.active) ||
        widget.focusedMeasureId != oldWidget.focusedMeasureId) {
      _staffPreviewActive = false;
      _editPreview = null;
    }
  }

  void _handleGlobalPointerEvent(PointerEvent event) {
    if (event is! PointerDownEvent ||
        !_staffPreviewActive ||
        !widget.active ||
        widget.focusedMeasureId == null) {
      return;
    }
    final RenderObject? renderObject = context.findRenderObject();
    if (renderObject is! RenderBox ||
        !renderObject.attached ||
        !renderObject.hasSize) {
      return;
    }
    final Offset localPosition = renderObject.globalToLocal(event.position);
    if (!(Offset.zero & renderObject.size).contains(localPosition)) {
      setState(() {
        _staffPreviewActive = false;
        _editPreview = null;
      });
    }
  }

  void _resumeScoreInput({bool resnap = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          !widget.active ||
          widget.focusedMeasureId == null ||
          !_staffPreviewActive ||
          _editPreview == null ||
          ModalRoute.of(context)?.isCurrent == false) {
        return;
      }
      final state = ref.read(editorControllerProvider);
      final preview = _editPreview!;
      final measure = state.pattern.measureById(preview.measureId);
      final painter = _currentPainter;
      if (measure == null ||
          painter == null ||
          preview.measureId != widget.focusedMeasureId) {
        return;
      }
      if (resnap) {
        final duration = state.placementDurationTicks;
        final group = TupletGrid.groupAt(
          measure,
          preview.instrument.id,
          preview.exactPosition ?? MusicalPosition.fromTicks(preview.tick),
        );
        final maxTick =
            math.max(0, (measure.lengthTicks - duration) ~/ duration) *
            duration;
        final tick = group == null
            ? ((preview.tick / duration).round() * duration).clamp(0, maxTick)
            : preview.tick;
        setState(
          () => _editPreview = _previewForPosition(
            painter,
            state,
            preview.measureId,
            preview.instrument.id,
            tick,
          ),
        );
      }
      _keyboardFocusNode.requestFocus();
    });
  }

  KeyEventResult _handleScoreKeyEvent(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent && event.logicalKey == LogicalKeyboardKey.keyE) {
      _instrumentCycleModifierHeld = false;
      return KeyEventResult.handled;
    }
    if (event is KeyDownEvent &&
        widget.focusedMeasureId != null &&
        event.logicalKey == StudioCommands.keys['rest']! &&
        !HardwareKeyboard.instance.isControlPressed &&
        !HardwareKeyboard.instance.isShiftPressed &&
        !HardwareKeyboard.instance.isAltPressed &&
        !HardwareKeyboard.instance.isMetaPressed) {
      ref.read(editorControllerProvider.notifier).toggleRestInput();
      return KeyEventResult.handled;
    }

    final String? measureId = widget.focusedMeasureId;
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

    final bool shiftOnly =
        HardwareKeyboard.instance.isShiftPressed &&
        !HardwareKeyboard.instance.isControlPressed &&
        !HardwareKeyboard.instance.isAltPressed &&
        !HardwareKeyboard.instance.isMetaPressed;
    if (!HardwareKeyboard.instance.isControlPressed &&
        !HardwareKeyboard.instance.isShiftPressed &&
        !HardwareKeyboard.instance.isAltPressed &&
        !HardwareKeyboard.instance.isMetaPressed &&
        event.logicalKey == StudioCommands.keys['dot']!) {
      ref.read(editorControllerProvider.notifier).togglePlacementDot();
      return KeyEventResult.handled;
    }
    if (shiftOnly &&
        !HardwareKeyboard.instance.isControlPressed &&
        (event.logicalKey == LogicalKeyboardKey.arrowUp ||
            event.logicalKey == LogicalKeyboardKey.arrowDown)) {
      final EditorController editor = ref.read(
        editorControllerProvider.notifier,
      );
      switch (event.logicalKey) {
        case LogicalKeyboardKey.arrowUp:
        case LogicalKeyboardKey.arrowDown:
          final int currentIndex = _durationChoices.indexOf(
            NoteDuration.base(state.placementDurationTicks),
          );
          final int direction = event.logicalKey == LogicalKeyboardKey.arrowUp
              ? 1
              : -1;
          final int nextIndex = (currentIndex + direction).clamp(
            0,
            _durationChoices.length - 1,
          );
          if (currentIndex >= 0 && nextIndex != currentIndex) {
            final next = _durationChoices[nextIndex];
            editor.setPlacementDuration(
              NoteDuration.isDotted(state.placementDurationTicks)
                  ? next * 3 ~/ 2
                  : next,
            );
          }
          return KeyEventResult.handled;
        default:
          break;
      }
    }

    if (shiftOnly &&
        (event.logicalKey == LogicalKeyboardKey.arrowLeft ||
            event.logicalKey == LogicalKeyboardKey.arrowRight)) {
      final int currentIndex = GridMode.values.indexOf(state.grid.mode);
      final int direction = event.logicalKey == LogicalKeyboardKey.arrowRight
          ? 1
          : -1;
      final GridMode nextMode =
          GridMode.values[(currentIndex + direction + GridMode.values.length) %
              GridMode.values.length];
      ref.read(editorControllerProvider.notifier).setGridMode(nextMode);
      _announceGridMode(nextMode);
      return KeyEventResult.handled;
    }

    if (HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed ||
        HardwareKeyboard.instance.isAltPressed ||
        HardwareKeyboard.instance.isShiftPressed) {
      return KeyEventResult.ignored;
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
        (event.logicalKey == StudioCommands.keys['insert']! ||
            event.logicalKey == StudioCommands.keys['removePreview']!)) {
      final StaffPainter? painter = _currentPainter;
      if (painter == null) return KeyEventResult.handled;
      final editor = ref.read(editorControllerProvider.notifier);
      if (event.logicalKey == StudioCommands.keys['insert']!) {
        if (state.placementIsRest) {
          editor.addScoreRest(
            measureId: measureId,
            voiceAnchor: preview.instrument,
            tick: tick,
            durationTicks: state.placementDurationTicks,
          );
        } else {
          _auditionInstrument(preview.instrument);
          editor.addScoreNote(
            measureId: measureId,
            instrument: preview.instrument,
            tick: tick,
            durationTicks: state.placementDurationTicks,
            exactPosition: tick == preview.tick ? preview.exactPosition : null,
          );
        }
      } else {
        final int duration = state.placementDurationTicks;
        final localGroup = TupletGrid.groupAt(
          measure,
          instrumentId,
          MusicalPosition.fromTicks(tick),
        );
        final int snappedTick = localGroup != null
            ? TupletGrid.snapIn(
                localGroup,
                preview.exactPosition ?? MusicalPosition.fromTicks(tick),
              ).approximateTicks.round()
            : ((tick + duration ~/ 2) ~/ duration) * duration;
        final StaffRest? hoveredRest = measure.rests
            .where((StaffRest rest) => rest.id == preview.existingNoteId)
            .firstOrNull;
        final bool removedRest = editor.removeScoreRestAt(
          measureId: measureId,
          voiceAnchor: hoveredRest == null
              ? preview.instrument
              : DrumKit.requireById(hoveredRest.instrumentId),
          tick: hoveredRest?.tick ?? snappedTick,
          durationTicks: hoveredRest?.durationTicks ?? duration,
        );
        if (!removedRest && !state.placementIsRest) {
          final DrumNote? targetNote = measure.noteAt(
            preview.instrument.id,
            snappedTick,
          );
          final String? noteId = preview.existingNoteId ?? targetNote?.id;
          if (noteId != null) {
            editor.removeNote(measureId: measureId, noteId: noteId);
          }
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
        if (state.placementIsRest) return KeyEventResult.handled;
        final direction = event.logicalKey == LogicalKeyboardKey.arrowUp
            ? 1
            : -1;
        if (_instrumentCycleModifierHeld) {
          final List<String> variants = _variantsForInstrument(instrumentId);
          if (variants.length < 2) {
            return KeyEventResult.handled;
          }
          final String currentVariant = instrumentId == 'closed-hi-hat'
              ? 'hi-hat'
              : instrumentId;
          final int currentIndex = variants.indexOf(currentVariant);
          final int nextIndex =
              (currentIndex + direction + variants.length) % variants.length;
          instrumentId = variants[nextIndex];
        } else {
          final int currentIndex = _staffInstrumentOrder.indexOf(
            _staffPositionInstrument(instrumentId),
          );
          final int nextIndex = currentIndex - direction;
          if (currentIndex < 0 ||
              nextIndex < 0 ||
              nextIndex >= _staffInstrumentOrder.length) {
            return KeyEventResult.handled;
          }
          instrumentId = _staffInstrumentOrder[nextIndex];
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

  List<String> _variantsForInstrument(String instrumentId) {
    final DrumInstrument? instrument = DrumKit.byId(instrumentId);
    if (instrument?.family == InstrumentFamily.tom) {
      return const <String>['high-tom', 'mid-tom', 'low-tom'];
    }
    final String family = DrumKit.familyId(instrumentId);
    if (instrument?.family == InstrumentFamily.cymbal) {
      return const <String>[
        'crash',
        'crash-choked',
        'ride',
        'ride-bell',
        'ride-choked',
        'china',
        'china-choked',
        'splash',
        'splash-choked',
        'stack',
      ];
    }
    return DrumKit.variants[family] ?? <String>[family];
  }

  String _staffPositionInstrument(String instrumentId) =>
      instrumentId == 'pedal-hi-hat'
      ? instrumentId
      : DrumKit.familyId(instrumentId);

  void _onScorePointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent ||
        event.scrollDelta.dy == 0 ||
        widget.focusedMeasureId == null ||
        widget.focusedMeasureId !=
            ref.read(editorControllerProvider).selectedMeasureId ||
        _editPreview == null) {
      return;
    }
    final HardwareKeyboard keyboard = HardwareKeyboard.instance;
    final int direction = event.scrollDelta.dy < 0 ? 1 : -1;
    final bool shiftOnly =
        keyboard.isShiftPressed &&
        !keyboard.isControlPressed &&
        !keyboard.isAltPressed &&
        !keyboard.isMetaPressed;
    final bool variantOnly =
        _instrumentCycleModifierHeld &&
        !keyboard.isShiftPressed &&
        !keyboard.isControlPressed &&
        !keyboard.isAltPressed &&
        !keyboard.isMetaPressed;
    if (!shiftOnly && !variantOnly) return;

    GestureBinding.instance.pointerSignalResolver.register(event, (_) {
      if (!mounted) return;
      if (shiftOnly) {
        final state = ref.read(editorControllerProvider);
        final int currentIndex = _durationChoices.indexOf(
          NoteDuration.base(state.placementDurationTicks),
        );
        if (currentIndex < 0) return;
        final int nextIndex = (currentIndex + direction).clamp(
          0,
          _durationChoices.length - 1,
        );
        if (nextIndex == currentIndex) return;
        final int next = _durationChoices[nextIndex];
        ref
            .read(editorControllerProvider.notifier)
            .setPlacementDuration(
              NoteDuration.isDotted(state.placementDurationTicks)
                  ? next * 3 ~/ 2
                  : next,
            );
      } else if (variantOnly) {
        final StaffNotePreview? preview = _editPreview;
        if (preview == null) return;
        final List<String> variants = _variantsForInstrument(
          preview.instrument.id,
        );
        if (variants.length < 2) return;
        final String currentVariant = preview.instrument.id == 'closed-hi-hat'
            ? 'hi-hat'
            : preview.instrument.id;
        final int currentIndex = variants.indexOf(currentVariant);
        final int nextIndex =
            (currentIndex + direction + variants.length) % variants.length;
        final String nextInstrument = variants[nextIndex];
        final StaffPainter? painter = _currentPainter;
        if (painter == null) return;
        setState(() {
          _editPreview = _previewForPosition(
            painter,
            ref.read(editorControllerProvider),
            preview.measureId,
            nextInstrument,
            preview.tick,
          );
        });
        _announceInstrument(nextInstrument);
        _auditionInstrument(DrumKit.requireById(nextInstrument));
      }
    });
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
    // The painter may render the full score or a reflowed, single-measure
    // editing view. Use its local index for geometry: the pattern's global
    // index would offset previews for every focused measure after the first
    // beyond the visible canvas.
    final int displayMeasureIndex = painter.pattern.indexOfMeasure(measureId);
    if (displayMeasureIndex < 0) return null;
    final instrument = DrumKit.byId(instrumentId);
    if (instrument == null) return null;
    double left = 60;
    for (var index = 0; index < displayMeasureIndex; index++) {
      left += painter.barWidth(index);
    }
    final geometry = painter.measureLayout(displayMeasureIndex);
    final int safeTick = tick.clamp(0, measure.lengthTicks - 1);
    final int voice = state.voicing.voiceOf(instrument);
    final StaffRest? existingRest = measure.rests.where((StaffRest rest) {
      return state.voicing.voiceOf(DrumKit.requireById(rest.instrumentId)) ==
              voice &&
          rest.tick == safeTick;
    }).firstOrNull;
    return StaffNotePreview(
      measureId: measureId,
      instrument: instrument,
      tick: safeTick,
      center: Offset(
        left + geometry.x(safeTick),
        state.placementIsRest || existingRest != null
            ? painter.restPreviewY(
                measure,
                instrument,
                state.placementDurationTicks,
              )
            : painter.staffTop + StaffRhythm.position(instrumentId) * 5.0,
      ),
      existingNoteId:
          existingRest?.id ??
          (state.placementIsRest
              ? null
              : measure.noteAt(instrumentId, safeTick)?.id),
      isRest: state.placementIsRest || existingRest != null,
      isRestTarget: existingRest != null,
    );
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

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(editorControllerProvider);
    final playing =
        widget.active &&
        ref.watch(playbackProvider.select((state) => state.playing));
    ref.listen<int>(
      editorControllerProvider.select(
        (editor) => editor.placementDurationRevision,
      ),
      (previous, next) {
        _resumeScoreInput(resnap: true);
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
    ref.listen<bool>(
      editorControllerProvider.select((editor) => editor.placementIsRest),
      (previous, next) => _resumeScoreInput(),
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
    final displayPattern = _displayPattern(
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
      tieContext: state.scorePattern,
      palette: context.studio,
      zoom: displayZoom,
      devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
      voicing: state.voicing,
      measureNumberOffset: focusedMeasureIndex < 0 ? 0 : focusedMeasureIndex,
      singleMeasureWidth: focusedMeasureWidth,
      showTempoMarks: widget.showTempoMarks,
    );
    final StaffNotePreview? storedEditPreview = _editPreview;
    final StaffNotePreview? activePreview =
        !_staffPreviewActive ||
            widget.focusedMeasureId != state.selectedMeasureId ||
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
    final bool gridObjectSelection =
        state.selectionOrigin == SelectionOrigin.gridNotes;
    final Set<NoteSelection> previewSelectedNotes = <NoteSelection>{
      if (!gridObjectSelection) ...state.selectedNotes,
      if (_selectionStart != null && selectionRect != null)
        ...previewMapper.notesInRect(selectionRect),
    };
    final painter = StaffPainter(
      pattern: displayPattern,
      tieContext: state.scorePattern,
      palette: context.studio,
      selection: gridObjectSelection ? null : state.selection,
      selectedNotes: previewSelectedNotes,
      selectionRect: selectionRect,
      selectionRange: state.selectionRange,
      zoom: displayZoom,
      devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
      voicing: state.voicing,
      hoveredTimeSignatureMeasureId: _hoveredTimeSignatureMeasureId,
      hoveredRestId: _hoveredRestId,
      notePreview: activePreview,
      previewDurationTicks: state.placementDurationTicks,
      insertionCursorTick:
          !playing &&
              (widget.focusedMeasureId == null ||
                  widget.focusedMeasureId == state.selectedMeasureId) &&
              state.insertionCursorSurface == CursorSurface.score
          ? widget.focusedMeasureId == null
                ? state.insertionCursorTick
                : state.insertionCursorTick == null
                ? null
                : state.insertionCursorTick! - focusedStartTick
          : null,
      measureNumberOffset: focusedMeasureIndex < 0 ? 0 : focusedMeasureIndex,
      singleMeasureWidth: focusedMeasureWidth,
      showTempoMarks: widget.showTempoMarks,
    );
    _currentPainter = painter;
    return Focus(
      focusNode: _keyboardFocusNode,
      onKeyEvent: _handleScoreKeyEvent,
      onFocusChange: (hasFocus) {
        if (!hasFocus) {
          _instrumentCycleModifierHeld = false;
          _staffPreviewActive = false;
          _editPreview = null;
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
                  child: Listener(
                    onPointerSignal: _onScorePointerSignal,
                    child: MouseRegion(
                      onHover: (event) {
                        final restHit =
                            widget.focusedMeasureId == state.selectedMeasureId
                            ? painter.restAt(event.localPosition)
                            : null;
                        final measureId =
                            widget.focusedMeasureId == state.selectedMeasureId
                            ? painter.timeSignatureMeasureAt(
                                event.localPosition,
                              )
                            : null;
                        final preview = !_staffPreviewActive
                            ? null
                            : restHit != null
                            ? _previewForPosition(
                                painter,
                                state,
                                restHit.measureId,
                                restHit.instrumentId,
                                restHit.tick,
                              )
                            : widget.focusedMeasureId == state.selectedMeasureId
                            ? painter.previewAt(
                                event.localPosition,
                                selectedMeasureId: state.selectedMeasureId,
                                visibleInstruments: DrumKit.all,
                                durationTicks: state.placementDurationTicks,
                                isRest: state.placementIsRest,
                              )
                            : null;
                        if (measureId != _hoveredTimeSignatureMeasureId ||
                            restHit?.restId != _hoveredRestId ||
                            (_staffPreviewActive && preview != _editPreview)) {
                          setState(() {
                            _hoveredTimeSignatureMeasureId = measureId;
                            _hoveredRestId = restHit?.restId;
                            if (_staffPreviewActive) {
                              _editPreview = preview;
                            }
                          });
                        }
                      },
                      onExit: (_) {
                        if (_hoveredTimeSignatureMeasureId != null ||
                            _hoveredRestId != null) {
                          setState(() {
                            _hoveredTimeSignatureMeasureId = null;
                            _hoveredRestId = null;
                          });
                        }
                      },
                      child: GestureDetector(
                        excludeFromSemantics: true,
                        behavior: HitTestBehavior.opaque,
                        dragStartBehavior: DragStartBehavior.down,
                        onPanStart: (details) {
                          final Offset position = Offset(
                            details.localPosition.dx
                                .clamp(0.0, painter.width)
                                .toDouble(),
                            details.localPosition.dy
                                .clamp(
                                  0.0,
                                  painter.renderedHeight * StaffPainter.scale,
                                )
                                .toDouble(),
                          );
                          setState(() {
                            final String? measureId = painter.measureAtStaff(
                              details.localPosition,
                            );
                            final StaffNotePreview? preview =
                                measureId == widget.focusedMeasureId &&
                                    measureId == state.selectedMeasureId
                                ? painter.previewAt(
                                    details.localPosition,
                                    selectedMeasureId: state.selectedMeasureId,
                                    visibleInstruments: DrumKit.all,
                                    durationTicks: state.placementDurationTicks,
                                    isRest: state.placementIsRest,
                                  )
                                : null;
                            // Drag-selection must not enter score edit mode;
                            // only a deliberate double-click enables previews.
                            _editPreview = _staffPreviewActive ? preview : null;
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
                                    painter.renderedHeight * StaffPainter.scale,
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
                              rangeRight > rangeLeft
                                  ? rangeRight
                                  : rangeLeft + 1,
                              rangeBottom > rangeTop
                                  ? rangeBottom
                                  : rangeTop + 1,
                            );
                            final Set<NoteSelection> selectedNotes = painter
                                .notesInRect(selectionRect);
                            ref
                                .read(editorControllerProvider.notifier)
                                .selectNoteRange(
                                  selectedNotes,
                                  origin: SelectionOrigin.score,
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
                          final bool insideSelection = _isInsideSelection(
                            details.localPosition,
                            painter,
                            state,
                          );
                          final NoteSelection? note = painter.noteAt(
                            details.localPosition,
                          );
                          if (note != null) {
                            ref
                                .read(editorControllerProvider.notifier)
                                .clearGridInsertionCursor();
                          }
                          final String? staffMeasureId = painter.measureAtStaff(
                            details.localPosition,
                          );
                          final String? signatureMeasureId = painter
                              .timeSignatureMeasureAt(details.localPosition);
                          if (note == null &&
                              staffMeasureId == widget.focusedMeasureId &&
                              staffMeasureId == state.selectedMeasureId &&
                              signatureMeasureId == null) {
                            final StaffRestHit? restHit = painter.restAt(
                              details.localPosition,
                            );
                            final StaffNotePreview? preview = restHit != null
                                ? _previewForPosition(
                                    painter,
                                    state,
                                    restHit.measureId,
                                    restHit.instrumentId,
                                    restHit.tick,
                                  )
                                : painter.previewAt(
                                    details.localPosition,
                                    selectedMeasureId: staffMeasureId!,
                                    visibleInstruments: DrumKit.all,
                                    durationTicks: state.placementDurationTicks,
                                    isRest: state.placementIsRest,
                                  );
                            setState(() {
                              _staffPreviewActive = preview != null;
                              _editPreview = preview;
                            });
                            ref
                                .read(editorControllerProvider.notifier)
                                .clearGridInsertionCursor();
                            return;
                          }
                          if (note == null &&
                              (staffMeasureId != widget.focusedMeasureId ||
                                  signatureMeasureId != null)) {
                            setState(() {
                              _staffPreviewActive = false;
                              _editPreview = null;
                            });
                            ref
                                .read(editorControllerProvider.notifier)
                                .clearGridInsertionCursor();
                          }
                          if (widget.stickingMode) {
                            final Set<NoteSelection> selected = <NoteSelection>{
                              ...state.selectedNotes,
                              if (state.selection != null) state.selection!,
                            };
                            if (selected.length > 1) {
                              unawaited(
                                showStickingPatternMenu(
                                  context: context,
                                  globalPosition: details.globalPosition,
                                ).then((preset) {
                                  if (preset != null && context.mounted) {
                                    ref
                                        .read(editorControllerProvider.notifier)
                                        .setStickingPattern(preset.hands);
                                  }
                                }),
                              );
                              return;
                            }
                            if (note == null) return;
                            ref
                                .read(editorControllerProvider.notifier)
                                .setNoteSticking(
                                  note.measureId,
                                  note.noteId,
                                  StickingHand.right,
                                );
                            return;
                          }
                          if (widget.onNoteContext != null &&
                              (note != null ||
                                  (insideSelection &&
                                      state.selectedNotes.isNotEmpty))) {
                            widget.onNoteContext!(
                              note ?? state.selectedNotes.first,
                              details.globalPosition,
                            );
                            return;
                          }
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
                        onTertiaryTapUp: (details) {
                          if (!widget.stickingMode) return;
                          final Set<NoteSelection> selected = <NoteSelection>{
                            ...state.selectedNotes,
                            if (state.selection != null) state.selection!,
                          };
                          final controller = ref.read(
                            editorControllerProvider.notifier,
                          );
                          if (selected.length > 1) {
                            controller.setSticking(null);
                            return;
                          }
                          final NoteSelection? note = painter.noteAt(
                            details.localPosition,
                          );
                          if (note == null) return;
                          controller.setNoteSticking(
                            note.measureId,
                            note.noteId,
                            null,
                          );
                        },
                        onTapUp: (details) {
                          final String? staffMeasureId = painter.measureAtStaff(
                            details.localPosition,
                          );
                          final String? timeSignatureMeasureId = painter
                              .timeSignatureMeasureAt(details.localPosition);
                          final StaffRestHit? clickedRest = widget.stickingMode
                              ? null
                              : painter.restAt(details.localPosition);
                          final NoteSelection? clickedNote = painter.noteAt(
                            details.localPosition,
                          );
                          final bool inFocusedStaff =
                              staffMeasureId != null &&
                              staffMeasureId == widget.focusedMeasureId &&
                              staffMeasureId == state.selectedMeasureId &&
                              timeSignatureMeasureId == null;
                          final StaffNotePreview? previewAtClick =
                              !_staffPreviewActive || !inFocusedStaff
                              ? null
                              : clickedRest != null
                              ? _previewForPosition(
                                  painter,
                                  state,
                                  clickedRest.measureId,
                                  clickedRest.instrumentId,
                                  clickedRest.tick,
                                )
                              : painter.previewAt(
                                  details.localPosition,
                                  selectedMeasureId: staffMeasureId,
                                  visibleInstruments: DrumKit.all,
                                  durationTicks: state.placementDurationTicks,
                                  isRest: state.placementIsRest,
                                );
                          if (!inFocusedStaff ||
                              _editPreview != previewAtClick) {
                            setState(() {
                              if (!inFocusedStaff) {
                                _staffPreviewActive = false;
                              }
                              _editPreview = previewAtClick;
                            });
                          }
                          if (inFocusedStaff &&
                              clickedNote == null &&
                              clickedRest == null) {
                            final int cursorTick = painter
                                .scoreCursorTickForPoint(
                                  staffMeasureId,
                                  details.localPosition,
                                  state.grid,
                                );
                            ref
                                .read(editorControllerProvider.notifier)
                                .setGridInsertionCursor(
                                  measureId: staffMeasureId,
                                  tick: cursorTick,
                                  surface: CursorSurface.score,
                                );
                          } else {
                            ref
                                .read(editorControllerProvider.notifier)
                                .clearGridInsertionCursor();
                          }
                          final bool insideSelection = _isInsideSelection(
                            details.localPosition,
                            painter,
                            state,
                          );
                          final NoteSelection? note = clickedNote;
                          if (widget.stickingMode && note != null) {
                            ref
                                .read(editorControllerProvider.notifier)
                                .setNoteSticking(
                                  note.measureId,
                                  note.noteId,
                                  StickingHand.left,
                                );
                            return;
                          }
                          final String? measureId = painter.measureAt(
                            details.localPosition,
                          );
                          if (timeSignatureMeasureId != null &&
                              timeSignatureMeasureId ==
                                  widget.focusedMeasureId) {
                            widget.onMeasureTimeRequest(
                              timeSignatureMeasureId,
                              details.globalPosition,
                            );
                            return;
                          }
                          final restHit = clickedRest;
                          if (restHit != null &&
                              restHit.measureId == widget.focusedMeasureId) {
                            setState(() {
                              _hoveredRestId = restHit.restId;
                              _editPreview = _previewForPosition(
                                painter,
                                state,
                                restHit.measureId,
                                restHit.instrumentId,
                                restHit.tick,
                              );
                            });
                            return;
                          }
                          final editor = ref.read(
                            editorControllerProvider.notifier,
                          );
                          if (note != null) {
                            if (!insideSelection ||
                                !state.selectedNotes.contains(note)) {
                              editor.selectNote(
                                measureId: note.measureId,
                                noteId: note.noteId,
                              );
                            }
                            return;
                          }
                          if (measureId == null) {
                            return;
                          }
                          if (measureId == widget.focusedMeasureId) {
                            final preview = _staffPreviewActive
                                ? painter.previewAt(
                                    details.localPosition,
                                    selectedMeasureId: measureId,
                                    visibleInstruments: DrumKit.all,
                                    durationTicks: state.placementDurationTicks,
                                    isRest: state.placementIsRest,
                                  )
                                : null;
                            if (preview != null) {
                              setState(() => _editPreview = preview);
                            }
                          }
                        },
                        child: Stack(
                          children: [
                            RepaintBoundary(
                              child: CustomPaint(
                                painter: painter,
                                size: Size(
                                  painter.width,
                                  painter.renderedHeight,
                                ),
                              ),
                            ),
                            if (widget.active)
                              Positioned.fill(
                                child: StaffPlayhead(
                                  metrics: painter,
                                  scoreStartTick: focusedStartTick,
                                  color: context.studio.textPrimary,
                                ),
                              ),
                          ],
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
    final int baseDuration = NoteDuration.base(durationTicks);
    final String baseLabel = switch (baseDuration) {
      >= 3840 => 'Whole note',
      >= 1920 => 'Half note',
      >= 960 => 'Quarter note',
      >= 480 => 'Eighth note',
      >= 240 => 'Sixteenth note',
      >= 120 => 'Thirty-second note',
      >= 60 => 'Sixty-fourth note',
      _ => 'Note',
    };
    final String label = NoteDuration.isDotted(durationTicks)
        ? 'Dotted $baseLabel'
        : baseLabel;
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
            switch (mode) {
              GridMode.straight => 'Straight',
              GridMode.triplet => 'Triplet',
              GridMode.dotted => 'Dotted',
            },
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
    if (mode == GridMode.dotted) {
      canvas.drawCircle(Offset(headXs.first + 10, 25), 1.7, ink);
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
    final int baseDuration = NoteDuration.base(durationTicks);
    final bool whole = baseDuration >= 3840;
    final Offset head = whole
        ? Offset(size.width / 2, size.height / 2)
        : Offset(9, size.height - 7);
    StaffGlyphs.head(
      canvas,
      head,
      DrumKit.snare,
      baseDuration,
      NoteArticulation.normal,
      color,
    );
    final int beams = switch (baseDuration) {
      960 => 0,
      480 => 1,
      240 => 2,
      120 => 3,
      60 => 4,
      _ => 0,
    };
    if (!whole) {
      const Offset stemTip = Offset(15, 3);
      canvas.drawLine(
        Offset(head.dx + 5, head.dy - 1),
        stemTip,
        Paint()
          ..color = color
          ..strokeWidth = 1.5,
      );
      if (beams > 0) StaffGlyphs.flag(canvas, stemTip, beams, true, color);
    }
    if (NoteDuration.isDotted(durationTicks)) {
      canvas.drawCircle(
        Offset(head.dx + (whole ? 9 : 11), head.dy - 4),
        1.6,
        Paint()..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _DurationNotePainter oldDelegate) =>
      durationTicks != oldDelegate.durationTicks || color != oldDelegate.color;
}
