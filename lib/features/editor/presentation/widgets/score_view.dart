import '../../../../core/utilities/edit_drag_devices.dart';
import '../../../../core/utilities/score_double_tap.dart';
import '../../../../core/utilities/studio_commands.dart';
import '../../../../core/widgets/modified_trackpad_scroll.dart';
import '../../domain/services/tuplet_grid.dart';
import '../../domain/entities/musical_position.dart';
import '../../domain/entities/notation_settings.dart';

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';

import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../core/utilities/browser_wheel_event.dart';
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
import '../painters/staff_measure_layout.dart';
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

class _ScoreViewState extends ConsumerState<ScoreView>
    with WidgetsBindingObserver {
  static const List<String> _staffInstrumentOrder = <String>[
    'china',
    'stack',
    'crash',
    'splash',
    'crash-2',
    'hi-hat',
    'cowbell',
    'ride',
    'high-tom',
    'snare',
    'mid-tom',
    'low-tom',
    'very-low-tom',
    'kick-f',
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
  Map<String, StaffRestHit> _selectedScoreRestTargets =
      <String, StaffRestHit>{};
  bool _instrumentCycleModifierHeld = false;
  bool _staffPreviewActive = false;
  bool _pointerOutsideStaff = false;
  Offset? _lastPointerLocalPosition;
  NoteSelection? _previewNavigationSelection;
  EditorController? _previewNavigationController;
  Map<NoteSelection, ScoreNoteMoveTarget>? _keyboardMoveTargets;
  EditorController? _keyboardMoveController;
  Map<NoteSelection, ScoreNoteMoveTarget>? _pointerMoveTargets;
  NoteSelection? _pointerMoveAnchor;
  MusicalPosition? _pointerMoveAnchorPosition;
  String? _pointerMoveAnchorInstrument;
  String? _pointerDropInstrument;
  double? _pointerDropVariantY;
  Offset? _pointerDropPosition;
  NoteSelection? _pressedScoreNote;
  final _noteTaps = ScoreDoubleTap<NoteSelection>();
  double _modifiedScrollRemainder = 0;
  final GlobalKey _scoreInputSurfaceKey = GlobalKey();
  final FocusNode _keyboardFocusNode = FocusNode(debugLabel: 'score-staff');
  StaffPainter? _currentPainter;
  (DrumPattern, int)? _focusedScoreKey;
  DrumPattern? _focusedScore;
  void Function()? _removeBrowserWheelListener;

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
    WidgetsBinding.instance.addObserver(this);
    _removeBrowserWheelListener = BrowserWheelEvent.listen(_handleBrowserWheel);
    GestureBinding.instance.pointerRouter.addGlobalRoute(
      _handleGlobalPointerEvent,
    );
  }

  @override
  void dispose() {
    _noteTaps.reset();
    _finishKeyboardMove(repaint: false);
    WidgetsBinding.instance.removeObserver(this);
    _removeBrowserWheelListener?.call();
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
    if ((oldWidget.active && !widget.active) ||
        oldWidget.focusedMeasureId != widget.focusedMeasureId) {
      _finishKeyboardMove(repaint: false);
    }
    if ((!widget.active && oldWidget.active) ||
        widget.focusedMeasureId != oldWidget.focusedMeasureId) {
      _staffPreviewActive = false;
      _editPreview = null;
      _selectedScoreRestTargets = <String, StaffRestHit>{};
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      _finishKeyboardMove();
      _instrumentCycleModifierHeld = false;
    }
  }

  void _handleGlobalPointerEvent(PointerEvent event) {
    if (event is! PointerDownEvent ||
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
      if (_keyboardMoveTargets != null) _finishKeyboardMove();
      if (_staffPreviewActive || _selectedScoreRestTargets.isNotEmpty) {
        setState(() {
          _staffPreviewActive = false;
          _editPreview = null;
          _selectedScoreRestTargets = <String, StaffRestHit>{};
        });
      }
    }
  }

  void _handleBrowserWheel(BrowserWheelEvent wheel) {
    if (!widget.active ||
        !_staffPreviewActive ||
        !_keyboardFocusNode.hasFocus ||
        ModalRoute.of(context)?.isCurrent == false ||
        !wheel.primaryModifier ||
        wheel.otherModifier ||
        wheel.shift ||
        wheel.alt ||
        wheel.delta == 0 ||
        widget.focusedMeasureId == null) {
      return;
    }
    final BuildContext? surfaceContext = _scoreInputSurfaceKey.currentContext;
    final RenderObject? renderObject = surfaceContext?.findRenderObject();
    if (renderObject is! RenderBox ||
        !renderObject.attached ||
        !renderObject.hasSize) {
      return;
    }
    final Offset localPosition = renderObject.globalToLocal(wheel.position);
    if (!(Offset.zero & renderObject.size).contains(localPosition)) return;
    final EditorState state = ref.read(editorControllerProvider);
    if (widget.focusedMeasureId != state.selectedMeasureId) return;
    final selected = _verticalMoveSelection(state, localPosition);
    if (selected.isEmpty) return;
    wheel.consume();
    _moveSelectedVertically(wheel.delta < 0 ? 1 : -1);
  }

  Set<NoteSelection> _verticalMoveSelection(EditorState state, Offset? point) {
    final selection = _selectScoreNotesAtPointer(state, null);
    if (selection.any((note) => note.measureId == widget.focusedMeasureId)) {
      return selection;
    }
    final hit = point == null ? null : _currentPainter?.noteAt(point);
    return hit != null && hit.measureId == widget.focusedMeasureId
        ? _selectScoreNotesAtPointer(state, hit)
        : const {};
  }

  void _moveSelectedVertically(int direction) => _moveSelectedByKeyboard(
    direction > 0 ? LogicalKeyboardKey.arrowUp : LogicalKeyboardKey.arrowDown,
    withinCategory: false,
  );

  bool _cycleStaffInstrument(int direction, Offset? point) {
    if (_cycleSharedDropInstrument(direction)) return true;
    if (!_staffPreviewActive || _pointerMoveTargets != null) return false;
    final state = ref.read(editorControllerProvider);
    if (state.placementIsRest) return false;
    final hit = point == null ? null : _currentPainter?.noteAt(point);
    final selected = hit != null && hit.measureId == widget.focusedMeasureId
        ? _selectScoreNotesAtPointer(state, hit)
        : _verticalMoveSelection(state, null);
    if (selected.isNotEmpty) {
      _moveSelectedByKeyboard(
        direction > 0
            ? LogicalKeyboardKey.arrowUp
            : LogicalKeyboardKey.arrowDown,
        withinCategory: true,
      );
      _finishKeyboardMove();
      final changed = ref.read(editorControllerProvider).selectedNote;
      if (changed != null) {
        _announceInstrument(changed.instrumentId);
        _auditionInstrument(DrumKit.requireById(changed.instrumentId));
      }
      return true;
    }
    final preview = _editPreview;
    final painter = _currentPainter;
    if (preview == null || painter == null) return false;
    final id = _instrumentForVerticalMove(
      preview.instrument.id,
      direction,
      withinCategory: true,
    );
    if (id == null) return false;
    setState(() {
      _editPreview = _previewForPosition(
        painter,
        state,
        preview.measureId,
        id,
        preview.tick,
      );
    });
    _announceInstrument(id);
    _auditionInstrument(DrumKit.requireById(id));
    return true;
  }

  void _finishKeyboardMove({bool repaint = true, bool commit = true}) {
    final Map<NoteSelection, ScoreNoteMoveTarget>? targets =
        _keyboardMoveTargets;
    _keyboardMoveTargets = null;
    _pointerMoveTargets = null;
    _pointerMoveAnchor = null;
    _pointerMoveAnchorPosition = null;
    _pointerMoveAnchorInstrument = null;
    _pointerDropPosition = null;
    _pointerDropInstrument = null;
    _pointerDropVariantY = null;
    final EditorController? controller = _keyboardMoveController;
    _keyboardMoveController = null;
    if (commit && targets != null) {
      controller?.commitScoreNoteMove(targets);
      // Rebase the visible preview on the committed model. A rejected or
      // boundary-limited move must not leave a ghost preview at its attempted
      // destination.
      final EditorState committed = ref.read(editorControllerProvider);
      final StaffPainter? painter = _currentPainter;
      final String? previewNoteId = _editPreview?.existingNoteId;
      if (painter != null && previewNoteId != null) {
        for (final Measure measure in committed.pattern.measures) {
          final DrumNote? note = measure.noteById(previewNoteId);
          if (note != null && measure.id == widget.focusedMeasureId) {
            _editPreview = _previewForExistingNote(
              painter,
              committed,
              measure.id,
              note,
            );
            break;
          }
        }
      }
    }
    // Once Ctrl movement starts, a preview-navigation selection becomes a
    // deliberate edit selection. Keep it after commit so another Ctrl series
    // can start from the newly moved note.
    _previewNavigationSelection = null;
    _previewNavigationController = null;
    if (mounted && repaint) setState(() {});
  }

  void _clearPreviewNavigationSelection() {
    final NoteSelection? previewSelection = _previewNavigationSelection;
    _previewNavigationSelection = null;
    final EditorController? controller = _previewNavigationController;
    _previewNavigationController = null;
    if (previewSelection == null || controller == null) return;
    controller.clearSelection();
  }

  void _removeSelectedScoreRestTargets() {
    if (_selectedScoreRestTargets.isEmpty) return;
    final Map<String, Set<String>> enteredIds = <String, Set<String>>{};
    final Map<String, Set<String>> automaticKeys = <String, Set<String>>{};
    for (final StaffRestHit hit in _selectedScoreRestTargets.values) {
      if (hit.restId.startsWith('auto:')) {
        (automaticKeys[hit.measureId] ??= <String>{}).addAll(
          hit.allAutomaticKeys,
        );
      } else {
        (enteredIds[hit.measureId] ??= <String>{}).add(hit.restId);
        (automaticKeys[hit.measureId] ??= <String>{}).addAll(
          hit.allAutomaticKeys,
        );
      }
    }
    ref
        .read(editorControllerProvider.notifier)
        .removeScoreRestTargets(
          enteredRestIdsByMeasure: enteredIds,
          automaticKeysByMeasure: automaticKeys,
        );
    setState(() => _selectedScoreRestTargets.clear());
  }

  void _syncPreviewNavigationSelection(StaffNotePreview? nextPreview) {
    final NoteSelection? current = _previewNavigationSelection;
    final EditorState state = ref.read(editorControllerProvider);
    final NoteSelection? singleSelected = state.selectedNotes.length == 1
        ? state.selectedNotes.single
        : state.selection;
    final bool sameNote =
        singleSelected != null &&
        nextPreview?.measureId == singleSelected.measureId &&
        nextPreview?.existingNoteId == singleSelected.noteId;
    if (sameNote) return;

    if (current != null) {
      _clearPreviewNavigationSelection();
    }
  }

  bool _activateStaffPreviewAt(
    Offset position,
    StaffPainter painter,
    EditorState state,
  ) {
    final String? staffMeasureId = painter.measureAtStaff(position);
    if (staffMeasureId == null ||
        staffMeasureId != widget.focusedMeasureId ||
        staffMeasureId != state.selectedMeasureId ||
        painter.timeSignatureMeasureAt(position) != null) {
      return false;
    }
    final NoteSelection? noteHit = painter.noteAt(position);
    final StaffNotePreview? preview = noteHit != null
        ? _previewForExistingNote(
            painter,
            state,
            noteHit.measureId,
            state.pattern
                .measureById(noteHit.measureId)!
                .noteById(noteHit.noteId)!,
          )
        : painter.previewAt(
            position,
            selectedMeasureId: staffMeasureId,
            visibleInstruments: DrumKit.all,
            durationTicks: state.placementDurationTicks,
            isRest: state.placementIsRest,
            snapToNearestInstrument: true,
            preferredInstrumentId: _editPreview?.instrument.id,
          );
    if (preview == null) return false;
    _syncPreviewNavigationSelection(preview);
    if (noteHit != null) _selectPreviewNote(preview, state);
    setState(() {
      _staffPreviewActive = true;
      _editPreview = preview;
    });
    ref.read(editorControllerProvider.notifier).clearGridInsertionCursor();
    return true;
  }

  void _insertOrToggleScoreNote(StaffNotePreview preview, EditorState state) {
    final EditorController editor = ref.read(editorControllerProvider.notifier);
    if (state.placementIsRest) {
      if (preview.isRestTarget) {
        editor.removeScoreRestTargets(
          enteredRestIdsByMeasure:
              preview.existingNoteId == null ||
                  preview.existingNoteId!.startsWith('auto:')
              ? const <String, Set<String>>{}
              : <String, Set<String>>{
                  preview.measureId: <String>{preview.existingNoteId!},
                },
          automaticKeysByMeasure: <String, Set<String>>{
            if (preview.allAutomaticRestKeys.isNotEmpty)
              preview.measureId: preview.allAutomaticRestKeys,
          },
        );
      } else {
        editor.addScoreRest(
          measureId: preview.measureId,
          voiceAnchor: preview.instrument,
          tick: preview.tick,
          durationTicks: state.placementDurationTicks,
          staffOffset: preview.restStaffOffset,
        );
      }
      return;
    }

    final Measure? measure = state.pattern.measureById(preview.measureId);
    final DrumNote? existing =
        (preview.existingNoteId == null
            ? null
            : measure?.noteById(preview.existingNoteId!)) ??
        measure?.notes
            .where(
              (note) =>
                  note.instrumentId == preview.instrument.id &&
                  note.musicalPosition ==
                      (preview.exactPosition ??
                          MusicalPosition.fromTicks(preview.tick)),
            )
            .firstOrNull;
    if (existing != null) {
      editor.removeNote(measureId: preview.measureId, noteId: existing.id);
      return;
    }
    // PatternEditing.addNote trims an overlapping authored rest in the same
    // undoable edit as the note insertion, preserving any silent tail.
    _auditionInstrument(preview.instrument);
    editor.addScoreNote(
      measureId: preview.measureId,
      instrument: preview.instrument,
      tick: preview.tick,
      durationTicks: state.placementDurationTicks,
      exactPosition: preview.exactPosition,
    );
  }

  void _applyStaffToolShortcut(LogicalKeyboardKey key, {required bool shift}) {
    final EditorController controller = ref.read(
      editorControllerProvider.notifier,
    );
    final EditorState state = ref.read(editorControllerProvider);
    final Set<NoteSelection> selected = <NoteSelection>{
      ...state.selectedNotes,
      if (state.selectedNotes.isEmpty && state.selection != null)
        state.selection!,
    };
    if (selected.isEmpty) return;
    switch ((key, shift)) {
      case (LogicalKeyboardKey.keyA, false):
        controller.setArticulation(NoteArticulation.accent);
      case (LogicalKeyboardKey.keyA, true):
        controller.setSelectedMarcato();
      case (LogicalKeyboardKey.keyG, false):
        controller.setArticulation(NoteArticulation.ghost);
      case (LogicalKeyboardKey.keyF, false):
        controller.setGraceGroup(GraceGroupKind.flam);
      case (LogicalKeyboardKey.keyD, false):
        controller.setGraceGroup(GraceGroupKind.drag);
      case (LogicalKeyboardKey.keyB, false):
        controller.cycleSelectedRolls();
      case (LogicalKeyboardKey.keyB, true):
        final List<DrumNote> selectedNotes = <DrumNote>[
          for (final NoteSelection selection in selected)
            if (state.pattern
                    .measureById(selection.measureId)
                    ?.noteById(selection.noteId)
                case final DrumNote note)
              note,
        ];
        final bool allBuzz =
            selectedNotes.isNotEmpty &&
            selectedNotes.every((note) => note.roll?.kind == RollKind.buzz);
        controller.setRollSpec(
          allBuzz
              ? null
              : RollSpec(
                  kind: RollKind.buzz,
                  slashes: 1,
                  writtenDurationTicks: controller.selectedWrittenDuration,
                ),
        );
    }
  }

  ({String measureId, MusicalPosition position, String instrumentId})?
  _scoreDropTarget(
    Offset point,
    StaffPainter painter,
    EditorState state, {
    required String preferredInstrumentId,
    String? overrideInstrumentId,
  }) {
    final String? measureId = painter.measureAtStaff(point);
    if (measureId == null) return null;
    final int index = state.pattern.indexOfMeasure(measureId);
    if (index < 0) return null;
    final Measure measure = state.pattern.measures[index];
    final double staffY = point.dy / StaffPainter.scale;
    final String preferredFamily = _staffPositionInstrument(
      preferredInstrumentId,
    );
    final int preferredIndex = _staffInstrumentOrder.indexOf(preferredFamily);
    final Map<String, double> distanceByFamily = <String, double>{};
    for (final String family in _staffInstrumentOrder) {
      distanceByFamily[family] =
          (staffY - (painter.staffTop + StaffRhythm.position(family) * 5))
              .abs();
    }
    final double nearestY = distanceByFamily.values.reduce(
      (left, right) => left < right ? left : right,
    );
    final List<String> nearestFamilies = _staffInstrumentOrder
        .where((family) => (distanceByFamily[family]! - nearestY).abs() < .001)
        .toList(growable: false);
    final String instrumentId =
        overrideInstrumentId ??
        (nearestFamilies.contains(preferredFamily)
            ? preferredFamily
            : nearestFamilies.reduce((left, right) {
                if (preferredIndex < 0) return left;
                final int leftDistance =
                    (_staffInstrumentOrder.indexOf(left) - preferredIndex)
                        .abs();
                final int rightDistance =
                    (_staffInstrumentOrder.indexOf(right) - preferredIndex)
                        .abs();
                return rightDistance < leftDistance ? right : left;
              }));
    final DrumInstrument? instrument = DrumKit.byId(instrumentId);
    if (instrument == null) return null;
    final double rawTick = painter.measureTickForX(index, point.dx);
    final MusicalPosition rawPosition = MusicalPosition(
      (rawTick * 1000000).round(),
      1000000,
    );
    final TupletHint? tuplet = TupletGrid.groupAt(
      measure,
      instrument.id,
      rawPosition,
    );
    final MusicalPosition position = tuplet != null
        ? TupletGrid.snapIn(tuplet, rawPosition)
        : MusicalPosition.fromTicks(
            ((rawTick / 60).round() * 60).clamp(0, measure.lengthTicks - 1),
          );
    return (
      measureId: measureId,
      position: position,
      instrumentId: instrumentId,
    );
  }

  void _startPointerNoteMove(
    NoteSelection anchor,
    Offset point,
    EditorState state,
  ) {
    final EditorController editor = ref.read(editorControllerProvider.notifier);
    final Set<NoteSelection> selected = <NoteSelection>{
      ...state.selectedNotes,
      if (state.selectedNotes.isEmpty && state.selection != null)
        state.selection!,
    };
    if (!selected.contains(anchor)) {
      editor.selectNote(measureId: anchor.measureId, noteId: anchor.noteId);
    }
    final EditorState currentState = ref.read(editorControllerProvider);
    final Map<NoteSelection, ScoreNoteMoveTarget> targets =
        _selectedScoreMoveTargets(currentState);
    final ScoreNoteMoveTarget? anchorTarget = targets[anchor];
    if (anchorTarget == null) return;
    _pointerMoveTargets = targets;
    _pointerMoveAnchor = anchor;
    _pointerMoveAnchorPosition = anchorTarget.position;
    _pointerMoveAnchorInstrument = anchorTarget.instrumentId;
    _keyboardMoveTargets = targets;
    _keyboardMoveController = editor;
  }

  void _updatePointerNoteMove(Offset point, StaffPainter painter) {
    final Map<NoteSelection, ScoreNoteMoveTarget>? origins =
        _pointerMoveTargets;
    final NoteSelection? anchor = _pointerMoveAnchor;
    final MusicalPosition? anchorPosition = _pointerMoveAnchorPosition;
    final String? anchorInstrument = _pointerMoveAnchorInstrument;
    if (origins == null ||
        anchor == null ||
        anchorPosition == null ||
        anchorInstrument == null) {
      return;
    }
    final EditorState state = ref.read(editorControllerProvider);
    _pointerDropPosition = point;
    if (_pointerDropVariantY case final y? when (point.dy - y).abs() > 5) {
      _pointerDropVariantY = null;
      _pointerDropInstrument = null;
    }
    final target = _scoreDropTarget(
      point,
      painter,
      state,
      preferredInstrumentId: anchorInstrument,
      overrideInstrumentId: _pointerDropInstrument,
    );
    if (target == null) return;
    final int anchorStaffIndex = _staffInstrumentOrder.indexOf(
      _staffPositionInstrument(anchorInstrument),
    );
    final int targetStaffIndex = _staffInstrumentOrder.indexOf(
      _staffPositionInstrument(target.instrumentId),
    );
    if (anchorStaffIndex < 0 || targetStaffIndex < 0) return;
    final int verticalSteps = anchorStaffIndex - targetStaffIndex;
    final int targetMeasureIndex = state.pattern.indexOfMeasure(
      target.measureId,
    );
    if (targetMeasureIndex < 0) return;
    final int targetMeasureStart = state.pattern.measures
        .take(targetMeasureIndex)
        .fold<int>(0, (sum, measure) => sum + measure.lengthTicks);
    final MusicalPosition targetAbsolutePosition =
        MusicalPosition.fromTicks(targetMeasureStart) + target.position;
    final MusicalPosition delta = targetAbsolutePosition - anchorPosition;
    final Map<NoteSelection, ScoreNoteMoveTarget> next =
        <NoteSelection, ScoreNoteMoveTarget>{};
    for (final MapEntry<NoteSelection, ScoreNoteMoveTarget> entry
        in origins.entries) {
      String instrumentId = entry.value.instrumentId;
      final int direction = verticalSteps.sign;
      for (var step = 0; step < verticalSteps.abs(); step++) {
        final String? moved = _instrumentForVerticalMove(
          instrumentId,
          direction,
          withinCategory: false,
        );
        if (moved == null) break;
        instrumentId = moved;
      }
      next[entry.key] = ScoreNoteMoveTarget(
        instrumentId: entry.key == anchor && _pointerDropInstrument != null
            ? target.instrumentId
            : instrumentId,
        position: entry.value.position + delta,
      );
    }
    if (!_keyboardMoveFits(state, next)) {
      _keyboardMoveTargets = origins;
      _updateEditPreviewForMove(state, origins);
      setState(() {});
      return;
    }
    _keyboardMoveTargets = next;
    _updateEditPreviewForMove(state, next);
    setState(() {});
  }

  bool _cycleSharedDropInstrument(int direction) {
    final point = _pointerDropPosition;
    final painter = _currentPainter;
    final anchor = _pointerMoveAnchorInstrument;
    if (point == null || painter == null || anchor == null) return false;
    final state = ref.read(editorControllerProvider);
    final current =
        _pointerDropInstrument ??
        _scoreDropTarget(
          point,
          painter,
          state,
          preferredInstrumentId: anchor,
        )?.instrumentId;
    if (current == null || DrumKit.byId(current)?.isCymbal != true) {
      return false;
    }
    final id = _instrumentForVerticalMove(
      current,
      direction,
      withinCategory: true,
    );
    if (id == null) return false;
    _pointerDropInstrument = id;
    _pointerDropVariantY = point.dy;
    _updatePointerNoteMove(point, painter);
    final applied = _keyboardMoveTargets?[_pointerMoveAnchor]?.instrumentId;
    if (applied != null) _announceInstrument(applied);
    return true;
  }

  void _selectPreviewNote(StaffNotePreview preview, EditorState state) {
    final String? noteId = preview.existingNoteId;
    if (preview.isRest || noteId == null) {
      _syncPreviewNavigationSelection(preview);
      return;
    }
    final Measure? measure = state.pattern.measureById(preview.measureId);
    if (measure?.noteById(noteId) == null) {
      _syncPreviewNavigationSelection(preview);
      return;
    }
    final NoteSelection target = NoteSelection(
      measureId: preview.measureId,
      noteId: noteId,
    );
    _syncPreviewNavigationSelection(preview);
    final EditorController controller = ref.read(
      editorControllerProvider.notifier,
    );
    controller.selectNote(measureId: target.measureId, noteId: target.noteId);
    _previewNavigationSelection = target;
    _previewNavigationController = controller;
  }

  Map<NoteSelection, ScoreNoteMoveTarget> _selectedScoreMoveTargets(
    EditorState state,
  ) {
    final Set<NoteSelection> selected = <NoteSelection>{
      ...state.selectedNotes,
      if (state.selectedNotes.isEmpty && state.selection != null)
        state.selection!,
    };
    final List<int> starts = <int>[];
    var cursor = 0;
    for (final Measure measure in state.pattern.measures) {
      starts.add(cursor);
      cursor += measure.lengthTicks;
    }
    final Map<NoteSelection, ScoreNoteMoveTarget> result =
        <NoteSelection, ScoreNoteMoveTarget>{};
    for (final NoteSelection ref in selected) {
      final int index = state.pattern.indexOfMeasure(ref.measureId);
      if (index < 0) continue;
      final DrumNote? note = state.pattern.measures[index].noteById(ref.noteId);
      if (note == null) continue;
      result[ref] = ScoreNoteMoveTarget(
        instrumentId: note.instrumentId,
        position:
            MusicalPosition.fromTicks(starts[index]) + note.musicalPosition,
      );
    }
    return result;
  }

  MusicalPosition _scoreMoveStep(
    EditorState state,
    Map<NoteSelection, ScoreNoteMoveTarget> targets,
  ) {
    if (targets.isEmpty) return MusicalPosition.fromTicks(60);
    final ScoreNoteMoveTarget target = targets.values.first;
    final List<int> starts = <int>[];
    var cursor = 0;
    for (final Measure measure in state.pattern.measures) {
      starts.add(cursor);
      cursor += measure.lengthTicks;
    }
    for (var index = 0; index < state.pattern.measures.length; index++) {
      final int start = starts[index];
      final Measure measure = state.pattern.measures[index];
      if (target.position.compareTo(MusicalPosition.fromTicks(start)) >= 0 &&
          target.position.compareTo(
                MusicalPosition.fromTicks(start + measure.lengthTicks),
              ) <
              0) {
        final MusicalPosition local =
            target.position - MusicalPosition.fromTicks(start);
        final TupletHint? group = TupletGrid.groupAt(
          measure,
          target.instrumentId,
          local,
        );
        return group?.step ?? MusicalPosition.fromTicks(60);
      }
    }
    return MusicalPosition.fromTicks(60);
  }

  bool _keyboardMoveFits(
    EditorState state,
    Map<NoteSelection, ScoreNoteMoveTarget> targets,
  ) {
    final List<int> starts = <int>[];
    final moving = targets.keys.map((ref) => ref.noteId).toSet();
    final destinations = <(String, String, MusicalPosition)>{};
    var cursor = 0;
    for (final Measure measure in state.pattern.measures) {
      starts.add(cursor);
      cursor += measure.lengthTicks;
    }
    for (final MapEntry<NoteSelection, ScoreNoteMoveTarget> entry
        in targets.entries) {
      final int sourceIndex = state.pattern.indexOfMeasure(entry.key.measureId);
      if (sourceIndex < 0) return false;
      final DrumNote? source = state.pattern.measures[sourceIndex].noteById(
        entry.key.noteId,
      );
      if (source == null) return false;
      int destinationIndex = -1;
      for (var index = 0; index < state.pattern.measures.length; index++) {
        final int start = starts[index];
        final int end = start + state.pattern.measures[index].lengthTicks;
        if (entry.value.position.compareTo(MusicalPosition.fromTicks(start)) >=
                0 &&
            entry.value.position.compareTo(MusicalPosition.fromTicks(end)) <
                0) {
          destinationIndex = index;
          break;
        }
      }
      if (destinationIndex < 0) return false;
      final MusicalPosition local =
          entry.value.position -
          MusicalPosition.fromTicks(starts[destinationIndex]);
      if ((local + source.musicalDuration).compareTo(
            MusicalPosition.fromTicks(
              state.pattern.measures[destinationIndex].lengthTicks,
            ),
          ) >
          0) {
        return false;
      }
      final destination = state.pattern.measures[destinationIndex];
      final id = entry.value.instrumentId;
      if (!destinations.add((destination.id, id, local)) ||
          destination.notes.any(
            (note) =>
                !moving.contains(note.id) &&
                note.instrumentId == id &&
                note.musicalPosition == local,
          )) {
        return false;
      }
    }
    return true;
  }

  void _updateEditPreviewForMove(
    EditorState state,
    Map<NoteSelection, ScoreNoteMoveTarget> targets,
  ) {
    if (!_staffPreviewActive || targets.isEmpty) return;
    final StaffPainter? painter = _currentPainter;
    if (painter == null) return;
    final StaffNotePreview? currentPreview = _editPreview;
    NoteSelection? anchor;
    if (currentPreview?.existingNoteId != null) {
      anchor = targets.keys
          .where((ref) => ref.noteId == currentPreview!.existingNoteId)
          .firstOrNull;
    }
    anchor ??= state.selection != null && targets.containsKey(state.selection)
        ? state.selection
        : targets.keys.first;
    final NoteSelection anchorRef = anchor ?? targets.keys.first;
    final ScoreNoteMoveTarget target = targets[anchorRef]!;
    final List<int> starts = <int>[];
    var absoluteStart = 0;
    for (final Measure measure in state.pattern.measures) {
      starts.add(absoluteStart);
      absoluteStart += measure.lengthTicks;
    }
    final int destinationIndex = state.pattern.measures.indexWhere((measure) {
      final int start = starts[state.pattern.measures.indexOf(measure)];
      final MusicalPosition startPosition = MusicalPosition.fromTicks(start);
      final MusicalPosition endPosition = MusicalPosition.fromTicks(
        start + measure.lengthTicks,
      );
      return target.position.compareTo(startPosition) >= 0 &&
          target.position.compareTo(endPosition) < 0;
    });
    if (destinationIndex < 0) return;
    final Measure destination = state.pattern.measures[destinationIndex];
    if (destination.id != widget.focusedMeasureId) return;
    final MusicalPosition localPosition =
        target.position - MusicalPosition.fromTicks(starts[destinationIndex]);
    final StaffNotePreview? positioned = _previewForPosition(
      painter,
      state,
      destination.id,
      target.instrumentId,
      localPosition.approximateTicks.round(),
    );
    if (positioned == null) return;
    _editPreview = StaffNotePreview(
      measureId: destination.id,
      instrument: DrumKit.requireById(target.instrumentId),
      tick: localPosition.approximateTicks.round(),
      exactPosition: localPosition,
      center: positioned.center,
      existingNoteId: anchorRef.noteId,
    );
  }

  Set<NoteSelection> _selectScoreNotesAtPointer(
    EditorState state,
    NoteSelection? hovered,
  ) {
    final Set<NoteSelection> selected = <NoteSelection>{
      ...state.selectedNotes,
      if (state.selection != null) state.selection!,
    };
    if (hovered == null || selected.contains(hovered)) return selected;
    ref
        .read(editorControllerProvider.notifier)
        .selectNote(measureId: hovered.measureId, noteId: hovered.noteId);
    final EditorState updated = ref.read(editorControllerProvider);
    return <NoteSelection>{
      ...updated.selectedNotes,
      if (updated.selection != null) updated.selection!,
    };
  }

  String? _instrumentForVerticalMove(
    String instrumentId,
    int direction, {
    required bool withinCategory,
  }) {
    if (withinCategory) {
      final List<String> variants = _variantsForInstrument(instrumentId);
      if (variants.length < 2) return null;
      final String currentVariant = instrumentId == 'closed-hi-hat'
          ? 'hi-hat'
          : instrumentId;
      var currentIndex = variants.indexOf(currentVariant);
      if (currentIndex < 0) {
        currentIndex = variants.indexOf(DrumKit.familyId(instrumentId));
      }
      if (currentIndex < 0) return null;
      return variants[(currentIndex + direction + variants.length) %
          variants.length];
    }
    final int currentIndex = _staffInstrumentOrder.indexOf(
      _staffPositionInstrument(instrumentId),
    );
    final int nextIndex = currentIndex - direction;
    if (currentIndex < 0 ||
        nextIndex < 0 ||
        nextIndex >= _staffInstrumentOrder.length) {
      return null;
    }
    return _staffInstrumentOrder[nextIndex];
  }

  void _moveSelectedByKeyboard(
    LogicalKeyboardKey key, {
    required bool withinCategory,
  }) {
    final EditorState state = ref.read(editorControllerProvider);
    final Map<NoteSelection, ScoreNoteMoveTarget> current;
    if (_keyboardMoveTargets == null) {
      _keyboardMoveController = ref.read(editorControllerProvider.notifier);
      _keyboardMoveTargets = _selectedScoreMoveTargets(state);
    }
    current = _keyboardMoveTargets!;
    if (current.isEmpty) return;
    _previewNavigationSelection = null;
    _previewNavigationController = null;
    final Map<NoteSelection, ScoreNoteMoveTarget> next =
        Map<NoteSelection, ScoreNoteMoveTarget>.of(current);
    if (key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowRight) {
      final MusicalPosition step = _scoreMoveStep(state, current);
      final MusicalPosition delta = key == LogicalKeyboardKey.arrowRight
          ? step
          : MusicalPosition.fromTicks(0) - step;
      for (final MapEntry<NoteSelection, ScoreNoteMoveTarget> entry
          in current.entries) {
        next[entry.key] = ScoreNoteMoveTarget(
          instrumentId: entry.value.instrumentId,
          position: entry.value.position + delta,
        );
      }
    } else if (key == LogicalKeyboardKey.arrowUp ||
        key == LogicalKeyboardKey.arrowDown) {
      final int direction = key == LogicalKeyboardKey.arrowUp ? 1 : -1;
      for (final MapEntry<NoteSelection, ScoreNoteMoveTarget> entry
          in current.entries) {
        final String? instrument = _instrumentForVerticalMove(
          entry.value.instrumentId,
          direction,
          withinCategory: withinCategory,
        );
        if (instrument == null) return;
        next[entry.key] = ScoreNoteMoveTarget(
          instrumentId: instrument,
          position: entry.value.position,
        );
      }
    } else {
      return;
    }
    if (!_keyboardMoveFits(state, next)) return;
    _keyboardMoveTargets = next;
    _updateEditPreviewForMove(state, next);
    setState(() {});
  }

  void _resizeSelectedByKeyboard(LogicalKeyboardKey key) {
    final int currentDuration = ref
        .read(editorControllerProvider.notifier)
        .selectedWrittenDuration;
    final int base = NoteDuration.base(currentDuration);
    final int currentIndex = _durationChoices.indexOf(base);
    if (currentIndex < 0) return;
    final int direction = key == LogicalKeyboardKey.arrowLeft ? 1 : -1;
    final int nextIndex = (currentIndex + direction).clamp(
      0,
      _durationChoices.length - 1,
    );
    if (nextIndex == currentIndex) return;
    final int duration = NoteDuration.isDotted(currentDuration)
        ? _durationChoices[nextIndex] * 3 ~/ 2
        : _durationChoices[nextIndex];
    ref.read(editorControllerProvider.notifier).setPlacementDuration(duration);
  }

  Set<NoteSelection> _keyboardPreviewSelection(EditorState state) {
    final Map<NoteSelection, ScoreNoteMoveTarget>? targets =
        _keyboardMoveTargets;
    if (targets == null) return state.selectedNotes;
    final List<int> starts = <int>[];
    var cursor = 0;
    for (final Measure measure in state.pattern.measures) {
      starts.add(cursor);
      cursor += measure.lengthTicks;
    }
    final Set<NoteSelection> result = <NoteSelection>{};
    for (final NoteSelection ref in targets.keys) {
      for (var index = 0; index < state.pattern.measures.length; index++) {
        final Measure measure = state.pattern.measures[index];
        final MusicalPosition start = MusicalPosition.fromTicks(starts[index]);
        final MusicalPosition end = MusicalPosition.fromTicks(
          starts[index] + measure.lengthTicks,
        );
        final MusicalPosition position = targets[ref]!.position;
        if (position.compareTo(start) >= 0 && position.compareTo(end) < 0) {
          result.add(NoteSelection(measureId: measure.id, noteId: ref.noteId));
          break;
        }
      }
    }
    return result;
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
    if (event is KeyUpEvent &&
        StudioCommands.isPrimaryModifierKey(event.logicalKey) &&
        !StudioCommands.primaryModifierPressed(HardwareKeyboard.instance)) {
      _finishKeyboardMove();
      return KeyEventResult.handled;
    }
    if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.keyE) {
      _instrumentCycleModifierHeld = true;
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

    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }

    final HardwareKeyboard keyboard = HardwareKeyboard.instance;
    final bool isArrow =
        event.logicalKey == LogicalKeyboardKey.arrowLeft ||
        event.logicalKey == LogicalKeyboardKey.arrowRight ||
        event.logicalKey == LogicalKeyboardKey.arrowUp ||
        event.logicalKey == LogicalKeyboardKey.arrowDown;
    final EditorState state = ref.read(editorControllerProvider);
    final bool plainKey =
        !keyboard.isControlPressed &&
        !keyboard.isMetaPressed &&
        !keyboard.isAltPressed;
    if (plainKey && event.logicalKey == StudioCommands.keys['tie']!) {
      final Set<NoteSelection> selected = <NoteSelection>{
        ...state.selectedNotes,
        if (state.selectedNotes.isEmpty && state.selection != null)
          state.selection!,
      };
      if (selected.isEmpty) return KeyEventResult.ignored;
      final String? error = keyboard.isShiftPressed
          ? ref.read(editorControllerProvider.notifier).makeSelectedTriplets()
          : ref.read(editorControllerProvider.notifier).toggleSelectedTies();
      if (error != null && mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error)));
      }
      return KeyEventResult.handled;
    }
    if (_staffPreviewActive && plainKey) {
      final bool shortcutKey = <LogicalKeyboardKey>{
        LogicalKeyboardKey.keyA,
        LogicalKeyboardKey.keyG,
        LogicalKeyboardKey.keyF,
        LogicalKeyboardKey.keyD,
        LogicalKeyboardKey.keyB,
      }.contains(event.logicalKey);
      if (shortcutKey) {
        _applyStaffToolShortcut(
          event.logicalKey,
          shift: keyboard.isShiftPressed,
        );
        return KeyEventResult.handled;
      }
    }
    if (StudioCommands.primaryModifierPressed(keyboard) &&
        !keyboard.isAltPressed &&
        !(StudioCommands.usesCommand
            ? keyboard.isControlPressed
            : keyboard.isMetaPressed) &&
        isArrow) {
      final StaffPainter? painter = _currentPainter;
      final NoteSelection? pointerHit =
          !_pointerOutsideStaff && _lastPointerLocalPosition != null
          ? painter?.noteAt(_lastPointerLocalPosition!)
          : null;
      final NoteSelection? hovered =
          pointerHit?.measureId == widget.focusedMeasureId ? pointerHit : null;
      if (event.logicalKey == LogicalKeyboardKey.arrowUp ||
          event.logicalKey == LogicalKeyboardKey.arrowDown) {
        _verticalMoveSelection(
          state,
          _pointerOutsideStaff ? null : _lastPointerLocalPosition,
        );
        _moveSelectedVertically(
          event.logicalKey == LogicalKeyboardKey.arrowUp ? 1 : -1,
        );
        return KeyEventResult.handled;
      }
      _selectScoreNotesAtPointer(state, hovered);
      if (keyboard.isShiftPressed &&
          (event.logicalKey == LogicalKeyboardKey.arrowLeft ||
              event.logicalKey == LogicalKeyboardKey.arrowRight)) {
        _resizeSelectedByKeyboard(event.logicalKey);
      } else {
        // Promote a preview-navigation selection to a persistent edit
        // selection before beginning the movement transaction.
        _previewNavigationSelection = null;
        _previewNavigationController = null;
        _moveSelectedByKeyboard(event.logicalKey, withinCategory: false);
      }
      return KeyEventResult.handled;
    }

    final String? measureId = widget.focusedMeasureId;
    StaffNotePreview? preview = _editPreview;
    final bool plainArrow =
        isArrow &&
        !keyboard.isControlPressed &&
        !keyboard.isMetaPressed &&
        !keyboard.isAltPressed &&
        !keyboard.isShiftPressed;
    if (plainArrow &&
        _instrumentCycleModifierHeld &&
        (event.logicalKey == LogicalKeyboardKey.arrowUp ||
            event.logicalKey == LogicalKeyboardKey.arrowDown) &&
        _cycleStaffInstrument(
          event.logicalKey == LogicalKeyboardKey.arrowUp ? 1 : -1,
          _pointerOutsideStaff ? null : _lastPointerLocalPosition,
        )) {
      return KeyEventResult.handled;
    }
    if (preview == null && plainArrow && measureId != null) {
      final Set<NoteSelection> selected = <NoteSelection>{
        ...state.selectedNotes,
        if (state.selectedNotes.isEmpty && state.selection != null)
          state.selection!,
      };
      if (selected.length == 1) {
        final NoteSelection selection = selected.single;
        final Measure? selectedMeasure = state.pattern.measureById(
          selection.measureId,
        );
        final DrumNote? selectedNote = selectedMeasure?.noteById(
          selection.noteId,
        );
        final StaffPainter? painter = _currentPainter;
        if (selectedNote != null &&
            painter != null &&
            selection.measureId == measureId) {
          preview = _previewForExistingNote(
            painter,
            state,
            selection.measureId,
            selectedNote,
          );
          if (preview != null) {
            _staffPreviewActive = true;
            _editPreview = preview;
          }
        }
      }
    }
    if (measureId == null || preview == null) {
      return isArrow && !keyboard.isControlPressed
          ? KeyEventResult.handled
          : KeyEventResult.ignored;
    }

    final int measureIndex = state.pattern.indexOfMeasure(measureId);
    if (measureIndex < 0) return KeyEventResult.ignored;
    final measure = state.pattern.measures[measureIndex];
    final StaffNotePreview currentPreview = preview;
    var tick = preview.tick;
    var previewPosition =
        preview.exactPosition ?? MusicalPosition.fromTicks(preview.tick);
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

    if (keyboard.isControlPressed ||
        keyboard.isMetaPressed ||
        keyboard.isAltPressed ||
        keyboard.isShiftPressed) {
      return KeyEventResult.ignored;
    }

    if (!HardwareKeyboard.instance.isControlPressed &&
        !HardwareKeyboard.instance.isAltPressed &&
        !HardwareKeyboard.instance.isMetaPressed &&
        event.logicalKey == StudioCommands.keys['insert']!) {
      final StaffPainter? painter = _currentPainter;
      if (painter == null) return KeyEventResult.handled;
      if (_selectedScoreRestTargets.isNotEmpty) {
        _removeSelectedScoreRestTargets();
        return KeyEventResult.handled;
      } else {
        _insertOrToggleScoreNote(currentPreview, state);
      }
      setState(() {
        _editPreview = _previewForPosition(
          painter,
          ref.read(editorControllerProvider),
          measureId,
          currentPreview.instrument.id,
          tick,
        );
      });
      return KeyEventResult.handled;
    }

    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowLeft:
      case LogicalKeyboardKey.arrowRight:
        final int direction = event.logicalKey == LogicalKeyboardKey.arrowRight
            ? 1
            : -1;
        final int targetMaxTick =
            ((measure.lengthTicks - 1) ~/ state.placementDurationTicks) *
            state.placementDurationTicks;
        final int nextTick = (tick + direction * state.placementDurationTicks)
            .clamp(0, targetMaxTick)
            .toInt();
        if (!state.placementIsRest && nextTick != tick) {
          final MusicalPosition target = MusicalPosition.fromTicks(nextTick);
          final List<DrumNote> crossed =
              measure.notes.where((DrumNote note) {
                if (_staffPositionInstrument(note.instrumentId) !=
                    _staffPositionInstrument(instrumentId)) {
                  return false;
                }
                final int from = note.musicalPosition.compareTo(
                  previewPosition,
                );
                final int to = note.musicalPosition.compareTo(target);
                return direction > 0
                    ? from > 0 && to <= 0
                    : from < 0 && to >= 0;
              }).toList()..sort(
                (a, b) => direction > 0
                    ? a.musicalPosition.compareTo(b.musicalPosition)
                    : b.musicalPosition.compareTo(a.musicalPosition),
              );
          if (crossed.isNotEmpty) {
            final StaffPainter? painter = _currentPainter;
            if (painter == null) return KeyEventResult.ignored;
            final StaffNotePreview? nextPreview = _previewForExistingNote(
              painter,
              state,
              measureId,
              crossed.first,
            );
            if (nextPreview != null) {
              _selectPreviewNote(nextPreview, state);
              setState(() {
                _staffPreviewActive = true;
                _editPreview = nextPreview;
              });
              return KeyEventResult.handled;
            }
          }
        }
        tick = nextTick;
        previewPosition = MusicalPosition.fromTicks(tick);
        break;
      case LogicalKeyboardKey.arrowUp:
      case LogicalKeyboardKey.arrowDown:
        final direction = event.logicalKey == LogicalKeyboardKey.arrowUp
            ? 1
            : -1;
        if (state.placementIsRest) {
          final int nextOffset = (preview.restStaffOffset - direction)
              .clamp(-12, 12)
              .toInt();
          final StaffPainter? painter = _currentPainter;
          if (painter == null) return KeyEventResult.ignored;
          final StaffNotePreview nextPreview = preview.copyWith(
            restStaffOffset: nextOffset,
            center: Offset(
              preview.center.dx,
              painter.restPreviewY(
                measure,
                preview.instrument,
                state.placementDurationTicks,
                staffOffset: nextOffset,
              ),
            ),
          );
          setState(() {
            _staffPreviewActive = true;
            _editPreview = nextPreview;
          });
          return KeyEventResult.handled;
        }
        if (_instrumentCycleModifierHeld) return KeyEventResult.handled;
        final nextInstrument = _instrumentForVerticalMove(
          instrumentId,
          direction,
          withinCategory: false,
        );
        if (nextInstrument == null) return KeyEventResult.handled;
        instrumentId = nextInstrument;
        final StaffPainter? painter = _currentPainter;
        if (painter == null) return KeyEventResult.ignored;
        final StaffNotePreview? nextPreview = _previewForPosition(
          painter,
          state,
          measureId,
          instrumentId,
          tick,
        );
        if (nextPreview == null) return KeyEventResult.handled;
        _selectPreviewNote(nextPreview, state);
        setState(() {
          _staffPreviewActive = true;
          _editPreview = nextPreview;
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
    final StaffNotePreview? targetPreview = _previewForPosition(
      painter,
      state,
      measureId,
      instrumentId,
      tick,
    );
    final StaffNotePreview? nextPreview = targetPreview == null
        ? null
        : state.placementIsRest
        ? targetPreview.copyWith(
            restStaffOffset: preview.restStaffOffset,
            center: Offset(
              targetPreview.center.dx,
              painter.restPreviewY(
                measure,
                targetPreview.instrument,
                state.placementDurationTicks,
                staffOffset: preview.restStaffOffset,
              ),
            ),
          )
        : targetPreview;
    if (nextPreview == null) return KeyEventResult.handled;
    _selectPreviewNote(nextPreview, state);
    setState(() {
      _staffPreviewActive = true;
      _editPreview = nextPreview;
    });
    return KeyEventResult.handled;
  }

  List<String> _variantsForInstrument(String instrumentId) {
    final DrumInstrument? instrument = DrumKit.byId(instrumentId);
    if (instrument?.family == InstrumentFamily.tom) {
      return const <String>['high-tom', 'mid-tom', 'low-tom', 'very-low-tom'];
    }
    final String family = DrumKit.familyId(instrumentId);
    if (instrument?.family == InstrumentFamily.cymbal) {
      return const <String>[
        'crash',
        'china',
        'splash',
        'crash-2',
        'ride',
        'ride-edge',
        'ride-bell',
        'stack',
      ];
    }
    if (family == 'snare') {
      return const ['snare', 'snare-rimshot', 'snare-side-stick'];
    }
    final rows = DrumKit.expandedRows(family);
    return rows.isEmpty ? <String>[family] : rows;
  }

  String _staffPositionInstrument(String instrumentId) =>
      const {'pedal-hi-hat', 'crash-2', 'kick-f'}.contains(instrumentId)
      ? instrumentId
      : DrumKit.familyId(instrumentId);

  void _onScorePointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent || event.scrollDelta.dy == 0) return;
    final action = _scoreScrollAction(
      event.localPosition,
      event.scrollDelta.dy < 0 ? 1 : -1,
    );
    if (action == null) return;
    GestureBinding.instance.pointerSignalResolver.register(event, (_) {
      if (mounted) action();
    });
  }

  bool _canStartModifiedScroll(Offset position) {
    if (!StudioCommands.usesCommand ||
        !_staffPreviewActive ||
        !widget.active ||
        widget.focusedMeasureId == null ||
        widget.focusedMeasureId !=
            ref.read(editorControllerProvider).selectedMeasureId) {
      return false;
    }
    final surface = _scoreInputSurfaceKey.currentContext?.findRenderObject();
    if (surface is! RenderBox ||
        !(Offset.zero & surface.size).contains(
          surface.globalToLocal(position),
        )) {
      return false;
    }
    final keys = HardwareKeyboard.instance;
    return !keys.isControlPressed &&
        !keys.isAltPressed &&
        (keys.isMetaPressed != keys.isShiftPressed ||
            (_instrumentCycleModifierHeld &&
                !keys.isMetaPressed &&
                !keys.isShiftPressed));
  }

  void _updateModifiedScroll(Offset position, double delta) {
    if (!_canStartModifiedScroll(position)) return;
    _modifiedScrollRemainder += delta;
    if (_modifiedScrollRemainder.abs() < 45) return;
    final direction = _modifiedScrollRemainder.sign.toInt();
    _modifiedScrollRemainder = 0;
    final surface = _scoreInputSurfaceKey.currentContext?.findRenderObject();
    if (surface is RenderBox) {
      _scoreScrollAction(surface.globalToLocal(position), direction)?.call();
    }
  }

  VoidCallback? _scoreScrollAction(Offset position, int direction) {
    if (!widget.active ||
        widget.focusedMeasureId == null ||
        widget.focusedMeasureId !=
            ref.read(editorControllerProvider).selectedMeasureId) {
      return null;
    }
    final HardwareKeyboard keyboard = HardwareKeyboard.instance;
    final EditorState state = ref.read(editorControllerProvider);
    final bool primaryOnly =
        StudioCommands.primaryModifierPressed(keyboard) &&
        !keyboard.isShiftPressed &&
        !keyboard.isAltPressed &&
        !(StudioCommands.usesCommand
            ? keyboard.isControlPressed
            : keyboard.isMetaPressed);
    final bool shiftOnly =
        keyboard.isShiftPressed &&
        !keyboard.isControlPressed &&
        !keyboard.isAltPressed &&
        !keyboard.isMetaPressed;
    final StaffPainter? painter = _currentPainter;
    _lastPointerLocalPosition = position;
    _pointerOutsideStaff = false;
    final NoteSelection? hit = painter?.noteAt(position);
    final NoteSelection? hoveredNote = hit?.measureId == widget.focusedMeasureId
        ? hit
        : null;
    if (primaryOnly && _staffPreviewActive) {
      final selected = _verticalMoveSelection(state, position);
      return selected.isEmpty ? null : () => _moveSelectedVertically(direction);
    }
    if (shiftOnly) {
      if (!_staffPreviewActive) return null;
      final Set<NoteSelection> selected = _selectScoreNotesAtPointer(
        state,
        hoveredNote,
      );
      if (selected.isEmpty) return null;
      return () => _resizeSelectedByKeyboard(
        direction > 0
            ? LogicalKeyboardKey.arrowLeft
            : LogicalKeyboardKey.arrowRight,
      );
    }
    if (!_staffPreviewActive) return null;
    final bool variantOnly =
        _instrumentCycleModifierHeld &&
        !keyboard.isShiftPressed &&
        !keyboard.isControlPressed &&
        !keyboard.isAltPressed &&
        !keyboard.isMetaPressed;
    return variantOnly
        ? () => _cycleStaffInstrument(direction, position)
        : null;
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
    int tick, {
    int restStaffOffset = 0,
  }) {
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
    final int existingRestOffset = existingRest == null
        ? 0
        : measure
                  .notation
                  .enteredRestStaffOffsets[NotationSettings.enteredRestKey(
                existingRest.instrumentId,
                existingRest.tick,
                existingRest.durationTicks,
              )] ??
              0;
    final int effectiveRestOffset = existingRest == null
        ? restStaffOffset
        : existingRestOffset;
    final DrumNote? existingNote = measure.noteAt(instrumentId, safeTick);
    final bool showRestPreview = state.placementIsRest;
    return StaffNotePreview(
      measureId: measureId,
      instrument: instrument,
      tick: safeTick,
      center: Offset(
        left + geometry.x(safeTick),
        showRestPreview
            ? painter.restPreviewY(
                measure,
                instrument,
                state.placementDurationTicks,
                staffOffset: effectiveRestOffset,
              )
            : painter.staffTop + StaffRhythm.position(instrumentId) * 5.0,
      ),
      existingNoteId: showRestPreview
          ? existingRest?.id ?? existingNote?.id
          : existingNote?.id,
      isRest: showRestPreview,
      isRestTarget: showRestPreview && existingRest != null,
      restStaffOffset: effectiveRestOffset,
    );
  }

  StaffNotePreview? _previewForExistingNote(
    StaffPainter painter,
    EditorState state,
    String measureId,
    DrumNote note,
  ) {
    final int displayIndex = painter.pattern.indexOfMeasure(measureId);
    final int sourceIndex = state.pattern.indexOfMeasure(measureId);
    if (displayIndex < 0 || sourceIndex < 0) return null;
    final DrumInstrument? instrument = DrumKit.byId(note.instrumentId);
    if (instrument == null) return null;
    double left = 60;
    for (var index = 0; index < displayIndex; index++) {
      left += painter.barWidth(index);
    }
    final StaffMeasureLayout geometry = painter.measureLayout(displayIndex);
    return StaffNotePreview(
      measureId: measureId,
      instrument: instrument,
      tick: note.tick,
      exactPosition: note.musicalPosition,
      center: Offset(
        left + geometry.x(note.musicalPosition.approximateTicks),
        painter.staffTop + StaffRhythm.notePosition(note) * 5,
      ),
      existingNoteId: note.id,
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
    if (state.selectionRange != null &&
        (state.selectedNotes.isNotEmpty ||
            _selectedScoreRestTargets.isNotEmpty)) {
      TimelineRangeSelection displayRange = _selectedScoreRestTargets.isNotEmpty
          ? state.selectionRange!
          : _rangeForNotes(state.selectedNotes, state.scorePattern) ??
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
    final Map<NoteSelection, ScoreNoteMoveTarget>? keyboardTargets =
        _keyboardMoveTargets;
    final DrumPattern fullScorePattern = keyboardTargets == null
        ? state.scorePattern
        : ref
              .read(editorControllerProvider.notifier)
              .previewScoreNoteMove(state.scorePattern, keyboardTargets);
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
      tieContext: displayPattern,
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
        : storedEditPreview.allAutomaticRestKeys.isNotEmpty
        ? storedEditPreview
        : _previewForPosition(
            previewMapper,
            state,
            storedEditPreview.measureId,
            storedEditPreview.instrument.id,
            storedEditPreview.tick,
            restStaffOffset: storedEditPreview.restStaffOffset,
          );
    final Rect? selectionRect = _activeSelectionRect(previewMapper, state);
    final bool gridObjectSelection =
        state.selectionOrigin == SelectionOrigin.gridNotes;
    final Set<NoteSelection> previewSelectedNotes = <NoteSelection>{
      if (!gridObjectSelection) ..._keyboardPreviewSelection(state),
      if (_selectionStart != null && selectionRect != null)
        ...previewMapper.notesInRect(selectionRect),
    };
    final painter = StaffPainter(
      pattern: displayPattern,
      tieContext: displayPattern,
      palette: context.studio,
      selection: gridObjectSelection ? null : state.selection,
      selectedNotes: previewSelectedNotes,
      selectionRect: selectionRect,
      selectionRange: state.selectionRange,
      selectedRestKeys: _selectedScoreRestTargets.keys.toSet(),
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
    final score = Focus(
      focusNode: _keyboardFocusNode,
      onKeyEvent: _handleScoreKeyEvent,
      onFocusChange: (hasFocus) {
        if (!hasFocus) {
          _finishKeyboardMove();
          _instrumentCycleModifierHeld = false;
          if (!_pointerOutsideStaff) {
            _staffPreviewActive = false;
            _editPreview = null;
          }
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
                    key: _scoreInputSurfaceKey,
                    onPointerSignal: _onScorePointerSignal,
                    onPointerDown: (event) {
                      _lastPointerLocalPosition = event.localPosition;
                      _pointerOutsideStaff = false;
                      if ((event.buttons & kPrimaryMouseButton) != 0) {
                        _pressedScoreNote = painter.noteAt(event.localPosition);
                      }
                      if (event.kind == PointerDeviceKind.mouse &&
                          event.buttons & kSecondaryMouseButton != 0) {
                        _activateStaffPreviewAt(
                          event.localPosition,
                          painter,
                          state,
                        );
                      }
                    },
                    child: MouseRegion(
                      onHover: (event) {
                        _lastPointerLocalPosition = event.localPosition;
                        _pointerOutsideStaff = false;
                        final NoteSelection? noteHit = _staffPreviewActive
                            ? painter.noteAt(event.localPosition)
                            : null;
                        final DrumNote? hoveredNote = noteHit == null
                            ? null
                            : state.pattern
                                  .measureById(noteHit.measureId)
                                  ?.noteById(noteHit.noteId);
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
                            : hoveredNote != null &&
                                  noteHit?.measureId == widget.focusedMeasureId
                            ? _previewForExistingNote(
                                painter,
                                state,
                                noteHit!.measureId,
                                hoveredNote,
                              )
                            : widget.focusedMeasureId == state.selectedMeasureId
                            ? painter.previewAt(
                                event.localPosition,
                                selectedMeasureId: state.selectedMeasureId,
                                visibleInstruments: DrumKit.all,
                                durationTicks: state.placementDurationTicks,
                                isRest: state.placementIsRest,
                                snapToNearestInstrument: true,
                                preferredInstrumentId:
                                    _editPreview?.instrument.id,
                              )
                            : null;
                        if (measureId != _hoveredTimeSignatureMeasureId ||
                            restHit?.restId != _hoveredRestId ||
                            (_staffPreviewActive &&
                                preview != null &&
                                preview != _editPreview)) {
                          if (_staffPreviewActive &&
                              preview != null &&
                              preview != _editPreview) {
                            _syncPreviewNavigationSelection(preview);
                          }
                          setState(() {
                            _hoveredTimeSignatureMeasureId = measureId;
                            _hoveredRestId = restHit?.restId;
                            if (_staffPreviewActive && preview != null) {
                              _editPreview = preview;
                            }
                          });
                        }
                      },
                      onExit: (_) {
                        _pointerOutsideStaff = true;
                        if (_staffPreviewActive && _editPreview != null) {
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            if (mounted &&
                                _staffPreviewActive &&
                                _pointerOutsideStaff) {
                              _keyboardFocusNode.requestFocus();
                            }
                          });
                        }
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
                        supportedDevices: editDragDevices,
                        onPanStart: (details) {
                          _noteTaps.reset();
                          final NoteSelection? note = painter.noteAt(
                            details.localPosition,
                          );
                          if (_staffPreviewActive &&
                              !widget.stickingMode &&
                              note != null &&
                              note.measureId == widget.focusedMeasureId) {
                            _startPointerNoteMove(
                              note,
                              details.localPosition,
                              state,
                            );
                            setState(() {
                              _selectionStart = null;
                              _selectionCurrent = null;
                            });
                            return;
                          }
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
                                    preferredInstrumentId:
                                        _editPreview?.instrument.id,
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
                          if (_pointerMoveTargets != null) {
                            _updatePointerNoteMove(
                              details.localPosition,
                              painter,
                            );
                            return;
                          }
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
                          if (_pointerMoveTargets != null) {
                            _pointerMoveTargets = null;
                            _pointerMoveAnchor = null;
                            _pointerMoveAnchorPosition = null;
                            _pointerMoveAnchorInstrument = null;
                            _finishKeyboardMove();
                            return;
                          }
                          final Offset? start = _selectionStart;
                          final Offset? current = _selectionCurrent;
                          Map<String, StaffRestHit> selectedRests =
                              <String, StaffRestHit>{};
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
                            selectedRests = {
                              for (final StaffRestHit hit
                                  in painter.restsInRect(selectionRect))
                                hit.selectionKey: hit,
                            };
                            final Map<String, double> measureStarts =
                                <String, double>{};
                            var absoluteTick = 0.0;
                            for (final Measure measure
                                in state.pattern.measures) {
                              measureStarts[measure.id] = absoluteTick;
                              absoluteTick += measure.lengthTicks;
                            }
                            final List<double> selectedOnsets = <double>[
                              for (final NoteSelection selected
                                  in selectedNotes)
                                if (state.pattern.measureById(
                                      selected.measureId,
                                    )
                                    case final Measure measure)
                                  measureStarts[selected.measureId]! +
                                      measure
                                          .noteById(selected.noteId)!
                                          .musicalPosition
                                          .approximateTicks,
                              for (final StaffRestHit hit
                                  in selectedRests.values)
                                if (measureStarts.containsKey(hit.measureId))
                                  measureStarts[hit.measureId]! +
                                      hit.position.approximateTicks,
                            ];
                            final TimelineRangeSelection? visibleRange =
                                selectedOnsets.isEmpty
                                ? null
                                : TimelineRangeSelection(
                                    startTick: selectedOnsets.reduce(math.min),
                                    endTick: selectedOnsets.reduce(math.max),
                                  );
                            final TimelineRangeSelection? restLoopRange =
                                selectedRests.isEmpty
                                ? null
                                : TimelineRangeSelection(
                                    startTick: selectedRests.values
                                        .map(
                                          (hit) =>
                                              measureStarts[hit.measureId]! +
                                              hit.position.approximateTicks,
                                        )
                                        .reduce(math.min),
                                    endTick: selectedRests.values
                                        .map(
                                          (hit) =>
                                              measureStarts[hit.measureId]! +
                                              (hit.position + hit.length)
                                                  .approximateTicks,
                                        )
                                        .reduce(math.max),
                                  );
                            ref
                                .read(editorControllerProvider.notifier)
                                .selectNoteRange(
                                  selectedNotes,
                                  origin: SelectionOrigin.score,
                                  visibleRange: visibleRange,
                                  additionalLoopRange: restLoopRange,
                                );
                          }
                          setState(() {
                            _selectionStart = null;
                            _selectionCurrent = null;
                            _selectedScoreRestTargets = selectedRests;
                          });
                        },
                        onPanCancel: () {
                          if (_pointerMoveTargets != null) {
                            _pointerMoveTargets = null;
                            _pointerMoveAnchor = null;
                            _pointerMoveAnchorPosition = null;
                            _pointerMoveAnchorInstrument = null;
                            _finishKeyboardMove(commit: false);
                            return;
                          }
                          setState(() {
                            _selectionStart = null;
                            _selectionCurrent = null;
                            _selectedScoreRestTargets.clear();
                          });
                        },
                        onSecondaryTapUp: (details) {
                          _noteTaps.reset();
                          if (_activateStaffPreviewAt(
                            details.localPosition,
                            painter,
                            state,
                          )) {
                            return;
                          }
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
                            final StaffNotePreview? preview = painter.previewAt(
                              details.localPosition,
                              selectedMeasureId: staffMeasureId!,
                              visibleInstruments: DrumKit.all,
                              durationTicks: state.placementDurationTicks,
                              isRest: state.placementIsRest,
                              snapToNearestInstrument: true,
                              preferredInstrumentId:
                                  _editPreview?.instrument.id,
                            );
                            _syncPreviewNavigationSelection(preview);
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
                          final NoteSelection? pressedNote = _pressedScoreNote;
                          _pressedScoreNote = null;
                          final NoteSelection? clickedNote =
                              pressedNote ??
                              painter.noteAt(details.localPosition);
                          if (!widget.stickingMode &&
                              timeSignatureMeasureId == null &&
                              StudioCommands.primaryModifierPressed(
                                HardwareKeyboard.instance,
                              )) {
                            _noteTaps.reset();
                            if (clickedNote != null) {
                              ref
                                  .read(editorControllerProvider.notifier)
                                  .toggleNoteSelection(
                                    measureId: clickedNote.measureId,
                                    noteId: clickedNote.noteId,
                                  );
                            }
                            return;
                          }
                          if (_staffPreviewActive &&
                              !widget.stickingMode &&
                              clickedNote != null &&
                              timeSignatureMeasureId == null) {
                            if (_noteTaps.register(
                              clickedNote,
                              details.globalPosition,
                            )) {
                              ref
                                  .read(editorControllerProvider.notifier)
                                  .removeNote(
                                    measureId: clickedNote.measureId,
                                    noteId: clickedNote.noteId,
                                  );
                              setState(() => _editPreview = null);
                              return;
                            }
                          } else {
                            _noteTaps.reset();
                          }
                          final StaffRestHit? clickedRest =
                              widget.stickingMode || clickedNote != null
                              ? null
                              : painter.restAt(details.localPosition);
                          if (clickedRest != null) {
                            setState(() {
                              _selectedScoreRestTargets =
                                  <String, StaffRestHit>{
                                    clickedRest.selectionKey: clickedRest,
                                  };
                            });
                          } else if (_selectedScoreRestTargets.isNotEmpty) {
                            setState(() => _selectedScoreRestTargets.clear());
                          }
                          final bool inFocusedStaff =
                              staffMeasureId != null &&
                              staffMeasureId == widget.focusedMeasureId &&
                              staffMeasureId == state.selectedMeasureId &&
                              timeSignatureMeasureId == null;
                          if (_staffPreviewActive &&
                              timeSignatureMeasureId == null) {
                            final EditorController editor = ref.read(
                              editorControllerProvider.notifier,
                            );
                            editor.clearGridInsertionCursor();
                            if (!inFocusedStaff) {
                              setState(() {
                                _staffPreviewActive = false;
                                _editPreview = null;
                              });
                              return;
                            }
                            if (clickedNote != null) {
                              final current = ref.read(
                                editorControllerProvider,
                              );
                              final DrumNote? note = current.pattern
                                  .measureById(clickedNote.measureId)
                                  ?.noteById(clickedNote.noteId);
                              if (note != null) {
                                // A direct mouse selection is user-owned,
                                // not a temporary selection created by cursor
                                // navigation. Do not clear it when Ctrl ends.
                                _previewNavigationSelection = null;
                                _previewNavigationController = null;
                                editor.selectNote(
                                  measureId: clickedNote.measureId,
                                  noteId: clickedNote.noteId,
                                );
                                setState(() {
                                  _editPreview = _previewForExistingNote(
                                    painter,
                                    current,
                                    clickedNote.measureId,
                                    note,
                                  );
                                  _selectedScoreRestTargets.clear();
                                });
                              }
                              return;
                            }
                            final StaffNotePreview? preview = painter.previewAt(
                              details.localPosition,
                              selectedMeasureId: staffMeasureId,
                              visibleInstruments: DrumKit.all,
                              durationTicks: state.placementDurationTicks,
                              isRest: state.placementIsRest,
                              snapToNearestInstrument: true,
                              preferredInstrumentId:
                                  _editPreview?.instrument.id,
                            );
                            if (preview != null) {
                              if (preview.existingNoteId == null ||
                                  preview.isRest) {
                                _insertOrToggleScoreNote(preview, state);
                              } else {
                                final DrumNote? existing = state.pattern
                                    .measureById(preview.measureId)
                                    ?.noteById(preview.existingNoteId!);
                                if (existing != null) {
                                  editor.selectNote(
                                    measureId: preview.measureId,
                                    noteId: existing.id,
                                  );
                                }
                              }
                              final EditorState updatedState = ref.read(
                                editorControllerProvider,
                              );
                              final StaffNotePreview? updatedPreview =
                                  _previewForPosition(
                                    painter,
                                    updatedState,
                                    preview.measureId,
                                    preview.instrument.id,
                                    preview.tick,
                                  );
                              setState(() {
                                _editPreview = updatedPreview ?? preview;
                                _selectedScoreRestTargets.clear();
                              });
                            }
                            return;
                          }
                          final StaffNotePreview? previewAtClick =
                              !_staffPreviewActive || !inFocusedStaff
                              ? null
                              : painter.previewAt(
                                  details.localPosition,
                                  selectedMeasureId: staffMeasureId,
                                  visibleInstruments: DrumKit.all,
                                  durationTicks: state.placementDurationTicks,
                                  isRest: state.placementIsRest,
                                  preferredInstrumentId:
                                      _editPreview?.instrument.id,
                                );
                          if (clickedNote != null) {
                            _previewNavigationSelection = null;
                            _previewNavigationController = null;
                          } else if (_staffPreviewActive &&
                              previewAtClick != _editPreview) {
                            _syncPreviewNavigationSelection(previewAtClick);
                          }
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
                                    preferredInstrumentId:
                                        _editPreview?.instrument.id,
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
    return ModifiedTrackpadScroll(
      canStart: _canStartModifiedScroll,
      onStart: () => _modifiedScrollRemainder = 0,
      onUpdate: _updateModifiedScroll,
      child: score,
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
