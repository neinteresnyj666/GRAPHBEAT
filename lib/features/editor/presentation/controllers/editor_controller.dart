import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utilities/id_factory.dart';
import '../../data/initial_pattern.dart';
import '../../domain/entities/grid_subdivision.dart';
import '../../domain/entities/instrument.dart';
import '../../domain/entities/measure.dart';
import '../../domain/entities/note.dart';
import '../../domain/entities/musical_position.dart';
import '../../domain/entities/instrument_mix.dart';
import '../../domain/entities/instrument_sample.dart';
import '../../domain/entities/pattern_variation.dart';
import '../../domain/entities/pattern.dart';
import '../../domain/entities/time_signature.dart';
import '../../domain/entities/staff_voicing.dart';
import '../../domain/entities/tuplet_group.dart';
import '../../domain/services/pattern_editing.dart';
import '../../domain/services/rhythm_calculator.dart';
import '../../domain/services/staff_rhythm.dart';
import 'editor_state.dart';

final NotifierProvider<EditorController, EditorState> editorControllerProvider =
    NotifierProvider<EditorController, EditorState>(EditorController.new);

/// Owns every editor mutation. The musical layer has no knowledge of widgets,
/// scrolling, zoom, or pointer coordinates.
final class EditorController extends Notifier<EditorState> {
  static const int _historyLimit = 100;
  static const int _minZoomPercent = 65;
  static const int _maxZoomPercent = 160;

  final List<_HistorySnapshot> _undo = <_HistorySnapshot>[];
  final List<_HistorySnapshot> _redo = <_HistorySnapshot>[];
  List<_ClipboardNote> _noteClipboard = <_ClipboardNote>[];
  int _clipboardSourceStartTick = 0;
  int _clipboardLengthTicks = 0;
  String? _clipboardSourceMeasureId;
  List<_ClipboardTuplet> _tupletClipboard = <_ClipboardTuplet>[];

  DateTime get _now => DateTime.now();
  bool _groupedEditGesture = false;
  bool _groupedEditRecorded = false;
  String? _keyboardMoveGeneratedInstrumentId;
  String? _keyboardMoveGeneratedNoteId;
  List<_NoteMoveOrigin>? _noteMoveOrigins;
  DrumPattern? _noteMoveInitialPattern;
  bool _noteMoveIncludesTuplet = false;

  void beginNoteMoveGesture() {
    _beginGroupedEditGesture();
    _noteMoveInitialPattern = state.pattern;
    _noteMoveIncludesTuplet = false;
    final Set<NoteSelection> selected = _selectedNoteRefs();
    final Set<String> tupletMemberIds = <String>{};
    for (final Measure measure in state.pattern.measures) {
      for (final TupletGroup group in measure.tuplets) {
        final bool touched = group.memberNoteIds.any(
          (String noteId) => selected.contains(
            NoteSelection(measureId: measure.id, noteId: noteId),
          ),
        );
        if (!touched) continue;
        _noteMoveIncludesTuplet = true;
        tupletMemberIds.addAll(group.memberNoteIds);
      }
    }
    selected.addAll(<NoteSelection>{
      for (final Measure measure in state.pattern.measures)
        for (final String noteId in tupletMemberIds)
          if (measure.noteById(noteId) != null)
            NoteSelection(measureId: measure.id, noteId: noteId),
    });
    _noteMoveOrigins = <_NoteMoveOrigin>[];
    var measureStartTick = 0;
    for (final Measure measure in state.pattern.measures) {
      for (final DrumNote note in measure.notes) {
        final NoteSelection selection = NoteSelection(
          measureId: measure.id,
          noteId: note.id,
        );
        if (selected.contains(selection)) {
          _noteMoveOrigins!.add(
            _NoteMoveOrigin(
              note: note,
              absolutePosition:
                  MusicalPosition.fromTicks(measureStartTick) +
                  note.musicalPosition,
            ),
          );
        }
      }
      measureStartTick += measure.lengthTicks;
    }
  }

  void endNoteMoveGesture() {
    _endGroupedEditGesture();
    _noteMoveOrigins = null;
    _noteMoveInitialPattern = null;
    _noteMoveIncludesTuplet = false;
  }

  void _beginGroupedEditGesture() {
    _groupedEditGesture = true;
    _groupedEditRecorded = false;
  }

  void _endGroupedEditGesture() {
    _groupedEditGesture = false;
    _groupedEditRecorded = false;
  }

  void moveMeasure(String source, String target) {
    final from = state.pattern.indexOfMeasure(source);
    final to = state.pattern.indexOfMeasure(target);
    if (from < 0 || to < 0 || from == to) return;
    final bars = [...state.pattern.measures];
    bars.insert(to, bars.removeAt(from));
    _commit(
      state.pattern.copyWith(measures: bars, modifiedAt: _now),
      selectedMeasureId: source,
    );
  }

  void moveInstrument(String source, String target) {
    final ids = [...state.visibleInstrumentIds];
    final from = ids.indexOf(source), to = ids.indexOf(target);
    if (from < 0 || to < 0 || from == to) return;
    ids.insert(to, ids.removeAt(from));
    final List<String> kitIds = <String>[...state.pattern.kitInstrumentIds];
    final int kitFrom = kitIds.indexOf(source);
    final int kitTo = kitIds.indexOf(target);
    if (kitFrom < 0 || kitTo < 0) return;
    kitIds.insert(kitTo, kitIds.removeAt(kitFrom));
    _commit(
      state.pattern.copyWith(kitInstrumentIds: kitIds, modifiedAt: _now),
      selectedMeasureId: state.selectedMeasureId,
      visibleInstrumentIds: ids,
    );
  }

  bool canReplaceInstrument(String source, String target) =>
      source != target &&
      DrumKit.byId(target) != null &&
      state.visibleInstrumentIds.contains(source) &&
      !state.visibleInstrumentIds.contains(target) &&
      !state.pattern.measures.any(
        (bar) => bar.notes.any((note) => note.instrumentId == target),
      ) &&
      !state.pattern.variations.any(
        (PatternVariation variation) => variation.notesByMeasureId.values.any(
          (List<DrumNote> notes) =>
              notes.any((DrumNote note) => note.instrumentId == target),
        ),
      );

  void replaceInstrument(String source, String target) {
    if (!canReplaceInstrument(source, target)) return;
    final instrument = DrumKit.requireById(target);
    final bars = [
      for (final bar in state.pattern.measures)
        bar.copyWith(
          notes: [
            for (final note in bar.notes)
              if (note.instrumentId != source)
                note
              else
                note.copyWith(
                  instrumentId: target,
                  articulation:
                      instrument.supportedArticulations.contains(
                        note.articulation,
                      )
                      ? note.articulation
                      : NoteArticulation.normal,
                ),
          ],
        ),
    ];
    final int sourceKitIndex = state.pattern.kitInstrumentIds.indexOf(source);
    final List<String> kitInstrumentIds = <String>[
      ...state.pattern.kitInstrumentIds.where(
        (String id) => id != source && id != target,
      ),
    ];
    kitInstrumentIds.insert(
      sourceKitIndex < 0
          ? kitInstrumentIds.length
          : sourceKitIndex.clamp(0, kitInstrumentIds.length),
      target,
    );
    final List<PatternVariation> variations = <PatternVariation>[
      for (final PatternVariation variation in state.pattern.variations)
        variation.copyWith(
          notesByMeasureId: <String, List<DrumNote>>{
            for (final MapEntry<String, List<DrumNote>> entry
                in variation.notesByMeasureId.entries)
              entry.key: <DrumNote>[
                for (final DrumNote note in entry.value)
                  if (note.instrumentId != source)
                    note
                  else
                    note.copyWith(
                      instrumentId: target,
                      articulation:
                          instrument.supportedArticulations.contains(
                            note.articulation,
                          )
                          ? note.articulation
                          : NoteArticulation.normal,
                    ),
              ],
          },
        ),
    ];
    _commit(
      state.pattern.copyWith(
        measures: bars,
        kitInstrumentIds: kitInstrumentIds,
        variations: variations,
        modifiedAt: _now,
      ),
      selectedMeasureId: state.selectedMeasureId,
      selection: state.selection,
      visibleInstrumentIds: <String>[
        for (final String id in state.visibleInstrumentIds)
          id == source ? target : id,
      ],
    );
  }

  /// Fills every [gridSteps]th grid position for one instrument. When
  /// [measureId] is omitted, the fill is applied to every measure.
  /// Existing hits stay intact, and the whole fill is one undo step.
  void fillInstrumentPattern(
    String instrumentId, {
    required int gridSteps,
    String? measureId,
  }) {
    if (gridSteps < 1 || !state.visibleInstrumentIds.contains(instrumentId)) {
      return;
    }
    final int interval = state.grid.tickStep * gridSteps;
    var changed = false;
    final List<Measure> measures = <Measure>[];
    for (final Measure measure in state.pattern.measures) {
      if (measureId != null && measure.id != measureId) {
        measures.add(measure);
        continue;
      }
      final List<DrumNote> notes = <DrumNote>[...measure.notes];
      var measureChanged = false;
      for (var tick = 0; tick < measure.lengthTicks; tick += interval) {
        if (measure.noteAt(instrumentId, tick) != null) continue;
        notes.add(
          DrumNote(
            id: IdFactory.next('note'),
            instrumentId: instrumentId,
            tick: tick,
            durationTicks: state.grid.tickStep.clamp(
              1,
              measure.lengthTicks - tick,
            ),
            velocity: NoteArticulation.normal.defaultVelocity,
          ),
        );
        changed = true;
        measureChanged = true;
      }
      measures.add(measureChanged ? measure.copyWith(notes: notes) : measure);
    }
    if (!changed) return;
    _commit(
      state.pattern.copyWith(measures: measures, modifiedAt: _now),
      selectedMeasureId: state.selectedMeasureId,
    );
  }

  void setVoicing(StaffVoicing voicing) {
    state = state.copyWith(voicing: voicing);
  }

  void setPlacementDuration(int ticks) {
    if (![960, 480, 240, 120].contains(ticks)) return;
    state = state.copyWith(
      placementDurationTicks: ticks,
      placementDurationRevision: state.placementDurationRevision + 1,
    );
  }

  @override
  EditorState build() {
    _undo.clear();
    _redo.clear();
    return EditorState.initial(pattern: createInitialPattern());
  }

  /// Выбирает существующий такт и снимает выделение ноты. Музыку и историю не меняет.
  void selectMeasure(String measureId, {bool preserveRangeSelection = false}) {
    if (state.pattern.measureById(measureId) == null) return;
    if (preserveRangeSelection) {
      state = state.copyWith(selectedMeasureId: measureId);
      return;
    }
    if (state.selectedMeasureId == measureId &&
        state.selectedNotes.isEmpty &&
        state.selectionOrigin == null) {
      return;
    }
    state = state.copyWith(
      selectedMeasureId: measureId,
      clearSelection: true,
      clearLoopRange: _isLoopSelectionOrigin(state.selectionOrigin),
    );
  }

  /// Выбирает ноту только при совпадении measureId/noteId; устаревшие ID игнорируются.
  void selectNote({required String measureId, required String noteId}) {
    final Measure? measure = state.pattern.measureById(measureId);
    if (measure == null || measure.noteById(noteId) == null) return;
    state = state.copyWith(
      selectedMeasureId: measureId,
      selection: NoteSelection(measureId: measureId, noteId: noteId),
      selectedNotes: <NoteSelection>{
        NoteSelection(measureId: measureId, noteId: noteId),
      },
      clearLoopRange: _isLoopSelectionOrigin(state.selectionOrigin),
      clearSelectionOrigin: true,
    );
  }

  /// Ctrl-click toggles one hit in the current object selection without
  /// changing the pattern. Object selections never create a playback loop.
  void toggleNoteSelection({
    required String measureId,
    required String noteId,
  }) {
    final Measure? measure = state.pattern.measureById(measureId);
    if (measure == null || measure.noteById(noteId) == null) return;

    final NoteSelection target = NoteSelection(
      measureId: measureId,
      noteId: noteId,
    );
    final Set<NoteSelection> selected = _selectedNoteRefs();
    if (!selected.add(target)) {
      selected.remove(target);
    }

    if (selected.isEmpty) {
      state = state.copyWith(
        clearSelection: true,
        clearLoopRange: true,
        selectedMeasureId: measureId,
      );
      return;
    }

    final NoteSelection primary = selected.contains(target)
        ? target
        : selected.first;
    state = state.copyWith(
      selectedMeasureId: primary.measureId,
      selection: primary,
      selectedNotes: selected,
      clearSelectionOrigin: true,
      clearLoopRange: true,
    );
  }

  /// Moves the grid insertion caret to a measure-local subdivision.
  void setGridInsertionCursor({required String measureId, required int tick}) {
    final int measureIndex = state.pattern.indexOfMeasure(measureId);
    if (measureIndex < 0) return;
    var timelineTick = 0;
    for (var index = 0; index < measureIndex; index++) {
      timelineTick += state.pattern.measures[index].lengthTicks;
    }
    final Measure measure = state.pattern.measures[measureIndex];
    state = state.copyWith(
      selectedMeasureId: measureId,
      insertionCursorTick:
          timelineTick + tick.clamp(0, measure.lengthTicks - 1),
    );
  }

  void clearGridInsertionCursor() {
    if (state.insertionCursorTick == null) return;
    state = state.copyWith(clearInsertionCursor: true);
  }

  /// Starts a new marquee and immediately relinquishes any previous range.
  void beginRangeSelection(SelectionOrigin origin) {
    state = state.copyWith(clearSelection: true, selectionOrigin: origin);
  }

  /// Selects all still-existing notes in a marquee range. The first note stays
  /// the primary selection for the existing articulation and note tools.
  void selectNotes(
    Iterable<NoteSelection> notes, {
    required SelectionOrigin origin,
    required TimelineRangeSelection? range,
    TimelineRangeSelection? loopRange,
  }) {
    final TimelineRangeSelection? effectiveLoopRange =
        _isLoopSelectionOrigin(origin) ? loopRange ?? range : null;
    final Set<NoteSelection> valid = <NoteSelection>{
      for (final NoteSelection note in notes)
        if (state.pattern.measureById(note.measureId)?.noteById(note.noteId) !=
            null)
          note,
    };
    if (valid.isEmpty) {
      state = state.copyWith(
        selectedNotes: const <NoteSelection>{},
        selectionOrigin: origin,
        selectionRange: range,
        loopRange: effectiveLoopRange,
        clearSelectionOrigin: range == null,
        clearLoopRange: effectiveLoopRange == null,
      );
      return;
    }
    final NoteSelection primary = valid.first;
    state = state.copyWith(
      selectedMeasureId: primary.measureId,
      selection: primary,
      selectedNotes: valid,
      selectionOrigin: origin,
      selectionRange: range,
      loopRange: effectiveLoopRange,
      clearSelectionOrigin: range == null,
      clearLoopRange: effectiveLoopRange == null,
    );
  }

  /// Снимает выделение, не меняя выбранный такт и историю.
  void clearSelection() {
    if (state.selection == null &&
        state.selectedNotes.isEmpty &&
        state.selectionOrigin == null) {
      return;
    }
    state = state.copyWith(
      clearSelection: true,
      clearLoopRange: _isLoopSelectionOrigin(state.selectionOrigin),
    );
  }

  /// Adds a note on the current subdivision or selects an existing one.
  void addNote({
    required String measureId,
    required DrumInstrument instrument,
    required int tick,
  }) {
    final Measure? measure = state.pattern.measureById(measureId);
    if (measure == null) return;
    final exact = measure.noteAt(instrument.id, tick);
    if (exact != null) {
      selectNote(measureId: measureId, noteId: exact.id);
      return;
    }
    final int snapped = RhythmCalculator.snapTick(
      tick: tick,
      grid: state.grid,
      timeSignature: measure.timeSignature,
    );
    final DrumNote? existing = measure.noteAt(instrument.id, snapped);
    if (existing != null) {
      selectNote(measureId: measureId, noteId: existing.id);
      return;
    }

    final DrumNote note = DrumNote(
      id: IdFactory.next('note'),
      instrumentId: instrument.id,
      tick: snapped,
      durationTicks: state.grid.tickStep.clamp(
        1,
        measure.lengthTicks - snapped,
      ),
      velocity: NoteArticulation.normal.defaultVelocity,
    );
    final DrumPattern next = PatternEditing.addNote(
      pattern: state.pattern,
      measureId: measureId,
      note: note,
      now: _now,
    );
    _commit(
      next.copyWith(
        kitInstrumentIds: <String>[
          ...state.pattern.kitInstrumentIds,
          if (!state.pattern.kitInstrumentIds.contains(instrument.id))
            instrument.id,
        ],
      ),
      selectedMeasureId: measureId,
      selection: NoteSelection(measureId: measureId, noteId: note.id),
    );
    setGridInsertionCursor(measureId: measureId, tick: snapped);
  }

  /// Adds a note from the score surface, snapping its onset and duration to
  /// the currently chosen note value.
  void addScoreNote({
    required String measureId,
    required DrumInstrument instrument,
    required int tick,
    required int durationTicks,
  }) {
    final Measure? measure = state.pattern.measureById(measureId);
    if (measure == null || ![960, 480, 240, 120].contains(durationTicks)) {
      return;
    }
    final int snapped =
        ((tick + durationTicks ~/ 2) ~/ durationTicks) * durationTicks;
    final int safeTick = snapped.clamp(0, measure.lengthTicks - 1);
    final DrumNote? existing = measure.noteAt(instrument.id, safeTick);
    final List<String> visibleInstrumentIds = <String>[
      ...state.visibleInstrumentIds,
      if (!state.visibleInstrumentIds.contains(instrument.id)) instrument.id,
    ];
    if (existing != null) {
      if (!state.visibleInstrumentIds.contains(instrument.id)) {
        _commit(
          state.pattern,
          selectedMeasureId: measureId,
          selection: NoteSelection(measureId: measureId, noteId: existing.id),
          visibleInstrumentIds: visibleInstrumentIds,
        );
        return;
      }
      selectNote(measureId: measureId, noteId: existing.id);
      return;
    }
    final DrumNote note = DrumNote(
      id: IdFactory.next('note'),
      instrumentId: instrument.id,
      tick: safeTick,
      durationTicks: durationTicks.clamp(1, measure.lengthTicks - safeTick),
      velocity: NoteArticulation.normal.defaultVelocity,
    );
    final DrumPattern next = PatternEditing.addNote(
      pattern: state.pattern,
      measureId: measureId,
      note: note,
      now: _now,
    );
    _commit(
      next,
      selectedMeasureId: measureId,
      selection: NoteSelection(measureId: measureId, noteId: note.id),
      visibleInstrumentIds: visibleInstrumentIds,
    );
  }

  /// Удаляет существующую ноту через immutable edit и добавляет снимок в Undo.
  void removeNote({required String measureId, required String noteId}) {
    final Measure? measure = state.pattern.measureById(measureId);
    if (measure == null || measure.noteById(noteId) == null) return;
    final DrumPattern next = PatternEditing.removeNote(
      pattern: state.pattern,
      measureId: measureId,
      noteId: noteId,
      now: _now,
    );
    final Set<NoteSelection> remainingSelections = <NoteSelection>{
      for (final NoteSelection selected in state.selectedNotes)
        if (selected.measureId != measureId || selected.noteId != noteId)
          selected,
    };
    final bool removedSelection =
        remainingSelections.length != state.selectedNotes.length;
    final NoteSelection? nextSelection =
        state.selection?.measureId == measureId &&
            state.selection?.noteId == noteId
        ? (remainingSelections.isEmpty ? null : remainingSelections.first)
        : state.selection;
    _commit(
      next,
      selectedMeasureId: state.selectedMeasureId,
      selection: removedSelection ? nextSelection : state.selection,
      selectedNotes: removedSelection ? remainingSelections : null,
      clearSelection:
          removedSelection &&
          remainingSelections.isEmpty &&
          state.selectionRange == null,
    );
  }

  /// Перемещает существующую ноту в другую ячейку или строку без перезаписи
  /// уже занятого удара; серия обновлений во время drag объединяется в один Undo.
  void moveNote({
    required String noteId,
    required String destinationMeasureId,
    required String instrumentId,
    required int tick,
  }) {
    if (_noteMoveOrigins != null &&
        (_noteMoveOrigins!.length > 1 || _noteMoveIncludesTuplet)) {
      _moveNoteGroup(
        noteId: noteId,
        destinationMeasureId: destinationMeasureId,
        instrumentId: instrumentId,
        tick: tick,
      );
      return;
    }
    Measure? sourceMeasure;
    DrumNote? note;
    for (final Measure measure in state.pattern.measures) {
      final DrumNote? candidate = measure.noteById(noteId);
      if (candidate != null) {
        sourceMeasure = measure;
        note = candidate;
        break;
      }
    }
    final Measure? destinationMeasure = state.pattern.measureById(
      destinationMeasureId,
    );
    if (sourceMeasure == null || note == null || destinationMeasure == null) {
      return;
    }

    final int snappedTick = RhythmCalculator.snapTick(
      tick: tick,
      grid: state.grid,
      timeSignature: destinationMeasure.timeSignature,
    );
    if (snappedTick < 0 ||
        snappedTick + note.durationTicks > destinationMeasure.lengthTicks) {
      return;
    }
    final DrumNote? occupied = destinationMeasure.noteAt(
      instrumentId,
      snappedTick,
    );
    if (occupied != null && occupied.id != noteId) return;
    if (sourceMeasure.id == destinationMeasure.id &&
        note.instrumentId == instrumentId &&
        note.tick == snappedTick) {
      return;
    }

    final DrumInstrument? targetInstrument = DrumKit.byId(instrumentId);
    if (targetInstrument == null) return;
    final bool keepsArticulation = targetInstrument.supportsArticulation(
      note.articulation,
    );
    final DrumNote noteToMove = keepsArticulation
        ? note
        : note.copyWith(
            articulation: NoteArticulation.normal,
            velocity: NoteArticulation.normal.defaultVelocity,
          );
    final DrumPattern next = PatternEditing.moveNote(
      pattern: state.pattern,
      sourceMeasureId: sourceMeasure.id,
      destinationMeasureId: destinationMeasure.id,
      note: noteToMove,
      instrumentId: instrumentId,
      tick: snappedTick,
      now: _now,
    );
    _commit(
      next,
      selectedMeasureId: destinationMeasure.id,
      selection: NoteSelection(
        measureId: destinationMeasure.id,
        noteId: noteId,
      ),
    );
  }

  void _moveNoteGroup({
    required String noteId,
    required String destinationMeasureId,
    required String instrumentId,
    required int tick,
  }) {
    final List<_NoteMoveOrigin>? origins = _noteMoveOrigins;
    if (origins == null || origins.isEmpty) return;
    _NoteMoveOrigin? anchor;
    for (final _NoteMoveOrigin origin in origins) {
      if (origin.note.id == noteId) {
        anchor = origin;
        break;
      }
    }
    if (anchor == null) return;

    final DrumPattern initialPattern = _noteMoveInitialPattern ?? state.pattern;
    // The drag origins are captured at pointer-down; derive all destinations
    // from those fixed positions so repeated pointer events do not accumulate
    // rounding error or distort the spacing between selected notes.
    final List<Measure> measures = initialPattern.measures;
    final int targetMeasureIndex = initialPattern.indexOfMeasure(
      destinationMeasureId,
    );
    if (targetMeasureIndex < 0) return;
    final Measure targetMeasure = measures[targetMeasureIndex];
    final int snappedTick = RhythmCalculator.snapTick(
      tick: tick,
      grid: state.grid,
      timeSignature: targetMeasure.timeSignature,
    );
    final MusicalPosition targetAbsolutePosition = MusicalPosition.fromTicks(
      _measureStartTick(measures, targetMeasureIndex) + snappedTick,
    );
    // Tuplet events can sit between legacy PPQ ticks. Anchor the gesture to
    // the exact musical onset so moving the group preserves its internal
    // spacing and keeps its bracket aligned with the notes.
    final MusicalPosition positionDelta =
        targetAbsolutePosition - anchor.absolutePosition;

    final int anchorRow = state.visibleInstrumentIds.indexOf(
      anchor.note.instrumentId,
    );
    final int targetRow = state.visibleInstrumentIds.indexOf(instrumentId);
    if (anchorRow < 0 || targetRow < 0) return;
    final int rowDelta = targetRow - anchorRow;
    final Set<String> movingIds = <String>{
      for (final _NoteMoveOrigin origin in origins) origin.note.id,
    };
    final Map<String, String> tupletMeasureIds = <String, String>{};
    final Map<String, TupletGroup> movedTuplets = <String, TupletGroup>{};
    for (final Measure measure in measures) {
      for (final TupletGroup group in measure.tuplets) {
        if (!group.memberNoteIds.any(movingIds.contains)) continue;
        if (!group.memberNoteIds.every(movingIds.contains)) return;
        tupletMeasureIds[group.id] = measure.id;
        movedTuplets[group.id] = group;
      }
    }
    final Map<String, List<DrumNote>> additions = <String, List<DrumNote>>{};
    final Set<String> destinationCells = <String>{};
    final Set<NoteSelection> movedSelections = <NoteSelection>{};
    NoteSelection? movedAnchor;

    for (final _NoteMoveOrigin origin in origins) {
      final int destinationRow =
          state.visibleInstrumentIds.indexOf(origin.note.instrumentId) +
          rowDelta;
      if (destinationRow < 0 ||
          destinationRow >= state.visibleInstrumentIds.length) {
        return;
      }
      final String destinationInstrumentId =
          state.visibleInstrumentIds[destinationRow];
      final MusicalPosition absolutePosition =
          origin.absolutePosition + positionDelta;
      if (absolutePosition.compareTo(MusicalPosition.fromTicks(0)) < 0 ||
          absolutePosition.compareTo(
                MusicalPosition.fromTicks(initialPattern.totalTicks),
              ) >=
              0) {
        return;
      }

      int measureStart = 0;
      Measure? destinationMeasure;
      var localPosition = MusicalPosition.fromTicks(0);
      for (final Measure measure in measures) {
        final MusicalPosition measureStartPosition = MusicalPosition.fromTicks(
          measureStart,
        );
        final int measureEnd = measureStart + measure.lengthTicks;
        if (absolutePosition.compareTo(measureStartPosition) >= 0 &&
            absolutePosition.compareTo(MusicalPosition.fromTicks(measureEnd)) <
                0) {
          destinationMeasure = measure;
          localPosition = absolutePosition - measureStartPosition;
          break;
        }
        measureStart = measureEnd;
      }
      if (destinationMeasure == null ||
          (localPosition + origin.note.musicalDuration).compareTo(
                MusicalPosition.fromTicks(destinationMeasure.lengthTicks),
              ) >
              0) {
        return;
      }
      final String? sourceTupletId = movedTuplets.values
          .where(
            (TupletGroup group) => group.memberNoteIds.contains(origin.note.id),
          )
          .map((TupletGroup group) => group.id)
          .firstOrNull;
      if (sourceTupletId != null &&
          tupletMeasureIds[sourceTupletId] != destinationMeasure.id) {
        return;
      }

      final String cellKey =
          '${destinationMeasure.id}|$destinationInstrumentId|'
          '${localPosition.numerator}/${localPosition.denominator}';
      if (!destinationCells.add(cellKey)) return;
      final MusicalPosition localEnd =
          localPosition + origin.note.musicalDuration;
      final bool occupiedByUnselected = destinationMeasure.notes.any(
        (DrumNote note) =>
            !movingIds.contains(note.id) &&
            note.instrumentId == destinationInstrumentId &&
            localPosition.compareTo(note.musicalEnd) < 0 &&
            note.musicalPosition.compareTo(localEnd) < 0,
      );
      if (occupiedByUnselected) return;

      final DrumInstrument? targetInstrument = DrumKit.byId(
        destinationInstrumentId,
      );
      if (targetInstrument == null) return;
      final bool keepsArticulation = targetInstrument.supportsArticulation(
        origin.note.articulation,
      );
      final int localTick = localPosition.approximateTicks.round();
      final DrumNote moved = origin.note.copyWith(
        instrumentId: destinationInstrumentId,
        tick: localTick,
        exactPosition: localPosition,
        articulation: keepsArticulation
            ? origin.note.articulation
            : NoteArticulation.normal,
        velocity: keepsArticulation
            ? origin.note.velocity
            : NoteArticulation.normal.defaultVelocity,
      );
      additions
          .putIfAbsent(destinationMeasure.id, () => <DrumNote>[])
          .add(moved);
      final NoteSelection movedSelection = NoteSelection(
        measureId: destinationMeasure.id,
        noteId: moved.id,
      );
      movedSelections.add(movedSelection);
      if (origin.note.id == noteId) movedAnchor = movedSelection;
    }

    if (movedSelections.length != origins.length || movedAnchor == null) return;
    late final DrumPattern next;
    try {
      next = initialPattern.copyWith(
        measures: <Measure>[
          for (final Measure measure in measures)
            measure.copyWith(
              notes: <DrumNote>[
                ...measure.notes.where(
                  (DrumNote note) => !movingIds.contains(note.id),
                ),
                ...?additions[measure.id],
              ],
              tuplets: <TupletGroup>[
                for (final TupletGroup group in measure.tuplets)
                  movedTuplets.containsKey(group.id)
                      ? group.copyWith(start: group.start + positionDelta)
                      : group,
              ],
            ),
        ],
        modifiedAt: _now,
      );
    } on ArgumentError {
      return;
    }
    final Map<String, DrumNote> nextNotesById = <String, DrumNote>{
      for (final Measure measure in next.measures)
        for (final DrumNote note in measure.notes) note.id: note,
    };
    final Map<String, DrumNote> currentNotesById = <String, DrumNote>{
      for (final Measure measure in state.pattern.measures)
        for (final DrumNote note in measure.notes) note.id: note,
    };
    if (movingIds.every((String id) {
      final DrumNote? a = nextNotesById[id];
      final DrumNote? b = currentNotesById[id];
      return a != null &&
          b != null &&
          a.tick == b.tick &&
          a.musicalPosition == b.musicalPosition &&
          a.instrumentId == b.instrumentId &&
          a.articulation == b.articulation &&
          a.velocity == b.velocity &&
          _measureForNote(next, id)?.id ==
              _measureForNote(state.pattern, id)?.id;
    })) {
      return;
    }
    _commit(
      next,
      selectedMeasureId: movedAnchor.measureId,
      selection: movedAnchor,
      selectedNotes: movedSelections,
    );
  }

  int _measureStartTick(List<Measure> measures, int measureIndex) {
    var tick = 0;
    for (var index = 0; index < measureIndex; index++) {
      tick += measures[index].lengthTicks;
    }
    return tick;
  }

  Measure? _measureForNote(DrumPattern pattern, String noteId) {
    for (final Measure measure in pattern.measures) {
      if (measure.noteById(noteId) != null) return measure;
    }
    return null;
  }

  /// Удаляет все ноты из текущего выделения одним действием Undo.
  bool removeSelectedNote() {
    final selected = _selectedNoteRefs();
    if (selected.isEmpty) return false;
    final measures = state.pattern.measures
        .map(
          (measure) => measure.copyWith(
            notes: measure.notes
                .where(
                  (note) => !selected.contains(
                    NoteSelection(measureId: measure.id, noteId: note.id),
                  ),
                )
                .toList(growable: false),
          ),
        )
        .toList(growable: false);
    _commit(
      state.pattern.copyWith(measures: measures, modifiedAt: _now),
      selectedMeasureId: state.selectedMeasureId,
      clearSelection: true,
    );
    return true;
  }

  bool copySelectedNotes() {
    final Set<NoteSelection> selected = _selectedNoteRefs();
    final Set<String> selectedTupletIds = <String>{};
    for (final Measure measure in state.pattern.measures) {
      for (final TupletGroup group in measure.tuplets) {
        if (!group.memberNoteIds.any(
          (String id) => selected.contains(
            NoteSelection(measureId: measure.id, noteId: id),
          ),
        )) {
          continue;
        }
        selectedTupletIds.add(group.id);
        selected.addAll(<NoteSelection>{
          for (final String id in group.memberNoteIds)
            NoteSelection(measureId: measure.id, noteId: id),
        });
      }
    }
    final copied = <_ClipboardNote>[];
    final copiedTuplets = <_ClipboardTuplet>[];
    var measureOffset = 0;
    var minTick = state.pattern.totalTicks;
    var maxEndTick = 0;
    MusicalPosition? minimumPosition;
    MusicalPosition? maximumEndPosition;
    var firstMeasureId = state.selectedMeasureId;
    for (final measure in state.pattern.measures) {
      for (final note in measure.notes) {
        if (!selected.contains(
          NoteSelection(measureId: measure.id, noteId: note.id),
        )) {
          continue;
        }
        final MusicalPosition absolutePosition =
            MusicalPosition.fromTicks(measureOffset) + note.musicalPosition;
        final int absoluteTick = absolutePosition.approximateTicks.round();
        if (absoluteTick < minTick) {
          minTick = absoluteTick;
          firstMeasureId = measure.id;
        }
        if (minimumPosition == null ||
            absolutePosition.compareTo(minimumPosition) < 0) {
          minimumPosition = absolutePosition;
        }
        final MusicalPosition absoluteEnd =
            absolutePosition + note.musicalDuration;
        if (maximumEndPosition == null ||
            absoluteEnd.compareTo(maximumEndPosition) > 0) {
          maximumEndPosition = absoluteEnd;
        }
        maxEndTick = math.max(maxEndTick, absoluteEnd.approximateTicks.ceil());
        copied.add(
          _ClipboardNote(
            sourceNoteId: note.id,
            relativePosition: absolutePosition,
            instrumentId: note.instrumentId,
            duration: note.musicalDuration,
            articulation: note.articulation,
            technique: note.technique,
            sticking: note.sticking,
            velocity: note.velocity,
            beamDirective: note.beamDirective,
            graceGroup: note.graceGroup,
          ),
        );
      }
      for (final TupletGroup group in measure.tuplets) {
        if (!selectedTupletIds.contains(group.id)) continue;
        copiedTuplets.add(
          _ClipboardTuplet(
            sourceGroupId: group.id,
            relativeStart:
                MusicalPosition.fromTicks(measureOffset) + group.start,
            actualCount: group.actualCount,
            normalCount: group.normalCount,
            normalUnitTicks: group.normalUnitTicks,
            memberNoteIds: group.memberNoteIds,
            beamPolicy: group.beamPolicy,
            durationPolicy: group.durationPolicy,
          ),
        );
      }
      measureOffset += measure.lengthTicks;
    }
    if (copied.isEmpty) return false;

    final range = state.selectionRange;
    final rangeStart = range == null
        ? minTick
        : (range.startTick < range.endTick ? range.startTick : range.endTick)
              .round();
    final rangeEnd = range == null
        ? maxEndTick
        : (range.startTick > range.endTick ? range.startTick : range.endTick)
              .round();
    final MusicalPosition originPosition = range == null
        ? minimumPosition ?? MusicalPosition.fromTicks(minTick)
        : MusicalPosition.fromTicks(rangeStart);
    _noteClipboard = <_ClipboardNote>[
      for (final _ClipboardNote note in copied)
        note.copyWith(relativePosition: note.relativePosition - originPosition),
    ];
    _tupletClipboard = <_ClipboardTuplet>[
      for (final _ClipboardTuplet group in copiedTuplets)
        group.copyWith(relativeStart: group.relativeStart - originPosition),
    ];
    _clipboardSourceStartTick = rangeStart;
    _clipboardLengthTicks =
        (range == null
                ? (maximumEndPosition?.approximateTicks.ceil() ?? maxEndTick) -
                      originPosition.approximateTicks.floor()
                : rangeEnd - rangeStart)
            .clamp(1, state.pattern.totalTicks)
            .toInt();
    _clipboardSourceMeasureId = firstMeasureId;
    return true;
  }

  bool cutSelectedNotes() {
    if (!copySelectedNotes()) return false;
    final Set<NoteSelection> cutSelection = <NoteSelection>{
      for (final _ClipboardNote item in _noteClipboard)
        for (final Measure measure in state.pattern.measures)
          if (measure.noteById(item.sourceNoteId) != null)
            NoteSelection(measureId: measure.id, noteId: item.sourceNoteId),
    };
    selectNotes(cutSelection, origin: SelectionOrigin.objects, range: null);
    return removeSelectedNote();
  }

  bool pasteNotes() {
    if (_noteClipboard.isEmpty) return false;
    final range = state.selectionRange;
    final int destinationTick;
    if (state.insertionCursorTick != null) {
      destinationTick = state.insertionCursorTick!
          .clamp(0, state.pattern.totalTicks - 1)
          .toInt();
    } else if (range != null) {
      final rangeStart =
          (range.startTick < range.endTick ? range.startTick : range.endTick)
              .round();
      destinationTick = rangeStart != _clipboardSourceStartTick
          ? rangeStart
          : _clipboardSourceStartTick + _clipboardLengthTicks;
    } else if (state.selection case final selected?) {
      final selectedIsCopied = _selectedNoteRefs().contains(selected);
      final measure = state.pattern.measureById(selected.measureId);
      final note = measure?.noteById(selected.noteId);
      if (!selectedIsCopied && measure != null && note != null) {
        destinationTick = _absoluteTickFor(measure.id, note.tick);
      } else {
        destinationTick = _clipboardSourceStartTick + _clipboardLengthTicks;
      }
    } else if (state.selectedMeasureId != _clipboardSourceMeasureId) {
      destinationTick = _absoluteTickFor(state.selectedMeasureId, 0);
    } else {
      destinationTick = _clipboardSourceStartTick + _clipboardLengthTicks;
    }

    final DrumPattern current = state.pattern;
    final Map<String, _PastedNotePlacement> placements =
        <String, _PastedNotePlacement>{};
    final Set<String> clipboardCells = <String>{};
    for (final item in _noteClipboard) {
      final MusicalPosition absolutePosition =
          MusicalPosition.fromTicks(destinationTick) + item.relativePosition;
      if (absolutePosition.compareTo(MusicalPosition.fromTicks(0)) < 0 ||
          absolutePosition.compareTo(
                MusicalPosition.fromTicks(current.totalTicks),
              ) >=
              0) {
        continue;
      }
      var offset = 0;
      Measure? destinationMeasure;
      for (final measure in current.measures) {
        if (absolutePosition.compareTo(MusicalPosition.fromTicks(offset)) >=
                0 &&
            absolutePosition.compareTo(
                  MusicalPosition.fromTicks(offset + measure.lengthTicks),
                ) <
                0) {
          destinationMeasure = measure;
          break;
        }
        offset += measure.lengthTicks;
      }
      if (destinationMeasure == null) continue;
      final MusicalPosition localPosition =
          absolutePosition - MusicalPosition.fromTicks(offset);
      if ((localPosition + item.duration).compareTo(
            MusicalPosition.fromTicks(destinationMeasure.lengthTicks),
          ) >
          0) {
        continue;
      }
      final String cell =
          '${destinationMeasure.id}|${item.instrumentId}|'
          '${localPosition.numerator}/${localPosition.denominator}';
      if (!clipboardCells.add(cell) ||
          destinationMeasure.notes.any(
            (DrumNote note) =>
                note.instrumentId == item.instrumentId &&
                localPosition.compareTo(note.musicalEnd) < 0 &&
                note.musicalPosition.compareTo(localPosition + item.duration) <
                    0,
          ) ||
          placements.values.any(
            (_PastedNotePlacement other) =>
                other.measureId == destinationMeasure!.id &&
                other.source.instrumentId == item.instrumentId &&
                localPosition.compareTo(
                      other.localPosition + other.source.duration,
                    ) <
                    0 &&
                other.localPosition.compareTo(localPosition + item.duration) <
                    0,
          )) {
        continue;
      }
      placements[item.sourceNoteId] = _PastedNotePlacement(
        source: item,
        measureId: destinationMeasure.id,
        localPosition: localPosition,
      );
    }

    final Set<String> rejectedTuplets = <String>{};
    final Map<String, String> groupForSourceNote = <String, String>{
      for (final _ClipboardTuplet group in _tupletClipboard)
        for (final String id in group.memberNoteIds) id: group.sourceGroupId,
    };
    for (final _ClipboardTuplet group in _tupletClipboard) {
      final List<_PastedNotePlacement?> members = <_PastedNotePlacement?>[
        for (final String id in group.memberNoteIds) placements[id],
      ];
      if (members.any((_PastedNotePlacement? item) => item == null)) {
        rejectedTuplets.add(group.sourceGroupId);
        continue;
      }
      final String measureId = members.first!.measureId;
      final Measure? measure = current.measureById(measureId);
      final int measureStart = _absoluteTickFor(measureId, 0);
      final MusicalPosition localGroupStart =
          MusicalPosition.fromTicks(destinationTick) +
          group.relativeStart -
          MusicalPosition.fromTicks(measureStart);
      if (measure == null ||
          members.any(
            (_PastedNotePlacement? item) => item!.measureId != measureId,
          ) ||
          (localGroupStart + group.duration).compareTo(
                MusicalPosition.fromTicks(measure.lengthTicks),
              ) >
              0) {
        rejectedTuplets.add(group.sourceGroupId);
      }
    }
    placements.removeWhere(
      (String noteId, _PastedNotePlacement placement) =>
          rejectedTuplets.contains(groupForSourceNote[noteId]),
    );
    if (placements.isEmpty) return false;

    final Map<String, String> pastedIds = <String, String>{
      for (final String sourceId in placements.keys)
        sourceId: IdFactory.next('note'),
    };
    final Map<String, List<DrumNote>> additions = <String, List<DrumNote>>{};
    final Set<NoteSelection> pasted = <NoteSelection>{};
    for (final MapEntry<String, _PastedNotePlacement> entry
        in placements.entries) {
      final _ClipboardNote item = entry.value.source;
      final MusicalPosition position = entry.value.localPosition;
      final DrumNote note = DrumNote(
        id: pastedIds[entry.key]!,
        instrumentId: item.instrumentId,
        tick: position.approximateTicks.round(),
        durationTicks: item.duration.approximateTicks.round().clamp(1, 1 << 30),
        exactPosition: position,
        exactDuration: item.duration,
        articulation: item.articulation,
        technique: item.technique,
        sticking: item.sticking,
        velocity: item.velocity,
        beamDirective: item.beamDirective,
        graceGroup: _cloneGraceGroup(item.graceGroup),
      );
      additions
          .putIfAbsent(entry.value.measureId, () => <DrumNote>[])
          .add(note);
      pasted.add(
        NoteSelection(measureId: entry.value.measureId, noteId: note.id),
      );
    }
    final Map<String, List<TupletGroup>> tupletAdditions =
        <String, List<TupletGroup>>{};
    for (final _ClipboardTuplet group in _tupletClipboard) {
      if (rejectedTuplets.contains(group.sourceGroupId) ||
          !group.memberNoteIds.every(pastedIds.containsKey)) {
        continue;
      }
      final String measureId = placements[group.memberNoteIds.first]!.measureId;
      final int measureStart = _absoluteTickFor(measureId, 0);
      final MusicalPosition localStart =
          MusicalPosition.fromTicks(destinationTick) +
          group.relativeStart -
          MusicalPosition.fromTicks(measureStart);
      tupletAdditions
          .putIfAbsent(measureId, () => <TupletGroup>[])
          .add(
            TupletGroup(
              id: IdFactory.next('tuplet'),
              start: localStart,
              actualCount: group.actualCount,
              normalCount: group.normalCount,
              normalUnitTicks: group.normalUnitTicks,
              memberNoteIds: <String>[
                for (final String id in group.memberNoteIds) pastedIds[id]!,
              ],
              beamPolicy: group.beamPolicy,
              durationPolicy: group.durationPolicy,
            ),
          );
    }
    late final DrumPattern next;
    try {
      next = current.copyWith(
        measures: <Measure>[
          for (final Measure measure in current.measures)
            measure.copyWith(
              notes: <DrumNote>[...measure.notes, ...?additions[measure.id]],
              tuplets: <TupletGroup>[
                ...measure.tuplets,
                ...?tupletAdditions[measure.id],
              ],
            ),
        ],
        modifiedAt: _now,
      );
    } on ArgumentError {
      return false;
    }
    final validPasted = <NoteSelection>{
      for (final selection in pasted)
        if (next.measureById(selection.measureId)?.noteById(selection.noteId) !=
            null)
          selection,
    };
    if (validPasted.isEmpty) return false;
    final primary = validPasted.first;
    _commit(
      next,
      selectedMeasureId: primary.measureId,
      selection: primary,
      selectedNotes: validPasted,
    );
    state = state.copyWith(clearSelectionOrigin: true);
    return true;
  }

  Set<NoteSelection> _selectedNoteRefs() => <NoteSelection>{
    ...state.selectedNotes,
    if (state.selection != null) state.selection!,
  };

  int _absoluteTickFor(String measureId, int localTick) {
    var offset = 0;
    for (final measure in state.pattern.measures) {
      if (measure.id == measureId) return offset + localTick;
      offset += measure.lengthTicks;
    }
    return localTick;
  }

  /// Applies an articulation to every selected hit that supports it.
  void setArticulation(NoteArticulation articulation) {
    final Set<NoteSelection> selections = _selectedNoteRefs();
    if (selections.isEmpty) return;

    final Map<String, Set<String>> selectedIdsByMeasure =
        <String, Set<String>>{};
    for (final NoteSelection selected in selections) {
      selectedIdsByMeasure
          .putIfAbsent(selected.measureId, () => <String>{})
          .add(selected.noteId);
    }

    final bool changed = selections.any((NoteSelection selected) {
      final DrumNote? note = state.pattern
          .measureById(selected.measureId)
          ?.noteById(selected.noteId);
      return note != null &&
          note.articulation != articulation &&
          DrumKit.byId(note.instrumentId)?.supportsArticulation(articulation) ==
              true;
    });
    if (!changed) return;

    final DrumPattern next = state.pattern.copyWith(
      measures: <Measure>[
        for (final Measure measure in state.pattern.measures)
          if (!selectedIdsByMeasure.containsKey(measure.id))
            measure
          else
            measure.copyWith(
              notes: <DrumNote>[
                for (final DrumNote note in measure.notes)
                  if (!selectedIdsByMeasure[measure.id]!.contains(note.id) ||
                      DrumKit.byId(note.instrumentId)
                              ?.supportsArticulation(articulation) !=
                          true ||
                      note.articulation == articulation)
                    note
                  else
                    note.copyWith(
                      articulation: articulation,
                      velocity: articulation.defaultVelocity,
                    ),
              ],
            ),
      ],
      modifiedAt: _now,
    );
    _commit(
      next,
      selectedMeasureId: state.selectedMeasureId,
      selection: state.selection,
      selectedNotes: selections,
    );
  }

  /// Applies an instrument-specific playing technique to the current note
  /// selection without changing dynamics or the underlying hit identity.
  void setTechnique(DrumTechnique technique) {
    final Set<NoteSelection> selections = _selectedNoteRefs();
    if (selections.isEmpty) return;
    final Map<String, Set<String>> selectedByMeasure = <String, Set<String>>{};
    for (final NoteSelection selected in selections) {
      selectedByMeasure
          .putIfAbsent(selected.measureId, () => <String>{})
          .add(selected.noteId);
    }
    final bool changed = selections.any((NoteSelection selected) {
      final DrumNote? note = state.pattern
          .measureById(selected.measureId)
          ?.noteById(selected.noteId);
      return note != null &&
          note.technique != technique &&
          DrumKit.byId(note.instrumentId)?.supportsTechnique(technique) == true;
    });
    if (!changed) return;

    final DrumPattern next = state.pattern.copyWith(
      measures: <Measure>[
        for (final Measure measure in state.pattern.measures)
          if (!selectedByMeasure.containsKey(measure.id))
            measure
          else
            measure.copyWith(
              notes: <DrumNote>[
                for (final DrumNote note in measure.notes)
                  if (!selectedByMeasure[measure.id]!.contains(note.id) ||
                      !DrumKit.requireById(note.instrumentId)
                          .supportsTechnique(technique) ||
                      note.technique == technique)
                    note
                  else
                    note.copyWith(technique: technique),
              ],
            ),
      ],
      modifiedAt: _now,
    );
    _commit(
      next,
      selectedMeasureId: state.selectedMeasureId,
      selection: state.selection,
      selectedNotes: selections,
    );
  }

  /// Creates a linked grace-note group before every selected principal hit.
  /// The grace strokes use the principal instrument and its bundled sample;
  /// moving, copying, or deleting the principal keeps the group together.
  void setGraceGroup(GraceGroupKind? kind) {
    final Set<NoteSelection> selections = _selectedNoteRefs();
    if (selections.isEmpty) return;
    final Map<String, Set<String>> selectedByMeasure = <String, Set<String>>{};
    for (final NoteSelection selected in selections) {
      selectedByMeasure
          .putIfAbsent(selected.measureId, () => <String>{})
          .add(selected.noteId);
    }
    final DrumPattern next = state.pattern.copyWith(
      measures: <Measure>[
        for (final Measure measure in state.pattern.measures)
          if (!selectedByMeasure.containsKey(measure.id))
            measure
          else
            measure.copyWith(
              notes: <DrumNote>[
                for (final DrumNote note in measure.notes)
                  if (!selectedByMeasure[measure.id]!.contains(note.id))
                    note
                  else if (kind == null)
                    note.copyWith(clearGraceGroup: true)
                  else
                    note.copyWith(graceGroup: _graceGroupFor(note, kind)),
              ],
            ),
      ],
      modifiedAt: _now,
    );
    _commit(
      next,
      selectedMeasureId: state.selectedMeasureId,
      selection: state.selection,
      selectedNotes: selections,
    );
  }

  /// Applies or clears a measured roll on all selected snare/tom hits.
  void setRollSpec(RollSpec? roll) {
    final Set<NoteSelection> selections = _selectedNoteRefs();
    if (selections.isEmpty) return;
    final Map<String, Set<String>> selectedByMeasure = <String, Set<String>>{};
    for (final NoteSelection selection in selections) {
      selectedByMeasure
          .putIfAbsent(selection.measureId, () => <String>{})
          .add(selection.noteId);
    }
    final DrumPattern next = state.pattern.copyWith(
      measures: <Measure>[
        for (final Measure measure in state.pattern.measures)
          if (!selectedByMeasure.containsKey(measure.id))
            measure
          else
            measure.copyWith(
              notes: <DrumNote>[
                for (final DrumNote note in measure.notes)
                  if (!selectedByMeasure[measure.id]!.contains(note.id) ||
                      !<InstrumentFamily>{
                        InstrumentFamily.snare,
                        InstrumentFamily.tom,
                      }.contains(
                        DrumKit.requireById(note.instrumentId).family,
                      ) ||
                      (roll != null &&
                          roll.measured &&
                          roll.strokeCount > note.durationTicks ~/ 40))
                    note
                  else
                    note.copyWith(roll: roll, clearRoll: roll == null),
              ],
            ),
      ],
      modifiedAt: _now,
    );
    _commit(
      next,
      selectedMeasureId: state.selectedMeasureId,
      selection: state.selection,
      selectedNotes: selections,
    );
  }

  /// Applies editorial R/L sticking to the current note selection.
  void setSticking(StickingHand? hand) {
    final Set<NoteSelection> selections = _selectedNoteRefs();
    if (selections.isEmpty) return;
    final Map<String, Set<String>> selectedByMeasure = <String, Set<String>>{};
    for (final NoteSelection selection in selections) {
      selectedByMeasure
          .putIfAbsent(selection.measureId, () => <String>{})
          .add(selection.noteId);
    }
    final DrumPattern next = state.pattern.copyWith(
      measures: <Measure>[
        for (final Measure measure in state.pattern.measures)
          if (!selectedByMeasure.containsKey(measure.id))
            measure
          else
            measure.copyWith(
              notes: <DrumNote>[
                for (final DrumNote note in measure.notes)
                  if (!selectedByMeasure[measure.id]!.contains(note.id))
                    note
                  else
                    note.copyWith(sticking: hand, clearSticking: hand == null),
              ],
            ),
      ],
      modifiedAt: _now,
    );
    _commit(
      next,
      selectedMeasureId: state.selectedMeasureId,
      selection: state.selection,
      selectedNotes: selections,
    );
  }

  /// Converts the selected earlier hits into grace strokes attached to the
  /// latest selected hit. This preserves cross-instrument grace choices while
  /// preventing the source hits from also sounding as ordinary notes.
  void createGraceFromSelection(GraceGroupKind kind) {
    final Set<NoteSelection> refs = _selectedNoteRefs();
    if (refs.length < 2 || refs.length > 9) return;
    final Map<String, int> measureOffsets = <String, int>{};
    var timelineOffset = 0;
    for (final Measure measure in state.pattern.measures) {
      measureOffsets[measure.id] = timelineOffset;
      timelineOffset += measure.lengthTicks;
    }
    final List<({NoteSelection ref, DrumNote note, int absoluteTick})> ordered =
        <({NoteSelection ref, DrumNote note, int absoluteTick})>[];
    for (final NoteSelection ref in refs) {
      final Measure? measure = state.pattern.measureById(ref.measureId);
      final DrumNote? note = measure?.noteById(ref.noteId);
      final int? offset = measureOffsets[ref.measureId];
      if (note == null || offset == null) return;
      ordered.add((ref: ref, note: note, absoluteTick: offset + note.tick));
    }
    ordered.sort((a, b) {
      final int byTime = a.absoluteTick.compareTo(b.absoluteTick);
      if (byTime != 0) return byTime;
      final int byMeasure = state.pattern
          .indexOfMeasure(a.ref.measureId)
          .compareTo(state.pattern.indexOfMeasure(b.ref.measureId));
      return byMeasure != 0 ? byMeasure : a.note.id.compareTo(b.note.id);
    });
    final ({NoteSelection ref, DrumNote note, int absoluteTick}) principal =
        ordered.last;
    if (principal.note.graceGroup != null) return;
    final int minimumGap = 40;
    final List<GraceHit> graceHits = <GraceHit>[];
    var previousDelay = 0;
    for (var index = ordered.length - 2; index >= 0; index--) {
      final ({NoteSelection ref, DrumNote note, int absoluteTick}) source =
          ordered[index];
      final int positionalDelay = principal.absoluteTick - source.absoluteTick;
      final int delay = math.max(positionalDelay, previousDelay + minimumGap);
      previousDelay = delay;
      graceHits.add(
        GraceHit(
          id: IdFactory.next('grace'),
          instrumentId: source.note.instrumentId,
          delayTicksBefore: delay,
          velocity: source.note.velocity,
          articulation: source.note.articulation,
          technique: source.note.technique,
        ),
      );
    }
    // Sort by distance from the principal, nearest first as required by the
    // GraceGroup model, without losing the selected source instruments.
    graceHits.sort(
      (GraceHit a, GraceHit b) =>
          a.delayTicksBefore.compareTo(b.delayTicksBefore),
    );
    final Set<String> consumedIds = <String>{
      for (final item in ordered.take(ordered.length - 1)) item.note.id,
    };
    final DrumPattern next = state.pattern.copyWith(
      measures: <Measure>[
        for (final Measure measure in state.pattern.measures)
          measure.copyWith(
            notes: <DrumNote>[
              for (final DrumNote note in measure.notes)
                if (!consumedIds.contains(note.id))
                  if (note.id == principal.note.id)
                    note.copyWith(
                      graceGroup: GraceGroup(kind: kind, hits: graceHits),
                    )
                  else
                    note,
            ],
          ),
      ],
      modifiedAt: _now,
    );
    final NoteSelection principalRef = principal.ref;
    _commit(
      next,
      selectedMeasureId: principalRef.measureId,
      selection: principalRef,
      selectedNotes: <NoteSelection>{principalRef},
    );
  }

  GraceGroup _graceGroupFor(DrumNote principal, GraceGroupKind kind) {
    final int count = switch (kind) {
      GraceGroupKind.flam => 1,
      GraceGroupKind.drag => 2,
      GraceGroupKind.ruff => 3,
    };
    final int interval = (principal.durationTicks ~/ (count + 1))
        .clamp(40, 160)
        .toInt();
    return GraceGroup(
      kind: kind,
      hits: <GraceHit>[
        for (var index = 1; index <= count; index++)
          GraceHit(
            id: '${principal.id}-grace-$index',
            instrumentId: principal.instrumentId,
            delayTicksBefore: interval * index,
            velocity:
                (principal.velocity * (kind == GraceGroupKind.flam ? .7 : .62))
                    .round()
                    .clamp(1, 127),
            articulation: principal.articulation,
            technique: principal.technique,
          ),
      ],
    );
  }

  /// Adds or clears a teaching annotation on one hit as an undoable edit.
  void setNoteTeacherComment({
    required String measureId,
    required String noteId,
    required String? comment,
  }) {
    final Measure? measure = state.pattern.measureById(measureId);
    final DrumNote? target = measure?.noteById(noteId);
    if (measure == null || target == null) return;
    final String? normalized = comment?.trim();
    if (normalized != null && normalized.length > 1000) {
      throw ArgumentError.value(comment, 'comment', 'Maximum length is 1000.');
    }
    final String? value = normalized == null || normalized.isEmpty
        ? null
        : normalized;
    if (value == target.teacherComment) return;
    final DrumPattern next = state.pattern.copyWith(
      measures: <Measure>[
        for (final Measure item in state.pattern.measures)
          if (item.id != measureId)
            item
          else
            item.copyWith(
              notes: <DrumNote>[
                for (final DrumNote note in item.notes)
                  if (note.id != noteId)
                    note
                  else
                    note.copyWith(
                      teacherComment: value,
                      clearTeacherComment: value == null,
                    ),
              ],
            ),
      ],
      modifiedAt: _now,
    );
    _commit(
      next,
      selectedMeasureId: measureId,
      selection: NoteSelection(measureId: measureId, noteId: noteId),
    );
  }

  /// Changes only score engraving for selected neighbouring hits. The
  /// directive is stored on the earlier hit as a rule for its outgoing beam.
  void setBeamDirective(BeamDirective directive) {
    final Set<NoteSelection> selections = _selectedNoteRefs();
    if (selections.isEmpty) return;

    final Map<String, Set<String>> selectedByMeasure = <String, Set<String>>{};
    for (final NoteSelection selected in selections) {
      selectedByMeasure
          .putIfAbsent(selected.measureId, () => <String>{})
          .add(selected.noteId);
    }
    final Map<String, Map<String, BeamDirective>> updates =
        <String, Map<String, BeamDirective>>{};

    for (final Measure measure in state.pattern.measures) {
      final Set<String>? selectedIds = selectedByMeasure[measure.id];
      if (selectedIds == null) continue;
      if (directive == BeamDirective.automatic) {
        updates[measure.id] = <String, BeamDirective>{
          for (final DrumNote note in measure.notes)
            if (selectedIds.contains(note.id)) note.id: BeamDirective.automatic,
        };
        continue;
      }

      for (var voice = 0; voice < state.voicing.voiceCount; voice++) {
        final List<int> voiceTicks = <int>{
          for (final DrumNote note in measure.notes)
            if (state.voicing.voiceOf(DrumKit.requireById(note.instrumentId)) ==
                voice)
              note.tick,
        }.toList()..sort();
        final List<int> selectedTicks = <int>{
          for (final DrumNote note in measure.notes)
            if (selectedIds.contains(note.id) &&
                state.voicing.voiceOf(DrumKit.requireById(note.instrumentId)) ==
                    voice)
              note.tick,
        }.toList()..sort();
        for (var index = 0; index + 1 < selectedTicks.length; index++) {
          final int tick = selectedTicks[index];
          final int voiceIndex = voiceTicks.indexOf(tick);
          if (voiceIndex < 0 ||
              voiceIndex + 1 >= voiceTicks.length ||
              !selectedTicks.contains(voiceTicks[voiceIndex + 1])) {
            continue;
          }
          final List<DrumNote> chord = measure.notes
              .where(
                (note) =>
                    note.tick == tick &&
                    selectedIds.contains(note.id) &&
                    state.voicing.voiceOf(
                          DrumKit.requireById(note.instrumentId),
                        ) ==
                        voice,
              )
              .toList();
          for (final DrumNote note in chord) {
            updates.putIfAbsent(
              measure.id,
              () => <String, BeamDirective>{},
            )[note.id] = directive;
          }
        }
      }
    }

    if (updates.isEmpty) return;
    final bool changed = updates.entries.any((entry) {
      final Measure? measure = state.pattern.measureById(entry.key);
      return measure != null &&
          entry.value.entries.any((change) {
            final DrumNote? note = measure.noteById(change.key);
            return note != null && note.beamDirective != change.value;
          });
    });
    if (!changed) return;

    final DrumPattern next = state.pattern.copyWith(
      measures: <Measure>[
        for (final Measure measure in state.pattern.measures)
          if (!updates.containsKey(measure.id))
            measure
          else
            measure.copyWith(
              notes: <DrumNote>[
                for (final DrumNote note in measure.notes)
                  if (updates[measure.id]!.containsKey(note.id))
                    note.copyWith(beamDirective: updates[measure.id]![note.id])
                  else
                    note,
              ],
            ),
      ],
      modifiedAt: _now,
    );
    _commit(
      next,
      selectedMeasureId: state.selectedMeasureId,
      selection: state.selection,
      selectedNotes: selections,
    );
  }

  /// Converts selected events from one measure into exact tuplet slots.
  /// Existing notes are all-or-nothing: if the selection cannot fit the ratio,
  /// collides with another event, or crosses a group boundary, no edit is made.
  bool createTupletFromSelection({
    required int actualCount,
    required int normalCount,
    required int normalUnitTicks,
    bool preserveDurations = false,
    TupletBeamPolicy beamPolicy = TupletBeamPolicy.automatic,
  }) {
    final Set<NoteSelection> selected = _selectedNoteRefs();
    if (selected.isEmpty ||
        selected.map((ref) => ref.measureId).toSet().length != 1) {
      return false;
    }
    final String measureId = selected.first.measureId;
    final Measure? measure = state.pattern.measureById(measureId);
    if (measure == null) return false;
    final Set<String> selectedIds = selected.map((ref) => ref.noteId).toSet();
    final List<DrumNote> members =
        <DrumNote>[
          for (final DrumNote note in measure.notes)
            if (selectedIds.contains(note.id)) note,
        ]..sort(
          (DrumNote a, DrumNote b) =>
              a.musicalPosition.compareTo(b.musicalPosition),
        );
    if (members.length != selectedIds.length) return false;
    final Set<String> alreadyGrouped = <String>{
      for (final TupletGroup group in measure.tuplets) ...group.memberNoteIds,
    };
    if (members.any((DrumNote note) => alreadyGrouped.contains(note.id))) {
      return false;
    }

    try {
      if (actualCount < 2 ||
          actualCount > 64 ||
          normalCount < 1 ||
          normalCount > 64 ||
          normalUnitTicks < 1 ||
          normalUnitTicks > 15360) {
        return false;
      }
      final MusicalPosition start = members.first.musicalPosition;
      final MusicalPosition duration = MusicalPosition.fromTicks(
        normalCount * normalUnitTicks,
      );
      final MusicalPosition groupEnd = start + duration;
      final MusicalPosition slot = duration.dividedBy(actualCount);
      final Set<MusicalPosition> sourceOnsets = members
          .map((DrumNote note) => note.musicalPosition)
          .toSet();
      if (sourceOnsets.length > actualCount ||
          members.any(
            (DrumNote note) => note.musicalPosition.compareTo(groupEnd) >= 0,
          )) {
        return false;
      }

      final Map<MusicalPosition, int> slotByOnset = <MusicalPosition, int>{};
      final Set<int> occupiedSlots = <int>{};
      int slotFor(DrumNote note) {
        final int? existing = slotByOnset[note.musicalPosition];
        if (existing != null) return existing;
        final MusicalPosition offset = note.musicalPosition - start;
        final BigInt numerator =
            BigInt.from(offset.numerator) * BigInt.from(actualCount);
        final BigInt denominator =
            BigInt.from(offset.denominator) * BigInt.from(duration.numerator);
        final BigInt two = BigInt.from(2);
        final BigInt rounded =
            (numerator * two + denominator) ~/ (denominator * two);
        if (rounded < BigInt.zero || rounded >= BigInt.from(actualCount)) {
          throw const FormatException('Event is outside tuplet slots.');
        }
        final int index = rounded.toInt();
        if (!occupiedSlots.add(index)) {
          throw const FormatException('Events collapse into the same slot.');
        }
        slotByOnset[note.musicalPosition] = index;
        return index;
      }

      final Map<String, DrumNote> shifted = <String, DrumNote>{};
      for (final DrumNote note in members) {
        final int slotIndex = slotFor(note);
        final MusicalPosition exactPosition = start + slot * slotIndex;
        final MusicalPosition exactDuration = preserveDurations
            ? note.musicalDuration
            : slot;
        if ((exactPosition + exactDuration).compareTo(groupEnd) > 0) {
          return false;
        }
        shifted[note.id] = note.copyWith(
          tick: exactPosition.approximateTicks.round(),
          durationTicks: exactDuration.approximateTicks.round().clamp(
            1,
            1 << 30,
          ),
          exactPosition: exactPosition,
          exactDuration: exactDuration,
        );
      }
      final TupletGroup group = TupletGroup(
        id: IdFactory.next('tuplet'),
        start: start,
        actualCount: actualCount,
        normalCount: normalCount,
        normalUnitTicks: normalUnitTicks,
        memberNoteIds: members.map((DrumNote note) => note.id).toList(),
        beamPolicy: beamPolicy,
        durationPolicy: preserveDurations
            ? TupletDurationPolicy.preserveMemberValues
            : TupletDurationPolicy.slotValues,
      );
      final List<DrumNote> nextNotes = <DrumNote>[
        for (final DrumNote note in measure.notes) shifted[note.id] ?? note,
      ];
      final Measure nextMeasure = measure.copyWith(
        notes: nextNotes,
        tuplets: <TupletGroup>[...measure.tuplets, group],
      );
      final DrumPattern next = state.pattern.copyWith(
        measures: <Measure>[
          for (final Measure current in state.pattern.measures)
            current.id == measureId ? nextMeasure : current,
        ],
        modifiedAt: _now,
      );
      _commit(
        next,
        selectedMeasureId: measureId,
        selection: state.selection,
        selectedNotes: selected,
      );
      return true;
    } on ArgumentError {
      return false;
    } on FormatException {
      return false;
    }
  }

  /// Finds the explicit rhythmic group containing [noteId] in [measureId].
  TupletGroup? tupletGroupForNote({
    required String measureId,
    required String noteId,
  }) {
    final Measure? measure = state.pattern.measureById(measureId);
    if (measure == null) return null;
    for (final TupletGroup group in measure.tuplets) {
      if (group.memberNoteIds.contains(noteId)) return group;
    }
    return null;
  }

  /// Re-spaces an existing flat tuplet as one atomic edit. All members are
  /// moved together; the model rejects overlaps or a group that no longer fits.
  bool updateTupletGroupForSelection({
    required int actualCount,
    required int normalCount,
    required int normalUnitTicks,
    bool preserveDurations = false,
    TupletBeamPolicy? beamPolicy,
  }) {
    final Set<NoteSelection> selected = _selectedNoteRefs();
    if (selected.isEmpty ||
        selected.map((ref) => ref.measureId).toSet().length != 1) {
      return false;
    }
    final String measureId = selected.first.measureId;
    final Measure? measure = state.pattern.measureById(measureId);
    if (measure == null) return false;
    TupletGroup? group;
    for (final NoteSelection ref in selected) {
      final TupletGroup? candidate = tupletGroupForNote(
        measureId: measureId,
        noteId: ref.noteId,
      );
      if (candidate == null || (group != null && candidate.id != group.id)) {
        return false;
      }
      group = candidate;
    }
    if (group == null) return false;
    try {
      if (actualCount < 2 ||
          actualCount > 64 ||
          normalCount < 1 ||
          normalCount > 64 ||
          normalUnitTicks < 1 ||
          normalUnitTicks > 15360) {
        return false;
      }
      final MusicalPosition duration = MusicalPosition.fromTicks(
        normalCount * normalUnitTicks,
      );
      final MusicalPosition end = group.start + duration;
      final MusicalPosition slot = duration.dividedBy(actualCount);
      final List<DrumNote> members = <DrumNote>[
        for (final String id in group.memberNoteIds)
          if (measure.noteById(id) case final DrumNote note) note,
      ];
      if (members.length != group.memberNoteIds.length ||
          members.map((note) => note.musicalPosition).toSet().length >
              actualCount ||
          members.any((note) => note.musicalPosition.compareTo(end) >= 0)) {
        return false;
      }

      final Map<MusicalPosition, int> slotByOnset = <MusicalPosition, int>{};
      final Set<int> occupiedSlots = <int>{};
      int slotFor(DrumNote note) {
        final MusicalPosition source = note.musicalPosition;
        final int? existing = slotByOnset[source];
        if (existing != null) return existing;
        final MusicalPosition offset = source - group!.start;
        final BigInt numerator =
            BigInt.from(offset.numerator) *
            BigInt.from(actualCount) *
            BigInt.from(duration.denominator);
        final BigInt denominator =
            BigInt.from(offset.denominator) * BigInt.from(duration.numerator);
        final BigInt two = BigInt.from(2);
        final BigInt rounded =
            (numerator * two + denominator) ~/ (denominator * two);
        if (rounded < BigInt.zero || rounded >= BigInt.from(actualCount)) {
          throw const FormatException('Event is outside tuplet slots.');
        }
        final int index = rounded.toInt();
        if (!occupiedSlots.add(index)) {
          throw const FormatException('Events collapse into the same slot.');
        }
        slotByOnset[source] = index;
        return index;
      }

      final Map<String, DrumNote> shifted = <String, DrumNote>{};
      for (final DrumNote note in members) {
        final MusicalPosition position = group.start + slot * slotFor(note);
        final MusicalPosition noteDuration = preserveDurations
            ? note.musicalDuration
            : slot;
        if ((position + noteDuration).compareTo(end) > 0) return false;
        shifted[note.id] = note.copyWith(
          tick: position.approximateTicks.round(),
          durationTicks: noteDuration.approximateTicks.round().clamp(
            1,
            1 << 30,
          ),
          exactPosition: position,
          exactDuration: noteDuration,
        );
      }
      final TupletGroup updated = TupletGroup(
        id: group.id,
        start: group.start,
        actualCount: actualCount,
        normalCount: normalCount,
        normalUnitTicks: normalUnitTicks,
        memberNoteIds: group.memberNoteIds,
        beamPolicy: beamPolicy ?? group.beamPolicy,
        durationPolicy: preserveDurations
            ? TupletDurationPolicy.preserveMemberValues
            : TupletDurationPolicy.slotValues,
      );
      final Measure nextMeasure = measure.copyWith(
        notes: <DrumNote>[
          for (final DrumNote note in measure.notes) shifted[note.id] ?? note,
        ],
        tuplets: <TupletGroup>[
          for (final TupletGroup existing in measure.tuplets)
            existing.id == group.id ? updated : existing,
        ],
      );
      _commit(
        state.pattern.copyWith(
          measures: <Measure>[
            for (final Measure current in state.pattern.measures)
              current.id == measureId ? nextMeasure : current,
          ],
          modifiedAt: _now,
        ),
        selectedMeasureId: measureId,
        selection: state.selection,
        selectedNotes: selected,
      );
      return true;
    } on ArgumentError {
      return false;
    } on FormatException {
      return false;
    }
  }

  /// Removes rhythmic grouping metadata while preserving every event's exact
  /// onset and duration. The next engraving pass chooses ordinary notation.
  bool removeTupletGroupForSelection() {
    final Set<NoteSelection> selected = _selectedNoteRefs();
    if (selected.isEmpty ||
        selected.map((ref) => ref.measureId).toSet().length != 1) {
      return false;
    }
    final String measureId = selected.first.measureId;
    final Measure? measure = state.pattern.measureById(measureId);
    if (measure == null) return false;
    final Set<String> groupIds = <String>{
      for (final NoteSelection ref in selected)
        if (tupletGroupForNote(measureId: measureId, noteId: ref.noteId)
            case final TupletGroup group)
          group.id,
    };
    if (groupIds.isEmpty) return false;
    final Measure nextMeasure = measure.copyWith(
      tuplets: <TupletGroup>[
        for (final TupletGroup group in measure.tuplets)
          if (!groupIds.contains(group.id)) group,
      ],
    );
    _commit(
      state.pattern.copyWith(
        measures: <Measure>[
          for (final Measure current in state.pattern.measures)
            current.id == measureId ? nextMeasure : current,
        ],
        modifiedAt: _now,
      ),
      selectedMeasureId: measureId,
      selection: state.selection,
      selectedNotes: selected,
    );
    return true;
  }

  /// Starts one grouped slider gesture in the project undo history.
  void beginMixGesture() => _beginGroupedEditGesture();

  /// Ends one grouped slider gesture in the project undo history.
  void endMixGesture() => _endGroupedEditGesture();

  /// Updates one track's saved mix and records it in project undo history.
  void setInstrumentMix(String instrumentId, InstrumentMixSettings settings) {
    if (!state.pattern.effectiveKitInstrumentIds.contains(instrumentId)) return;
    final Map<String, InstrumentMixSettings> nextMix =
        Map<String, InstrumentMixSettings>.of(state.pattern.instrumentMix);
    if (settings == InstrumentMixSettings.defaults) {
      nextMix.remove(instrumentId);
    } else {
      nextMix[instrumentId] = settings;
    }
    if (_sameMix(nextMix, state.pattern.instrumentMix)) return;
    _commit(
      state.pattern.copyWith(instrumentMix: nextMix, modifiedAt: _now),
      selectedMeasureId: state.selectedMeasureId,
      selection: state.selection,
      selectedNotes: state.selectedNotes,
    );
  }

  void resetInstrumentMix() {
    if (state.pattern.instrumentMix.isEmpty) return;
    _commit(
      state.pattern.copyWith(
        instrumentMix: const <String, InstrumentMixSettings>{},
        modifiedAt: _now,
      ),
      selectedMeasureId: state.selectedMeasureId,
      selection: state.selection,
      selectedNotes: state.selectedNotes,
    );
  }

  /// Saves or removes a portable WAV override for a kit instrument.
  void setInstrumentSample(String instrumentId, InstrumentSample? sample) {
    if (!state.pattern.effectiveKitInstrumentIds.contains(instrumentId)) return;
    final Map<String, InstrumentSample> nextSamples =
        Map<String, InstrumentSample>.of(state.pattern.instrumentSamples);
    if (sample == null) {
      nextSamples.remove(instrumentId);
    } else {
      nextSamples[instrumentId] = sample;
    }
    if (_sameSamples(nextSamples, state.pattern.instrumentSamples)) return;
    _commit(
      state.pattern.copyWith(instrumentSamples: nextSamples, modifiedAt: _now),
      selectedMeasureId: state.selectedMeasureId,
      selection: state.selection,
      selectedNotes: state.selectedNotes,
    );
  }

  bool _sameSamples(
    Map<String, InstrumentSample> a,
    Map<String, InstrumentSample> b,
  ) {
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      if (b[entry.key] != entry.value) return false;
    }
    return true;
  }

  bool _sameMix(
    Map<String, InstrumentMixSettings> a,
    Map<String, InstrumentMixSettings> b,
  ) {
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      if (b[entry.key] != entry.value) return false;
    }
    return true;
  }

  /// Ограничивает BPM диапазоном 30–300. Реальное изменение входит в Undo.
  void setTempo(int bpm) {
    final int nextTempo = bpm.clamp(30, 300);
    final bool scoreRangeSelected =
        (state.selectionOrigin == SelectionOrigin.score ||
            state.selectionOrigin == SelectionOrigin.scoreObjects) &&
        state.selectionRange != null;
    if (scoreRangeSelected) {
      final TimelineRangeSelection range = state.selectionRange!;
      final int start = math.min(range.startTick, range.endTick).floor();
      final int end = math.max(range.startTick, range.endTick).ceil();
      if (end > start) {
        final DrumPattern next = PatternEditing.setTempoRange(
          pattern: state.pattern,
          startTick: start,
          endTick: end,
          tempo: nextTempo,
          now: _now,
        );
        if (identical(next, state.pattern)) return;
        _commit(
          next,
          selectedMeasureId: state.selectedMeasureId,
          selection: state.selection,
          selectedNotes: state.selectedNotes,
        );
        return;
      }
    }
    if (nextTempo == state.pattern.tempo) return;
    final DrumPattern next = PatternEditing.setTempo(
      pattern: state.pattern,
      tempo: nextTempo,
      now: _now,
    );
    _commit(
      next,
      selectedMeasureId: state.selectedMeasureId,
      selection: state.selection,
    );
  }

  /// Применяет относительное изменение темпа через общую проверку setTempo.
  void incrementTempo(int delta) => setTempo(state.pattern.tempo + delta);

  /// Предварительно считает потери при смене размера для подтверждения в UI.
  int notesOutsideSelectedMeasure(TimeSignature nextSignature) {
    return state.selectedMeasure.notesOutside(nextSignature);
  }

  /// Applies a signature to the selected measure. Callers must first warn if
  /// [notesOutsideSelectedMeasure] is greater than zero.
  void setSelectedTimeSignature(TimeSignature timeSignature) {
    final Measure measure = state.selectedMeasure;
    if (measure.timeSignature == timeSignature) return;
    final DrumPattern next = PatternEditing.setTimeSignature(
      pattern: state.pattern,
      measureId: measure.id,
      timeSignature: timeSignature,
      now: _now,
    );
    _commit(next, selectedMeasureId: measure.id, clearSelection: true);
  }

  /// Меняет только сетку будущего ввода: уже записанные тики не квантуются заново.
  void setGrid(GridSubdivision grid) {
    if (grid == state.grid) return;
    state = state.copyWith(
      grid: grid,
      pattern: state.pattern.copyWith(grid: grid, modifiedAt: _now),
    );
  }

  void setGridMode(GridMode mode) => setGrid(state.grid.withMode(mode));

  /// Ограничивает визуальный масштаб 65–160%; Undo и музыкальные данные не затрагивает.
  void setZoomPercent(int percent) {
    final int nextPercent = percent.clamp(_minZoomPercent, _maxZoomPercent);
    if (nextPercent == state.zoomPercent) return;
    state = state.copyWith(zoomPercent: nextPercent);
  }

  /// Увеличивает масштаб на десять процентных пунктов с общим ограничением диапазона.
  void zoomIn() => setZoomPercent(state.zoomPercent + 10);

  /// Уменьшает масштаб на десять процентных пунктов с общим ограничением диапазона.
  void zoomOut() => setZoomPercent(state.zoomPercent - 10);

  /// Добавляет пустой такт с размером выбранного такта и сразу выбирает его.
  void addMeasure() {
    final TimeSignature signature = state.selectedMeasure.timeSignature;
    final String id = IdFactory.next('measure');
    final Measure measure = Measure(
      id: id,
      timeSignature: signature,
      sectionName: state.selectedMeasure.sectionName,
    );
    final DrumPattern next = PatternEditing.appendMeasure(
      pattern: state.pattern,
      measure: measure,
      now: _now,
    );
    _commit(next, selectedMeasureId: id);
  }

  /// Вставляет пустой такт сразу после указанного с тем же размером и выбирает
  /// его. Используется контекстным меню пустого места сетки.
  void addMeasureAfter(String measureId) {
    final int index = state.pattern.indexOfMeasure(measureId);
    if (index < 0) return;
    final String id = IdFactory.next('measure');
    final Measure measure = Measure(
      id: id,
      timeSignature: state.pattern.measures[index].timeSignature,
      sectionName: state.pattern.measures[index].sectionName,
    );
    final measures = [...state.pattern.measures]..insert(index + 1, measure);
    _commit(
      state.pattern.copyWith(measures: measures, modifiedAt: _now),
      selectedMeasureId: id,
      clearSelection: true,
    );
  }

  /// Заменяет сессию, очищает Undo/Redo и показывает инструменты загруженной партии.
  void openPattern(DrumPattern pattern) {
    _undo.clear();
    _redo.clear();
    state = EditorState.initial(pattern: pattern)
        .copyWith(visibleInstrumentIds: pattern.effectiveKitInstrumentIds);
  }

  /// Создаёт новый проект 4/4 при 90 BPM с уникальными ID. Проверка имени выполняется диалогом.
  void newPattern(String name) {
    final now = _now;
    openPattern(createEmptyPattern(name, now: now));
  }

  /// Переименовывает с trim; пустое или неизменившееся имя не создаёт шаг истории.
  void rename(String name) {
    if (name.trim().isEmpty || name.trim() == state.pattern.name) return;
    _commit(
      state.pattern.copyWith(name: name.trim(), modifiedAt: _now),
      selectedMeasureId: state.selectedMeasureId,
    );
  }

  /// Assigns or clears a measure section as an undoable project edit.
  void setMeasureSection(String measureId, String? sectionName) {
    final int index = state.pattern.indexOfMeasure(measureId);
    if (index < 0) return;
    final Measure target = state.pattern.measures[index];
    final String? normalized = sectionName?.trim();
    if ((normalized == null || normalized.isEmpty) &&
        target.sectionName == null) {
      return;
    }
    if (normalized == target.sectionName) return;
    final measures = [...state.pattern.measures];
    measures[index] = target.copyWith(
      sectionName: normalized,
      clearSectionName: normalized == null || normalized.isEmpty,
    );
    _commit(
      state.pattern.copyWith(measures: measures, modifiedAt: _now),
      selectedMeasureId: state.selectedMeasureId,
    );
  }

  /// Saves or clears the teaching annotation for one measure as an undoable edit.
  void setMeasureTeacherNote(String measureId, String? teacherNote) {
    final int index = state.pattern.indexOfMeasure(measureId);
    if (index < 0) return;
    final Measure target = state.pattern.measures[index];
    final String? normalized = teacherNote?.trim();
    if ((normalized == null || normalized.isEmpty) &&
        target.teacherNote == null) {
      return;
    }
    if (normalized == target.teacherNote) return;
    final measures = [...state.pattern.measures];
    measures[index] = target.copyWith(
      teacherNote: normalized,
      clearTeacherNote: normalized == null || normalized.isEmpty,
    );
    _commit(
      state.pattern.copyWith(measures: measures, modifiedAt: _now),
      selectedMeasureId: state.selectedMeasureId,
    );
  }

  /// Копирует выбранный такт следом за оригиналом. Все ID новые, чтобы SQLite не конфликтовала.
  void duplicateMeasure([String? measureId]) {
    final int sourceIndex = measureId == null
        ? state.selectedMeasureIndex
        : state.pattern.indexOfMeasure(measureId);
    if (sourceIndex < 0) return;
    final Measure source = state.pattern.measures[sourceIndex];
    final copy = Measure(
      id: IdFactory.next('measure'),
      timeSignature: source.timeSignature,
      sectionName: source.sectionName,
      notes: [
        for (final n in source.notes)
          DrumNote(
            id: IdFactory.next('note'),
            instrumentId: n.instrumentId,
            tick: n.tick,
            durationTicks: n.durationTicks,
            articulation: n.articulation,
            technique: n.technique,
            sticking: n.sticking,
            velocity: n.velocity,
            beamDirective: n.beamDirective,
            graceGroup: _cloneGraceGroup(n.graceGroup),
          ),
      ],
    );
    final measures = [...state.pattern.measures]..insert(sourceIndex + 1, copy);
    _commit(
      state.pattern.copyWith(measures: measures, modifiedAt: _now),
      selectedMeasureId: copy.id,
      clearSelection: true,
    );
  }

  /// Duplicates the contiguous section containing [measureId] after its source.
  /// The copy receives a distinct section label and fresh IDs throughout.
  void duplicateSection(String measureId) {
    final int targetIndex = state.pattern.indexOfMeasure(measureId);
    if (targetIndex < 0) return;
    final String? sourceName = state.pattern.measures[targetIndex].sectionName;
    if (sourceName == null) return;

    int start = targetIndex;
    while (start > 0 &&
        state.pattern.measures[start - 1].sectionName == sourceName) {
      start--;
    }
    int end = targetIndex;
    while (end + 1 < state.pattern.measureCount &&
        state.pattern.measures[end + 1].sectionName == sourceName) {
      end++;
    }

    final String rawBase = '$sourceName Copy';
    final String base = rawBase.length <= 32
        ? rawBase
        : rawBase.substring(0, 32);
    final Set<String> names = state.pattern.measures
        .map((measure) => measure.sectionName)
        .whereType<String>()
        .toSet();
    String copyName = base;
    var suffix = 2;
    while (names.contains(copyName)) {
      final String tail = ' $suffix';
      final int prefixLength = (32 - tail.length).clamp(0, base.length).toInt();
      copyName = '${base.substring(0, prefixLength)}$tail';
      suffix++;
    }

    final List<Measure> copies = [
      for (final Measure source in state.pattern.measures.sublist(
        start,
        end + 1,
      ))
        Measure(
          id: IdFactory.next('measure'),
          timeSignature: source.timeSignature,
          sectionName: copyName,
          notes: [
            for (final DrumNote note in source.notes)
              DrumNote(
                id: IdFactory.next('note'),
                instrumentId: note.instrumentId,
                tick: note.tick,
                durationTicks: note.durationTicks,
                articulation: note.articulation,
                technique: note.technique,
                sticking: note.sticking,
                velocity: note.velocity,
                beamDirective: note.beamDirective,
                graceGroup: _cloneGraceGroup(note.graceGroup),
              ),
          ],
        ),
    ];
    final measures = [...state.pattern.measures]..insertAll(end + 1, copies);
    _commit(
      state.pattern.copyWith(measures: measures, modifiedAt: _now),
      selectedMeasureId: copies.first.id,
      clearSelection: true,
    );
  }

  /// Удаляет выбранный такт, кроме последнего. Выбирает ближайший оставшийся; операция undoable.
  void deleteMeasure([String? measureId]) {
    if (state.pattern.measureCount == 1) return;
    final index = measureId == null
        ? state.selectedMeasureIndex
        : state.pattern.indexOfMeasure(measureId);
    if (index < 0) return;
    final measures = [...state.pattern.measures]..removeAt(index);
    _commit(
      state.pattern.copyWith(measures: measures, modifiedAt: _now),
      selectedMeasureId: measures[index.clamp(0, measures.length - 1)].id,
      clearSelection: true,
    );
  }

  /// Перемещает такт на delta позиций; выход за границы списка игнорируется.
  void reorderMeasure(int delta) {
    final index = state.selectedMeasureIndex;
    final target = index + delta;
    if (target < 0 || target >= state.pattern.measureCount) return;
    final measures = [...state.pattern.measures];
    measures.insert(target, measures.removeAt(index));
    _commit(
      state.pattern.copyWith(measures: measures, modifiedAt: _now),
      selectedMeasureId: state.selectedMeasureId,
    );
  }

  /// Переключает видимость строки. Не удаляет ноты и не является mute; минимум одна строка.
  void toggleInstrument(String id) {
    final visible = [...state.visibleInstrumentIds];
    if (visible.contains(id)) {
      if (visible.length == 1) return;
      visible.remove(id);
    } else {
      visible.add(id);
      if (!state.pattern.kitInstrumentIds.contains(id)) {
        _commit(
          state.pattern.copyWith(
            kitInstrumentIds: <String>[...state.pattern.kitInstrumentIds, id],
            modifiedAt: _now,
          ),
          selectedMeasureId: state.selectedMeasureId,
          visibleInstrumentIds: visible,
        );
        return;
      }
    }
    state = state.copyWith(
      visibleInstrumentIds: visible,
      clearSelection:
          state.selectedNote != null &&
          !visible.contains(state.selectedNote!.instrumentId),
    );
  }

  /// Removes an instrument row and every hit assigned to it as one undoable edit.
  void deleteInstrument(String id) {
    final visible = [...state.visibleInstrumentIds];
    if (!visible.contains(id) || visible.length <= 1) return;
    visible.remove(id);
    final measures = [
      for (final measure in state.pattern.measures)
        measure.notes.every((note) => note.instrumentId != id)
            ? measure
            : measure.copyWith(
                notes: [
                  for (final note in measure.notes)
                    if (note.instrumentId != id) note,
                ],
              ),
    ];
    _commit(
      state.pattern.copyWith(
        measures: measures,
        kitInstrumentIds: <String>[
          for (final String instrumentId in state.pattern.kitInstrumentIds)
            if (instrumentId != id) instrumentId,
        ],
        instrumentMix: <String, InstrumentMixSettings>{
          for (final MapEntry<String, InstrumentMixSettings> entry
              in state.pattern.instrumentMix.entries)
            if (entry.key != id) entry.key: entry.value,
        },
        instrumentSamples: <String, InstrumentSample>{
          for (final MapEntry<String, InstrumentSample> entry
              in state.pattern.instrumentSamples.entries)
            if (entry.key != id) entry.key: entry.value,
        },
        modifiedAt: _now,
      ),
      selectedMeasureId: state.selectedMeasureId,
      clearSelection: state.selectedNote?.instrumentId == id,
      visibleInstrumentIds: visible,
    );
  }

  /// Clears an instrument's hits from one measure, or every measure when
  /// [measureId] is omitted, as one undoable edit.
  void clearInstrumentNotes(String id, {String? measureId}) {
    if (!state.visibleInstrumentIds.contains(id) ||
        (measureId != null && state.pattern.measureById(measureId) == null)) {
      return;
    }
    var changed = false;
    final measures = <Measure>[];
    for (final measure in state.pattern.measures) {
      if (measureId != null && measure.id != measureId) {
        measures.add(measure);
        continue;
      }
      final notes = measure.notes
          .where((note) => note.instrumentId != id)
          .toList(growable: false);
      if (notes.length != measure.notes.length) {
        changed = true;
        measures.add(measure.copyWith(notes: notes));
      } else {
        measures.add(measure);
      }
    }
    if (!changed) return;

    final selected = <NoteSelection>{
      ...state.selectedNotes,
      if (state.selection case final NoteSelection selection) selection,
    };
    final remainingSelection = <NoteSelection>{
      for (final selection in selected)
        if (!(measureId == null || selection.measureId == measureId) ||
            state.pattern
                    .measureById(selection.measureId)
                    ?.noteById(selection.noteId)
                    ?.instrumentId !=
                id)
          selection,
    };
    final selectionChanged = remainingSelection.length != selected.length;
    final clearSelection = selectionChanged && remainingSelection.isEmpty;
    final NoteSelection? primarySelection =
        selectionChanged && remainingSelection.isNotEmpty
        ? (remainingSelection.contains(state.selection)
              ? state.selection
              : remainingSelection.first)
        : null;
    _commit(
      state.pattern.copyWith(measures: measures, modifiedAt: _now),
      selectedMeasureId: state.selectedMeasureId,
      selection: primarySelection,
      selectedNotes: selectionChanged && remainingSelection.isNotEmpty
          ? remainingSelection
          : null,
      clearSelection: clearSelection,
    );
  }

  /// Сдвигает onset на один шаг текущей сетки, не пересекая тактовую черту.
  void moveSelectedNote(int steps) {
    final n = state.selectedNote;
    if (n == null) return;
    final m = state.selectionMeasure!;
    final tick = n.tick + steps * state.grid.tickStep;
    if (tick < 0 ||
        tick + n.durationTicks > m.lengthTicks ||
        m.noteAt(n.instrumentId, tick) != null) {
      return;
    }
    _commit(
      PatternEditing.replaceNote(
        pattern: state.pattern,
        measureId: m.id,
        note: n.copyWith(tick: tick),
        now: _now,
      ),
      selectedMeasureId: m.id,
      selection: state.selection,
    );
  }

  /// Moves the selected note to the adjacent instrument position on the staff.
  void moveSelectedNoteRow(int rows) {
    final DrumNote? note = state.selectedNote;
    final Measure? measure = state.selectionMeasure;
    if (note == null || measure == null || rows == 0) {
      return;
    }

    final List<DrumInstrument> staffOrder = [...DrumKit.all]
      ..sort((a, b) {
        final int positionOrder = StaffRhythm.position(a.id)
            .compareTo(StaffRhythm.position(b.id));
        if (positionOrder != 0) return positionOrder;
        return DrumKit.all.indexOf(a).compareTo(DrumKit.all.indexOf(b));
      });
    final int currentIndex = staffOrder.indexWhere(
      (instrument) => instrument.id == note.instrumentId,
    );
    final int destinationIndex = currentIndex + (rows < 0 ? -1 : 1);
    if (currentIndex < 0 ||
        destinationIndex < 0 ||
        destinationIndex >= staffOrder.length) {
      return;
    }
    final String instrumentId = staffOrder[destinationIndex].id;
    if (measure.noteAt(instrumentId, note.tick) != null) return;
    final DrumInstrument instrument = DrumKit.requireById(instrumentId);
    final bool sourceIsGeneratedForThisNote =
        _keyboardMoveGeneratedNoteId == note.id &&
        _keyboardMoveGeneratedInstrumentId == note.instrumentId &&
        state.visibleInstrumentIds.contains(note.instrumentId);
    final bool destinationWasVisible = state.visibleInstrumentIds.contains(
      instrumentId,
    );
    final bool sourceHasOtherNotes =
        sourceIsGeneratedForThisNote &&
        state.pattern.measures.any(
          (bar) => bar.notes.any(
            (candidate) =>
                candidate.instrumentId == note.instrumentId &&
                candidate.id != note.id,
          ),
        );
    final List<String> visibleInstrumentIds = <String>[
      ...state.visibleInstrumentIds,
    ];
    final int generatedSourceIndex =
        sourceIsGeneratedForThisNote && !sourceHasOtherNotes
        ? visibleInstrumentIds.indexOf(note.instrumentId)
        : -1;
    if (generatedSourceIndex >= 0) {
      visibleInstrumentIds.removeAt(generatedSourceIndex);
    }
    if (!destinationWasVisible) {
      if (generatedSourceIndex >= 0) {
        // Reuse the automatically-created row as the note moves through the kit.
        visibleInstrumentIds.insert(generatedSourceIndex, instrumentId);
      } else {
        visibleInstrumentIds.add(instrumentId);
      }
      _keyboardMoveGeneratedInstrumentId = instrumentId;
      _keyboardMoveGeneratedNoteId = note.id;
    } else if (sourceIsGeneratedForThisNote && !sourceHasOtherNotes) {
      _keyboardMoveGeneratedInstrumentId = null;
      _keyboardMoveGeneratedNoteId = null;
    } else if (_keyboardMoveGeneratedNoteId != note.id) {
      _keyboardMoveGeneratedInstrumentId = null;
      _keyboardMoveGeneratedNoteId = null;
    }
    final bool keepsArticulation = instrument.supportsArticulation(
      note.articulation,
    );
    final DrumNote moved = note.copyWith(
      instrumentId: instrumentId,
      articulation: keepsArticulation
          ? note.articulation
          : NoteArticulation.normal,
      velocity: keepsArticulation
          ? note.velocity
          : NoteArticulation.normal.defaultVelocity,
    );
    final List<String> kitInstrumentIds = <String>[
      ...state.pattern.kitInstrumentIds,
    ];
    if (sourceIsGeneratedForThisNote && !sourceHasOtherNotes) {
      final int sourceKitIndex = kitInstrumentIds.indexOf(note.instrumentId);
      final int targetKitIndex = kitInstrumentIds.indexOf(instrumentId);
      if (sourceKitIndex >= 0) {
        kitInstrumentIds.removeAt(sourceKitIndex);
        if (targetKitIndex >= 0) {
          kitInstrumentIds.remove(instrumentId);
        }
        kitInstrumentIds.insert(
          sourceKitIndex.clamp(0, kitInstrumentIds.length),
          instrumentId,
        );
      } else if (!kitInstrumentIds.contains(instrumentId)) {
        kitInstrumentIds.add(instrumentId);
      }
    } else if (!kitInstrumentIds.contains(instrumentId)) {
      kitInstrumentIds.add(instrumentId);
    }
    final List<Measure> measures = <Measure>[
      for (final Measure bar in state.pattern.measures)
        if (bar.id != measure.id)
          bar
        else
          bar.copyWith(
            notes: <DrumNote>[
              for (final DrumNote existing in bar.notes)
                if (existing.id == note.id) moved else existing,
            ],
          ),
    ];
    final DrumPattern updatedPattern = state.pattern.copyWith(
      measures: measures,
      kitInstrumentIds: kitInstrumentIds,
      modifiedAt: _now,
    );
    _commit(
      updatedPattern,
      selectedMeasureId: measure.id,
      selection: state.selection,
      visibleInstrumentIds: visibleInstrumentIds,
    );
  }

  /// Moves the selected hit one row in the step sequencer without changing
  /// the kit layout or jumping to instruments that are not currently shown.
  void moveSelectedNoteGridRow(int rows) {
    final DrumNote? note = state.selectedNote;
    final Measure? measure = state.selectionMeasure;
    if (note == null || measure == null || rows == 0) return;

    final int currentIndex = state.visibleInstrumentIds.indexOf(
      note.instrumentId,
    );
    final int destinationIndex = currentIndex + (rows < 0 ? -1 : 1);
    if (currentIndex < 0 ||
        destinationIndex < 0 ||
        destinationIndex >= state.visibleInstrumentIds.length) {
      return;
    }
    final String instrumentId = state.visibleInstrumentIds[destinationIndex];
    if (measure.noteAt(instrumentId, note.tick) != null) return;
    final DrumInstrument? instrument = DrumKit.byId(instrumentId);
    if (instrument == null) return;

    final bool keepsArticulation = instrument.supportsArticulation(
      note.articulation,
    );
    final DrumNote moved = note.copyWith(
      instrumentId: instrumentId,
      articulation: keepsArticulation
          ? note.articulation
          : NoteArticulation.normal,
      velocity: keepsArticulation
          ? note.velocity
          : NoteArticulation.normal.defaultVelocity,
    );
    final bool sourceIsGeneratedForThisNote =
        _keyboardMoveGeneratedNoteId == note.id &&
        _keyboardMoveGeneratedInstrumentId == note.instrumentId;
    final bool sourceHasOtherNotes =
        sourceIsGeneratedForThisNote &&
        state.pattern.measures.any(
          (bar) => bar.notes.any(
            (candidate) =>
                candidate.instrumentId == note.instrumentId &&
                candidate.id != note.id,
          ),
        );
    final List<String> visibleInstrumentIds = <String>[
      ...state.visibleInstrumentIds,
    ];
    if (sourceIsGeneratedForThisNote && !sourceHasOtherNotes) {
      visibleInstrumentIds.remove(note.instrumentId);
    }
    _keyboardMoveGeneratedInstrumentId = null;
    _keyboardMoveGeneratedNoteId = null;

    _commit(
      PatternEditing.replaceNote(
        pattern: state.pattern,
        measureId: measure.id,
        note: moved,
        now: _now,
      ),
      selectedMeasureId: measure.id,
      selection: state.selection,
      visibleInstrumentIds: visibleInstrumentIds,
    );
  }

  /// Saves the current arrangement as a named alternate note variation.
  /// Variations share meter, sections, tempo, kit and mix with the project.
  void createVariation() {
    final DrumPattern pattern = state.pattern;
    if (pattern.variations.length >= 16) return;
    final Map<String, List<DrumNote>> current = <String, List<DrumNote>>{
      for (final Measure measure in pattern.measures) measure.id: measure.notes,
    };
    final Map<String, List<TupletGroup>> currentTuplets =
        <String, List<TupletGroup>>{
          for (final Measure measure in pattern.measures)
            measure.id: measure.tuplets,
        };
    final List<PatternVariation> variations = <PatternVariation>[
      ...pattern.variations,
    ];
    if (variations.isEmpty) {
      variations.add(
        PatternVariation(
          id: IdFactory.next('variation'),
          name: 'Main',
          notesByMeasureId: current,
          tupletsByMeasureId: currentTuplets,
        ),
      );
    }
    var suffix = variations.length + 1;
    var name = 'Variation $suffix';
    while (variations.any(
      (PatternVariation variation) =>
          variation.name.toLowerCase() == name.toLowerCase(),
    )) {
      name = 'Variation ${++suffix}';
    }
    final PatternVariation added = PatternVariation(
      id: IdFactory.next('variation'),
      name: name,
      notesByMeasureId: current,
      tupletsByMeasureId: currentTuplets,
    );
    variations.add(added);
    _commit(
      pattern.copyWith(
        variations: variations,
        activeVariationId: added.id,
        modifiedAt: _now,
      ),
      selectedMeasureId: state.selectedMeasureId,
      clearSelection: true,
    );
  }

  /// Creates an alternate arrangement from the current pattern, then gently
  /// varies a subset of the selected hits by one active grid step. Hit count,
  /// instruments, duration and articulation stay unchanged.
  void createVariationFromSelection() {
    final DrumPattern pattern = state.pattern;
    if (pattern.variations.length >= 16) return;

    final Set<NoteSelection> selected = _selectedNoteRefs();
    if (selected.isEmpty) return;

    final Map<String, List<DrumNote>> notesByMeasure = <String, List<DrumNote>>{
      for (final Measure measure in pattern.measures)
        measure.id: <DrumNote>[...measure.notes],
    };
    final Map<String, int> measureOrder = <String, int>{
      for (var index = 0; index < pattern.measures.length; index++)
        pattern.measures[index].id: index,
    };
    final List<NoteSelection> orderedSelection = selected.toList()
      ..sort((NoteSelection a, NoteSelection b) {
        final int byMeasure = (measureOrder[a.measureId] ?? -1).compareTo(
          measureOrder[b.measureId] ?? -1,
        );
        if (byMeasure != 0) return byMeasure;
        final Measure? measure = pattern.measureById(a.measureId);
        final int aTick = measure?.noteById(a.noteId)?.tick ?? -1;
        final int bTick = measure?.noteById(b.noteId)?.tick ?? -1;
        return aTick.compareTo(bTick);
      });

    // Prefer alternating selected hits so the result remains recognizable.
    // If the preferred subset cannot move (for example, it is at a bar edge),
    // try the remaining selected hits before abandoning the operation.
    final List<NoteSelection> preferred = <NoteSelection>[
      for (var index = 0; index < orderedSelection.length; index++)
        if (index.isEven) orderedSelection[index],
    ];
    final List<NoteSelection> candidates = <NoteSelection>[
      ...preferred,
      for (var index = 0; index < orderedSelection.length; index++)
        if (index.isOdd) orderedSelection[index],
    ];
    final int step = state.grid.tickStep;
    var movedCount = 0;
    for (final NoteSelection ref in candidates) {
      final Measure? measure = pattern.measureById(ref.measureId);
      final List<DrumNote>? measureNotes = notesByMeasure[ref.measureId];
      if (measure == null || measureNotes == null) continue;
      final int noteIndex = measureNotes.indexWhere(
        (DrumNote note) => note.id == ref.noteId,
      );
      if (noteIndex < 0) continue;
      final DrumNote note = measureNotes[noteIndex];
      final int preferredOffset = movedCount.isEven ? step : -step;
      final List<int> offsets = <int>[preferredOffset, -preferredOffset];
      for (final int offset in offsets) {
        final int nextTick = note.tick + offset;
        if (nextTick < 0 ||
            nextTick + note.durationTicks > measure.lengthTicks) {
          continue;
        }
        final bool occupied = measureNotes.any(
          (DrumNote other) =>
              other.id != note.id &&
              other.instrumentId == note.instrumentId &&
              other.tick == nextTick,
        );
        if (occupied) continue;
        measureNotes[noteIndex] = note.copyWith(tick: nextTick);
        movedCount++;
        break;
      }
    }
    if (movedCount == 0) return;

    final List<PatternVariation> variations = <PatternVariation>[
      ...pattern.variations,
    ];
    final Map<String, List<DrumNote>> originalNotes = <String, List<DrumNote>>{
      for (final Measure measure in pattern.measures) measure.id: measure.notes,
    };
    final Map<String, List<TupletGroup>> originalTuplets =
        <String, List<TupletGroup>>{
          for (final Measure measure in pattern.measures)
            measure.id: measure.tuplets,
        };
    final Map<String, List<TupletGroup>> movedTuplets =
        <String, List<TupletGroup>>{
          for (final Measure measure in pattern.measures)
            measure.id: measure
                .copyWith(notes: notesByMeasure[measure.id])
                .tuplets,
        };
    if (variations.isEmpty) {
      variations.add(
        PatternVariation(
          id: IdFactory.next('variation'),
          name: 'Main',
          notesByMeasureId: originalNotes,
          tupletsByMeasureId: originalTuplets,
        ),
      );
    }
    var suffix = variations.length + 1;
    var name = 'Variation $suffix';
    while (variations.any(
      (PatternVariation variation) =>
          variation.name.toLowerCase() == name.toLowerCase(),
    )) {
      name = 'Variation ${++suffix}';
    }
    final PatternVariation added = PatternVariation(
      id: IdFactory.next('variation'),
      name: name,
      notesByMeasureId: notesByMeasure,
      tupletsByMeasureId: movedTuplets,
    );
    variations.add(added);
    _commit(
      pattern.copyWith(
        measures: <Measure>[
          for (final Measure measure in pattern.measures)
            measure.copyWith(
              notes: notesByMeasure[measure.id],
              tuplets: movedTuplets[measure.id],
            ),
        ],
        variations: variations,
        activeVariationId: added.id,
        modifiedAt: _now,
      ),
      selectedMeasureId: state.selectedMeasureId,
      selection: state.selection,
      selectedNotes: state.selectedNotes,
    );
  }

  void switchVariation(String variationId) {
    final DrumPattern pattern = state.pattern;
    if (pattern.activeVariationId == variationId) return;
    PatternVariation? target;
    for (final PatternVariation variation in pattern.variations) {
      if (variation.id == variationId) target = variation;
    }
    if (target == null) return;
    final List<Measure> measures = <Measure>[
      for (final Measure measure in pattern.measures)
        measure.copyWith(
          notes: target.notesFor(measure),
          tuplets: target.tupletsFor(measure),
        ),
    ];
    _commit(
      pattern.copyWith(
        measures: measures,
        activeVariationId: target.id,
        modifiedAt: _now,
      ),
      selectedMeasureId: state.selectedMeasureId,
      clearSelection: true,
    );
  }

  void renameVariation(String variationId, String name) {
    final String normalized = name.trim();
    final List<PatternVariation> variations = <PatternVariation>[
      ...state.pattern.variations,
    ];
    final int index = variations.indexWhere(
      (PatternVariation variation) => variation.id == variationId,
    );
    if (index < 0 || normalized.isEmpty || normalized.length > 32) return;
    if (variations.any(
      (PatternVariation variation) =>
          variation.id != variationId &&
          variation.name.toLowerCase() == normalized.toLowerCase(),
    )) {
      return;
    }
    variations[index] = variations[index].copyWith(name: normalized);
    _commit(
      state.pattern.copyWith(variations: variations, modifiedAt: _now),
      selectedMeasureId: state.selectedMeasureId,
    );
  }

  void deleteVariation(String variationId) {
    final DrumPattern pattern = state.pattern;
    final List<PatternVariation> remaining = <PatternVariation>[
      for (final PatternVariation variation in pattern.variations)
        if (variation.id != variationId) variation,
    ];
    if (remaining.length == pattern.variations.length) return;
    if (remaining.isEmpty) {
      _commit(
        pattern.copyWith(
          variations: const <PatternVariation>[],
          clearActiveVariationId: true,
          modifiedAt: _now,
        ),
        selectedMeasureId: state.selectedMeasureId,
      );
      return;
    }
    String activeId = pattern.activeVariationId!;
    List<Measure> measures = pattern.measures;
    if (activeId == variationId) {
      final PatternVariation next = remaining.first;
      activeId = next.id;
      measures = <Measure>[
        for (final Measure measure in pattern.measures)
          measure.copyWith(
            notes: next.notesFor(measure),
            tuplets: next.tupletsFor(measure),
          ),
      ];
    }
    _commit(
      pattern.copyWith(
        measures: measures,
        variations: remaining,
        activeVariationId: activeId,
        modifiedAt: _now,
      ),
      selectedMeasureId: state.selectedMeasureId,
      clearSelection: pattern.activeVariationId == variationId,
    );
  }

  /// Восстанавливает предыдущий музыкальный снимок вместе с выделением; текущий переносит в Redo.
  void undo() {
    if (_undo.isEmpty) return;
    final _HistorySnapshot snapshot = _undo.removeLast();
    _redo.add(
      _HistorySnapshot(
        visibleInstrumentIds: state.visibleInstrumentIds,
        pattern: state.pattern,
        selectedMeasureId: state.selectedMeasureId,
        selection: state.selection,
        selectedNotes: state.selectedNotes,
      ),
    );
    _restore(snapshot);
  }

  /// Возвращает отменённый снимок. Любая новая музыкальная правка предварительно очищает Redo.
  void redo() {
    if (_redo.isEmpty) return;
    final _HistorySnapshot snapshot = _redo.removeLast();
    _undo.add(
      _HistorySnapshot(
        visibleInstrumentIds: state.visibleInstrumentIds,
        pattern: state.pattern,
        selectedMeasureId: state.selectedMeasureId,
        selection: state.selection,
        selectedNotes: state.selectedNotes,
      ),
    );
    _restore(snapshot);
  }

  /// Единая точка записи истории: ограничивает её 100 снимками и публикует immutable state.
  void _commit(
    DrumPattern next, {
    required String selectedMeasureId,
    NoteSelection? selection,
    Set<NoteSelection>? selectedNotes,
    bool clearSelection = false,
    List<String>? visibleInstrumentIds,
    List<String>? kitInstrumentIds,
  }) {
    if (!_groupedEditGesture || !_groupedEditRecorded) {
      _undo.add(
        _HistorySnapshot(
          visibleInstrumentIds: state.visibleInstrumentIds,
          pattern: state.pattern,
          selectedMeasureId: state.selectedMeasureId,
          selection: state.selection,
          selectedNotes: state.selectedNotes,
        ),
      );
    }
    if (_groupedEditGesture) _groupedEditRecorded = true;
    if (_undo.length > _historyLimit) _undo.removeAt(0);
    _redo.clear();
    if (kitInstrumentIds != null) {
      next = next.copyWith(kitInstrumentIds: kitInstrumentIds);
    }
    next = _syncVariationNotes(next, state.pattern);
    state = state.copyWith(
      pattern: next,
      visibleInstrumentIds: visibleInstrumentIds,
      selectedMeasureId: selectedMeasureId,
      selection: selection,
      selectedNotes: selectedNotes,
      clearSelection: clearSelection,
      clearLoopRange:
          clearSelection && _isLoopSelectionOrigin(state.selectionOrigin),
      canUndo: true,
      canRedo: false,
    );
  }

  DrumPattern _syncVariationNotes(DrumPattern next, DrumPattern previous) {
    if (next.variations.isEmpty) return next;
    final Map<String, PatternVariation> previousById =
        <String, PatternVariation>{
          for (final PatternVariation variation in previous.variations)
            variation.id: variation,
        };
    final List<PatternVariation> synchronized = <PatternVariation>[];
    for (final PatternVariation variation in next.variations) {
      final PatternVariation? old = previousById[variation.id];
      final Map<String, List<DrumNote>> notes = <String, List<DrumNote>>{};
      final Map<String, List<TupletGroup>> tuplets =
          <String, List<TupletGroup>>{};
      for (final Measure measure in next.measures) {
        if (variation.id == next.activeVariationId) {
          notes[measure.id] = measure.notes;
          tuplets[measure.id] = measure.tuplets;
          continue;
        }
        final List<DrumNote>? saved =
            variation.notesByMeasureId[measure.id] ??
            old?.notesByMeasureId[measure.id];
        if (saved == null) {
          notes[measure.id] = measure.notes;
          tuplets[measure.id] = measure.tuplets;
        } else {
          final List<DrumNote> retainedNotes = <DrumNote>[
            for (final DrumNote note in saved)
              if (note.tick < measure.lengthTicks &&
                  note.endTick <= measure.lengthTicks &&
                  next.kitInstrumentIds.contains(note.instrumentId))
                note,
          ];
          notes[measure.id] = retainedNotes;
          final List<TupletGroup> savedGroups =
              variation.tupletsByMeasureId[measure.id] ??
              old?.tupletsByMeasureId[measure.id] ??
              const <TupletGroup>[];
          tuplets[measure.id] = _retainValidTuplets(
            measure,
            retainedNotes,
            savedGroups,
          );
        }
      }
      synchronized.add(
        variation.copyWith(
          notesByMeasureId: notes,
          tupletsByMeasureId: tuplets,
        ),
      );
    }
    return next.copyWith(variations: synchronized);
  }

  /// Восстанавливает музыку/выделение, сохраняя текущие настройки сетки, масштаба и видимых строк.
  void _restore(_HistorySnapshot snapshot) {
    final modifiedAt = state.pattern.modifiedAt;
    state = state.copyWith(
      visibleInstrumentIds: snapshot.visibleInstrumentIds,
      // Grid choice is project metadata, but remains outside undo history.
      pattern: snapshot.pattern.copyWith(
        grid: state.grid,
        modifiedAt: modifiedAt,
      ),
      selectedMeasureId: snapshot.selectedMeasureId,
      selection: snapshot.selection,
      selectedNotes: snapshot.selectedNotes,
      clearSelection: snapshot.selection == null,
      canUndo: _undo.isNotEmpty,
      canRedo: _redo.isNotEmpty,
    );
  }
}

List<TupletGroup> _retainValidTuplets(
  Measure measure,
  List<DrumNote> notes,
  List<TupletGroup> groups,
) {
  final List<TupletGroup> retained = <TupletGroup>[];
  for (final TupletGroup group in groups) {
    try {
      measure.copyWith(
        notes: notes,
        tuplets: <TupletGroup>[...retained, group],
      );
      retained.add(group);
    } on ArgumentError {
      // A removed, moved, or out-of-range member invalidates only its group.
    }
  }
  return List<TupletGroup>.unmodifiable(retained);
}

bool _isLoopSelectionOrigin(SelectionOrigin? origin) =>
    origin == SelectionOrigin.grid || origin == SelectionOrigin.score;

GraceGroup? _cloneGraceGroup(GraceGroup? group) {
  if (group == null) return null;
  return GraceGroup(
    kind: group.kind,
    hits: <GraceHit>[
      for (final GraceHit hit in group.hits)
        GraceHit(
          id: IdFactory.next('grace'),
          instrumentId: hit.instrumentId,
          delayTicksBefore: hit.delayTicksBefore,
          velocity: hit.velocity,
          articulation: hit.articulation,
          technique: hit.technique,
        ),
    ],
  );
}

final class _HistorySnapshot {
  const _HistorySnapshot({
    required this.visibleInstrumentIds,
    required this.pattern,
    required this.selectedMeasureId,
    required this.selection,
    required this.selectedNotes,
  });

  final List<String> visibleInstrumentIds;
  final DrumPattern pattern;
  final String selectedMeasureId;
  final NoteSelection? selection;
  final Set<NoteSelection> selectedNotes;
}

final class _ClipboardNote {
  const _ClipboardNote({
    required this.sourceNoteId,
    required this.relativePosition,
    required this.instrumentId,
    required this.duration,
    required this.articulation,
    required this.technique,
    this.sticking,
    required this.velocity,
    required this.beamDirective,
    this.graceGroup,
  });

  final String sourceNoteId;
  final MusicalPosition relativePosition;
  final String instrumentId;
  final MusicalPosition duration;
  final NoteArticulation articulation;
  final DrumTechnique technique;
  final StickingHand? sticking;
  final int velocity;
  final BeamDirective beamDirective;
  final GraceGroup? graceGroup;

  _ClipboardNote copyWith({MusicalPosition? relativePosition}) =>
      _ClipboardNote(
        sourceNoteId: sourceNoteId,
        relativePosition: relativePosition ?? this.relativePosition,
        instrumentId: instrumentId,
        duration: duration,
        articulation: articulation,
        technique: technique,
        sticking: sticking,
        velocity: velocity,
        beamDirective: beamDirective,
        graceGroup: graceGroup,
      );
}

final class _ClipboardTuplet {
  const _ClipboardTuplet({
    required this.sourceGroupId,
    required this.relativeStart,
    required this.actualCount,
    required this.normalCount,
    required this.normalUnitTicks,
    required this.memberNoteIds,
    required this.beamPolicy,
    required this.durationPolicy,
  });

  final String sourceGroupId;
  final MusicalPosition relativeStart;
  final int actualCount;
  final int normalCount;
  final int normalUnitTicks;
  final List<String> memberNoteIds;
  final TupletBeamPolicy beamPolicy;
  final TupletDurationPolicy durationPolicy;

  MusicalPosition get duration =>
      MusicalPosition.fromTicks(normalCount * normalUnitTicks);

  _ClipboardTuplet copyWith({MusicalPosition? relativeStart}) =>
      _ClipboardTuplet(
        sourceGroupId: sourceGroupId,
        relativeStart: relativeStart ?? this.relativeStart,
        actualCount: actualCount,
        normalCount: normalCount,
        normalUnitTicks: normalUnitTicks,
        memberNoteIds: memberNoteIds,
        beamPolicy: beamPolicy,
        durationPolicy: durationPolicy,
      );
}

final class _PastedNotePlacement {
  const _PastedNotePlacement({
    required this.source,
    required this.measureId,
    required this.localPosition,
  });

  final _ClipboardNote source;
  final String measureId;
  final MusicalPosition localPosition;
}

final class _NoteMoveOrigin {
  const _NoteMoveOrigin({required this.note, required this.absolutePosition});

  final DrumNote note;
  final MusicalPosition absolutePosition;
}
