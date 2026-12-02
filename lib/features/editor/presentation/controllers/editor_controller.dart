import '../../domain/services/tuplet_editing.dart';
import '../../domain/services/tuplet_grid.dart';
import '../../domain/entities/triplet_feel.dart';
import '../../domain/services/rhythmic_performance.dart';
import '../../domain/entities/notation_settings.dart';

import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utilities/id_factory.dart';
import '../../data/initial_pattern.dart';
import '../../domain/entities/grid_subdivision.dart';
import '../../domain/entities/instrument.dart';
import '../../domain/entities/measure.dart';
import '../../domain/entities/note.dart';
import '../../domain/entities/note_duration.dart';
import '../../domain/entities/musical_position.dart';
import '../../domain/entities/instrument_mix.dart';
import '../../domain/entities/instrument_sample.dart';
import '../../domain/entities/pattern_variation.dart';
import '../../domain/entities/pattern.dart';
import '../../domain/entities/time_signature.dart';
import '../../domain/entities/tempo_region.dart';
import '../../domain/entities/staff_voicing.dart';
import '../../domain/entities/playback_filter.dart';
import '../../domain/services/pattern_editing.dart';
import '../../domain/services/rhythm_calculator.dart';
import '../../domain/services/staff_rhythm.dart';
import 'editor_state.dart';
import 'selection_loop.dart';

part 'editor_history.dart';

final NotifierProvider<EditorController, EditorState> editorControllerProvider =
    NotifierProvider<EditorController, EditorState>(EditorController.new);

/// A score-only keyboard move destination. Positions are absolute within the
/// project so a selected group can cross barlines without losing exact time.
final class ScoreNoteMoveTarget {
  const ScoreNoteMoveTarget({
    required this.instrumentId,
    required this.position,
  });

  final String instrumentId;
  final MusicalPosition position;
}

/// Owns every editor mutation. The musical layer has no knowledge of widgets,
/// scrolling, zoom, or pointer coordinates.
final class EditorController extends Notifier<EditorState> {
  static const int _minZoomPercent = 65;
  static const int _maxZoomPercent = 160;

  final _history = _EditorHistory();
  List<_ClipboardNote> _noteClipboard = <_ClipboardNote>[];
  List<({MusicalPosition relativeStart, TupletHint group})> _tupletClipboard =
      [];
  int _clipboardSourceStartTick = 0;
  int _clipboardLengthTicks = 0;
  String? _clipboardSourceMeasureId;

  DateTime get _now => DateTime.now();
  bool _groupedEditGesture = false;
  bool _groupedEditRecorded = false;
  String? _keyboardMoveGeneratedInstrumentId;
  String? _keyboardMoveGeneratedNoteId;
  List<_NoteMoveOrigin>? _noteMoveOrigins;
  DrumPattern? _noteMoveInitialPattern;
  bool _noteMoveCopyMode = false;
  bool _noteMoveHasMoved = false;

  /// Builds an ephemeral render pattern for an in-progress score keyboard
  /// move. It never mutates editor state or enters history/playback.
  DrumPattern previewScoreNoteMove(
    DrumPattern source,
    Map<NoteSelection, ScoreNoteMoveTarget> targets,
  ) {
    if (targets.isEmpty) return source;
    final Map<String, ScoreNoteMoveTarget> targetsByNoteId =
        <String, ScoreNoteMoveTarget>{
          for (final MapEntry<NoteSelection, ScoreNoteMoveTarget> entry
              in targets.entries)
            entry.key.noteId: entry.value,
        };
    final List<int> starts = _measureStartTicks(source);
    final List<List<DrumNote>> notesByMeasure = <List<DrumNote>>[
      for (var index = 0; index < source.measures.length; index++) <DrumNote>[],
    ];
    final Set<int> touchedMeasures = <int>{};
    for (var index = 0; index < source.measures.length; index++) {
      for (final DrumNote note in source.measures[index].notes) {
        final ScoreNoteMoveTarget? target = targetsByNoteId[note.id];
        if (target == null) {
          notesByMeasure[index].add(note);
          continue;
        }
        final int destinationIndex = _measureIndexAtAbsolutePosition(
          source,
          starts,
          target.position,
        );
        if (destinationIndex < 0) {
          notesByMeasure[index].add(note);
          continue;
        }
        final MusicalPosition localPosition =
            target.position -
            MusicalPosition.fromTicks(starts[destinationIndex]);
        final DrumInstrument instrument = DrumKit.requireById(
          target.instrumentId,
        );
        notesByMeasure[destinationIndex].add(
          note.copyWith(
            instrumentId: target.instrumentId,
            articulation: note.canDisplayArticulation(instrument)
                ? note.articulation
                : NoteArticulation.normal,
            tick: localPosition.approximateTicks.round(),
            exactPosition: localPosition,
          ),
        );
        touchedMeasures
          ..add(index)
          ..add(destinationIndex);
      }
    }
    return source.copyWith(
      measures: <Measure>[
        for (var index = 0; index < source.measures.length; index++)
          source.measures[index].copyWith(
            notes: notesByMeasure[index],
            allowTransientNoteOverlaps:
                source.measures[index].allowTransientNoteOverlaps ||
                touchedMeasures.contains(index),
          ),
      ],
    );
  }

  /// Applies the final keyboard move as one history entry. Same-instrument
  /// collisions are resolved only here; untouched notes and rests are retained.
  void commitScoreNoteMove(Map<NoteSelection, ScoreNoteMoveTarget> targets) {
    if (targets.isEmpty) return;
    final DrumPattern source = state.pattern;
    final List<int> starts = _measureStartTicks(source);
    final Map<String, ScoreNoteMoveTarget> targetsByNoteId =
        <String, ScoreNoteMoveTarget>{};
    final Map<String, DrumNote> sourceNotes = <String, DrumNote>{};
    for (final Measure measure in source.measures) {
      for (final DrumNote note in measure.notes) {
        sourceNotes[note.id] = note;
      }
    }
    for (final MapEntry<NoteSelection, ScoreNoteMoveTarget> entry
        in targets.entries) {
      final DrumNote? note = sourceNotes[entry.key.noteId];
      if (note != null &&
          source.indexOfMeasure(entry.key.measureId) >= 0 &&
          DrumKit.byId(entry.value.instrumentId) != null) {
        targetsByNoteId[note.id] = entry.value;
      }
    }
    if (targetsByNoteId.isEmpty) return;

    final List<_ScoreMoveCandidate> candidates = <_ScoreMoveCandidate>[];
    for (final MapEntry<String, ScoreNoteMoveTarget> entry
        in targetsByNoteId.entries) {
      final DrumNote note = sourceNotes[entry.key]!;
      final int destinationIndex = _measureIndexAtAbsolutePosition(
        source,
        starts,
        entry.value.position,
      );
      if (destinationIndex < 0) continue;
      final Measure destination = source.measures[destinationIndex];
      final MusicalPosition localPosition =
          entry.value.position -
          MusicalPosition.fromTicks(starts[destinationIndex]);
      final DrumInstrument instrument = DrumKit.requireById(
        entry.value.instrumentId,
      );
      final DrumNote moved = note.copyWith(
        instrumentId: entry.value.instrumentId,
        articulation: note.canDisplayArticulation(instrument)
            ? note.articulation
            : NoteArticulation.normal,
        tick: localPosition.approximateTicks.round(),
        exactPosition: localPosition,
      );
      if (moved.musicalEnd.compareTo(
            MusicalPosition.fromTicks(destination.lengthTicks),
          ) >
          0) {
        continue;
      }
      candidates.add(
        _ScoreMoveCandidate(
          note: moved,
          measureId: destination.id,
          originalNoteId: note.id,
        ),
      );
    }

    final Set<String> candidateOriginIds = <String>{
      for (final _ScoreMoveCandidate candidate in candidates)
        candidate.originalNoteId,
    };
    final Map<String, List<DrumNote>> stationaryByMeasure =
        <String, List<DrumNote>>{
          for (final Measure measure in source.measures)
            measure.id: <DrumNote>[
              for (final DrumNote note in measure.notes)
                if (!candidateOriginIds.contains(note.id)) note,
            ],
        };

    final Set<String> acceptedIds = <String>{};
    final Map<String, Set<String>> occupied = <String, Set<String>>{
      for (final Measure measure in source.measures)
        measure.id: <String>{
          for (final DrumNote note in stationaryByMeasure[measure.id]!)
            _scoreMovePositionKey(note.instrumentId, note.musicalPosition),
        },
    };
    for (final _ScoreMoveCandidate candidate in candidates) {
      final Set<String> measurePositions = occupied[candidate.measureId]!;
      final String key = _scoreMovePositionKey(
        candidate.note.instrumentId,
        candidate.note.musicalPosition,
      );
      // Do not discard a moved note on commit when it lands on an occupied
      // onset. Reject the whole keyboard move so the original events remain.
      if (!measurePositions.add(key)) return;
      acceptedIds.add(candidate.originalNoteId);
    }

    final Map<String, List<DrumNote>> finalNotes = <String, List<DrumNote>>{
      for (final Measure measure in source.measures)
        measure.id: <DrumNote>[...stationaryByMeasure[measure.id]!],
    };
    for (final _ScoreMoveCandidate candidate in candidates) {
      if (acceptedIds.contains(candidate.originalNoteId)) {
        finalNotes[candidate.measureId]!.add(candidate.note);
      }
    }
    final List<Measure> measures = <Measure>[
      for (final Measure measure in source.measures)
        measure.copyWith(notes: finalNotes[measure.id]),
    ];
    final bool changed = source.measures.any((Measure measure) {
      final List<DrumNote> updated = finalNotes[measure.id]!;
      if (updated.length != measure.notes.length) return true;
      for (final DrumNote note in updated) {
        final DrumNote? before = sourceNotes[note.id];
        if (before == null ||
            before.instrumentId != note.instrumentId ||
            before.musicalPosition != note.musicalPosition) {
          return true;
        }
      }
      return false;
    });
    if (!changed) return;

    final Set<NoteSelection> survivingSelection = <NoteSelection>{
      for (final _ScoreMoveCandidate candidate in candidates)
        if (acceptedIds.contains(candidate.originalNoteId))
          NoteSelection(
            measureId: candidate.measureId,
            noteId: candidate.note.id,
          ),
    };
    final List<String> kitIds = <String>[...source.kitInstrumentIds];
    for (final _ScoreMoveCandidate candidate in candidates) {
      if (acceptedIds.contains(candidate.originalNoteId) &&
          !kitIds.contains(candidate.note.instrumentId)) {
        kitIds.add(candidate.note.instrumentId);
      }
    }
    final NoteSelection? primary = survivingSelection.firstOrNull;
    _commit(
      source.copyWith(
        measures: measures,
        kitInstrumentIds: kitIds,
        modifiedAt: _now,
      ),
      selectedMeasureId: primary?.measureId ?? state.selectedMeasureId,
      selection: primary,
      selectedNotes: survivingSelection,
      visibleInstrumentIds: DrumKit.families([
        ...state.visibleInstrumentIds,
        for (final candidate in candidates) candidate.note.instrumentId,
      ]),
    );
  }

  static List<int> _measureStartTicks(DrumPattern pattern) {
    final List<int> starts = <int>[];
    var cursor = 0;
    for (final Measure measure in pattern.measures) {
      starts.add(cursor);
      cursor += measure.lengthTicks;
    }
    return starts;
  }

  static int _measureIndexAtAbsolutePosition(
    DrumPattern pattern,
    List<int> starts,
    MusicalPosition position,
  ) {
    for (var index = 0; index < pattern.measures.length; index++) {
      final MusicalPosition start = MusicalPosition.fromTicks(starts[index]);
      final MusicalPosition end = MusicalPosition.fromTicks(
        starts[index] + pattern.measures[index].lengthTicks,
      );
      if (position.compareTo(start) >= 0 && position.compareTo(end) < 0) {
        return index;
      }
    }
    return -1;
  }

  static String _scoreMovePositionKey(
    String instrumentId,
    MusicalPosition position,
  ) => '$instrumentId@${position.numerator}/${position.denominator}';

  void beginNoteMoveGesture({bool copyMode = false}) {
    _beginGroupedEditGesture();
    _noteMoveInitialPattern = state.pattern;
    _noteMoveCopyMode = copyMode;
    _noteMoveHasMoved = false;
    final Set<NoteSelection> selected = _selectedNoteRefs();
    final Map<String, String> copiedDynamicGroups = <String, String>{};
    _noteMoveOrigins = <_NoteMoveOrigin>[];
    var measureStartTick = 0;
    for (final Measure measure in state.pattern.measures) {
      for (final DrumNote note in measure.notes) {
        final NoteSelection selection = NoteSelection(
          measureId: measure.id,
          noteId: note.id,
        );
        if (selected.contains(selection)) {
          final DrumNote dragNote = copyMode ? _cloneNote(note) : note;
          final String? groupId = note.dynamicGroupId;
          final DrumNote independentCopy = copyMode && groupId != null
              ? dragNote.copyWith(
                  dynamicGroupId: copiedDynamicGroups.putIfAbsent(
                    groupId,
                    () => IdFactory.next('dynamic'),
                  ),
                )
              : dragNote;
          _noteMoveOrigins!.add(
            _NoteMoveOrigin(
              note: note,
              absolutePosition:
                  MusicalPosition.fromTicks(measureStartTick) +
                  note.musicalPosition,
              dragNote: independentCopy,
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
    _noteMoveCopyMode = false;
    _noteMoveHasMoved = false;
  }

  void beginGraceMoveGesture() => _beginGroupedEditGesture();

  void endGraceMoveGesture() => _endGroupedEditGesture();

  /// Records a continuous secondary-button paint stroke as one undo step.
  void beginGridPaintGesture() => _beginGroupedEditGesture();

  void endGridPaintGesture() => _endGroupedEditGesture();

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

  void swapMeasures(String first, String second) {
    final pattern = state.pattern;
    final from = pattern.indexOfMeasure(first);
    final to = pattern.indexOfMeasure(second);
    if (from < 0 || to < 0 || from == to) return;
    final bars = [...pattern.measures];
    final active = bars[from];
    bars[from] = bars[to];
    bars[to] = active;
    clearGridInsertionCursor();
    applyStructure(pattern, bars, selectedMeasureId: first);
  }

  void toggleInstrumentFamily(String id) {
    final family = DrumKit.familyId(id);
    if (DrumKit.expandedRailRows(family).isEmpty) return;
    final expanded = {...state.expandedInstrumentFamilies};
    if (!expanded.add(family)) expanded.remove(family);
    state = state.copyWith(expandedInstrumentFamilies: expanded);
  }

  void moveInstrument(String source, String target) {
    final ids = [...state.instrumentFamilies];
    source = DrumKit.familyId(source);
    target = DrumKit.familyId(target);
    final from = ids.indexOf(source), to = ids.indexOf(target);
    if (from < 0 || to < 0 || from == to) return;
    ids.insert(to, ids.removeAt(from));
    final kitFamilies = DrumKit.families(state.pattern.kitInstrumentIds);
    final kitFrom = kitFamilies.indexOf(source),
        kitTo = kitFamilies.indexOf(target);
    if (kitFrom < 0 || kitTo < 0) return;
    kitFamilies.insert(kitTo, kitFamilies.removeAt(kitFrom));
    final kitIds = [
      for (final family in kitFamilies)
        for (final id in state.pattern.kitInstrumentIds)
          if (DrumKit.familyId(id) == family) id,
    ];
    _commit(
      state.pattern.copyWith(kitInstrumentIds: kitIds, modifiedAt: _now),
      selectedMeasureId: state.selectedMeasureId,
      visibleInstrumentIds: ids,
    );
  }

  bool canReplaceInstrument(String source, String target) {
    final targetInstrument = DrumKit.byId(target);
    if (targetInstrument == null) return false;
    final sourceGroup = DrumKit.rowGroupId(source);
    final sourceIsVisible = state.visibleInstrumentIds.any(
      (id) => DrumKit.rowGroupId(id) == sourceGroup,
    );
    if (!sourceIsVisible) return false;

    // Summary rows pass their summary ID (for example `kick-summary`) to the
    // replacement menu, while menu choices use the concrete instrument ID.
    // Compare by row family in that case so a parent cannot be replaced by
    // itself; compare exact IDs for ordinary and expanded rows.
    final isSummary = DrumKit.summaries.containsKey(source);
    if (source == target ||
        (isSummary && sourceGroup == DrumKit.rowGroupId(target))) {
      return false;
    }

    // A replacement may not create a duplicate row/instrument already used by
    // the kit, the current arrangement, or a saved variation.
    if (state.visibleInstrumentIds.any(
          (id) => DrumKit.rowGroupId(id) == DrumKit.rowGroupId(target),
        ) &&
        DrumKit.rowGroupId(target) != sourceGroup) {
      return false;
    }
    if (state.pattern.kitInstrumentIds.contains(target) ||
        state.pattern.measures.any(
          (bar) => bar.notes.any((note) => note.instrumentId == target),
        ) ||
        state.pattern.variations.any(
          (variation) => variation.notesByMeasureId.values.any(
            (notes) => notes.any((note) => note.instrumentId == target),
          ),
        )) {
      return false;
    }
    return true;
  }

  void replaceInstrument(String source, String target) {
    if (!canReplaceInstrument(source, target)) return;
    final instrument = DrumKit.requireById(target);
    final bool replaceSourceGroup = DrumKit.summaries.containsKey(source);
    final sourceGroup = DrumKit.rowGroupId(source);
    final targetGroup = DrumKit.rowGroupId(target);
    bool isSourceId(String id) => replaceSourceGroup
        ? DrumKit.rowGroupId(id) == sourceGroup
        : id == source;

    List<DrumNote> replaceNotes(List<DrumNote> notes) {
      final occupiedTargetPositions = <MusicalPosition>[
        for (final note in notes)
          if (note.instrumentId == target && !isSourceId(note.instrumentId))
            note.musicalPosition,
      ];
      final result = <DrumNote>[];
      for (final note in notes) {
        if (!isSourceId(note.instrumentId)) {
          result.add(note);
          continue;
        }
        final position = note.musicalPosition;
        if (occupiedTargetPositions.any(
          (existing) => existing.compareTo(position) == 0,
        )) {
          continue;
        }
        occupiedTargetPositions.add(position);
        final technique = instrument.supportsTechnique(note.technique)
            ? note.technique
            : instrument.defaultTechnique;
        result.add(
          note.copyWith(
            instrumentId: target,
            technique: technique,
            articulation:
                instrument.supportedArticulations.contains(note.articulation)
                ? note.articulation
                : NoteArticulation.normal,
          ),
        );
      }
      return result;
    }

    final bars = [
      for (final bar in state.pattern.measures)
        bar.copyWith(notes: replaceNotes(bar.notes)),
    ];
    final sourceKitIndex = state.pattern.kitInstrumentIds.indexWhere(
      isSourceId,
    );
    final List<String> kitInstrumentIds = <String>[
      ...state.pattern.kitInstrumentIds.where((id) => !isSourceId(id)),
    ];
    if (!kitInstrumentIds.contains(target)) {
      kitInstrumentIds.insert(
        sourceKitIndex < 0
            ? kitInstrumentIds.length
            : sourceKitIndex.clamp(0, kitInstrumentIds.length),
        target,
      );
    }
    final List<PatternVariation> variations = <PatternVariation>[
      for (final PatternVariation variation in state.pattern.variations)
        variation.copyWith(
          notesByMeasureId: <String, List<DrumNote>>{
            for (final MapEntry<String, List<DrumNote>> entry
                in variation.notesByMeasureId.entries)
              entry.key: replaceNotes(entry.value),
          },
        ),
    ];
    final nextGroups = DrumKit.families([
      ...kitInstrumentIds,
      for (final bar in bars)
        for (final note in bar.notes) note.instrumentId,
      for (final variation in variations)
        for (final notes in variation.notesByMeasureId.values)
          for (final note in notes) note.instrumentId,
    ]).map(DrumKit.rowGroupId).toSet();
    String visibleIdForGroup(String group) =>
        group == 'toms' ? 'high-tom' : group;
    final visibleInstrumentIds = <String>[];
    for (final id in state.visibleInstrumentIds) {
      final oldGroup = DrumKit.rowGroupId(id);
      final nextGroup = replaceSourceGroup && oldGroup == sourceGroup
          ? targetGroup
          : oldGroup;
      final visibleId = visibleIdForGroup(nextGroup);
      if (nextGroups.contains(nextGroup) &&
          !visibleInstrumentIds.contains(visibleId)) {
        visibleInstrumentIds.add(visibleId);
      }
    }
    final targetVisibleId = visibleIdForGroup(targetGroup);
    if (nextGroups.contains(targetGroup) &&
        !visibleInstrumentIds.contains(targetVisibleId)) {
      visibleInstrumentIds.add(targetVisibleId);
    }
    _commit(
      state.pattern.copyWith(
        measures: bars,
        kitInstrumentIds: kitInstrumentIds,
        variations: variations,
        modifiedAt: _now,
      ),
      selectedMeasureId: state.selectedMeasureId,
      selection: state.selection,
      visibleInstrumentIds: visibleInstrumentIds,
    );
  }

  /// Replaces one instrument's hits with every [gridSteps]th grid position.
  /// Hits already on target steps keep their musical properties; off-pattern
  /// hits are removed. When [measureId] is omitted, all measures are updated.
  /// The whole replacement is one undo step.
  void fillInstrumentPattern(
    String instrumentId, {
    required int gridSteps,
    String? measureId,
  }) {
    if (gridSteps < 1 || !state.visibleInstrumentIds.contains(instrumentId)) {
      return;
    }
    final targetInstrumentId = DrumKit.instrumentIdForRow(instrumentId);
    var changed = false;
    final List<Measure> measures = <Measure>[];
    for (final Measure measure in state.pattern.measures) {
      if (measureId != null && measure.id != measureId) {
        measures.add(measure);
        continue;
      }
      final List<int> allGridTicks = TupletGrid.points(
        measure,
        targetInstrumentId,
        state.visibleInstrumentIds,
        state.grid,
      ).map((position) => position.approximateTicks.round()).toList();
      final List<int> targetGridTicks = <int>[
        for (var index = 0; index < allGridTicks.length; index += gridSteps)
          allGridTicks[index],
      ];
      final Set<int> targetTicks = targetGridTicks.toSet();
      final List<DrumNote> notes = <DrumNote>[
        for (final DrumNote note in measure.notes)
          if (!state.rowContains(instrumentId, note) ||
              targetTicks.contains(note.tick))
            note,
      ];
      var measureChanged = notes.length != measure.notes.length;
      changed |= measureChanged;
      final Set<int> existingTicks = <int>{
        for (final DrumNote note in notes)
          if (state.rowContains(instrumentId, note)) note.tick,
      };
      for (final tick in targetGridTicks) {
        if (!existingTicks.add(tick)) continue;
        notes.add(
          DrumNote(
            id: IdFactory.next('note'),
            instrumentId: targetInstrumentId,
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

  void setPlaybackFilter(PlaybackFilter filter) {
    if (filter == state.playbackFilter) return;
    var next = state.copyWith(playbackFilter: filter);
    if (next.selectionRange != null &&
        next.selectedNotes.isNotEmpty &&
        _isLoopSelectionOrigin(next.selectionOrigin) &&
        next.selectionOrigin != SelectionOrigin.scoreTime) {
      final span = selectedNoteSpan(next, next.selectedNotes);
      next = span == null
          ? next.copyWith(clearLoopRange: true)
          : next.copyWith(
              loopRange: _loopForNoteRange(
                next,
                next.selectionRange!,
                span.loop,
              ),
            );
    }
    state = next;
  }

  void setVoicing(StaffVoicing voicing) {
    if (voicing == state.voicing) return;
    final next = state.copyWith(voicing: voicing);
    final range = next.selectionRange;
    if (next.loopRange != null &&
        range != null &&
        next.selectionOrigin != SelectionOrigin.scoreTime) {
      final span = selectedNoteSpan(next, next.selectedNotes);
      if (span != null) {
        state = next.copyWith(
          loopRange: _loopForNoteRange(next, range, span.loop),
        );
        return;
      }
    }
    state = next;
  }

  TupletHint? _notationGroupFor(Measure bar, DrumNote note) => bar
      .notation
      .tuplets
      .where((g) => g.contains(note.musicalPosition) && g.includes(note))
      .firstOrNull;

  MusicalPosition _writtenDuration(Measure bar, DrumNote note, int ticks) {
    final group = _notationGroupFor(bar, note);
    return group == null
        ? MusicalPosition.fromTicks(ticks)
        : MusicalPosition.fromTicks(ticks * group.normalCount)
              .dividedBy(group.actualCount);
  }

  int get selectedWrittenDuration {
    final refs = _selectedNoteRefs();
    if (refs.isEmpty) return state.placementDurationTicks;
    final ref = refs.first;
    final bar = state.pattern.measureById(ref.measureId)!;
    final note = bar.noteById(ref.noteId)!;
    final group = _notationGroupFor(bar, note);
    final MusicalPosition? engravedEnd = StaffRhythm.engravedNoteEndPositions(
      bar,
      state.voicing,
    )[note.id];
    if (engravedEnd == null) return state.placementDurationTicks;
    final MusicalPosition performedDuration =
        engravedEnd - note.musicalPosition;
    final MusicalPosition value = group == null
        ? performedDuration
        : (performedDuration * group.actualCount).dividedBy(group.normalCount);
    return value.isWholeTick && NoteDuration.isSupported(value.wholeTicks)
        ? value.wholeTicks
        : state.placementDurationTicks;
  }

  void setPlacementDuration(int ticks) {
    if (!NoteDuration.isSupported(ticks)) return;
    final Set<NoteSelection> selections = _selectedNoteRefs();
    if (selections.isEmpty) {
      state = state.copyWith(
        placementDurationTicks: ticks,
        placementDurationRevision: state.placementDurationRevision + 1,
      );
      return;
    }
    if (!canSetPlacementDuration(ticks)) return;

    final Map<String, Set<String>> selectedByMeasure = <String, Set<String>>{};
    for (final NoteSelection selection in selections) {
      selectedByMeasure
          .putIfAbsent(selection.measureId, () => <String>{})
          .add(selection.noteId);
    }
    final List<Measure> measures = <Measure>[];
    var changed = false;
    for (final Measure measure in state.pattern.measures) {
      final Set<String>? selectedIds = selectedByMeasure[measure.id];
      if (selectedIds == null) {
        measures.add(measure);
        continue;
      }
      final List<DrumNote> notes = <DrumNote>[];
      for (final DrumNote note in measure.notes) {
        if (!selectedIds.contains(note.id)) {
          notes.add(note);
          continue;
        }
        final duration = _writtenDuration(measure, note, ticks);
        final DrumNote resized = note.copyWith(
          durationTicks: duration.approximateTicks.round(),
          exactDuration: duration,
          durationIsExplicit: true,
          roll: note.roll?.forWrittenDuration(ticks),
        );
        changed |=
            resized.durationTicks != note.durationTicks ||
            resized.musicalDuration != note.musicalDuration ||
            !note.durationIsExplicit;
        notes.add(resized);
      }
      final resized = measure.copyWith(notes: notes);
      if (_needsAutomaticTie(resized, selectedIds)) return;
      measures.add(resized);
    }
    if (changed) {
      _commit(
        state.pattern.copyWith(measures: measures, modifiedAt: _now),
        selectedMeasureId: state.selectedMeasureId,
        selection: state.selection,
        selectedNotes: state.selectedNotes,
      );
    }
    state = state.copyWith(
      placementDurationTicks: ticks,
      placementDurationRevision: state.placementDurationRevision + 1,
    );
  }

  void togglePlacementDot() {
    final int current = selectedWrittenDuration;
    final int target = NoteDuration.toggleDot(current);
    if (!NoteDuration.isSupported(target)) return;
    final Set<NoteSelection> selections = _selectedNoteRefs();
    if (selections.isEmpty || target < current) {
      setPlacementDuration(target);
      return;
    }
    if (canSetPlacementDuration(target)) {
      setPlacementDuration(target);
      return;
    }
    _applyDottedDurationWithRipple(target);
  }

  bool canTogglePlacementDot() {
    final int current = selectedWrittenDuration;
    final int target = NoteDuration.toggleDot(current);
    if (!NoteDuration.isSupported(target)) return false;
    if (_selectedNoteRefs().isEmpty || target < current) {
      return canSetPlacementDuration(target);
    }
    return canSetPlacementDuration(target) ||
        _canApplyDottedDurationWithRipple(target);
  }

  bool _canApplyDottedDurationWithRipple(int durationTicks) =>
      _dottedRippleMeasures(durationTicks) != null;

  Map<String, Measure>? _dottedRippleMeasures(int durationTicks) {
    final Set<NoteSelection> selections = _selectedNoteRefs();
    if (selections.isEmpty || !NoteDuration.isDotted(durationTicks)) {
      return null;
    }
    final Map<String, Set<String>> selectedByMeasure = <String, Set<String>>{};
    for (final NoteSelection selection in selections) {
      selectedByMeasure
          .putIfAbsent(selection.measureId, () => <String>{})
          .add(selection.noteId);
    }
    final Map<String, Measure> result = <String, Measure>{};
    for (final Measure measure in state.pattern.measures) {
      final Set<String>? selectedIds = selectedByMeasure[measure.id];
      if (selectedIds == null) continue;
      final Map<String, DrumNote> selectedNotes = <String, DrumNote>{
        for (final DrumNote note in measure.notes)
          if (selectedIds.contains(note.id)) note.id: note,
      };
      if (selectedNotes.length != selectedIds.length) return null;
      final Map<String, MusicalPosition> ends =
          StaffRhythm.engravedNoteEndPositions(measure, state.voicing);
      final Map<int, MusicalPosition> shiftsByOnset = <int, MusicalPosition>{};
      for (final DrumNote note in selectedNotes.values) {
        final MusicalPosition? oldEnd = ends[note.id];
        if (oldEnd == null) return null;
        final MusicalPosition nextDuration = _writtenDuration(
          measure,
          note,
          durationTicks,
        );
        final MusicalPosition delta =
            nextDuration - (oldEnd - note.musicalPosition);
        if (delta.compareTo(MusicalPosition.fromTicks(0)) <= 0) continue;
        final int onset = note.musicalPosition.approximateTicks.round();
        final MusicalPosition previous =
            shiftsByOnset[onset] ?? MusicalPosition.fromTicks(0);
        if (delta.compareTo(previous) > 0) shiftsByOnset[onset] = delta;
      }
      if (shiftsByOnset.isEmpty) return null;
      final int earliestOnset = shiftsByOnset.keys.reduce(math.min);
      if (measure.notation.tuplets.any(
        (TupletHint group) =>
            group.start.approximateTicks >= earliestOnset &&
            group.end.approximateTicks > earliestOnset,
      )) {
        // Keep saved rhythmic groups intact; their own member spacing is not
        // expanded as a side effect of dotting an earlier note.
        return null;
      }
      MusicalPosition shiftBefore(MusicalPosition position) {
        var shift = MusicalPosition.fromTicks(0);
        for (final MapEntry<int, MusicalPosition> entry
            in shiftsByOnset.entries) {
          if (entry.key < position.approximateTicks) shift += entry.value;
        }
        return shift;
      }

      final List<DrumNote> nextNotes = <DrumNote>[];
      for (final DrumNote note in measure.notes) {
        final bool selected = selectedIds.contains(note.id);
        final MusicalPosition shift = shiftBefore(note.musicalPosition);
        final MusicalPosition nextPosition = note.musicalPosition + shift;
        final MusicalPosition nextDuration = selected
            ? _writtenDuration(measure, note, durationTicks)
            : note.musicalDuration;
        if (nextPosition.compareTo(MusicalPosition.fromTicks(0)) < 0 ||
            (nextPosition + nextDuration).compareTo(
                  MusicalPosition.fromTicks(measure.lengthTicks),
                ) >
                0) {
          return null;
        }
        nextNotes.add(
          note.copyWith(
            tick: nextPosition.approximateTicks.round(),
            exactPosition: nextPosition,
            durationTicks: nextDuration.approximateTicks.round(),
            exactDuration: nextDuration,
            durationIsExplicit: selected ? true : note.durationIsExplicit,
          ),
        );
      }
      final List<StaffRest> nextRests = <StaffRest>[];
      for (final StaffRest rest in measure.rests) {
        final MusicalPosition shift = shiftBefore(
          MusicalPosition.fromTicks(rest.tick),
        );
        if (!shift.isWholeTick) return null;
        final int nextTick = rest.tick + shift.wholeTicks;
        if (nextTick < 0 ||
            nextTick + rest.durationTicks > measure.lengthTicks) {
          return null;
        }
        nextRests.add(
          StaffRest(
            id: rest.id,
            instrumentId: rest.instrumentId,
            tick: nextTick,
            durationTicks: rest.durationTicks,
          ),
        );
      }
      bool sameVoice(String first, String second) =>
          state.voicing.voiceOf(DrumKit.requireById(first)) ==
          state.voicing.voiceOf(DrumKit.requireById(second));
      for (var i = 0; i < nextNotes.length; i++) {
        final DrumNote first = nextNotes[i];
        for (final DrumNote second in nextNotes.skip(i + 1)) {
          if (first.musicalPosition == second.musicalPosition ||
              !sameVoice(first.instrumentId, second.instrumentId)) {
            continue;
          }
          if (first.musicalPosition.compareTo(second.musicalEnd) < 0 &&
              second.musicalPosition.compareTo(first.musicalEnd) < 0) {
            return null;
          }
        }
        for (final StaffRest rest in nextRests) {
          if (!sameVoice(first.instrumentId, rest.instrumentId)) continue;
          final MusicalPosition restStart = MusicalPosition.fromTicks(
            rest.tick,
          );
          final MusicalPosition restEnd = MusicalPosition.fromTicks(
            rest.tick + rest.durationTicks,
          );
          if (first.musicalPosition.compareTo(restEnd) < 0 &&
              restStart.compareTo(first.musicalEnd) < 0) {
            return null;
          }
        }
      }
      final resized = measure.copyWith(notes: nextNotes, rests: nextRests);
      if (_needsAutomaticTie(resized, selectedIds)) return null;
      result[measure.id] = resized;
    }
    return result.length == selectedByMeasure.length ? result : null;
  }

  bool _needsAutomaticTie(Measure measure, Set<String> selectedIds) =>
      StaffVoicing.values.any(
        (mode) => StaffRhythm.plan(measure, mode).voices.any(
          (voice) => voice.tokens.any(
            (token) =>
                token.tieToNext && token.sourceIds.any(selectedIds.contains),
          ),
        ),
      );

  void _applyDottedDurationWithRipple(int durationTicks) {
    final Map<String, Measure>? updated = _dottedRippleMeasures(durationTicks);
    if (updated == null) return;
    final List<Measure> measures = <Measure>[
      for (final Measure measure in state.pattern.measures)
        updated[measure.id] ?? measure,
    ];
    _commit(
      state.pattern.copyWith(measures: measures, modifiedAt: _now),
      selectedMeasureId: state.selectedMeasureId,
      selection: state.selection,
      selectedNotes: state.selectedNotes,
    );
    state = state.copyWith(
      placementDurationTicks: durationTicks,
      placementDurationRevision: state.placementDurationRevision + 1,
    );
  }

  /// Return selected hits to inferred spelling, preserving stored event gates
  /// and all source data. Rolls retain their explicit rhythmic duration.
  void useAutomaticNoteDurations({bool entireProject = false}) {
    final selections = entireProject
        ? {
            for (final m in state.pattern.measures)
              for (final n in m.notes)
                NoteSelection(measureId: m.id, noteId: n.id),
          }
        : _selectedNoteRefs();
    if (selections.isEmpty) return;
    var changed = false;
    final measures = <Measure>[];
    for (final measure in state.pattern.measures) {
      var measureChanged = false;
      final notes = <DrumNote>[];
      for (final note in measure.notes) {
        if (note.durationIsExplicit &&
            note.roll == null &&
            selections.contains(
              NoteSelection(measureId: measure.id, noteId: note.id),
            )) {
          changed = measureChanged = true;
          notes.add(note.copyWith(durationIsExplicit: false));
        } else {
          notes.add(note);
        }
      }
      measures.add(measureChanged ? measure.copyWith(notes: notes) : measure);
    }
    if (!changed) return;
    _commit(
      state.pattern.copyWith(measures: measures, modifiedAt: _now),
      selectedMeasureId: state.selectedMeasureId,
      selection: state.selection,
      selectedNotes: state.selectedNotes,
    );
  }

  /// Whether every selected note can take this written duration without
  /// crossing a barline or colliding with another attack in the same voice.
  bool canSetPlacementDuration(int ticks) {
    if (!NoteDuration.isSupported(ticks)) {
      return false;
    }
    final Set<NoteSelection> selections = _selectedNoteRefs();
    if (selections.isEmpty) return true;
    final Map<String, Set<String>> selectedByMeasure = <String, Set<String>>{};
    for (final NoteSelection selection in selections) {
      selectedByMeasure
          .putIfAbsent(selection.measureId, () => <String>{})
          .add(selection.noteId);
    }
    var foundSelection = 0;
    for (final Measure measure in state.pattern.measures) {
      final Set<String>? selectedIds = selectedByMeasure[measure.id];
      if (selectedIds == null) continue;
      for (final DrumNote note in measure.notes) {
        if (!selectedIds.contains(note.id)) continue;
        foundSelection++;
        final MusicalPosition start = note.musicalPosition;
        final MusicalPosition end =
            start + _writtenDuration(measure, note, ticks);
        final localGroup = _notationGroupFor(measure, note);
        if (localGroup != null && end.compareTo(localGroup.end) > 0) {
          return false;
        }
        if (end.compareTo(MusicalPosition.fromTicks(measure.lengthTicks)) > 0) {
          return false;
        }
        final int voice = state.voicing.voiceOf(
          DrumKit.requireById(note.instrumentId),
        );
        for (final DrumNote other in measure.notes) {
          if ((localGroup != null && other.instrumentId != note.instrumentId) ||
              other.id == note.id ||
              state.voicing.voiceOf(DrumKit.requireById(other.instrumentId)) !=
                  voice ||
              other.musicalPosition == start) {
            continue;
          }
          final MusicalPosition otherEnd = selectedIds.contains(other.id)
              ? other.musicalPosition + _writtenDuration(measure, other, ticks)
              : other.musicalEnd;
          if (start.compareTo(otherEnd) < 0 &&
              other.musicalPosition.compareTo(end) < 0 &&
              other.musicalPosition.compareTo(otherEnd) < 0) {
            return false;
          }
        }
      }
    }
    return foundSelection == selections.length;
  }

  /// R only arms input; converting selected hits is a separate explicit action.
  void toggleRestInput() {
    state = state.copyWith(placementIsRest: !state.placementIsRest);
  }

  void toggleRest() {
    setPlacementRest(_selectedNoteRefs().isNotEmpty || !state.placementIsRest);
  }

  void setPlacementRest(bool enabled) {
    if (enabled) _convertSelectedNotesToRests();
    state = state.copyWith(placementIsRest: enabled);
  }

  void _convertSelectedNotesToRests() {
    final Set<NoteSelection> selections = _selectedNoteRefs();
    if (selections.isEmpty) return;
    for (final NoteSelection selection in selections) {
      final Measure? measure = state.pattern.measureById(selection.measureId);
      final DrumNote? note = measure?.noteById(selection.noteId);
      if (measure == null || note == null) return;
      final MusicalPosition? engravedEnd = StaffRhythm.engravedNoteEndPositions(
        measure,
        state.voicing,
      )[note.id];
      if (!note.musicalPosition.isWholeTick ||
          engravedEnd == null ||
          !engravedEnd.isWholeTick) {
        // StaffRest is backed by integer ticks. Leave the entire selection
        // untouched rather than quantizing an in-between tuplet position.
        return;
      }
    }
    final List<Measure> measures = <Measure>[];
    var converted = 0;
    for (final Measure sourceMeasure in state.pattern.measures) {
      var measure = sourceMeasure;
      final Set<String> selectedIds = <String>{
        for (final NoteSelection selection in selections)
          if (selection.measureId == measure.id) selection.noteId,
      };
      var selectedNotes = measure.notes
          .where((DrumNote note) => selectedIds.contains(note.id))
          .toList(growable: false);
      if (selectedNotes.isEmpty) {
        measures.add(measure);
        continue;
      }
      converted += selectedNotes.length;
      final Map<String, MusicalPosition> engravedEnds =
          StaffRhythm.engravedNoteEndPositions(measure, state.voicing);
      final List<StaffRest> rests = List<StaffRest>.of(measure.rests);
      for (final DrumNote note in selectedNotes) {
        final start = note.musicalPosition.wholeTicks;
        final end = engravedEnds[note.id]!.wholeTicks;
        if (end <= start) continue;
        final blocked = <_TickRange>[
          for (final other in measure.notes)
            if (!selectedIds.contains(other.id) &&
                other.instrumentId == note.instrumentId)
              (
                start: other.musicalPosition.approximateTicks.floor().clamp(
                  0,
                  measure.lengthTicks,
                ),
                end: other.musicalEnd.approximateTicks.ceil().clamp(
                  0,
                  measure.lengthTicks,
                ),
              ),
          for (final rest in rests)
            if (rest.instrumentId == note.instrumentId)
              (start: rest.tick, end: rest.tick + rest.durationTicks),
        ];
        // Keep each selected value and instrument. The engraving plan merges
        // identical chord rests visually, without merging successive values.
        for (final span in _subtractTickRanges([
          (start: start, end: end),
        ], _mergeTickRanges(blocked))) {
          rests.add(
            StaffRest(
              id: IdFactory.next('rest'),
              instrumentId: note.instrumentId,
              tick: span.start,
              durationTicks: span.end - span.start,
            ),
          );
        }
      }
      measures.add(
        measure.copyWith(
          notes: measure.notes
              .where((DrumNote note) => !selectedIds.contains(note.id))
              .toList(growable: false),
          rests: rests,
        ),
      );
    }
    if (converted == 0) return;
    _commit(
      state.pattern.copyWith(measures: measures, modifiedAt: _now),
      selectedMeasureId: state.selectedMeasureId,
      clearSelection: true,
    );
  }

  /// Writes a silent rest in the current staff voice. It never replaces a hit;
  /// overlaps are rejected so a rest cannot silently erase audible material.
  bool addScoreRest({
    required String measureId,
    required DrumInstrument voiceAnchor,
    required int tick,
    required int durationTicks,
    int staffOffset = 0,
  }) {
    final Measure? measure = state.pattern.measureById(measureId);
    if (measure == null || durationTicks <= 0) return false;
    final p = TupletGrid.snap(
      measure,
      voiceAnchor.id,
      MusicalPosition.fromTicks(tick),
      state.grid,
    );
    final group = TupletGrid.groupAt(measure, voiceAnchor.id, p);
    late final int start;
    late final int duration;
    if (group != null) {
      final end =
          p +
          MusicalPosition.fromTicks(durationTicks * group.normalCount)
              .dividedBy(group.actualCount);
      final MusicalPosition performedDuration = end - p;
      if (end.compareTo(group.end) > 0 ||
          !p.isWholeTick ||
          !performedDuration.isWholeTick) {
        return false;
      }
      start = p.wholeTicks;
      duration = performedDuration.wholeTicks;
    } else {
      final int snapped =
          ((tick + durationTicks ~/ 2) ~/ durationTicks) * durationTicks;
      start = snapped.clamp(0, measure.lengthTicks - 1);
      duration = durationTicks;
    }
    if (duration <= 0 || start < 0 || start + duration > measure.lengthTicks) {
      return false;
    }
    final int voice = state.voicing.voiceOf(voiceAnchor);
    final bool occupiedByHit = measure.notes.any((DrumNote note) {
      if (state.voicing.voiceOf(DrumKit.requireById(note.instrumentId)) !=
          voice) {
        return false;
      }
      final double hitStart = note.musicalPosition.approximateTicks;
      final double hitEnd = note.musicalEnd.approximateTicks;
      return hitStart < start + duration && hitEnd > start;
    });
    if (occupiedByHit) return false;
    final bool overlapsRest = measure.rests.any((StaffRest rest) {
      if (state.voicing.voiceOf(DrumKit.requireById(rest.instrumentId)) !=
          voice) {
        return false;
      }
      return rest.tick < start + duration &&
          rest.tick + rest.durationTicks > start;
    });
    if (overlapsRest) return false;
    final StaffRest rest = StaffRest(
      id: IdFactory.next('rest'),
      instrumentId: voiceAnchor.id,
      tick: start,
      durationTicks: duration,
    );
    final Map<String, int> restOffsets = Map<String, int>.of(
      measure.notation.enteredRestStaffOffsets,
    );
    final String restKey = NotationSettings.enteredRestKey(
      rest.instrumentId,
      rest.tick,
      rest.durationTicks,
    );
    if (staffOffset == 0) {
      restOffsets.remove(restKey);
    } else {
      restOffsets[restKey] = staffOffset.clamp(-12, 12).toInt();
    }
    final List<Measure> measures = <Measure>[
      for (final Measure item in state.pattern.measures)
        if (item.id == measureId)
          item.copyWith(
            rests: <StaffRest>[...item.rests, rest],
            notation: item.notation.copyWith(
              enteredRestStaffOffsets: restOffsets,
            ),
          )
        else
          item,
    ];
    _commit(
      state.pattern.copyWith(measures: measures, modifiedAt: _now),
      selectedMeasureId: measureId,
      clearSelection: true,
    );
    return true;
  }

  bool removeScoreRestAt({
    required String measureId,
    required DrumInstrument voiceAnchor,
    required int tick,
    required int durationTicks,
  }) {
    final Measure? measure = state.pattern.measureById(measureId);
    if (measure == null || measure.rests.isEmpty || durationTicks <= 0) {
      return false;
    }
    final int voice = state.voicing.voiceOf(voiceAnchor);
    final targets = measure.rests
        .where(
          (rest) =>
              rest.tick == tick &&
              rest.durationTicks == durationTicks &&
              state.voicing.voiceOf(DrumKit.requireById(rest.instrumentId)) ==
                  voice,
        )
        .map((rest) => rest.id)
        .toSet();
    if (targets.isEmpty) return false;
    final Map<String, int> restOffsets = Map<String, int>.of(
      measure.notation.enteredRestStaffOffsets,
    );
    for (final StaffRest rest in measure.rests.where(
      (rest) => targets.contains(rest.id),
    )) {
      restOffsets.remove(
        NotationSettings.enteredRestKey(
          rest.instrumentId,
          rest.tick,
          rest.durationTicks,
        ),
      );
    }
    final List<Measure> measures = <Measure>[
      for (final Measure item in state.pattern.measures)
        if (item.id == measureId)
          item.copyWith(
            rests: item.rests
                .where((StaffRest rest) => !targets.contains(rest.id))
                .toList(growable: false),
            notation: item.notation.copyWith(
              enteredRestStaffOffsets: restOffsets,
            ),
          )
        else
          item,
    ];
    _commit(
      state.pattern.copyWith(measures: measures, modifiedAt: _now),
      selectedMeasureId: measureId,
      clearSelection: true,
    );
    return true;
  }

  bool suppressAutomaticScoreRest({
    required String measureId,
    required String suppressionKey,
  }) => removeScoreRestTargets(
    automaticKeysByMeasure: <String, Set<String>>{
      measureId: <String>{suppressionKey},
    },
  );

  /// Removes a mixed set of entered and generated rests as one undoable edit.
  /// Generated rests are suppressed by their profile-scoped notation keys.
  bool removeScoreRestTargets({
    Map<String, Set<String>> enteredRestIdsByMeasure = const {},
    Map<String, Set<String>> automaticKeysByMeasure = const {},
  }) {
    final List<Measure> measures = <Measure>[];
    var changed = false;
    String? selectedMeasureId;
    for (final Measure measure in state.pattern.measures) {
      final Set<String> restIds =
          enteredRestIdsByMeasure[measure.id] ?? const <String>{};
      final Set<String> requestedAutoKeys =
          automaticKeysByMeasure[measure.id] ?? const <String>{};
      final List<StaffRest> removedRests = measure.rests
          .where((StaffRest rest) => restIds.contains(rest.id))
          .toList(growable: false);
      final Set<String> validRemovedIds = removedRests
          .map((StaffRest rest) => rest.id)
          .toSet();
      final Set<String> autoKeys = measure.notes.isEmpty
          ? <String>{}
          : requestedAutoKeys.difference(
              measure.notation.suppressedAutoRestKeys.toSet(),
            );
      if (removedRests.isEmpty && autoKeys.isEmpty) {
        measures.add(measure);
        continue;
      }
      changed = true;
      selectedMeasureId ??= measure.id;
      final Map<String, int> offsets = Map<String, int>.of(
        measure.notation.enteredRestStaffOffsets,
      );
      for (final StaffRest rest in removedRests) {
        offsets.remove(
          NotationSettings.enteredRestKey(
            rest.instrumentId,
            rest.tick,
            rest.durationTicks,
          ),
        );
      }
      measures.add(
        measure.copyWith(
          rests: measure.rests
              .where((StaffRest rest) => !validRemovedIds.contains(rest.id))
              .toList(growable: false),
          notation: measure.notation.copyWith(
            enteredRestStaffOffsets: offsets,
            suppressedAutoRestKeys: <String>[
              ...measure.notation.suppressedAutoRestKeys,
              ...autoKeys,
            ],
          ),
        ),
      );
    }
    if (!changed) return false;
    _commit(
      state.pattern.copyWith(measures: measures, modifiedAt: _now),
      selectedMeasureId: selectedMeasureId ?? state.selectedMeasureId,
      clearSelection: true,
    );
    return true;
  }

  /// Applies a linear dynamic contour to selected hits only. The saved hit
  /// velocities are the playback source of truth, so the change is undoable
  /// and survives project save/export without a separate playback overlay.
  void applySelectedDynamicContour({required bool crescendo}) {
    final Set<NoteSelection> selections = _selectedNoteRefs();
    if (selections.isEmpty) return;
    final DynamicMark requestedMark = crescendo
        ? DynamicMark.crescendo
        : DynamicMark.diminuendo;
    final DynamicMark oppositeMark = crescendo
        ? DynamicMark.diminuendo
        : DynamicMark.crescendo;
    final List<({String measureId, DrumNote note})> selected =
        <({String measureId, DrumNote note})>[];
    for (final NoteSelection selection in selections) {
      final Measure? measure = state.pattern.measureById(selection.measureId);
      final DrumNote? note = measure?.noteById(selection.noteId);
      if (measure == null || note == null) continue;
      selected.add((measureId: measure.id, note: note));
    }

    // The same contour button removes the entire contour touched by the
    // selection, even when only one member of that contour is selected.
    final Set<String> matchingGroups = _dynamicGroupKeys(
      selected,
      requestedMark,
    );
    if (matchingGroups.isNotEmpty) {
      final DrumPattern cleared = _clearDynamicGroups(
        state.pattern,
        matchingGroups,
        requestedMark,
      );
      _commit(
        cleared.copyWith(modifiedAt: _now),
        selectedMeasureId: state.selectedMeasureId,
        selection: state.selection,
        selectedNotes: selections,
      );
      return;
    }

    // Switching the direction replaces any opposite contour touched by the
    // selection as one undoable operation.
    final Set<String> oppositeGroups = _dynamicGroupKeys(
      selected,
      oppositeMark,
    );
    if (oppositeGroups.isNotEmpty) {
      _commit(
        _changeDynamicGroupDirection(
          state.pattern,
          oppositeGroups,
          from: oppositeMark,
          to: requestedMark,
        ).copyWith(modifiedAt: _now),
        selectedMeasureId: state.selectedMeasureId,
        selection: state.selection,
        selectedNotes: selections,
      );
      return;
    }
    final DrumPattern basePattern = state.pattern;
    final Map<String, Set<String>> selectedByMeasure = <String, Set<String>>{};
    final List<({String measureId, DrumNote note, int absoluteTick})> ordered =
        <({String measureId, DrumNote note, int absoluteTick})>[];
    for (final ({String measureId, DrumNote note}) item in selected) {
      final DrumNote note =
          basePattern.measureById(item.measureId)?.noteById(item.note.id) ??
          item.note;
      selectedByMeasure
          .putIfAbsent(item.measureId, () => <String>{})
          .add(note.id);
      ordered.add((
        measureId: item.measureId,
        note: note,
        absoluteTick: _absoluteTickFor(item.measureId, note.tick),
      ));
    }
    ordered.sort((a, b) => a.absoluteTick.compareTo(b.absoluteTick));
    if (ordered.length < 2) return;
    final int firstTick = ordered.first.absoluteTick;
    final int lastTick = ordered.last.absoluteTick;
    // A contour needs at least two distinct onsets. Chord members at the same
    // position share one dynamic value instead of being treated as successive
    // points in the ramp.
    if (lastTick == firstTick) return;
    final String groupId = IdFactory.next('dynamic');
    final Map<NoteSelection, int> targetVelocities = <NoteSelection, int>{
      for (final item in ordered)
        NoteSelection(
          measureId: item.measureId,
          noteId: item.note.id,
        ): _contourVelocity(
          item: item,
          firstTick: firstTick,
          lastTick: lastTick,
          crescendo: crescendo,
        ),
    };
    final DrumPattern next = basePattern.copyWith(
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
                    note.copyWith(
                      dynamicMark: requestedMark,
                      dynamicGroupId: groupId,
                      dynamicBaseVelocity: note.velocity,
                      velocity:
                          targetVelocities[NoteSelection(
                            measureId: measure.id,
                            noteId: note.id,
                          )]!,
                    ),
              ],
            ),
      ],
      modifiedAt: _now,
    );
    if (ordered.every(
      (item) =>
          item.note.velocity ==
              _contourVelocity(
                item: item,
                firstTick: firstTick,
                lastTick: lastTick,
                crescendo: crescendo,
              ) &&
          item.note.dynamicMark == requestedMark,
    )) {
      return;
    }
    _commit(
      next,
      selectedMeasureId: state.selectedMeasureId,
      selection: state.selection,
      selectedNotes: selections,
    );
  }

  Set<String> _dynamicGroupKeys(
    Iterable<({String measureId, DrumNote note})> notes,
    DynamicMark mark,
  ) => <String>{
    for (final ({String measureId, DrumNote note}) item in notes)
      if (item.note.dynamicMark == mark)
        item.note.dynamicGroupId == null
            ? 'legacy:${item.measureId}:${mark.name}'
            : 'group:${item.note.dynamicGroupId}',
  };

  DrumPattern _clearDynamicGroups(
    DrumPattern source,
    Set<String> groups,
    DynamicMark mark,
  ) => source.copyWith(
    measures: <Measure>[
      for (final Measure measure in source.measures)
        measure.copyWith(
          notes: <DrumNote>[
            for (final DrumNote note in measure.notes)
              if (note.dynamicMark != mark ||
                  !groups.contains(
                    note.dynamicGroupId == null
                        ? 'legacy:${measure.id}:${mark.name}'
                        : 'group:${note.dynamicGroupId}',
                  ))
                note
              else
                note.copyWith(
                  velocity:
                      note.articulation != NoteArticulation.normal &&
                          note.articulationBaseArticulation != null
                      ? note.articulation.defaultVelocity
                      : note.dynamicBaseVelocity ??
                            note.articulationBaseVelocity ??
                            note.articulation.defaultVelocity,
                  clearDynamicContour: true,
                ),
          ],
        ),
    ],
  );

  DrumPattern _changeDynamicGroupDirection(
    DrumPattern source,
    Set<String> groups, {
    required DynamicMark from,
    required DynamicMark to,
  }) {
    final Map<String, List<({String measureId, DrumNote note})>> members =
        <String, List<({String measureId, DrumNote note})>>{};
    for (final Measure measure in source.measures) {
      for (final DrumNote note in measure.notes) {
        if (note.dynamicMark != from) continue;
        final String key = note.dynamicGroupId == null
            ? 'legacy:${measure.id}:${from.name}'
            : 'group:${note.dynamicGroupId}';
        if (groups.contains(key)) {
          members
              .putIfAbsent(key, () => <({String measureId, DrumNote note})>[])
              .add((measureId: measure.id, note: note));
        }
      }
    }
    final Map<String, int> targetVelocities = <String, int>{};
    final Map<String, String> groupIds = <String, String>{};
    for (final MapEntry<String, List<({String measureId, DrumNote note})>> entry
        in members.entries) {
      final items =
          entry.value
              .map(
                (item) => (
                  measureId: item.measureId,
                  note: item.note,
                  absoluteTick: _absoluteTickFor(
                    item.measureId,
                    item.note.tick,
                  ),
                ),
              )
              .toList()
            ..sort((a, b) => a.absoluteTick.compareTo(b.absoluteTick));
      final int firstTick = items.first.absoluteTick;
      final int lastTick = items.last.absoluteTick;
      final String newGroupId =
          entry.value.first.note.dynamicGroupId ?? IdFactory.next('dynamic');
      for (final item in items) {
        targetVelocities[item.note.id] = firstTick == lastTick
            ? item.note.velocity
            : _contourVelocity(
                item: item,
                firstTick: firstTick,
                lastTick: lastTick,
                crescendo: to == DynamicMark.crescendo,
              );
        groupIds[item.note.id] = newGroupId;
      }
    }
    return source.copyWith(
      measures: <Measure>[
        for (final Measure measure in source.measures)
          measure.copyWith(
            notes: <DrumNote>[
              for (final DrumNote note in measure.notes)
                if (!targetVelocities.containsKey(note.id))
                  note
                else
                  note.copyWith(
                    dynamicMark: to,
                    dynamicGroupId: groupIds[note.id],
                    dynamicBaseVelocity:
                        note.dynamicBaseVelocity ??
                        note.articulationBaseVelocity ??
                        note.articulation.defaultVelocity,
                    velocity: targetVelocities[note.id],
                  ),
            ],
          ),
      ],
    );
  }

  int _velocityForDynamicNote(
    DrumPattern source,
    String measureId,
    DrumNote note,
  ) {
    if (note.dynamicMark == DynamicMark.none) return note.velocity;
    final List<({String measureId, DrumNote note, int absoluteTick})> members =
        <({String measureId, DrumNote note, int absoluteTick})>[];
    for (final Measure measure in source.measures) {
      for (final DrumNote candidate in measure.notes) {
        final bool sameGroup = note.dynamicGroupId != null
            ? candidate.dynamicGroupId == note.dynamicGroupId
            : measure.id == measureId &&
                  candidate.dynamicGroupId == null &&
                  candidate.dynamicMark == note.dynamicMark;
        if (!sameGroup || candidate.dynamicMark != note.dynamicMark) continue;
        members.add((
          measureId: measure.id,
          note: candidate,
          absoluteTick: _absoluteTickFor(measure.id, candidate.tick),
        ));
      }
    }
    members.sort((a, b) => a.absoluteTick.compareTo(b.absoluteTick));
    if (members.length < 2 ||
        members.first.absoluteTick == members.last.absoluteTick) {
      return note.velocity;
    }
    return _contourVelocity(
      item: (
        measureId: measureId,
        note: note,
        absoluteTick: _absoluteTickFor(measureId, note.tick),
      ),
      firstTick: members.first.absoluteTick,
      lastTick: members.last.absoluteTick,
      crescendo: note.dynamicMark == DynamicMark.crescendo,
    );
  }

  void setSelectedVelocity(int velocity) {
    final Set<NoteSelection> selections = _selectedNoteRefs();
    if (selections.isEmpty) return;
    final Map<String, Set<String>> selectedByMeasure = <String, Set<String>>{};
    for (final NoteSelection ref in selections) {
      selectedByMeasure
          .putIfAbsent(ref.measureId, () => <String>{})
          .add(ref.noteId);
    }
    final bool changed = selections.any((ref) {
      final DrumNote? note = state.pattern
          .measureById(ref.measureId)
          ?.noteById(ref.noteId);
      return note != null && note.velocity != velocity.clamp(1, 127).toInt();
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
                  if (!selectedByMeasure[measure.id]!.contains(note.id))
                    note
                  else
                    note.copyWith(velocity: velocity.clamp(1, 127).toInt()),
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

  /// Marcato is one editorial operation: retain the conventional accent
  /// marking while assigning the strongest supported hit velocity.
  void setSelectedMarcato() {
    final Set<NoteSelection> selections = _selectedNoteRefs();
    if (selections.isEmpty) return;
    final List<({NoteSelection selection, DrumNote note})> eligible =
        <({NoteSelection selection, DrumNote note})>[];
    for (final NoteSelection selection in selections) {
      final DrumNote? note = state.pattern
          .measureById(selection.measureId)
          ?.noteById(selection.noteId);
      if (note != null &&
          DrumKit.requireById(note.instrumentId).supportsAccent) {
        eligible.add((selection: selection, note: note));
      }
    }
    if (eligible.isEmpty) return;
    final bool remove = eligible.any(
      (item) =>
          item.note.articulation == NoteArticulation.accent &&
          item.note.velocity >= 127,
    );
    final Map<String, Set<String>> byMeasure = <String, Set<String>>{};
    for (final item in eligible) {
      if (!remove ||
          (item.note.articulation == NoteArticulation.accent &&
              item.note.velocity >= 127)) {
        byMeasure
            .putIfAbsent(item.selection.measureId, () => <String>{})
            .add(item.selection.noteId);
      }
    }
    final DrumPattern next = state.pattern.copyWith(
      measures: <Measure>[
        for (final Measure measure in state.pattern.measures)
          if (!byMeasure.containsKey(measure.id))
            measure
          else
            measure.copyWith(
              notes: <DrumNote>[
                for (final DrumNote note in measure.notes)
                  if (!byMeasure[measure.id]!.contains(note.id))
                    note
                  else if (remove)
                    note.copyWith(
                      articulation:
                          note.articulationBaseArticulation ??
                          NoteArticulation.normal,
                      velocity: note.dynamicMark == DynamicMark.none
                          ? note.articulationBaseVelocity ??
                                NoteArticulation.normal.defaultVelocity
                          : _velocityForDynamicNote(
                              state.pattern,
                              measure.id,
                              note,
                            ),
                      clearArticulationBase: true,
                      clearArticulationBaseVelocity: true,
                    )
                  else
                    note.copyWith(
                      articulation: NoteArticulation.accent,
                      velocity: 127,
                      articulationBaseArticulation:
                          note.articulationBaseArticulation ??
                          note.articulation,
                      articulationBaseVelocity:
                          note.articulationBaseVelocity ?? note.velocity,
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

  int _contourVelocity({
    required ({String measureId, DrumNote note, int absoluteTick}) item,
    required int firstTick,
    required int lastTick,
    required bool crescendo,
  }) {
    final double fraction =
        ((item.absoluteTick - firstTick) / (lastTick - firstTick))
            .clamp(0.0, 1.0)
            .toDouble();
    final double start = crescendo ? 58 : 120;
    final double end = crescendo ? 120 : 58;
    return (start + (end - start) * fraction).round().clamp(1, 127);
  }

  @override
  EditorState build() {
    _history.clear();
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
      selectedMeasureIds: <String>{measureId},
      measureSelectionAnchorId: measureId,
      clearSelection: true,
      clearLoopRange: _isLoopSelectionOrigin(state.selectionOrigin),
    );
  }

  /// Sheet measure selection: Shift extends from the anchor, Ctrl/Cmd toggles.
  void selectMeasures(
    String measureId, {
    bool extend = false,
    bool toggle = false,
    bool preserveRangeSelection = false,
  }) {
    final int target = state.pattern.indexOfMeasure(measureId);
    if (target < 0) return;
    final Set<String> selected = <String>{...state.selectedMeasureIds};
    String? anchor = state.measureSelectionAnchorId;
    if (toggle) {
      if (!selected.add(measureId)) selected.remove(measureId);
      if (selected.isEmpty) selected.add(measureId);
      anchor = measureId;
    } else if (extend) {
      final int anchorIndex = state.pattern.indexOfMeasure(
        anchor ?? state.selectedMeasureId,
      );
      final int start = math.min(
        anchorIndex < 0 ? target : anchorIndex,
        target,
      );
      final int end = math.max(anchorIndex < 0 ? target : anchorIndex, target);
      selected
        ..clear()
        ..addAll(
          state.pattern.measures
              .skip(start)
              .take(end - start + 1)
              .map((Measure measure) => measure.id),
        );
    } else {
      selected
        ..clear()
        ..add(measureId);
      anchor = measureId;
    }
    state = state.copyWith(
      selectedMeasureId: measureId,
      selectedMeasureIds: selected,
      measureSelectionAnchorId: anchor,
      clearSelection: !preserveRangeSelection,
      clearLoopRange:
          !preserveRangeSelection &&
          _isLoopSelectionOrigin(state.selectionOrigin),
    );
  }

  void clearMeasureSelection() {
    if (state.selectedMeasureIds.isEmpty) return;
    state = state.copyWith(selectedMeasureIds: const <String>{});
  }

  /// Stores a marquee-selected measure set without disturbing note or loop
  /// selection. The preferred measure remains the active measure when valid.
  void selectMeasureSet(
    Iterable<String> measureIds, {
    String? preferredMeasureId,
  }) {
    final Set<String> validIds = <String>{
      for (final Measure measure in state.pattern.measures)
        if (measureIds.contains(measure.id)) measure.id,
    };
    if (validIds.isEmpty) {
      clearMeasureSelection();
      return;
    }
    final String primary =
        preferredMeasureId != null && validIds.contains(preferredMeasureId)
        ? preferredMeasureId
        : validIds.contains(state.selectedMeasureId)
        ? state.selectedMeasureId
        : state.pattern.measures
              .firstWhere((Measure measure) => validIds.contains(measure.id))
              .id;
    state = state.copyWith(
      selectedMeasureId: primary,
      selectedMeasureIds: validIds,
      measureSelectionAnchorId: primary,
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
  void setGridInsertionCursor({
    required String measureId,
    required int tick,
    CursorSurface surface = CursorSurface.grid,
  }) {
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
      insertionCursorSurface: surface,
    );
  }

  void clearGridInsertionCursor() {
    if (state.insertionCursorTick == null) return;
    state = state.copyWith(clearInsertionCursor: true);
  }

  /// Commits the notes hit by a marquee. A ruler drag also preserves its
  /// explicit time window, including empty cells.
  void selectNoteRange(
    Set<NoteSelection> notes, {
    required SelectionOrigin origin,
    TimelineRangeSelection? rulerRange,
    TimelineRangeSelection? visibleRange,
    TimelineRangeSelection? additionalLoopRange,
  }) {
    clearTupletArea();
    final span = selectedNoteSpan(state, notes);
    // A free marquee in the step grid is an object selection only, regardless
    // of how many notes it contains. Only a ruler drag creates a shared range
    // and playback loop.
    final TimelineRangeSelection? range = origin == SelectionOrigin.gridNotes
        ? null
        : visibleRange ?? rulerRange ?? span?.onsets;
    TimelineRangeSelection? loopRange = range == null
        ? null
        : _loopForNoteRange(state, range, span?.loop, origin: origin);
    if (additionalLoopRange != null) {
      loopRange = TimelineRangeSelection(
        startTick: math.min(
          loopRange?.startTick ?? additionalLoopRange.startTick,
          additionalLoopRange.startTick,
        ),
        endTick: math.max(
          loopRange?.endTick ?? additionalLoopRange.endTick,
          additionalLoopRange.endTick,
        ),
      );
    }
    selectNotes(notes, origin: origin, range: range, loopRange: loopRange);
  }

  /// Selects all still-existing notes in a marquee range. The first note stays
  /// the primary selection for the existing articulation and note tools.
  void selectNotes(
    Iterable<NoteSelection> notes, {
    required SelectionOrigin origin,
    required TimelineRangeSelection? range,
    TimelineRangeSelection? loopRange,
  }) {
    final Set<NoteSelection> valid = <NoteSelection>{
      for (final NoteSelection note in notes)
        if (state.pattern.measureById(note.measureId)?.noteById(note.noteId) !=
            null)
          note,
    };
    final TimelineRangeSelection? effectiveLoopRange =
        !_isLoopSelectionOrigin(origin) ? null : loopRange ?? range;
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

  DrumPattern _addGridInput(Measure bar, DrumNote note) =>
      state.pattern.copyWith(
        measures: [
          for (final m in state.pattern.measures)
            if (m.id != bar.id)
              m
            else
              m.copyWith(
                notes: [...m.notes, note],
                rests: PatternEditing.restsAfterNotes(m.rests, [note]),
              ),
        ],
        modifiedAt: _now,
      );

  /// Adds a note on the current subdivision or selects an existing one.
  void addNote({
    required String measureId,
    required DrumInstrument instrument,
    required int tick,
    MusicalPosition? exactPosition,
  }) {
    final Measure? measure = state.pattern.measureById(measureId);
    if (measure == null) return;
    final localPosition = TupletGrid.snap(
      measure,
      instrument.id,
      exactPosition ?? MusicalPosition.fromTicks(tick),
      state.grid,
    );
    final localGroup = TupletGrid.groupAt(
      measure,
      instrument.id,
      localPosition,
    );
    if (localGroup != null) {
      final existing = measure.notes
          .where(
            (n) =>
                n.instrumentId == instrument.id &&
                n.musicalPosition == localPosition,
          )
          .firstOrNull;
      if (existing != null) {
        selectNote(measureId: measureId, noteId: existing.id);
        return;
      }
      final duration = localGroup.step;
      final note = DrumNote(
        id: IdFactory.next('note'),
        instrumentId: instrument.id,
        tick: localPosition.approximateTicks.round(),
        exactPosition: localPosition,
        durationTicks: duration.approximateTicks.round(),
        exactDuration: duration,
      );
      final next = measure.notation.inputGrids.contains(localGroup)
          ? _addGridInput(measure, note)
          : PatternEditing.addNote(
              pattern: state.pattern,
              measureId: measureId,
              note: note,
              now: _now,
            );
      _commit(
        next,
        selectedMeasureId: measureId,
        selection: NoteSelection(measureId: measureId, noteId: note.id),
      );
      return;
    }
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
        kitInstrumentIds: _withStaffOrderedInstrument(
          state.pattern.kitInstrumentIds,
          instrument.id,
        ),
      ),
      selectedMeasureId: measureId,
      selection: NoteSelection(measureId: measureId, noteId: note.id),
    );
  }

  /// Adds a note from the score surface. The chosen value controls input
  /// placement and the event gate; spelling remains automatic until an
  /// existing note is explicitly resized with setPlacementDuration.
  void addScoreNote({
    required String measureId,
    required DrumInstrument instrument,
    required int tick,
    required int durationTicks,
    MusicalPosition? exactPosition,
  }) {
    final Measure? measure = state.pattern.measureById(measureId);
    if (measure == null || !NoteDuration.isSupported(durationTicks)) {
      return;
    }
    final p = TupletGrid.snap(
      measure,
      instrument.id,
      exactPosition ?? MusicalPosition.fromTicks(tick),
      state.grid,
    );
    final group = TupletGrid.groupAt(measure, instrument.id, p);
    if (group != null) {
      final duration = MusicalPosition.fromTicks(
        durationTicks * group.normalCount,
      ).dividedBy(group.actualCount);
      if ((p + duration).compareTo(group.end) > 0) return;
      final existing = measure.notes
          .where(
            (n) => n.instrumentId == instrument.id && n.musicalPosition == p,
          )
          .firstOrNull;
      if (existing != null) {
        selectNote(measureId: measureId, noteId: existing.id);
        return;
      }
      final note = DrumNote(
        id: IdFactory.next('note'),
        instrumentId: instrument.id,
        tick: p.approximateTicks.round(),
        exactPosition: p,
        durationTicks: duration.approximateTicks.round(),
        exactDuration: duration,
      );
      final next = measure.notation.inputGrids.contains(group)
          ? _addGridInput(measure, note)
          : PatternEditing.addNote(
              pattern: state.pattern,
              measureId: measureId,
              note: note,
              now: _now,
            );
      _commit(
        next,
        selectedMeasureId: measureId,
        selection: NoteSelection(measureId: measureId, noteId: note.id),
      );
      return;
    }
    final int snapped =
        ((tick + durationTicks ~/ 2) ~/ durationTicks) * durationTicks;
    final int safeTick = snapped.clamp(0, measure.lengthTicks - 1);
    final DrumNote? existing = measure.noteAt(instrument.id, safeTick);
    final List<String> visibleInstrumentIds = _withStaffOrderedInstrument(
      state.visibleInstrumentIds,
      instrument.id,
    );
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
    if (safeTick + durationTicks > measure.lengthTicks) return;
    final DrumNote note = DrumNote(
      id: IdFactory.next('note'),
      instrumentId: instrument.id,
      tick: safeTick,
      durationTicks: durationTicks,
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
        kitInstrumentIds: _withStaffOrderedInstrument(
          state.pattern.kitInstrumentIds,
          instrument.id,
        ),
      ),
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
    MusicalPosition? exactPosition,
  }) {
    if (_noteMoveOrigins != null && _noteMoveOrigins!.isNotEmpty) {
      _moveNoteGroup(
        noteId: noteId,
        destinationMeasureId: destinationMeasureId,
        instrumentId: instrumentId,
        tick: tick,
        exactPosition: exactPosition,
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

    if (!state.expandedInstrumentFamilies.contains(
          DrumKit.familyId(instrumentId),
        ) &&
        DrumKit.familyId(note.instrumentId) == DrumKit.familyId(instrumentId)) {
      instrumentId = note.instrumentId;
    }
    final localTarget = TupletGrid.snap(
      destinationMeasure,
      instrumentId,
      exactPosition ?? MusicalPosition.fromTicks(tick),
      state.grid,
    );
    final targetGroup = TupletGrid.groupAt(
      destinationMeasure,
      instrumentId,
      localTarget,
    );
    final sourceGroup = TupletGrid.groupAt(
      sourceMeasure,
      note.instrumentId,
      note.musicalPosition,
    );
    if (targetGroup != null || sourceGroup != null) {
      if (sourceMeasure.id == destinationMeasure.id &&
          note.instrumentId == instrumentId &&
          note.musicalPosition == localTarget) {
        return;
      }
      var duration = note.musicalDuration;
      if (note.roll == null && targetGroup != null) duration = targetGroup.step;
      final end = MusicalPosition.fromTicks(destinationMeasure.lengthTicks);
      if ((localTarget + duration).compareTo(end) > 0) return;
      if (destinationMeasure.notes.any(
        (n) =>
            n.id != noteId &&
            n.instrumentId == instrumentId &&
            (n.musicalPosition == localTarget ||
                ((n.durationIsExplicit || n.roll != null) &&
                    n.musicalPosition.compareTo(localTarget) <= 0 &&
                    n.musicalEnd.compareTo(localTarget) > 0)),
      )) {
        return;
      }
      final moved = note.copyWith(
        instrumentId: instrumentId,
        tick: localTarget.approximateTicks.round(),
        exactPosition: localTarget,
        durationTicks: duration.approximateTicks.round(),
        exactDuration: duration,
        durationIsExplicit: note.roll != null && note.durationIsExplicit,
      );
      final bars = [
        for (final bar in state.pattern.measures)
          if (bar.id == destinationMeasure.id)
            bar.copyWith(
              notes: [
                for (final n in bar.notes)
                  if (n.id != noteId) n,
                moved,
              ],
              rests: PatternEditing.restsAfterNotes(bar.rests, [moved]),
            )
          else if (bar.id == sourceMeasure.id)
            bar.copyWith(notes: bar.notes.where((n) => n.id != noteId).toList())
          else
            bar,
      ];
      _commit(
        state.pattern.copyWith(measures: bars, modifiedAt: _now),
        selectedMeasureId: destinationMeasure.id,
        selection: NoteSelection(
          measureId: destinationMeasure.id,
          noteId: noteId,
        ),
      );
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
    if (destinationMeasure.notes.any(
      (other) =>
          other.id != noteId &&
          other.instrumentId == instrumentId &&
          (other.durationIsExplicit || other.roll != null) &&
          other.musicalPosition.compareTo(
                MusicalPosition.fromTicks(snappedTick),
              ) <
              0 &&
          MusicalPosition.fromTicks(snappedTick).compareTo(other.musicalEnd) <
              0,
    )) {
      return;
    }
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
      note: noteToMove.roll == null
          ? noteToMove.copyWith(durationIsExplicit: false)
          : noteToMove,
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
    MusicalPosition? exactPosition,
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
    final targetPosition = TupletGrid.snap(
      targetMeasure,
      instrumentId,
      exactPosition ?? MusicalPosition.fromTicks(tick),
      state.grid,
    );
    final MusicalPosition targetAbsolutePosition =
        MusicalPosition.fromTicks(
          _measureStartTick(measures, targetMeasureIndex),
        ) +
        targetPosition;
    final MusicalPosition positionDelta =
        targetAbsolutePosition - anchor.absolutePosition;

    final int anchorRow = state.visibleInstrumentIds.indexOf(
      state.rowIdFor(anchor.note),
    );
    final int targetRow = state.visibleInstrumentIds.indexOf(
      state.rowIdForInstrument(instrumentId),
    );
    if (anchorRow < 0 || targetRow < 0) return;
    final int rowDelta = targetRow - anchorRow;
    if (!_noteMoveHasMoved &&
        !_noteMoveCopyMode &&
        positionDelta == MusicalPosition.fromTicks(0) &&
        rowDelta == 0) {
      return;
    }
    final Set<String> movingIds = _noteMoveCopyMode
        ? const <String>{}
        : <String>{
            for (final _NoteMoveOrigin origin in origins) origin.note.id,
          };
    final Map<String, List<DrumNote>> additions = <String, List<DrumNote>>{};
    final Set<String> destinationCells = <String>{};
    final Set<NoteSelection> movedSelections = <NoteSelection>{};
    NoteSelection? movedAnchor;

    for (final _NoteMoveOrigin origin in origins) {
      final int destinationRow =
          state.visibleInstrumentIds.indexOf(state.rowIdFor(origin.note)) +
          rowDelta;
      if (destinationRow < 0 ||
          destinationRow >= state.visibleInstrumentIds.length) {
        return;
      }
      var destinationInstrumentId = DrumKit.instrumentIdForRow(
        state.visibleInstrumentIds[destinationRow],
      );
      if (rowDelta == 0 &&
          !state.expandedInstrumentFamilies.contains(
            DrumKit.familyId(destinationInstrumentId),
          )) {
        destinationInstrumentId = origin.note.instrumentId;
      }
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
      if (TupletGrid.groupAt(
            destinationMeasure,
            destinationInstrumentId,
            localPosition,
          ) !=
          null) {
        localPosition = TupletGrid.snap(
          destinationMeasure,
          destinationInstrumentId,
          localPosition,
          state.grid,
        );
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
            (note.musicalPosition == localPosition ||
                ((note.durationIsExplicit || note.roll != null) &&
                    note.musicalPosition.compareTo(localPosition) < 0 &&
                    localPosition.compareTo(note.musicalEnd) < 0) ||
                (origin.note.roll != null &&
                    localPosition.compareTo(note.musicalPosition) < 0 &&
                    note.musicalPosition.compareTo(localEnd) < 0)),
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
      final DrumNote moved = origin.dragNote.copyWith(
        instrumentId: destinationInstrumentId,
        durationIsExplicit: origin.note.roll == null
            ? false
            : origin.note.durationIsExplicit,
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
              rests: PatternEditing.restsAfterNotes(
                measure.rests,
                additions[measure.id] ?? const <DrumNote>[],
              ),
              notes: <DrumNote>[
                ...measure.notes.where(
                  (DrumNote note) => !movingIds.contains(note.id),
                ),
                ...?additions[measure.id],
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
    if (!_noteMoveCopyMode &&
        movingIds.every((String id) {
          final DrumNote? a = nextNotesById[id];
          final DrumNote? b = currentNotesById[id];
          return a != null &&
              b != null &&
              a.tick == b.tick &&
              a.musicalPosition == b.musicalPosition &&
              a.instrumentId == b.instrumentId &&
              a.articulation == b.articulation &&
              a.durationIsExplicit == b.durationIsExplicit &&
              a.velocity == b.velocity &&
              _measureForNote(next, id)?.id ==
                  _measureForNote(state.pattern, id)?.id;
        })) {
      return;
    }
    if (_noteMoveCopyMode &&
        movedSelections.every((NoteSelection ref) {
          final DrumNote? nextNote = next
              .measureById(ref.measureId)
              ?.noteById(ref.noteId);
          final DrumNote? currentNote = state.pattern
              .measureById(ref.measureId)
              ?.noteById(ref.noteId);
          return nextNote != null &&
              currentNote != null &&
              nextNote.musicalPosition == currentNote.musicalPosition &&
              nextNote.instrumentId == currentNote.instrumentId;
        })) {
      return;
    }
    _noteMoveHasMoved = true;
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
    final copiedTieSources = RhythmicPerformance(state.pattern).ties
        .where(
          (t) =>
              selected.contains(
                NoteSelection(measureId: t.fromBar.id, noteId: t.from.id),
              ) &&
              selected.contains(
                NoteSelection(measureId: t.toBar.id, noteId: t.to.id),
              ),
        )
        .map((t) => t.from.id)
        .toSet();
    final copied = <_ClipboardNote>[];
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
            stemDirection: note.stemDirection,
            linearStemDirection: note.linearStemDirection,
            tieToNext: copiedTieSources.contains(note.id),
            dynamicMark: note.dynamicMark,
            dynamicGroupId: note.dynamicGroupId,
            dynamicBaseVelocity: note.dynamicBaseVelocity,
            articulationBaseArticulation: note.articulationBaseArticulation,
            articulationBaseVelocity: note.articulationBaseVelocity,
            graceGroup: note.graceGroup,
          ),
        );
      }
      measureOffset += measure.lengthTicks;
    }
    if (copied.isEmpty) return false;

    final copiedTuplets =
        <({MusicalPosition absoluteStart, TupletHint group})>[];
    var tupletOffset = 0;
    for (final measure in state.pattern.measures) {
      for (final group in measure.notation.tuplets.where(
        (g) => g.localGrid || g.independent,
      )) {
        final members = measure.notes
            .where(
              (n) =>
                  copied.any((c) => c.sourceNoteId == n.id) &&
                  group.contains(n.musicalPosition) &&
                  group.includes(n),
            )
            .toList();
        if (members.isNotEmpty) {
          copiedTuplets.add((
            absoluteStart:
                MusicalPosition.fromTicks(tupletOffset) + group.start,
            group: TupletHint(
              start: group.start,
              baseDuration: group.baseDuration,
              actualCount: group.actualCount,
              normalCount: group.normalCount,
              instruments: members.map((n) => n.instrumentId).toSet().toList(),
              localGrid: group.localGrid,
              memberIds: group.localGrid
                  ? const []
                  : members.map((n) => n.id).toList(),
              independent: true,
              subdivision: group.subdivision,
            ),
          ));
        }
      }
      tupletOffset += measure.lengthTicks;
    }
    final range = state.selectionRange;
    var rangeStart = range == null
        ? minTick
        : (range.startTick < range.endTick ? range.startTick : range.endTick)
              .round();
    var rangeEnd = range == null
        ? maxEndTick
        : (range.startTick > range.endTick ? range.startTick : range.endTick)
              .round();
    for (final item in copiedTuplets) {
      rangeStart = math.min(
        rangeStart,
        item.absoluteStart.approximateTicks.floor(),
      );
      rangeEnd = math.max(
        rangeEnd,
        (item.absoluteStart +
                MusicalPosition.fromTicks(
                  item.group.baseDuration * item.group.normalCount,
                ))
            .approximateTicks
            .ceil(),
      );
    }
    final MusicalPosition originPosition =
        range == null && copiedTuplets.isEmpty
        ? minimumPosition ?? MusicalPosition.fromTicks(minTick)
        : MusicalPosition.fromTicks(rangeStart);
    _noteClipboard = <_ClipboardNote>[
      for (final _ClipboardNote note in copied)
        note.copyWith(relativePosition: note.relativePosition - originPosition),
    ];
    _tupletClipboard = [
      for (final item in copiedTuplets)
        (relativeStart: item.absoluteStart - originPosition, group: item.group),
    ];
    _clipboardSourceStartTick = rangeStart;
    _clipboardLengthTicks =
        (range == null && copiedTuplets.isEmpty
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

    if (placements.isEmpty) return false;

    if (_tupletClipboard.isNotEmpty &&
        placements.length != _noteClipboard.length) {
      return false;
    }
    final Map<String, String> pastedIds = <String, String>{
      for (final String sourceId in placements.keys)
        sourceId: IdFactory.next('note'),
    };
    final pastedTuplets = <String, List<TupletHint>>{};
    for (final item in _tupletClipboard) {
      final absolute =
          MusicalPosition.fromTicks(destinationTick) + item.relativeStart;
      var offset = 0;
      Measure? bar;
      for (final candidate in current.measures) {
        if (absolute.compareTo(MusicalPosition.fromTicks(offset)) >= 0 &&
            absolute.compareTo(
                  MusicalPosition.fromTicks(offset + candidate.lengthTicks),
                ) <
                0) {
          bar = candidate;
          break;
        }
        offset += candidate.lengthTicks;
      }
      if (bar == null) return false;
      final old = item.group;
      final group = TupletHint(
        start: absolute - MusicalPosition.fromTicks(offset),
        baseDuration: old.baseDuration,
        actualCount: old.actualCount,
        normalCount: old.normalCount,
        subdivision: old.subdivision,
        instruments: old.instruments,
        localGrid: old.localGrid,
        memberIds: [for (final id in old.memberIds) ?pastedIds[id]],
        independent: true,
      );
      if (group.end.compareTo(MusicalPosition.fromTicks(bar.lengthTicks)) > 0 ||
          bar.notes.any(
            (n) =>
                group.instruments.contains(n.instrumentId) &&
                group.contains(n.musicalPosition),
          )) {
        return false;
      }
      (pastedTuplets[bar.id] ??= []).add(group);
    }

    final Map<String, String> pastedDynamicGroups = <String, String>{};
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
        stemDirection: item.stemDirection,
        linearStemDirection: item.linearStemDirection,
        tieToNext: item.tieToNext,
        durationIsExplicit: item.tieToNext,
        dynamicMark: item.dynamicMark,
        dynamicGroupId: item.dynamicGroupId == null
            ? null
            : pastedDynamicGroups.putIfAbsent(
                item.dynamicGroupId!,
                () => IdFactory.next('dynamic'),
              ),
        dynamicBaseVelocity: item.dynamicBaseVelocity,
        articulationBaseArticulation: item.articulationBaseArticulation,
        articulationBaseVelocity: item.articulationBaseVelocity,
        graceGroup: _cloneGraceGroup(item.graceGroup),
      );
      additions
          .putIfAbsent(entry.value.measureId, () => <DrumNote>[])
          .add(note);
      pasted.add(
        NoteSelection(measureId: entry.value.measureId, noteId: note.id),
      );
    }
    late final DrumPattern next;
    try {
      next = current.copyWith(
        measures: <Measure>[
          for (final Measure measure in current.measures)
            measure.copyWith(
              notes: <DrumNote>[...measure.notes, ...?additions[measure.id]],
              notation: measure.notation.copyWith(
                tuplets: [
                  ...measure.notation.tuplets,
                  ...?pastedTuplets[measure.id],
                ],
              ),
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

    final bool toggleable =
        articulation == NoteArticulation.accent ||
        articulation == NoteArticulation.ghost;
    final List<({String measureId, DrumNote note})> eligible =
        <({String measureId, DrumNote note})>[];
    for (final NoteSelection selection in selections) {
      final DrumNote? note = state.pattern
          .measureById(selection.measureId)
          ?.noteById(selection.noteId);
      if (note != null &&
          DrumKit.byId(note.instrumentId)?.supportsArticulation(articulation) ==
              true) {
        eligible.add((measureId: selection.measureId, note: note));
      }
    }
    if (eligible.isEmpty) return;
    final bool remove =
        toggleable &&
        eligible.any((item) => item.note.articulation == articulation);
    final Set<String> changedIds = <String>{
      for (final item in eligible)
        if (!remove || item.note.articulation == articulation) item.note.id,
    };
    if (changedIds.isEmpty) return;

    final DrumPattern next = state.pattern.copyWith(
      measures: <Measure>[
        for (final Measure measure in state.pattern.measures)
          if (!eligible.any((item) => item.measureId == measure.id))
            measure
          else
            measure.copyWith(
              notes: <DrumNote>[
                for (final DrumNote note in measure.notes)
                  if (!changedIds.contains(note.id))
                    note
                  else if (remove)
                    note.copyWith(
                      articulation:
                          note.articulationBaseArticulation ??
                          NoteArticulation.normal,
                      velocity: note.dynamicMark == DynamicMark.none
                          ? note.articulationBaseVelocity ??
                                NoteArticulation.normal.defaultVelocity
                          : _velocityForDynamicNote(
                              state.pattern,
                              measure.id,
                              note,
                            ),
                      clearArticulationBase: true,
                      clearArticulationBaseVelocity: true,
                    )
                  else
                    note.copyWith(
                      articulation: articulation,
                      velocity: note.dynamicMark == DynamicMark.none
                          ? articulation.defaultVelocity
                          : note.velocity,
                      articulationBaseVelocity:
                          note.articulationBaseVelocity ?? note.velocity,
                      articulationBaseArticulation:
                          note.articulationBaseArticulation ??
                          note.articulation,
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

    DrumTechnique targetTechnique(DrumNote note) =>
        technique == DrumTechnique.standard &&
            note.technique == DrumTechnique.choked &&
            const {'ride-bell', 'ride-edge'}.contains(note.instrumentId)
        ? DrumKit.defaultTechnique(note.instrumentId)
        : technique;

    // A family conversion must never overwrite another physical attack.
    for (final measure in state.pattern.measures) {
      final cells = <String>{};
      for (final note in measure.notes) {
        final chosen =
            selectedByMeasure[measure.id]?.contains(note.id) == true &&
            DrumKit.requireById(note.instrumentId).supportsTechnique(technique);
        final targetId = chosen
            ? DrumKit.variantId(note.instrumentId, targetTechnique(note))
            : note.instrumentId;
        if (!cells.add('$targetId|${note.musicalPosition}')) return;
      }
    }
    late final DrumPattern next;
    try {
      final bars = <Measure>[];
      for (final measure in state.pattern.measures) {
        if (!selectedByMeasure.containsKey(measure.id)) {
          bars.add(measure);
          continue;
        }
        final notes = <DrumNote>[
          for (final DrumNote note in measure.notes)
            if (!selectedByMeasure[measure.id]!.contains(note.id) ||
                !DrumKit.requireById(note.instrumentId)
                    .supportsTechnique(technique) ||
                note.technique == technique)
              note
            else
              note.copyWith(
                technique: targetTechnique(note),
                articulation:
                    DrumKit.requireById(
                      DrumKit.variantId(
                        note.instrumentId,
                        targetTechnique(note),
                      ),
                    ).supportsArticulation(note.articulation)
                    ? note.articulation
                    : NoteArticulation.normal,
              ),
        ];
        final groups = <TupletHint>[];
        for (final g in measure.notation.tuplets) {
          final added = <String>{};
          for (final old in measure.notes) {
            if (g.instruments.isNotEmpty &&
                g.includes(old) &&
                g.contains(old.musicalPosition)) {
              final changed = notes.firstWhere((n) => n.id == old.id);
              if (changed.instrumentId != old.instrumentId) {
                added.add(changed.instrumentId);
              }
            }
          }
          groups.add(
            added.isEmpty
                ? g
                : TupletHint(
                    start: g.start,
                    baseDuration: g.baseDuration,
                    actualCount: g.actualCount,
                    normalCount: g.normalCount,
                    subdivision: g.subdivision,
                    localGrid: g.localGrid,
                    independent: g.independent,
                    memberIds: g.memberIds,
                    instruments: {...g.instruments, ...added}.toList(),
                  ),
          );
        }
        bars.add(
          measure.copyWith(
            notes: notes,
            notation: measure.notation.copyWith(tuplets: groups),
          ),
        );
      }
      next = state.pattern.copyWith(measures: bars, modifiedAt: _now);
    } on ArgumentError {
      return;
    }
    _commit(
      next.copyWith(kitInstrumentIds: next.effectiveKitInstrumentIds),
      selectedMeasureId: state.selectedMeasureId,
      selection: state.selection,
      selectedNotes: selections,
    );
  }

  /// Creates a linked grace-note group before every selected principal hit.
  /// The grace strokes use the principal instrument and its bundled sample;
  /// moving, copying, or deleting the principal keeps the group together.
  void setGraceGroup(GraceGroupKind? kind, {bool techniqueOnly = false}) {
    final Set<NoteSelection> selections = _selectedNoteRefs().where((ref) {
      final note = state.pattern
          .measureById(ref.measureId)
          ?.noteById(ref.noteId);
      return !techniqueOnly ||
          (note != null &&
              DrumKit.requireById(note.instrumentId).supportsGraceTechnique);
    }).toSet();
    if (selections.isEmpty) return;
    final bool remove =
        kind != null &&
        selections.every((selection) {
          final DrumNote? note = state.pattern
              .measureById(selection.measureId)
              ?.noteById(selection.noteId);
          return note?.graceGroup?.kind == kind;
        });
    final Set<String> targetIds = <String>{};
    for (final NoteSelection selection in selections) {
      final DrumNote? note = state.pattern
          .measureById(selection.measureId)
          ?.noteById(selection.noteId);
      if (kind == null ||
          (remove ? note?.graceGroup?.kind == kind : note != null)) {
        targetIds.add(selection.noteId);
      }
    }
    if ((kind == null || remove) &&
        selections.any(
          (r) =>
              state.pattern
                  .measureById(r.measureId)
                  ?.noteById(r.noteId)
                  ?.graceGroup
                  ?.pair !=
              null,
        )) {
      clearSelectedGrace(techniqueOnly: techniqueOnly);
      return;
    }
    final Map<String, Set<String>> selectedByMeasure = <String, Set<String>>{};
    for (final NoteSelection selected in selections) {
      if (!targetIds.contains(selected.noteId)) continue;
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
                  else if (kind == null || remove)
                    note.copyWith(clearGraceGroup: true)
                  else if (note.graceGroup?.pair != null)
                    _principalForPair(note.graceGroup!.pair!, note, kind)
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

  /// First click applies a per-note automatic density. Later clicks cycle it.
  void cycleSelectedRolls() {
    final refs = _selectedNoteRefs();
    if (refs.isEmpty) return;
    final measures = <Measure>[];
    final nextRefs = <NoteSelection>{...refs};
    var changed = false;
    for (final bar in state.pattern.measures) {
      final selected =
          bar.notes
              .where(
                (n) => refs.contains(
                  NoteSelection(measureId: bar.id, noteId: n.id),
                ),
              )
              .toList()
            ..sort((a, b) => a.musicalPosition.compareTo(b.musicalPosition));
      final consumed = <String>{};
      final replacements = <String, DrumNote>{};
      for (final note in selected) {
        if (consumed.contains(note.id)) continue;
        if (note.roll != null) {
          if (note.roll!.kind == RollKind.buzz) continue;
          final written =
              note.roll!.writtenDurationTicks ??
              _engravedWrittenDurationFor(bar, note);
          final maxSlashes = RollSpec.maxSlashesFor(written);
          final next = note.roll!.slashes % maxSlashes + 1;
          if (next == note.roll!.slashes &&
              note.roll!.writtenDurationTicks == written) {
            continue;
          }
          replacements[note.id] = note.copyWith(
            roll: RollSpec(
              slashes: next,
              expanded: note.roll!.expanded,
              lead: note.roll!.lead,
              sourcePair: note.roll!.sourcePair,
              writtenDurationTicks: written,
            ),
          );
        } else {
          final written = _engravedWrittenDurationFor(bar, note);
          if (NoteDuration.base(written) < 120) {
            final second = selected
                .where(
                  (n) =>
                      n.id != note.id &&
                      !consumed.contains(n.id) &&
                      n.instrumentId == note.instrumentId &&
                      n.musicalPosition == note.musicalEnd &&
                      n.musicalDuration == note.musicalDuration &&
                      n.roll == null &&
                      n.graceGroup == null &&
                      !n.tieToNext &&
                      n.articulation == note.articulation &&
                      n.technique == note.technique,
                )
                .firstOrNull;
            if (written != 60 ||
                note.musicalDuration != MusicalPosition.fromTicks(60) ||
                second == null ||
                note.graceGroup != null ||
                note.tieToNext) {
              continue;
            }
            consumed.add(second.id);
            nextRefs.remove(
              NoteSelection(measureId: bar.id, noteId: second.id),
            );
            final duration = note.musicalDuration + second.musicalDuration;
            replacements[note.id] = note.copyWith(
              durationTicks: duration.approximateTicks.round(),
              exactDuration: duration,
              durationIsExplicit: true,
              roll: RollSpec(
                slashes: 1,
                writtenDurationTicks: 120,
                sourcePair: GracePair(first: note, second: second),
              ),
            );
          } else {
            // Freeze the currently visible value when an inferred percussion
            // hit becomes a measured roll; its input gate may be much shorter.
            final length = note.durationIsExplicit
                ? note.musicalDuration
                : _engravedRollLengthFor(bar, note);
            replacements[note.id] = note.copyWith(
              durationTicks: length.approximateTicks.round(),
              exactDuration: length,
              roll: RollSpec(slashes: 1, writtenDurationTicks: written),
            );
          }
        }
        nextRefs.add(NoteSelection(measureId: bar.id, noteId: note.id));
      }
      changed |= replacements.isNotEmpty;
      measures.add(
        replacements.isEmpty
            ? bar
            : bar.copyWith(
                notes: [
                  for (final n in bar.notes)
                    if (!consumed.contains(n.id)) replacements[n.id] ?? n,
                ],
              ),
      );
    }
    if (!changed) return;
    _commit(
      state.pattern.copyWith(measures: measures, modifiedAt: _now),
      selectedMeasureId: state.selectedMeasureId,
      selectedNotes: nextRefs,
      selection: nextRefs.length == 1 ? nextRefs.single : null,
    );
  }

  MusicalPosition _engravedRollLengthFor(Measure bar, DrumNote note) {
    for (final voice in StaffRhythm.plan(bar, state.voicing).voices) {
      for (final token in voice.tokens) {
        if (!token.isContinuation && token.sourceIds.contains(note.id)) {
          return token.length;
        }
      }
    }
    return note.musicalDuration;
  }

  int _engravedWrittenDurationFor(Measure bar, DrumNote note) {
    for (final v in StaffRhythm.plan(bar, state.voicing).voices) {
      for (final t in v.tokens) {
        if (!t.isContinuation && t.sourceIds.contains(note.id)) {
          return t.tupletBaseDuration ?? t.duration;
        }
      }
    }
    return note.durationTicks;
  }

  /// Applies or clears a measured roll without changing source timing.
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
                  if (!selectedByMeasure[measure.id]!.contains(note.id))
                    note
                  else if (roll == null && note.roll?.sourcePair != null)
                    ..._restoreRollPair(note, measure)
                  else
                    note.copyWith(
                      roll: roll == null
                          ? null
                          : RollSpec(
                              kind: roll.kind,
                              slashes: roll.slashes,
                              expanded: roll.expanded,
                              lead: roll.lead,
                              sourcePair: note.roll?.sourcePair,
                              writtenDurationTicks:
                                  note.roll?.writtenDurationTicks ??
                                  _engravedWrittenDurationFor(measure, note),
                            ),
                      clearRoll: roll == null,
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

  List<DrumNote> _restoreRollPair(DrumNote current, Measure bar) {
    final pair = current.roll!.sourcePair!;
    final delta = current.musicalPosition - pair.first.musicalPosition;
    final result = <DrumNote>[];
    for (final (i, original) in [pair.first, pair.second].indexed) {
      final position = original.musicalPosition + delta;
      final duration = original.musicalDuration;
      if ((position + duration).compareTo(
                MusicalPosition.fromTicks(bar.lengthTicks),
              ) >
              0 ||
          bar.notes.any(
            (n) =>
                n.id != current.id &&
                n.instrumentId == current.instrumentId &&
                n.musicalPosition == position,
          )) {
        return [current]; // Never discard a source when restoration cannot fit.
      }
      final id = i == 0
          ? current.id
          : bar.notes.any((n) => n.id == original.id)
          ? IdFactory.next('note')
          : original.id;
      result.add(
        original.copyWith(
          id: id,
          instrumentId: current.instrumentId,
          tick: position.approximateTicks.round(),
          exactPosition: position,
          durationTicks: duration.approximateTicks.round(),
          exactDuration: duration,
        ),
      );
    }
    return result;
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

  /// Commits a modal's explicit draft atomically, without changing selection,
  /// rhythm or any other note attributes. A stale target rejects the draft.
  bool applyStickingAssignments(Map<NoteSelection, StickingHand?> assignments) {
    if (assignments.isEmpty) return true;
    final changed = <NoteSelection, StickingHand?>{};
    for (final entry in assignments.entries) {
      final note = state.pattern
          .measureById(entry.key.measureId)
          ?.noteById(entry.key.noteId);
      if (note == null) return false;
      if (note.sticking != entry.value) changed[entry.key] = entry.value;
    }
    if (changed.isEmpty) return true;
    final affected = changed.keys.map((r) => r.measureId).toSet();
    final next = state.pattern.copyWith(
      measures: [
        for (final m in state.pattern.measures)
          if (!affected.contains(m.id))
            m
          else
            m.copyWith(
              notes: [
                for (final n in m.notes)
                  if (changed.containsKey(
                    NoteSelection(measureId: m.id, noteId: n.id),
                  ))
                    n.copyWith(
                      sticking:
                          changed[NoteSelection(measureId: m.id, noteId: n.id)],
                      clearSticking:
                          changed[NoteSelection(
                            measureId: m.id,
                            noteId: n.id,
                          )] ==
                          null,
                    )
                  else
                    n,
              ],
            ),
      ],
      modifiedAt: _now,
    );
    _commit(
      next,
      selectedMeasureId: state.selectedMeasureId,
      selection: state.selection,
      selectedNotes: state.selectedNotes,
    );
    return true;
  }

  /// Applies a repeating rudiment pattern across selected note times.
  /// Simultaneous hits receive the same hand and advance the pattern once.
  void setStickingPattern(List<StickingHand> hands) {
    if (hands.isEmpty) return;
    final Set<NoteSelection> selections = _selectedNoteRefs();
    if (selections.isEmpty) return;
    final Map<String, int> measureOrder = <String, int>{
      for (var index = 0; index < state.pattern.measures.length; index++)
        state.pattern.measures[index].id: index,
    };
    final List<({NoteSelection selection, DrumNote note, int tick})> ordered =
        <({NoteSelection selection, DrumNote note, int tick})>[];
    for (final NoteSelection selection in selections) {
      final Measure? measure = state.pattern.measureById(selection.measureId);
      final DrumNote? note = measure?.noteById(selection.noteId);
      if (measure == null || note == null) continue;
      ordered.add((
        selection: selection,
        note: note,
        tick: _absoluteTickFor(selection.measureId, note.tick),
      ));
    }
    ordered.sort((a, b) {
      final int time = a.tick.compareTo(b.tick);
      if (time != 0) return time;
      final int measure = (measureOrder[a.selection.measureId] ?? 0).compareTo(
        measureOrder[b.selection.measureId] ?? 0,
      );
      if (measure != 0) return measure;
      return a.note.instrumentId.compareTo(b.note.instrumentId);
    });
    if (ordered.isEmpty) return;

    final Map<String, Map<String, StickingHand>> assignments =
        <String, Map<String, StickingHand>>{};
    var patternIndex = -1;
    int? previousTick;
    for (final item in ordered) {
      if (item.tick != previousTick) {
        patternIndex++;
        previousTick = item.tick;
      }
      assignments.putIfAbsent(
        item.selection.measureId,
        () => <String, StickingHand>{},
      )[item.selection.noteId] = hands[patternIndex % hands.length];
    }

    final DrumPattern next = state.pattern.copyWith(
      measures: <Measure>[
        for (final Measure measure in state.pattern.measures)
          if (!assignments.containsKey(measure.id))
            measure
          else
            measure.copyWith(
              notes: <DrumNote>[
                for (final DrumNote note in measure.notes)
                  if (!assignments[measure.id]!.containsKey(note.id))
                    note
                  else
                    note.copyWith(sticking: assignments[measure.id]![note.id]),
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

  /// Applies sticking to one clicked note even if a larger note selection is
  /// active. This is used by the per-note L/R sticking tool mode.
  void setNoteSticking(String measureId, String noteId, StickingHand? hand) {
    final Measure? measure = state.pattern.measureById(measureId);
    final DrumNote? note = measure?.noteById(noteId);
    if (measure == null || note == null || note.sticking == hand) return;
    final DrumPattern next = state.pattern.copyWith(
      measures: [
        for (final Measure item in state.pattern.measures)
          if (item.id != measureId)
            item
          else
            item.copyWith(
              notes: [
                for (final DrumNote existing in item.notes)
                  if (existing.id == noteId)
                    existing.copyWith(
                      sticking: hand,
                      clearSticking: hand == null,
                    )
                  else
                    existing,
              ],
            ),
      ],
      modifiedAt: _now,
    );
    final NoteSelection selected = NoteSelection(
      measureId: measureId,
      noteId: noteId,
    );
    _commit(
      next,
      selectedMeasureId: measureId,
      selection: selected,
      selectedNotes: <NoteSelection>{selected},
    );
  }

  bool get canCreateGraceFromSelection {
    final refs = _selectedNoteRefs();
    if (refs.isEmpty ||
        refs.length > 2 ||
        refs.map((r) => r.measureId).toSet().length != 1) {
      return false;
    }
    if (refs.length == 1) return true;
    final measure = state.pattern.measureById(refs.first.measureId)!;
    return _gracePairWithinReach(
      refs.map((r) => measure.noteById(r.noteId)!).toList(),
    );
  }

  bool _gracePairWithinReach(List<DrumNote> notes) {
    final gap = notes[0].musicalPosition - notes[1].musicalPosition;
    final distance = gap.numerator < 0 ? gap * -1 : gap;
    return distance.compareTo(MusicalPosition.fromTicks(480)) <= 0;
  }

  /// One selected hit toggles its grace kind. Two hits become one reversible pair;
  /// subsequent presses swap roles, then restore both original events.
  String? createGraceFromSelection(GraceGroupKind kind) {
    final refs = _selectedNoteRefs();
    if (refs.isEmpty) return null;
    if (refs.length > 2 || refs.map((r) => r.measureId).toSet().length != 1) {
      return 'Select one note or two notes in the same measure for a grace group.';
    }
    final measure = state.pattern.measureById(refs.first.measureId)!;
    final notes = refs.map((r) => measure.noteById(r.noteId)!).toList();
    if (notes.length == 1) {
      final current = notes.single;
      final pair = current.graceGroup?.pair;
      if (pair == null) {
        setGraceGroup(kind);
        return null;
      }
      // Changing grace kind keeps both lossless originals and the current roles.
      if (current.graceGroup!.kind != kind) {
        return _replaceGraceNotes(
          measure,
          {current.id},
          [_principalForPair(pair, current, kind)],
        );
      }
      if (kind == GraceGroupKind.flam) return clearSelectedGrace();
      if (pair.reversed) return clearSelectedGrace();
      final swapped = GracePair(
        first: pair.first,
        second: pair.second,
        reversed: true,
      );
      return _replaceGraceNotes(
        measure,
        {current.id},
        [_principalForPair(swapped, current, kind)],
      );
    }
    if (!_gracePairWithinReach(notes)) {
      return 'Grace notes must be no more than one eighth note apart.';
    }
    if (notes.any(
          (n) => n.graceGroup != null || n.roll != null || n.tieToNext,
        ) ||
        notes.any(
          (n) =>
              RhythmicPerformance(state.pattern)
                  .isContinuation(measure.id, n.id),
        )) {
      return 'Remove existing grace groups, rolls or ties before joining these notes.';
    }
    // Keep the later rhythmic slot; simultaneous hits use selection order.
    final first = notes.reduce(
      (a, b) => b.musicalPosition.compareTo(a.musicalPosition) > 0 ? b : a,
    );
    final second = notes.firstWhere((n) => n.id != first.id);
    final pair = GracePair(first: first, second: second);
    return _replaceGraceNotes(measure, notes.map((n) => n.id).toSet(), [
      _principalForPair(pair, first, kind),
    ]);
  }

  DrumNote _principalForPair(
    GracePair pair,
    DrumNote slot,
    GraceGroupKind kind,
  ) {
    final main = pair.reversed ? pair.second : pair.first;
    final grace = pair.reversed ? pair.first : pair.second;
    return main.copyWith(
      id: slot.id,
      tick: slot.tick,
      exactPosition: slot.musicalPosition,
      durationTicks: slot.durationTicks,
      exactDuration: slot.musicalDuration,
      durationIsExplicit: slot.durationIsExplicit,
      beamDirective: slot.beamDirective,
      stemDirection: slot.stemDirection,
      linearStemDirection: slot.linearStemDirection,
      clearLinearStemDirection: slot.linearStemDirection == null,
      graceGroup: GraceGroup(
        kind: kind,
        pair: pair,
        hits: [
          for (var index = 1; index <= kind.strokeCount; index++)
            GraceHit(
              id: index == 1
                  ? '${slot.id}-paired-grace'
                  : '${slot.id}-paired-grace-$index',
              instrumentId: grace.instrumentId,
              delayTicksBefore: kind.strokeSpacingTicks * index,
              velocity: grace.velocity,
              articulation: grace.articulation,
              technique: grace.technique,
            ),
        ],
      ),
    );
  }

  List<DrumNote> _restoreGracePair(DrumNote current) {
    final pair = current.graceGroup!.pair!;
    final delta = current.musicalPosition - pair.first.musicalPosition;
    if ([
      pair.first,
      pair.second,
    ].any((n) => (n.musicalPosition + delta).numerator < 0)) {
      throw ArgumentError('Restored flam notes would precede the measure.');
    }
    return [
      for (final original in [pair.first, pair.second])
        original.copyWith(
          id: identical(original, pair.first) ? current.id : original.id,
          tick: (original.musicalPosition + delta).approximateTicks.round(),
          exactPosition: original.musicalPosition + delta,
        ),
    ];
  }

  String? clearSelectedGrace({bool techniqueOnly = false}) {
    final refs = _selectedNoteRefs().where((ref) {
      final note = state.pattern
          .measureById(ref.measureId)
          ?.noteById(ref.noteId);
      return !techniqueOnly ||
          (note != null &&
              DrumKit.requireById(note.instrumentId).supportsGraceTechnique);
    }).toSet();
    if (refs.isEmpty) return null;
    try {
      final replacements = <String, List<DrumNote>>{};
      for (final ref in refs) {
        final n = state.pattern
            .measureById(ref.measureId)
            ?.noteById(ref.noteId);
        if (n?.graceGroup == null) continue;
        replacements[n!.id] = n.graceGroup!.pair == null
            ? [n.copyWith(clearGraceGroup: true)]
            : _restoreGracePair(n);
      }
      if (replacements.isEmpty) return null;
      for (final m in state.pattern.measures) {
        _checkGraceRestConflicts(m, [
          for (final n in m.notes) ...?replacements[n.id],
        ]);
      }
      final measures = [
        for (final m in state.pattern.measures)
          if (!m.notes.any((n) => replacements.containsKey(n.id)))
            m
          else
            m.copyWith(
              notes: [
                for (final n in m.notes) ...replacements[n.id] ?? [n],
              ],
            ),
      ];
      final selected = <NoteSelection>{
        for (final r in refs)
          for (final n
              in replacements[r.noteId] ??
                  [state.pattern.measureById(r.measureId)!.noteById(r.noteId)!])
            NoteSelection(measureId: r.measureId, noteId: n.id),
      };
      _commitGraceChange(
        state.pattern.copyWith(measures: measures, modifiedAt: _now),
        selected,
      );
      return null;
    } on ArgumentError {
      return 'The original notes no longer fit here. Move the flam or clear conflicting hits before restoring it.';
    }
  }

  String? _replaceGraceNotes(
    Measure measure,
    Set<String> removed,
    List<DrumNote> replacement,
  ) {
    try {
      _checkGraceRestConflicts(measure, replacement);
      final updated = measure.copyWith(
        notes: [
          for (final n in measure.notes)
            if (!removed.contains(n.id)) n,
          ...replacement,
        ],
      );
      final next = state.pattern.copyWith(
        measures: [
          for (final m in state.pattern.measures)
            if (m.id == updated.id) updated else m,
        ],
        modifiedAt: _now,
      );
      _commitGraceChange(next, {
        for (final n in replacement)
          NoteSelection(measureId: measure.id, noteId: n.id),
      });
      return null;
    } on ArgumentError {
      return 'This flam would collide with another hit. Move or deselect the conflicting notes first.';
    }
  }

  void _checkGraceRestConflicts(Measure measure, List<DrumNote> notes) {
    for (final n in notes) {
      for (final rest in measure.rests) {
        if (rest.instrumentId == n.instrumentId &&
            n.musicalPosition.compareTo(
                  MusicalPosition.fromTicks(rest.tick + rest.durationTicks),
                ) <
                0 &&
            n.musicalEnd.compareTo(MusicalPosition.fromTicks(rest.tick)) > 0) {
          throw ArgumentError('A flam note overlaps an entered rest.');
        }
      }
    }
  }

  void _commitGraceChange(DrumPattern next, Set<NoteSelection> refs) {
    final origin = state.selectionOrigin;
    final range = state.selectionRange;
    final wasLoop = state.loopRange != null;
    _commit(
      next,
      selectedMeasureId: refs.first.measureId,
      selection: refs.first,
      selectedNotes: refs,
    );
    if (wasLoop && origin != null && _isLoopSelectionOrigin(origin)) {
      // A joined pair is one principal ID with preliminary grace attacks. Keep
      // its existing marquee loop instead of treating it as a new single click.
      if (origin == SelectionOrigin.gridNotes && refs.length == 1) {
        final span = selectedNoteSpan(state, refs);
        if (span != null) {
          state = state.copyWith(
            selectionRange: span.onsets,
            loopRange: span.loop,
          );
        }
        return;
      }
      selectNoteRange(
        refs,
        origin: origin,
        rulerRange:
            origin == SelectionOrigin.scoreTime ||
                origin == SelectionOrigin.grid
            ? range
            : null,
      );
    }
  }

  /// Removes only a grace stroke, leaving its principal note intact.
  void removeGraceHit({
    required String measureId,
    required String noteId,
    required String graceHitId,
  }) {
    _editGraceHit(
      measureId: measureId,
      noteId: noteId,
      graceHitId: graceHitId,
      transform: (DrumNote note, GraceHit hit) {
        final GraceGroup? group = note.graceGroup;
        if (group == null) return note;
        final List<GraceHit> remaining = <GraceHit>[
          for (final GraceHit item in group.hits)
            if (item.id != hit.id) item,
        ];
        return remaining.isEmpty
            ? note.copyWith(clearGraceGroup: true)
            : note.copyWith(
                graceGroup: GraceGroup(
                  kind:
                      group.kind == GraceGroupKind.drag && remaining.length == 1
                      ? GraceGroupKind.flam
                      : group.kind,
                  hits: remaining,
                ),
              );
      },
    );
  }

  /// Repositions one flam stroke without changing the linked principal hit.
  void moveGraceHit({
    required String measureId,
    required String noteId,
    required String graceHitId,
    required int delayTicksBefore,
    String? instrumentId,
  }) {
    if (delayTicksBefore <= 0) return;
    _editGraceHit(
      measureId: measureId,
      noteId: noteId,
      graceHitId: graceHitId,
      transform: (DrumNote note, GraceHit hit) {
        final GraceGroup? group = note.graceGroup;
        if (group == null) return note;
        if (group.kind == GraceGroupKind.drag) {
          if (instrumentId == null ||
              group.hits.every((h) => h.instrumentId == instrumentId)) {
            return note;
          }
          return note.copyWith(
            graceGroup: GraceGroup(
              kind: group.kind,
              gainScale: group.gainScale,
              useHitVelocity: group.useHitVelocity,
              principalDelayTicks: group.principalDelayTicks,
              pair: group.pair,
              hits: [
                for (final h in group.hits)
                  h.copyWith(instrumentId: instrumentId),
              ],
            ),
          );
        }
        final GraceHit moved = hit.copyWith(
          delayTicksBefore: delayTicksBefore,
          instrumentId: instrumentId,
        );
        if (group.hits.any(
          (GraceHit other) =>
              other.id != hit.id &&
              other.delayTicksBefore == moved.delayTicksBefore,
        )) {
          return note;
        }
        final List<GraceHit> updated =
            <GraceHit>[
              for (final GraceHit other in group.hits)
                if (other.id == hit.id) moved else other,
            ]..sort(
              (GraceHit a, GraceHit b) =>
                  a.delayTicksBefore.compareTo(b.delayTicksBefore),
            );
        return note.copyWith(
          graceGroup: GraceGroup(
            kind: group.kind,
            gainScale: group.gainScale,
            useHitVelocity: group.useHitVelocity,
            principalDelayTicks: group.principalDelayTicks,
            hits: updated,
            pair: group.pair,
          ),
        );
      },
    );
  }

  void _editGraceHit({
    required String measureId,
    required String noteId,
    required String graceHitId,
    required DrumNote Function(DrumNote note, GraceHit hit) transform,
  }) {
    final Measure? measure = state.pattern.measureById(measureId);
    final DrumNote? principal = measure?.noteById(noteId);
    final GraceGroup? group = principal?.graceGroup;
    if (measure == null || principal == null || group == null) return;
    final GraceHit? hit = group.hits
        .where((GraceHit candidate) => candidate.id == graceHitId)
        .firstOrNull;
    if (hit == null) return;
    final DrumNote updated = transform(principal, hit);
    if (identical(updated, principal)) return;
    final DrumPattern next = state.pattern.copyWith(
      measures: <Measure>[
        for (final Measure item in state.pattern.measures)
          if (item.id != measureId)
            item
          else
            item.copyWith(
              notes: <DrumNote>[
                for (final DrumNote note in item.notes)
                  if (note.id == noteId) updated else note,
              ],
            ),
      ],
      modifiedAt: _now,
    );
    _commit(next, selectedMeasureId: state.selectedMeasureId);
  }

  GraceGroup _graceGroupFor(DrumNote principal, GraceGroupKind kind) {
    final int count = kind.strokeCount;
    // Drag: two 32nd-triplet strokes before the principal; flam stays 1/64.
    final int interval = kind.strokeSpacingTicks;
    return GraceGroup(
      kind: kind,
      hits: <GraceHit>[
        for (var index = 1; index <= count; index++)
          GraceHit(
            id: '${principal.id}-grace-$index',
            instrumentId: principal.instrumentId,
            delayTicksBefore: interval * index,
            velocity: kind == GraceGroupKind.drag
                ? principal.velocity
                : (principal.velocity * .7).round().clamp(1, 127),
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

  /// Manual Linear directions affect shared stem columns, never rhythm or
  /// the automatic hands/feet and drums/cymbals engraving.
  void setSelectedStemDirection(StemDirection direction) {
    if (state.voicing != StaffVoicing.linear) return;
    final Set<NoteSelection> selections = _selectedNoteRefs();
    if (selections.isEmpty) return;
    final Map<String, Set<String>> selectedByMeasure = <String, Set<String>>{};
    for (final NoteSelection selected in selections) {
      selectedByMeasure
          .putIfAbsent(selected.measureId, () => <String>{})
          .add(selected.noteId);
    }
    for (final measure in state.pattern.measures) {
      final ids = selectedByMeasure[measure.id];
      if (ids == null) continue;
      for (final voice in StaffRhythm.plan(
        measure,
        StaffVoicing.linear,
      ).voices) {
        for (final token in voice.tokens) {
          if (token.sourceIds.any(ids.contains)) ids.addAll(token.sourceIds);
        }
      }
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
                    note.copyWith(linearStemDirection: direction),
              ],
            ),
      ],
      modifiedAt: _now,
    );
    if (state.pattern.measures.every(
      (m) => m.notes.every(
        (n) =>
            !(selectedByMeasure[m.id]?.contains(n.id) ?? false) ||
            n.linearStemDirection == direction,
      ),
    )) {
      return;
    }
    _commit(
      next,
      selectedMeasureId: state.selectedMeasureId,
      selection: state.selection,
      selectedNotes: selections,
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
            state.selectionOrigin == SelectionOrigin.scoreTime ||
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

  /// Changes tempo only across the selected measure, restoring the prior tempo
  /// at the next measure boundary.
  void setTempoForMeasure(String measureId, int bpm) {
    final int measureIndex = state.pattern.indexOfMeasure(measureId);
    if (measureIndex < 0) return;
    final int startTick = state.pattern.measures
        .take(measureIndex)
        .fold<int>(
          0,
          (int total, Measure measure) => total + measure.lengthTicks,
        );
    final int endTick =
        startTick + state.pattern.measures[measureIndex].lengthTicks;
    final DrumPattern next = PatternEditing.setTempoSpan(
      pattern: state.pattern,
      startTick: startTick,
      endTick: endTick,
      tempo: bpm,
      now: _now,
    );
    if (identical(next, state.pattern)) return;
    _commit(next, selectedMeasureId: state.selectedMeasureId);
  }

  /// Применяет относительное изменение темпа через общую проверку setTempo.
  void incrementTempo(int delta) => setTempo(state.pattern.tempo + delta);

  /// Counts notes that will stop fitting in the selected measure and any
  /// following measures that inherit its current meter.
  int notesOutsideSelectedMeasure(TimeSignature nextSignature) {
    final int selectedIndex = state.pattern.indexOfMeasure(
      state.selectedMeasureId,
    );
    if (selectedIndex < 0) return 0;
    final TimeSignature inheritedSignature =
        state.pattern.measures[selectedIndex].timeSignature;
    var affected = 0;
    for (
      var index = selectedIndex;
      index < state.pattern.measureCount;
      index++
    ) {
      final Measure measure = state.pattern.measures[index];
      if (index > selectedIndex &&
          measure.timeSignature != inheritedSignature) {
        break;
      }
      affected += measure.notesOutside(nextSignature);
    }
    return affected;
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

  void clearTupletArea() {
    if (state.tupletArea == null) return;
    state = state.copyWith(clearTupletArea: true);
  }

  void selectTupletArea(TimelineRangeSelection range, Set<String> instruments) {
    state = state.copyWith(
      tupletArea: range,
      tupletAreaInstruments: Set.unmodifiable(instruments),
    );
  }

  /// Remembers the one-beat ruler target used by B + right-click.
  void selectInputGridArea(TimelineRangeSelection range) {
    state = state.copyWith(inputGridArea: range);
  }

  void clearInputGridArea() {
    if (state.inputGridArea == null) return;
    state = state.copyWith(clearInputGridArea: true);
  }

  bool get canMakeTuplet =>
      state.tupletArea != null ||
      selectedTupletGroups.isNotEmpty ||
      _selectedNoteRefs()
              .map((r) {
                final note = state.pattern
                    .measureById(r.measureId)!
                    .noteById(r.noteId)!;
                return '${r.measureId}:${note.musicalPosition}';
              })
              .toSet()
              .length >=
          2;

  List<({String measureId, TupletHint group})> get selectedTupletGroups {
    final refs = _selectedNoteRefs();
    var offset = 0;
    final result = <({String measureId, TupletHint group})>[];
    for (final bar in state.pattern.measures) {
      for (final group in bar.notation.tuplets.where(
        (g) => (g.localGrid || g.independent),
      )) {
        final selected = refs.any((r) {
          final n = r.measureId == bar.id ? bar.noteById(r.noteId) : null;
          return n != null &&
              group.contains(n.musicalPosition) &&
              group.includes(n);
        });
        final area = state.tupletArea;
        final inArea =
            area != null &&
            math.min(area.startTick, area.endTick) <
                offset + group.end.approximateTicks &&
            math.max(area.startTick, area.endTick) >
                offset + group.start.approximateTicks &&
            (state.tupletAreaInstruments.isEmpty ||
                group.instruments.isEmpty ||
                group.instruments.any(state.tupletAreaInstruments.contains));
        if (selected || inArea) result.add((measureId: bar.id, group: group));
      }
      offset += bar.lengthTicks;
    }
    return result;
  }

  List<({String measureId, TupletHint group})> get selectedInputGrids {
    final area = state.inputGridArea;
    if (area == null) return const [];
    var offset = 0;
    final groups = <({String measureId, TupletHint group})>[];
    for (final bar in state.pattern.measures) {
      for (final g in TupletGrid.groups(bar)) {
        if (math.min(area.startTick, area.endTick) <
                offset + g.end.approximateTicks &&
            math.max(area.startTick, area.endTick) >
                offset + g.start.approximateTicks) {
          groups.add((measureId: bar.id, group: g));
        }
      }
      offset += bar.lengthTicks;
    }
    return groups;
  }

  String? setRulerInputGrid({
    int actual = 3,
    int normal = 2,
    int? subdivision,
    bool remove = false,
  }) {
    final area = state.inputGridArea;
    if (area == null) return 'Choose a beat on the ruler with B + right-click.';
    final selected = selectedInputGrids;
    if ((remove || subdivision != null) && selected.isEmpty) return null;
    final bars = <Measure>[];
    var offset = 0;
    try {
      for (final bar in state.pattern.measures) {
        final from = math.max(
          0.0,
          math.min(area.startTick, area.endTick) - offset,
        );
        final to = math.min(
          bar.lengthTicks.toDouble(),
          math.max(area.startTick, area.endTick) - offset,
        );
        offset += bar.lengthTicks;
        if (from >= to) {
          bars.add(bar);
          continue;
        }
        final touched = selected
            .where((g) => g.measureId == bar.id)
            .map((g) => g.group)
            .toSet();
        final grids = <TupletHint>[
          for (final g in bar.notation.inputGrids)
            if (!touched.contains(g))
              g
            else if (subdivision != null)
              g.copyWith(subdivision: subdivision),
        ];
        final hints = <TupletHint>[
          for (final g in bar.notation.tuplets)
            if (!g.localGrid || !touched.contains(g))
              g
            else if (bar.notes.any(
              (n) => g.includes(n) && g.contains(n.musicalPosition),
            ))
              g.copyWith(
                localGrid: false,
                memberIds: bar.notes
                    .where(
                      (n) => g.includes(n) && g.contains(n.musicalPosition),
                    )
                    .map((n) => n.id)
                    .toList(),
              ),
        ];
        if (subdivision != null) {
          for (final g in touched.where(
            (g) => !bar.notation.inputGrids.contains(g),
          )) {
            grids.add(g.copyWith(subdivision: subdivision));
          }
        } else if (!remove) {
          final span = MusicalPosition.fromTicks((to - from).round())
              .dividedBy(normal);
          if (!span.isWholeTick ||
              !TupletEditing.bases.contains(span.wholeTicks)) {
            return 'Select a range of $normal ordinary note values (whole through 64th).';
          }
          grids.add(
            TupletHint(
              start: MusicalPosition.fromTicks(from.round()),
              baseDuration: span.wholeTicks,
              actualCount: actual,
              normalCount: normal,
              subdivision: _localSubdivisionForGrid(
                baseDuration: span.wholeTicks,
                actualCount: actual,
                normalCount: normal,
                grid: state.grid,
              ),
              localGrid: true,
            ),
          );
        }
        bars.add(
          bar.copyWith(
            notation: bar.notation.copyWith(tuplets: hints, inputGrids: grids),
          ),
        );
      }
      _commit(
        state.pattern.copyWith(measures: bars, modifiedAt: _now),
        selectedMeasureId: state.selectedMeasureId,
      );
      return null;
    } on ArgumentError catch (e) {
      return e.message?.toString() ?? 'This local grid is not available.';
    }
  }

  int _localSubdivisionForGrid({
    required int baseDuration,
    required int actualCount,
    required int normalCount,
    required GridSubdivision grid,
  }) {
    // Grid specifies the written value. The N:M ratio converts it to an exact
    // performed step afterwards; odd tuplets can legitimately be <60 ticks.
    final requested = grid.straightEquivalent.tickStep;
    var subdivision = 1;
    while (baseDuration ~/ subdivision > requested &&
        baseDuration ~/ (subdivision * 2) >= 60) {
      subdivision *= 2;
    }
    return subdivision;
  }

  /// Only genuinely entered/moved notes acquire musical interpretation from an
  /// entry region. Changing a grid alone must never reinterpret existing notes.
  DrumPattern _interpretLocalInput(DrumPattern next) {
    return next.copyWith(
      measures: [
        for (final bar in next.measures)
          (() {
            final before = state.pattern.measureById(bar.id);
            if (before == null ||
                bar.notation.inputGrids.isEmpty ||
                !listEquals(before.notation.tuplets, bar.notation.tuplets) ||
                identical(before.notes, bar.notes)) {
              return bar;
            }
            final hints = [...bar.notation.tuplets];
            var changed = false;
            for (final note in bar.notes) {
              final old = before.noteById(note.id);
              if (old != null &&
                  old.musicalPosition == note.musicalPosition &&
                  old.instrumentId == note.instrumentId) {
                continue;
              }
              final grid = bar.notation.inputGrids
                  .where(
                    (g) =>
                        g.contains(note.musicalPosition) &&
                        TupletGrid.snapIn(g, note.musicalPosition) ==
                            note.musicalPosition,
                  )
                  .firstOrNull;
              if (grid == null) continue;
              // A legacy explicit group owns the pre-existing attacks. New
              // input in another grid must not silently join that old ratio.
              for (var j = hints.length - 1; j >= 0; j--) {
                final hint = hints[j];
                if (!hint.localGrid &&
                    hint.memberIds.isEmpty &&
                    hint.start.compareTo(grid.end) < 0 &&
                    hint.end.compareTo(grid.start) > 0 &&
                    (hint.instruments.isEmpty ||
                        hint.instruments.contains(note.instrumentId))) {
                  final members = before.notes
                      .where(
                        (n) =>
                            hint.contains(n.musicalPosition) &&
                            hint.includes(n),
                      )
                      .map((n) => n.id)
                      .toList();
                  if (members.isEmpty) {
                    hints.removeAt(j);
                  } else {
                    hints[j] = hint.copyWith(memberIds: members);
                  }
                }
              }
              for (var j = hints.length - 1; j >= 0; j--) {
                final hint = hints[j];
                if (hint.memberIds.contains(note.id)) {
                  final kept = hint.memberIds
                      .where((id) => id != note.id)
                      .toList();
                  if (kept.isEmpty) {
                    hints.removeAt(j);
                  } else {
                    hints[j] = hint.copyWith(memberIds: kept);
                  }
                }
              }
              final i = hints.indexWhere(
                (h) =>
                    !h.localGrid &&
                    h.memberIds.isNotEmpty &&
                    h.start == grid.start &&
                    h.end == grid.end &&
                    h.actualCount == grid.actualCount &&
                    h.normalCount == grid.normalCount &&
                    h.instruments.contains(note.instrumentId),
              );
              if (i >= 0) {
                hints[i] = hints[i].copyWith(
                  memberIds: {...hints[i].memberIds, note.id}.toList(),
                );
              } else {
                hints.add(
                  TupletHint(
                    start: grid.start,
                    baseDuration: grid.baseDuration,
                    actualCount: grid.actualCount,
                    normalCount: grid.normalCount,
                    independent: true,
                    instruments: [note.instrumentId],
                    memberIds: [note.id],
                  ),
                );
              }
              changed = true;
            }
            if (!changed) return bar;
            return bar.copyWith(
              notation: bar.notation.copyWith(tuplets: hints),
            );
          })(),
      ],
    );
  }

  String? makeSelectedTriplets() {
    final refs = _selectedNoteRefs();
    if (refs.isEmpty) {
      return 'Select two successive attacks or complete groups of three.';
    }
    final measures = <Measure>[];
    try {
      for (final bar in state.pattern.measures) {
        final ids = refs
            .where((r) => r.measureId == bar.id)
            .map((r) => r.noteId)
            .toSet();
        if (ids.isEmpty) {
          measures.add(bar);
          continue;
        }
        final chosen = bar.notes.where((n) => ids.contains(n.id)).toList();
        final positions = chosen.map((n) => n.musicalPosition).toSet().toList()
          ..sort();
        final groupSize = positions.length == 2 ? 2 : 3;
        if (positions.isEmpty || positions.length % groupSize != 0) {
          return 'Select two successive attacks or complete groups of three in each measure.';
        }
        final updates = <String, DrumNote>{};
        final hints = <TupletHint>[];
        for (var i = 0; i < positions.length; i += groupSize) {
          final start = positions[i];
          final step = positions[i + 1] - start;
          if (!step.isWholeTick ||
              ![960, 480, 240, 120, 60].contains(step.wholeTicks) ||
              (groupSize == 3 && positions[i + 2] - positions[i + 1] != step)) {
            return 'Choose three equally spaced straight attacks of the same value.';
          }
          final unit = (step * 2).dividedBy(3);
          final groupPositions = positions.sublist(i, i + groupSize).toSet();
          final members = chosen
              .where((n) => groupPositions.contains(n.musicalPosition))
              .toList();
          var hint = TupletHint(
            start: start,
            baseDuration: step.wholeTicks,
            instruments: members.map((n) => n.instrumentId).toSet().toList(),
            memberIds: members.map((n) => n.id).toList(),
          );
          if (hint.end.compareTo(MusicalPosition.fromTicks(bar.lengthTicks)) >
              0) {
            return 'The triplet must fit inside the measure.';
          }
          for (final old in bar.notation.tuplets) {
            if (old.start.compareTo(hint.end) >= 0 ||
                old.end.compareTo(hint.start) <= 0) {
              continue;
            }
            if (old.start != hint.start ||
                old.baseDuration != hint.baseDuration ||
                old.actualCount != 3 ||
                old.normalCount != 2) {
              return 'This conversion overlaps an existing triplet group.';
            }
            hint = TupletHint(
              start: hint.start,
              baseDuration: hint.baseDuration,
              instruments: old.instruments.isEmpty
                  ? const []
                  : {...old.instruments, ...hint.instruments}.toList(),
              memberIds: {
                ...hint.memberIds,
                for (final note in bar.notes)
                  if (old.contains(note.musicalPosition) && old.includes(note))
                    note.id,
              }.toList(),
            );
          }
          // The missing third member is silence, not a new source event. Let the
          // shared tuplet plan engrave it, but never overwrite an unrelated hit.
          if (groupSize == 2 &&
              bar.notes.any(
                (n) =>
                    !ids.contains(n.id) &&
                    (hint.instruments.isEmpty ||
                        hint.instruments.contains(n.instrumentId)) &&
                    n.musicalPosition.compareTo(hint.end) < 0 &&
                    n.musicalEnd.compareTo(start + unit * 2) > 0,
              )) {
            return 'The final triplet rest would overlap an unselected note.';
          }
          hints.add(hint);
          for (var j = 0; j < groupSize; j++) {
            for (final note in chosen.where(
              (n) => n.musicalPosition == positions[i + j],
            )) {
              if (note.durationIsExplicit && note.musicalDuration != step) {
                return 'Choose three straight attacks with the same written duration.';
              }
              final p = start + unit * j;
              // Only selected events move; unrelated attacks are never shifted.
              if (bar.notes.any(
                (n) =>
                    !ids.contains(n.id) &&
                    n.instrumentId == note.instrumentId &&
                    n.musicalPosition.compareTo(p + unit) < 0 &&
                    n.musicalEnd.compareTo(p) > 0,
              )) {
                return 'The triplet would overlap an unselected note of the same instrument.';
              }
              updates[note.id] = note.copyWith(
                tick: p.approximateTicks.round(),
                exactPosition: p,
                durationTicks: unit.approximateTicks.round(),
                exactDuration: unit,
                durationIsExplicit: true,
                tieToNext: false,
              );
            }
          }
        }
        final notes = [for (final n in bar.notes) updates[n.id] ?? n];
        measures.add(
          bar.copyWith(
            notes: notes,
            rests: PatternEditing.restsAfterNotes(bar.rests, updates.values),
            notation: bar.notation.copyWith(
              tuplets: [
                for (final h in bar.notation.tuplets)
                  if (!hints.any(
                    (n) =>
                        h.start.compareTo(n.end) < 0 &&
                        h.end.compareTo(n.start) > 0,
                  ))
                    h,
                ...hints,
              ],
            ),
          ),
        );
      }
      _commit(
        state.pattern.copyWith(measures: measures, modifiedAt: _now),
        selectedMeasureId: state.selectedMeasureId,
        selectedNotes: refs,
      );
      selectNoteRange(
        refs,
        origin: state.selectionOrigin ?? SelectionOrigin.scoreObjects,
      );
      return null;
    } on ArgumentError {
      return 'This selection cannot form a valid triplet. Check rolls and overlapping events.';
    }
  }

  String? makeSelectedTuplet(int actual, int normal) {
    final refs = _selectedNoteRefs();
    if (!canMakeTuplet) return 'Select notes or a time area first.';
    final area = state.tupletArea;
    var offset = 0;
    final bars = <Measure>[];
    try {
      for (final bar in state.pattern.measures) {
        final ids = refs
            .where((r) => r.measureId == bar.id)
            .map((r) => r.noteId)
            .toSet();
        final instruments = area == null
            ? <String>{
                for (final n in bar.notes.where((n) => ids.contains(n.id)))
                  if (state.expandedInstrumentFamilies.contains(
                    DrumKit.familyId(n.instrumentId),
                  ))
                    n.instrumentId
                  else
                    ...DrumKit.members(n.instrumentId),
              }
            : state.tupletAreaInstruments;
        final from = area == null
            ? null
            : math.max(0.0, math.min(area.startTick, area.endTick) - offset);
        final to = area == null
            ? null
            : math.min(
                bar.lengthTicks.toDouble(),
                math.max(area.startTick, area.endTick) - offset,
              );
        if (area == null ? ids.isEmpty : from! >= to!) {
          bars.add(bar);
        } else {
          bars.add(
            TupletEditing.apply(
              bar,
              actual: actual,
              normal: normal,
              selectedIds: ids,
              instruments: instruments.isEmpty
                  ? state.visibleNoteInstrumentIds.toList()
                  : instruments.toList(),
              start: from == null
                  ? null
                  : MusicalPosition.fromTicks(from.round()),
              end: to == null ? null : MusicalPosition.fromTicks(to.round()),
            ),
          );
        }
        offset += bar.lengthTicks;
      }
      _commit(
        state.pattern.copyWith(measures: bars, modifiedAt: _now),
        selectedMeasureId: state.selectedMeasureId,
        selectedNotes: refs,
      );
      if (refs.isNotEmpty) {
        selectNoteRange(
          refs,
          origin: state.selectionOrigin ?? SelectionOrigin.scoreObjects,
        );
      }
      return null;
    } on ArgumentError catch (e) {
      return e.message?.toString() ?? 'This group cannot be applied.';
    }
  }

  String? editSelectedTuplets({
    int? subdivision,
    bool remove = false,
    bool quantize = false,
    bool restoreLocalGrid = false,
  }) {
    final selected = selectedTupletGroups;
    if (selected.isEmpty) return 'Select a local group first.';
    try {
      final bars = <Measure>[];
      for (final bar in state.pattern.measures) {
        final groups = selected
            .where((v) => v.measureId == bar.id)
            .map((v) => v.group)
            .toSet();
        if (groups.isEmpty) {
          bars.add(bar);
          continue;
        }
        final notes = <DrumNote>[];
        for (final n in bar.notes) {
          final belongs = groups.any(
            (g) => g.contains(n.musicalPosition) && g.includes(n),
          );
          if (!belongs) {
            notes.add(n);
            continue;
          }
          final p = quantize
              ? MusicalPosition.fromTicks(
                  RhythmCalculator.snapTick(
                    tick: n.tick,
                    grid: state.grid,
                    timeSignature: bar.timeSignature,
                  ),
                )
              : n.musicalPosition;
          var length = n.musicalDuration;
          if (quantize) {
            length = MusicalPosition.fromTicks(
              math.min(state.grid.tickStep, bar.lengthTicks - p.wholeTicks),
            );
          }
          notes.add(
            n.copyWith(
              tick: p.approximateTicks.round(),
              exactPosition: p,
              durationTicks: length.approximateTicks.round(),
              exactDuration: length,
              durationIsExplicit: quantize ? false : n.durationIsExplicit,
            ),
          );
        }
        bars.add(
          bar.copyWith(
            notes: notes,
            rests: PatternEditing.restsAfterNotes(bar.rests, notes),
            notation: bar.notation.copyWith(
              tuplets: [
                for (final g in bar.notation.tuplets)
                  if (!groups.contains(g))
                    g
                  else if (!quantize &&
                      (!remove ||
                          bar.notes.any(
                            (n) =>
                                g.includes(n) && g.contains(n.musicalPosition),
                          )))
                    g.copyWith(
                      subdivision: subdivision,
                      localGrid: remove
                          ? false
                          : subdivision != null || restoreLocalGrid
                          ? true
                          : null,
                      memberIds: remove
                          ? bar.notes
                                .where(
                                  (n) =>
                                      g.includes(n) &&
                                      g.contains(n.musicalPosition),
                                )
                                .map((n) => n.id)
                                .toList()
                          : null,
                    ),
              ],
            ),
          ),
        );
      }
      _commit(
        state.pattern.copyWith(measures: bars, modifiedAt: _now),
        selectedMeasureId: state.selectedMeasureId,
        selectedNotes: _selectedNoteRefs(),
      );
      return null;
    } on ArgumentError catch (e) {
      return e.message?.toString() ?? 'The operation would create a conflict.';
    }
  }

  String? toggleSelectedTies() {
    final refs = _selectedNoteRefs();
    if (refs.isEmpty) return 'Select consecutive notes of the same instrument.';
    final pattern = state.pattern;
    final selected = <({Measure bar, DrumNote note, int offset})>[];
    var offset = 0;
    for (final bar in pattern.measures) {
      for (final n in bar.notes) {
        if (refs.contains(NoteSelection(measureId: bar.id, noteId: n.id))) {
          selected.add((bar: bar, note: n, offset: offset));
        }
      }
      offset += bar.lengthTicks;
    }
    final updates = <String, DrumNote>{};
    if (selected.any((v) => v.note.tieToNext)) {
      for (final v in selected) {
        updates[v.note.id] = v.note.copyWith(tieToNext: false);
      }
    } else {
      final byInstrument =
          <String, List<({Measure bar, DrumNote note, int offset})>>{};
      for (final v in selected) {
        byInstrument.putIfAbsent(v.note.instrumentId, () => []).add(v);
      }
      for (final values in byInstrument.values) {
        values.sort(
          (a, b) => (a.offset + a.note.tick).compareTo(b.offset + b.note.tick),
        );
        for (var i = 0; i + 1 < values.length; i++) {
          final a = values[i], b = values[i + 1];
          final end = StaffRhythm.engravedNoteEndPositions(
            a.bar,
            state.voicing,
          )[a.note.id]!;
          if (MusicalPosition.fromTicks(a.offset) + end !=
                  MusicalPosition.fromTicks(b.offset) +
                      b.note.musicalPosition ||
              a.note.roll != null ||
              b.note.roll != null ||
              b.note.graceGroup != null) {
            return 'Ties require contiguous notes of one instrument without intervening rests, rolls or grace attacks.';
          }
          final duration = end - a.note.musicalPosition;
          updates[a.note.id] = a.note.copyWith(
            tieToNext: true,
            durationIsExplicit: true,
            durationTicks: duration.approximateTicks.round(),
            exactDuration: duration,
          );
        }
      }
      if (updates.isEmpty) {
        return 'Select at least two consecutive notes of the same instrument.';
      }
    }
    final next = pattern.copyWith(
      measures: [
        for (final bar in pattern.measures)
          bar.copyWith(notes: [for (final n in bar.notes) updates[n.id] ?? n]),
      ],
      modifiedAt: _now,
    );
    // Reject links that would skip a non-selected attack.
    final resolved = RhythmicPerformance(next).ties
        .map((t) => t.from.id)
        .toSet();
    if (updates.values.any((n) => n.tieToNext && !resolved.contains(n.id))) {
      return 'A tie cannot skip an intervening attack.';
    }
    _commit(
      next,
      selectedMeasureId: state.selectedMeasureId,
      selectedNotes: refs,
    );
    return null;
  }

  void setTripletFeel(TripletFeel feel) {
    final ids = state.selectedMeasureIds;
    final indexes = [
      for (var i = 0; i < state.pattern.measures.length; i++)
        if (ids.contains(state.pattern.measures[i].id)) i,
    ];
    final first = indexes.isEmpty
        ? state.pattern.indexOfMeasure(state.selectedMeasureId)
        : indexes.first;
    final last = indexes.isEmpty ? first : indexes.last;
    final performance = RhythmicPerformance(state.pattern);
    final measures = [...state.pattern.measures];
    if (indexes.length > 1) {
      for (var i = first; i <= last; i++) {
        measures[i] = measures[i].copyWith(
          notation: measures[i].notation.copyWith(tripletFeel: feel),
        );
      }
      if (last + 1 < measures.length) {
        measures[last + 1] = measures[last + 1].copyWith(
          notation: measures[last + 1].notation.copyWith(
            tripletFeel: performance.feelAtMeasure(last + 1),
          ),
        );
      }
    } else {
      measures[first] = measures[first].copyWith(
        notation: measures[first].notation.copyWith(tripletFeel: feel),
      );
    }
    _commit(
      state.pattern.copyWith(measures: measures, modifiedAt: _now),
      selectedMeasureId: state.selectedMeasureId,
    );
  }

  /// Saved, undoable interpretation; does not edit musical events.
  void setMeasureNotation(String measureId, NotationSettings settings) {
    final measure = state.pattern.measureById(measureId);
    if (measure == null) return;
    settings.validate(measure.timeSignature);
    _commit(
      state.pattern.copyWith(
        measures: [
          for (final m in state.pattern.measures)
            if (m.id == measureId) m.copyWith(notation: settings) else m,
        ],
        modifiedAt: _now,
      ),
      selectedMeasureId: measureId,
      clearSelection: true,
    );
  }

  /// Меняет только сетку будущего ввода: уже записанные тики не квантуются заново.
  void setGrid(GridSubdivision grid) {
    final bool globalGridChanged = grid != state.grid;
    final Map<String, Set<TupletHint>> targeted = <String, Set<TupletHint>>{};
    for (final target in selectedInputGrids) {
      targeted
          .putIfAbsent(target.measureId, () => <TupletHint>{})
          .add(target.group);
    }
    if (targeted.isEmpty) {
      if (!globalGridChanged) return;
      state = state.copyWith(
        grid: grid,
        pattern: state.pattern.copyWith(grid: grid, modifiedAt: _now),
      );
      return;
    }

    var localGridChanged = false;
    final List<Measure> measures = <Measure>[
      for (final Measure measure in state.pattern.measures)
        (() {
          final Set<TupletHint>? groups = targeted[measure.id];
          if (groups == null) return measure;
          bool measureChanged = false;
          List<TupletHint> update(List<TupletHint> source) {
            return <TupletHint>[
              for (final TupletHint group in source)
                if (!groups.contains(group))
                  group
                else
                  (() {
                    final int subdivision = _localSubdivisionForGrid(
                      baseDuration: group.baseDuration,
                      actualCount: group.actualCount,
                      normalCount: group.normalCount,
                      grid: grid,
                    );
                    final bool changed = subdivision != group.subdivision;
                    measureChanged |= changed;
                    localGridChanged |= changed;
                    return changed
                        ? group.copyWith(subdivision: subdivision)
                        : group;
                  })(),
            ];
          }

          final List<TupletHint> inputGrids = update(
            measure.notation.inputGrids,
          );
          final List<TupletHint> tuplets = update(measure.notation.tuplets);
          if (!measureChanged) return measure;
          return measure.copyWith(
            notation: measure.notation.copyWith(
              inputGrids: inputGrids,
              tuplets: tuplets,
            ),
          );
        })(),
    ];

    final DrumPattern next = state.pattern.copyWith(
      grid: grid,
      measures: measures,
      modifiedAt: localGridChanged || globalGridChanged
          ? _now
          : state.pattern.modifiedAt,
    );
    if (localGridChanged) {
      _commit(next, selectedMeasureId: state.selectedMeasureId);
      state = state.copyWith(grid: grid);
    } else if (globalGridChanged) {
      state = state.copyWith(grid: grid, pattern: next);
    }
  }

  void setGridMode(GridMode mode) {
    final GridSubdivision grid = state.grid.withMode(mode);
    if (grid == state.grid) return;
    // MODE is global only. A selected local tuplet grid is controlled by GRID.
    state = state.copyWith(
      grid: grid,
      pattern: state.pattern.copyWith(grid: grid, modifiedAt: _now),
    );
  }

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
    final TimeSignature signature = state.pattern.measures.last.timeSignature;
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

  void addMeasureAfterSelection() {
    if (state.selectedMeasureIds.isEmpty) {
      addMeasure();
      return;
    }
    final int lastIndex = state.pattern.measures.indexWhere(
      (Measure measure) => state.selectedMeasureIds.contains(measure.id),
    );
    var targetIndex = lastIndex;
    for (
      var index = lastIndex + 1;
      index < state.pattern.measureCount;
      index++
    ) {
      if (state.selectedMeasureIds.contains(state.pattern.measures[index].id)) {
        targetIndex = index;
      }
    }
    if (targetIndex < 0) {
      addMeasure();
    } else {
      addMeasureAfter(state.pattern.measures[targetIndex].id);
    }
  }

  /// Заменяет сессию, очищает Undo/Redo и показывает инструменты загруженной партии.
  void openPattern(DrumPattern pattern) {
    // Resolve legacy technique-only notes to physical variants without touching
    // timing or IDs. Keep a colliding legacy bar intact rather than lose a hit.
    List<DrumNote> canonicalNotes(List<DrumNote> notes) {
      final resolved = [
        for (final n in notes)
          if (DrumKit.requireById(
            DrumKit.variantId(n.instrumentId, n.technique),
          ).supportsArticulation(n.articulation))
            (DrumKit.variantId(n.instrumentId, n.technique) == n.instrumentId
                ? n
                : n.copyWith(technique: n.technique))
          else
            n,
      ];
      final cells = <String>{};
      for (final n in resolved) {
        if (!cells.add('${n.instrumentId}|${n.musicalPosition}')) return notes;
      }
      return resolved;
    }

    pattern = pattern.copyWith(
      measures: [
        for (final m in pattern.measures)
          m.copyWith(notes: canonicalNotes(m.notes)),
      ],
      variations: [
        for (final v in pattern.variations)
          v.copyWith(
            notesByMeasureId: {
              for (final e in v.notesByMeasureId.entries)
                e.key: canonicalNotes(e.value),
            },
          ),
      ],
    );
    pattern = pattern.copyWith(
      kitInstrumentIds: pattern.effectiveKitInstrumentIds,
    );
    _history.clear();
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
    setMeasuresSection(<String>{measureId}, sectionName);
  }

  /// Assigns or clears a section across selected measures as one undoable edit.
  void setMeasuresSection(Set<String> measureIds, String? sectionName) {
    if (measureIds.isEmpty) return;
    final String? normalized = sectionName?.trim();
    final String? value = normalized == null || normalized.isEmpty
        ? null
        : normalized;
    final bool renameOnlyUntitledSection =
        value != null &&
        state.pattern.sections.length == 1 &&
        state.pattern.sections.single.name == null;
    final Set<String> targets = renameOnlyUntitledSection
        ? state.pattern.measures.map((Measure measure) => measure.id).toSet()
        : measureIds;
    final measures = [...state.pattern.measures];
    var changed = false;
    for (var index = 0; index < measures.length; index++) {
      final Measure target = measures[index];
      if (!targets.contains(target.id) || target.sectionName == value) continue;
      measures[index] = target.copyWith(
        sectionName: value,
        clearSectionName: value == null,
      );
      changed = true;
    }
    if (!changed) return;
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
  Measure _remapCopiedTuplets(Measure source, Measure copy) {
    final ids = {
      for (var i = 0; i < source.notes.length; i++)
        source.notes[i].id: copy.notes[i].id,
    };
    return copy.copyWith(
      notation: source.notation.copyWith(
        tuplets: [
          for (final g in source.notation.tuplets)
            if (g.localGrid ||
                g.memberIds.isEmpty ||
                g.memberIds.any(ids.containsKey))
              g.copyWith(memberIds: [for (final id in g.memberIds) ?ids[id]]),
        ],
      ),
    );
  }

  void duplicateMeasure([String? measureId]) {
    final int sourceIndex = measureId == null
        ? state.selectedMeasureIndex
        : state.pattern.indexOfMeasure(measureId);
    if (sourceIndex < 0) return;
    final Measure source = state.pattern.measures[sourceIndex];
    final Map<String, String> duplicatedDynamicGroups = <String, String>{};
    var copy = Measure(
      id: IdFactory.next('measure'),
      timeSignature: source.timeSignature,
      notation: source.notation,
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
            stemDirection: n.stemDirection,
            linearStemDirection: n.linearStemDirection,
            tieToNext: n.tieToNext && n.endTick < source.lengthTicks,
            dynamicMark: n.dynamicMark,
            dynamicGroupId: n.dynamicGroupId == null
                ? null
                : duplicatedDynamicGroups.putIfAbsent(
                    n.dynamicGroupId!,
                    () => IdFactory.next('dynamic'),
                  ),
            dynamicBaseVelocity: n.dynamicBaseVelocity,
            articulationBaseArticulation: n.articulationBaseArticulation,
            articulationBaseVelocity: n.articulationBaseVelocity,
            graceGroup: _cloneGraceGroup(n.graceGroup),
            exactPosition: n.exactPosition,
            exactDuration: n.exactDuration,
            durationIsExplicit: n.durationIsExplicit,
          ),
      ],
      rests: [
        for (final StaffRest rest in source.rests)
          StaffRest(
            id: IdFactory.next('rest'),
            instrumentId: rest.instrumentId,
            tick: rest.tick,
            durationTicks: rest.durationTicks,
          ),
      ],
    );
    copy = _remapCopiedTuplets(source, copy);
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
    final String sourceName =
        state.pattern.measures[targetIndex].sectionName ?? 'Untitled section';

    int start = targetIndex;
    while (start > 0 &&
        (state.pattern.measures[start - 1].sectionName ?? 'Untitled section') ==
            sourceName) {
      start--;
    }
    int end = targetIndex;
    while (end + 1 < state.pattern.measureCount &&
        (state.pattern.measures[end + 1].sectionName ?? 'Untitled section') ==
            sourceName) {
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

    final List<Measure> sourceMeasures = state.pattern.measures.sublist(
      start,
      end + 1,
    );
    final List<Measure> copies = [
      for (final Measure source in sourceMeasures)
        Measure(
          id: IdFactory.next('measure'),
          timeSignature: source.timeSignature,
          notation: source.notation,
          rests: [
            for (final r in source.rests)
              StaffRest(
                id: IdFactory.next('rest'),
                instrumentId: r.instrumentId,
                tick: r.tick,
                durationTicks: r.durationTicks,
              ),
          ],
          sectionName: copyName,
          teacherNote: source.teacherNote,
          notes: [
            for (final DrumNote note in source.notes)
              _cloneNote(
                note,
                preserveTie:
                    note.endTick < source.lengthTicks ||
                    source != sourceMeasures.last,
              ),
          ],
        ),
    ];
    for (var i = 0; i < copies.length; i++) {
      copies[i] = _remapCopiedTuplets(sourceMeasures[i], copies[i]);
    }
    final List<Measure> measures = [...state.pattern.measures]
      ..insertAll(end + 1, copies);
    final List<PatternVariation> variations = <PatternVariation>[
      for (final PatternVariation variation in state.pattern.variations)
        variation.copyWith(
          notesByMeasureId: <String, List<DrumNote>>{
            ...variation.notesByMeasureId,
            for (var index = 0; index < sourceMeasures.length; index++)
              copies[index].id: [
                for (final DrumNote note in variation.notesFor(
                  sourceMeasures[index],
                ))
                  _cloneNote(
                    note,
                    preserveTie:
                        note.endTick < sourceMeasures[index].lengthTicks ||
                        index + 1 < sourceMeasures.length,
                  ),
              ],
          },
        ),
    ];
    final int insertionTick = state.pattern.measures
        .take(end + 1)
        .fold<int>(0, (tick, measure) => tick + measure.lengthTicks);
    final List<({int tick, int bpm})> copiedTempoPoints =
        <({int tick, int bpm})>[];
    var sourceTick = state.pattern.measures
        .take(start)
        .fold<int>(0, (tick, measure) => tick + measure.lengthTicks);
    var copyTick = insertionTick;
    for (final Measure source in sourceMeasures) {
      copiedTempoPoints.add((
        tick: copyTick,
        bpm: state.pattern.tempoAtTick(sourceTick),
      ));
      for (final TempoRegion region in state.pattern.tempoRegions) {
        if (region.startTick <= sourceTick) continue;
        if (region.startTick >= sourceTick + source.lengthTicks) break;
        copiedTempoPoints.add((
          tick: copyTick + region.startTick - sourceTick,
          bpm: region.bpm,
        ));
      }
      sourceTick += source.lengthTicks;
      copyTick += source.lengthTicks;
    }
    final List<TempoRegion> relocatedTempo = _relocateTempoRegions(
      state.pattern.measures,
      measures,
      state.pattern.tempoRegions,
      defaultTempo: state.pattern.tempo,
    );
    final List<TempoRegion> tempoRegions = _mergeTempoPoints(
      relocatedTempo,
      copiedTempoPoints,
      endTick: measures.fold<int>(
        0,
        (tick, measure) => tick + measure.lengthTicks,
      ),
      defaultTempo: state.pattern.tempo,
    );
    _commit(
      state.pattern.copyWith(
        measures: measures,
        variations: variations,
        tempoRegions: tempoRegions,
        modifiedAt: _now,
      ),
      selectedMeasureId: copies.first.id,
      clearSelection: true,
    );
  }

  /// Merge a section into its previous neighbour (or next for the first).
  /// Only labels change; all measures, musical events and IDs stay intact.
  void removeSectionBoundary(String firstMeasureId) {
    final sections = state.pattern.sections;
    final index = sections.indexWhere(
      (s) => s.firstMeasureId == firstMeasureId,
    );
    if (index < 0 || sections.length < 2) return;
    final section = sections[index];
    final neighbor = sections[index > 0 ? index - 1 : 1];
    final measures = [
      for (var i = 0; i < state.pattern.measureCount; i++)
        if (i >= section.startIndex && i < section.endIndex)
          state.pattern.measures[i].copyWith(
            sectionName: neighbor.name,
            clearSectionName: neighbor.name == null,
          )
        else
          state.pattern.measures[i],
    ];
    _commit(
      state.pattern.copyWith(measures: measures, modifiedAt: _now),
      selectedMeasureId: state.selectedMeasureId,
    );
  }

  void renameSection(String firstMeasureId, String name) {
    final MeasureSection? section = state.pattern.sections
        .where((MeasureSection item) => item.firstMeasureId == firstMeasureId)
        .firstOrNull;
    final String normalized = name.trim();
    if (section == null || normalized.length > 32) return;
    if (normalized.isNotEmpty &&
        state.pattern.sections.any(
          (MeasureSection item) =>
              item.firstMeasureId != firstMeasureId && item.name == normalized,
        )) {
      return;
    }
    final List<Measure> measures = <Measure>[
      for (var i = 0; i < state.pattern.measureCount; i++)
        if (i >= section.startIndex && i < section.endIndex)
          state.pattern.measures[i].copyWith(
            sectionName: normalized,
            clearSectionName: normalized.isEmpty,
          )
        else
          state.pattern.measures[i],
    ];
    _commit(
      state.pattern.copyWith(measures: measures, modifiedAt: _now),
      selectedMeasureId: state.selectedMeasureId,
    );
  }

  /// Names the whole-bar span covered by a time selection as one section.
  void createSectionFromRange(String name, TimelineRangeSelection range) {
    final String normalized = name.trim();
    if (normalized.isEmpty || normalized.length > 32) return;
    final int start = math.min(range.startTick, range.endTick).floor();
    final int end = math.max(range.startTick, range.endTick).ceil();
    var cursor = 0;
    final List<Measure> measures = <Measure>[];
    var included = false;
    for (final Measure measure in state.pattern.measures) {
      final int next = cursor + measure.lengthTicks;
      final bool intersects = next > start && cursor < end;
      if (intersects) {
        measures.add(measure.copyWith(sectionName: normalized));
        included = true;
      } else {
        measures.add(measure);
      }
      cursor = next;
    }
    if (!included || listEquals(measures, state.pattern.measures)) return;
    _commit(
      state.pattern.copyWith(measures: measures, modifiedAt: _now),
      selectedMeasureId: state.selectedMeasureId,
    );
  }

  /// Inserts a new, empty, named section after [afterMeasureId]. Existing
  /// material remains in place and the new section receives one undo entry.
  void createSectionAfter({
    required String afterMeasureId,
    required String name,
    required int measureCount,
    required TimeSignature timeSignature,
  }) {
    final int index = state.pattern.indexOfMeasure(afterMeasureId);
    final String normalized = name.trim();
    if (index < 0 ||
        normalized.isEmpty ||
        normalized.length > 32 ||
        measureCount < 1 ||
        state.pattern.sections.any(
          (MeasureSection s) => s.name == normalized,
        )) {
      return;
    }
    final String firstId = IdFactory.next('measure');
    final List<Measure> inserts = <Measure>[
      for (var i = 0; i < measureCount; i++)
        Measure(
          id: i == 0 ? firstId : IdFactory.next('measure'),
          timeSignature: timeSignature,
          sectionName: normalized,
        ),
    ];
    final List<Measure> measures = <Measure>[...state.pattern.measures]
      ..insertAll(index + 1, inserts);
    final List<PatternVariation> variations = <PatternVariation>[
      for (final PatternVariation variation in state.pattern.variations)
        variation.copyWith(
          notesByMeasureId: <String, List<DrumNote>>{
            ...variation.notesByMeasureId,
            for (final Measure measure in inserts)
              measure.id: const <DrumNote>[],
          },
        ),
    ];
    _commit(
      state.pattern.copyWith(
        measures: measures,
        variations: variations,
        modifiedAt: _now,
      ),
      selectedMeasureId: firstId,
      clearSelection: true,
    );
  }

  /// Changes a section's displayed measure count by moving the shared boundary.
  /// No existing measure or musical content is removed.
  void setSectionMeasureCount(String firstMeasureId, int requestedCount) {
    final List<MeasureSection> sections = state.pattern.sections;
    final int sectionIndex = sections.indexWhere(
      (MeasureSection item) => item.firstMeasureId == firstMeasureId,
    );
    if (sectionIndex < 0 || sections.length < 2) return;
    final MeasureSection section = sections[sectionIndex];
    final int neighborIndex = sectionIndex + 1 < sections.length
        ? sectionIndex + 1
        : sectionIndex - 1;
    final MeasureSection neighbor = sections[neighborIndex];
    final bool nextNeighbor = neighborIndex > sectionIndex;
    final int minimum = nextNeighbor ? 1 : 1;
    final int maximum = nextNeighbor
        ? section.measureCount + neighbor.measureCount - minimum
        : section.measureCount + neighbor.measureCount - minimum;
    final int count = requestedCount.clamp(minimum, maximum);
    if (count == section.measureCount) return;
    final int boundary = nextNeighbor
        ? section.startIndex + count
        : section.endIndex - count;
    final String? sectionName = section.name;
    final String? neighborName = neighbor.name;
    final List<Measure> measures = <Measure>[];
    for (var i = 0; i < state.pattern.measureCount; i++) {
      final Measure measure = state.pattern.measures[i];
      final bool belongsToSection = nextNeighbor
          ? i >= section.startIndex && i < neighbor.endIndex
          : i >= neighbor.startIndex && i < section.endIndex;
      if (!belongsToSection) {
        measures.add(measure);
        continue;
      }
      final bool inSection = nextNeighbor ? i < boundary : i >= boundary;
      measures.add(
        measure.copyWith(
          sectionName: inSection ? sectionName : neighborName,
          clearSectionName: inSection
              ? sectionName == null
              : neighborName == null,
        ),
      );
    }
    _commit(
      state.pattern.copyWith(measures: measures, modifiedAt: _now),
      selectedMeasureId: state.selectedMeasureId,
    );
  }

  /// Reorders whole contiguous sections while retaining measure IDs, notes,
  /// signatures, measure metadata, variations, and measure-relative tempo marks.
  void moveSection(String firstMeasureId, int targetSectionIndex) {
    final List<MeasureSection> sections = state.pattern.sections;
    final int from = sections.indexWhere(
      (MeasureSection item) => item.firstMeasureId == firstMeasureId,
    );
    if (from < 0 ||
        targetSectionIndex < 0 ||
        targetSectionIndex >= sections.length ||
        from == targetSectionIndex) {
      return;
    }
    final List<List<Measure>> blocks = <List<Measure>>[
      for (final MeasureSection section in sections)
        state.pattern.measures.sublist(section.startIndex, section.endIndex),
    ];
    final List<Measure> block = blocks.removeAt(from);
    blocks.insert(targetSectionIndex, block);
    final List<Measure> reordered = <Measure>[
      for (final List<Measure> section in blocks) ...section,
    ];
    applyStructure(state.pattern, reordered, selectedMeasureId: firstMeasureId);
  }

  /// Applies a complete structure draft as one edit. Existing bars can be
  /// moved and relabelled, while newly introduced bars start empty.
  bool applyStructure(
    DrumPattern base,
    List<Measure> arrangement, {
    required String selectedMeasureId,
  }) {
    if (!identical(base, state.pattern) || arrangement.isEmpty) return false;
    final original = {for (final measure in base.measures) measure.id: measure};
    final ids = arrangement.map((measure) => measure.id).toSet();
    if (ids.length != arrangement.length) {
      return false;
    }
    for (final Measure measure in arrangement) {
      if (!original.containsKey(measure.id) && measure.notes.isNotEmpty) {
        return false;
      }
    }
    final measures = [
      for (final entry in arrangement)
        if (original[entry.id] case final existing?)
          if (existing.sectionName == entry.sectionName)
            existing
          else
            existing.copyWith(
              sectionName: entry.sectionName,
              clearSectionName: entry.sectionName == null,
            )
        else
          Measure(
            id: entry.id,
            timeSignature: entry.timeSignature,
            sectionName: entry.sectionName,
          ),
    ];
    final sameOrder =
        measures.length == base.measureCount &&
        measures.indexed.every(
          (entry) => entry.$2.id == base.measures[entry.$1].id,
        );
    if (sameOrder &&
        measures.indexed.every(
          (entry) => identical(entry.$2, base.measures[entry.$1]),
        )) {
      return true;
    }
    _commit(
      base.copyWith(
        measures: measures,
        tempoRegions: sameOrder
            ? base.tempoRegions
            : _relocateTempoRegions(
                base.measures,
                measures,
                base.tempoRegions,
                defaultTempo: base.tempo,
              ),
        variations: [
          for (final variation in base.variations)
            variation.copyWith(
              notesByMeasureId: {
                for (final entry in variation.notesByMeasureId.entries)
                  if (ids.contains(entry.key)) entry.key: entry.value,
                for (final measure in measures)
                  if (!original.containsKey(measure.id)) measure.id: const [],
              },
            ),
        ],
        modifiedAt: _now,
      ),
      selectedMeasureId: ids.contains(selectedMeasureId)
          ? selectedMeasureId
          : state.selectedMeasureId,
      clearSelection: !sameOrder,
    );
    return true;
  }

  /// Deletes a complete contiguous section, including its variation data and
  /// measure-relative tempo marks, while keeping at least one project measure.
  void deleteSection(String firstMeasureId) {
    if (state.pattern.measureCount <= 1) return;
    final MeasureSection? section = state.pattern.sections
        .where((item) => item.firstMeasureId == firstMeasureId)
        .firstOrNull;
    if (section == null || section.measureCount >= state.pattern.measureCount) {
      return;
    }
    final List<Measure> oldMeasures = state.pattern.measures;
    final List<Measure> measures = <Measure>[
      ...oldMeasures.take(section.startIndex),
      ...oldMeasures.skip(section.endIndex),
    ];
    final Set<String> remainingIds = measures
        .map((measure) => measure.id)
        .toSet();
    final int selectedIndex = section.startIndex.clamp(0, measures.length - 1);
    _commit(
      state.pattern.copyWith(
        measures: measures,
        variations: [
          for (final variation in state.pattern.variations)
            variation.copyWith(
              notesByMeasureId: {
                for (final entry in variation.notesByMeasureId.entries)
                  if (remainingIds.contains(entry.key)) entry.key: entry.value,
              },
            ),
        ],
        tempoRegions: _relocateTempoRegions(
          oldMeasures,
          measures,
          state.pattern.tempoRegions,
          defaultTempo: state.pattern.tempo,
        ),
        modifiedAt: _now,
      ),
      selectedMeasureId: measures[selectedIndex].id,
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

  /// Removes the selected sheet measures as a single undoable operation.
  /// The final project measure is always preserved.
  void deleteSelectedMeasures() {
    final Set<String> selected = state.selectedMeasureIds;
    if (selected.isEmpty || state.pattern.measureCount <= 1) return;
    final List<Measure> remaining = <Measure>[
      for (final Measure measure in state.pattern.measures)
        if (!selected.contains(measure.id)) measure,
    ];
    if (remaining.isEmpty) remaining.add(state.pattern.measures.last);
    if (remaining.length == state.pattern.measureCount) return;
    final int oldSelectedIndex = state.pattern.indexOfMeasure(
      state.selectedMeasureId,
    );
    final String nextSelected =
        remaining[oldSelectedIndex.clamp(0, remaining.length - 1).toInt()].id;
    _commit(
      state.pattern.copyWith(measures: remaining, modifiedAt: _now),
      selectedMeasureId: nextSelected,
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

  /// Insert beside the nearest higher staff row without sorting existing rows.
  /// Saved kits and explicit row drags retain their relative order.
  List<String> _withStaffOrderedInstrument(List<String> ids, String id) {
    if (ids.contains(id)) return [...ids];
    int rank(String value) =>
        StaffRhythm.position(value) * (DrumKit.all.length + 1) +
        DrumKit.all.indexWhere((item) => item.id == value);
    final target = rank(id);
    String? above, below;
    for (final existing in ids) {
      final value = rank(existing);
      if (value <= target && (above == null || value > rank(above))) {
        above = existing;
      }
      if (value > target && (below == null || value < rank(below))) {
        below = existing;
      }
    }
    final at = above != null
        ? ids.indexOf(above) + 1
        : below != null
        ? ids.indexOf(below)
        : ids.length;
    return [...ids]..insert(at, id);
  }

  /// Переключает видимость строки. Не удаляет ноты и не является mute; минимум одна строка.
  void toggleInstrument(String id) {
    id = DrumKit.familyId(id);
    final visible = [...state.instrumentFamilies];
    if (visible.contains(id)) {
      if (visible.length == 1) return;
      visible.remove(id);
    } else {
      if (DrumKit.byId(id) == null) return;
      if (state.pattern.kitInstrumentIds.contains(id)) {
        // Re-enable a hidden row in its saved (possibly manually moved) place.
        final kit = state.pattern.kitInstrumentIds;
        final next = visible.indexWhere(
          (other) => kit.indexOf(other) > kit.indexOf(id),
        );
        visible.insert(next < 0 ? visible.length : next, id);
      } else {
        final ordered = _withStaffOrderedInstrument(visible, id);
        visible
          ..clear()
          ..addAll(ordered);
      }
      if (!state.pattern.kitInstrumentIds.contains(id)) {
        _commit(
          state.pattern.copyWith(
            kitInstrumentIds: _withStaffOrderedInstrument(
              state.pattern.kitInstrumentIds,
              id,
            ),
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

  /// Applies a saved visible-row arrangement without deleting notes from
  /// instruments hidden by that arrangement.
  void applyInstrumentSet(List<String> instrumentIds) {
    final List<String> ids = <String>[
      ...<String>{
        for (final String id in instrumentIds)
          if (DrumKit.byId(id) != null) id,
      },
    ];
    if (ids.isEmpty || listEquals(ids, state.visibleInstrumentIds)) return;

    final List<String> kitIds = <String>[
      ...state.pattern.kitInstrumentIds,
      for (final String id in ids)
        if (!state.pattern.kitInstrumentIds.contains(id)) id,
    ];
    final Set<String> nextVisible = ids.toSet();
    final bool clearSelection = _selectedNoteRefs().any((NoteSelection ref) {
      final Measure? measure = state.pattern.measureById(ref.measureId);
      final DrumNote? note = measure?.noteById(ref.noteId);
      return note != null && !nextVisible.contains(note.instrumentId);
    });
    if (!listEquals(kitIds, state.pattern.kitInstrumentIds)) {
      _commit(
        state.pattern.copyWith(kitInstrumentIds: kitIds, modifiedAt: _now),
        selectedMeasureId: state.selectedMeasureId,
        visibleInstrumentIds: ids,
        clearSelection: clearSelection,
      );
      return;
    }
    state = state.copyWith(
      visibleInstrumentIds: ids,
      clearSelection: clearSelection,
    );
  }

  /// Removes an instrument row and every hit assigned to it as one undoable edit.
  void deleteInstrument(String id) {
    final visible = [...state.instrumentFamilies];
    final family = DrumKit.rowGroupId(id);
    final families = family == 'toms'
        ? visible.where(DrumKit.tomIds.contains).toSet()
        : <String>{DrumKit.familyId(id)};
    if (!families.any(visible.contains) || visible.length <= families.length) {
      return;
    }
    visible.removeWhere(families.contains);
    final measures = [
      for (final measure in state.pattern.measures)
        measure.notes.every(
                  (note) =>
                      !families.contains(DrumKit.familyId(note.instrumentId)),
                ) &&
                measure.rests.every(
                  (rest) =>
                      !families.contains(DrumKit.familyId(rest.instrumentId)),
                )
            ? measure
            : measure.copyWith(
                rests: [
                  for (final rest in measure.rests)
                    if (!families.contains(DrumKit.familyId(rest.instrumentId)))
                      rest,
                ],
                notes: [
                  for (final note in measure.notes)
                    if (!families.contains(DrumKit.familyId(note.instrumentId)))
                      note,
                ],
              ),
    ];
    _commit(
      state.pattern.copyWith(
        measures: measures,
        kitInstrumentIds: <String>[
          for (final String instrumentId in state.pattern.kitInstrumentIds)
            if (!families.contains(DrumKit.familyId(instrumentId)))
              instrumentId,
        ],
        instrumentMix: <String, InstrumentMixSettings>{
          for (final MapEntry<String, InstrumentMixSettings> entry
              in state.pattern.instrumentMix.entries)
            if (!families.contains(DrumKit.familyId(entry.key)))
              entry.key: entry.value,
        },
        instrumentSamples: <String, InstrumentSample>{
          for (final MapEntry<String, InstrumentSample> entry
              in state.pattern.instrumentSamples.entries)
            if (!families.contains(DrumKit.familyId(entry.key)))
              entry.key: entry.value,
        },
        modifiedAt: _now,
      ),
      selectedMeasureId: state.selectedMeasureId,
      clearSelection:
          state.selectedNote != null &&
          state.rowContains(id, state.selectedNote!),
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
          .where((note) => !state.rowContains(id, note))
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
        if (measures.any(
          (m) =>
              m.id == selection.measureId &&
              m.noteById(selection.noteId) != null,
        ))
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
    final group = TupletGrid.groupAt(m, n.instrumentId, n.musicalPosition);
    if (group != null) {
      final target = n.musicalPosition + group.step * steps;
      if (target.numerator < 0 ||
          (target + n.musicalDuration).compareTo(
                MusicalPosition.fromTicks(m.lengthTicks),
              ) >
              0) {
        return;
      }
      if (state.selectionOrigin == SelectionOrigin.grid ||
          state.selectionOrigin == SelectionOrigin.gridNotes) {
        moveNote(
          noteId: n.id,
          destinationMeasureId: m.id,
          instrumentId: n.instrumentId,
          tick: target.approximateTicks.round(),
          exactPosition: target,
        );
      } else {
        if (m.notes.any(
          (other) =>
              other.id != n.id &&
              other.instrumentId == n.instrumentId &&
              other.musicalPosition == target,
        )) {
          return;
        }
        _commit(
          PatternEditing.replaceNote(
            pattern: state.pattern,
            measureId: m.id,
            note: n.copyWith(
              tick: target.approximateTicks.round(),
              exactPosition: target,
            ),
            now: _now,
          ),
          selectedMeasureId: m.id,
          selection: state.selection,
        );
      }
      return;
    }
    final List<MusicalPosition> gridPoints = TupletGrid.points(
      m,
      n.instrumentId,
      state.visibleInstrumentIds,
      state.grid,
    );
    final int currentIndex = gridPoints.indexWhere(
      (position) => position == n.musicalPosition,
    );
    final int snappedIndex = currentIndex >= 0
        ? currentIndex
        : RhythmCalculator.stepIndexForTick(
            tick: n.tick,
            grid: state.grid,
            measureTicks: m.lengthTicks,
          );
    final int targetIndex = (snappedIndex + steps).clamp(
      0,
      gridPoints.length - 1,
    );
    final int tick = gridPoints[targetIndex].approximateTicks.round();
    if (state.selectionOrigin == SelectionOrigin.grid ||
        state.selectionOrigin == SelectionOrigin.gridNotes) {
      moveNote(
        noteId: n.id,
        destinationMeasureId: m.id,
        instrumentId: n.instrumentId,
        tick: tick,
      );
      return;
    }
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
      state.rowIdFor(note),
    );
    final int destinationIndex = currentIndex + (rows < 0 ? -1 : 1);
    if (currentIndex < 0 ||
        destinationIndex < 0 ||
        destinationIndex >= state.visibleInstrumentIds.length) {
      return;
    }
    final String instrumentId = DrumKit.instrumentIdForRow(
      state.visibleInstrumentIds[destinationIndex],
    );
    if (measure.noteAt(instrumentId, note.tick) != null) return;
    if (measure.notes.any(
      (other) =>
          other.id != note.id &&
          other.instrumentId == instrumentId &&
          (other.durationIsExplicit || other.roll != null) &&
          other.musicalPosition.compareTo(note.musicalPosition) < 0 &&
          note.musicalPosition.compareTo(other.musicalEnd) < 0,
    )) {
      return;
    }
    final DrumInstrument? instrument = DrumKit.byId(instrumentId);
    if (instrument == null) return;

    final bool keepsArticulation = instrument.supportsArticulation(
      note.articulation,
    );
    final DrumNote moved = note.copyWith(
      instrumentId: instrumentId,
      durationIsExplicit: note.roll == null ? false : note.durationIsExplicit,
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
    final List<PatternVariation> variations = <PatternVariation>[
      ...pattern.variations,
    ];
    if (variations.isEmpty) {
      variations.add(
        PatternVariation(
          id: IdFactory.next('variation'),
          name: 'Main',
          notesByMeasureId: current,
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
      final List<int> measureTicks = state.grid.points(measure.lengthTicks);
      final int currentGridIndex = measureTicks.indexWhere(
        (tick) => tick == note.tick,
      );
      final int resolvedIndex = currentGridIndex >= 0
          ? currentGridIndex
          : RhythmCalculator.stepIndexForTick(
              tick: note.tick,
              grid: state.grid,
              measureTicks: measure.lengthTicks,
            );
      final List<int> destinationIndices = movedCount.isEven
          ? <int>[resolvedIndex + 1, resolvedIndex - 1]
          : <int>[resolvedIndex - 1, resolvedIndex + 1];
      for (final int destinationIndex in destinationIndices) {
        if (destinationIndex < 0 || destinationIndex >= measureTicks.length) {
          continue;
        }
        final int nextTick = measureTicks[destinationIndex];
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
    if (variations.isEmpty) {
      variations.add(
        PatternVariation(
          id: IdFactory.next('variation'),
          name: 'Main',
          notesByMeasureId: originalNotes,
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
    );
    variations.add(added);
    _commit(
      pattern.copyWith(
        measures: <Measure>[
          for (final Measure measure in pattern.measures)
            measure.copyWith(notes: notesByMeasure[measure.id]),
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
        measure.copyWith(notes: target.notesFor(measure)),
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
          measure.copyWith(notes: next.notesFor(measure)),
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
    if (_history.undo(state) case final _HistorySnapshot snapshot) {
      _restore(snapshot);
    }
  }

  /// Возвращает отменённый снимок. Любая новая музыкальная правка предварительно очищает Redo.
  void redo() {
    if (_history.redo(state) case final _HistorySnapshot snapshot) {
      _restore(snapshot);
    }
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
      _history.record(state);
    }
    if (_groupedEditGesture) _groupedEditRecorded = true;
    _history.clearRedo();
    if (kitInstrumentIds != null) {
      next = next.copyWith(kitInstrumentIds: kitInstrumentIds);
    }
    next = _interpretLocalInput(next);
    next = _syncVariationNotes(next, state.pattern);
    state = state.copyWith(
      pattern: next,
      visibleInstrumentIds: visibleInstrumentIds,
      selectedMeasureId: selectedMeasureId,
      selectedMeasureIds: <String>{selectedMeasureId},
      measureSelectionAnchorId: selectedMeasureId,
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
      for (final Measure measure in next.measures) {
        if (variation.id == next.activeVariationId) {
          notes[measure.id] = measure.notes;
          continue;
        }
        final List<DrumNote>? saved =
            variation.notesByMeasureId[measure.id] ??
            old?.notesByMeasureId[measure.id];
        if (saved == null) {
          notes[measure.id] = measure.notes;
        } else {
          final List<DrumNote> retainedNotes = <DrumNote>[
            for (final DrumNote note in saved)
              if (note.tick < measure.lengthTicks &&
                  note.endTick <= measure.lengthTicks &&
                  next.kitInstrumentIds.contains(note.instrumentId))
                note,
          ];
          notes[measure.id] = retainedNotes;
        }
      }
      synchronized.add(variation.copyWith(notesByMeasureId: notes));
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
      canUndo: _history.canUndo,
      canRedo: _history.canRedo,
    );
  }
}

bool _isLoopSelectionOrigin(SelectionOrigin? origin) =>
    origin == SelectionOrigin.grid ||
    origin == SelectionOrigin.scoreTime ||
    origin == SelectionOrigin.score;

TimelineRangeSelection? _loopForNoteRange(
  EditorState state,
  TimelineRangeSelection range,
  TimelineRangeSelection? noteLoop, {
  SelectionOrigin? origin,
}) {
  final source = origin ?? state.selectionOrigin;
  if (source == SelectionOrigin.scoreTime) {
    return TimelineRangeSelection(
      startTick: math.min(
        range.startTick,
        noteLoop?.startTick ?? range.startTick,
      ),
      endTick: math.max(range.endTick, noteLoop?.endTick ?? range.endTick),
    );
  }
  if (source != SelectionOrigin.grid) {
    return noteLoop;
  }
  return TimelineRangeSelection(
    startTick: math.min(range.startTick, range.endTick),
    // A ruler-defined selection is [start, end): don't add another grid cell
    // and don't extend it to the engraved duration of its last selected note.
    endTick: math.max(range.startTick, range.endTick),
  );
}

GraceGroup? _cloneGraceGroup(GraceGroup? group) {
  if (group == null) return null;
  return GraceGroup(
    kind: group.kind,
    gainScale: group.gainScale,
    useHitVelocity: group.useHitVelocity,
    principalDelayTicks: group.principalDelayTicks,
    pair: group.pair == null
        ? null
        : GracePair(
            first: group.pair!.first.copyWith(id: IdFactory.next('note')),
            second: group.pair!.second.copyWith(id: IdFactory.next('note')),
            reversed: group.pair!.reversed,
          ),
    hits: <GraceHit>[
      for (final GraceHit hit in group.hits)
        GraceHit(
          id: IdFactory.next('grace'),
          instrumentId: hit.instrumentId,
          delayTicksBefore: hit.delayTicksBefore,
          velocity: hit.velocity,
          sticking: hit.sticking,
          articulation: hit.articulation,
          technique: hit.technique,
        ),
    ],
  );
}

typedef _TickRange = ({int start, int end});

List<_TickRange> _mergeTickRanges(List<_TickRange> ranges) {
  if (ranges.isEmpty) return const <_TickRange>[];
  final List<_TickRange> sorted = [...ranges]
    ..sort((a, b) => a.start.compareTo(b.start));
  final List<_TickRange> merged = <_TickRange>[sorted.first];
  for (final _TickRange range in sorted.skip(1)) {
    final _TickRange previous = merged.last;
    if (range.start <= previous.end) {
      merged[merged.length - 1] = (
        start: previous.start,
        end: math.max(previous.end, range.end),
      );
    } else {
      merged.add(range);
    }
  }
  return merged;
}

List<_TickRange> _subtractTickRanges(
  List<_TickRange> source,
  List<_TickRange> blockers,
) {
  final List<_TickRange> result = <_TickRange>[];
  for (final _TickRange range in source) {
    var cursor = range.start;
    for (final _TickRange blocker in blockers) {
      if (blocker.end <= cursor) continue;
      if (blocker.start >= range.end) break;
      if (blocker.start > cursor) {
        result.add((start: cursor, end: math.min(blocker.start, range.end)));
      }
      cursor = math.max(cursor, blocker.end);
      if (cursor >= range.end) break;
    }
    if (cursor < range.end) result.add((start: cursor, end: range.end));
  }
  return result;
}

DrumNote _cloneNote(DrumNote note, {String? id, bool preserveTie = false}) =>
    DrumNote(
      id: id ?? IdFactory.next('note'),
      instrumentId: note.instrumentId,
      tick: note.tick,
      durationTicks: note.durationTicks,
      articulation: note.articulation,
      technique: note.technique,
      graceGroup: _cloneGraceGroup(note.graceGroup),
      roll: note.roll,
      sticking: note.sticking,
      velocity: note.velocity,
      beamDirective: note.beamDirective,
      stemDirection: note.stemDirection,
      linearStemDirection: note.linearStemDirection,
      tieToNext: preserveTie && note.tieToNext,
      dynamicMark: note.dynamicMark,
      dynamicGroupId: note.dynamicGroupId,
      dynamicBaseVelocity: note.dynamicBaseVelocity,
      articulationBaseArticulation: note.articulationBaseArticulation,
      articulationBaseVelocity: note.articulationBaseVelocity,
      teacherComment: note.teacherComment,
      exactPosition: note.exactPosition,
      exactDuration: note.exactDuration,
      durationIsExplicit: note.durationIsExplicit,
    );

List<TempoRegion> _mergeTempoPoints(
  List<TempoRegion> existing,
  List<({int tick, int bpm})> additions, {
  required int endTick,
  required int defaultTempo,
}) {
  final Map<int, int> events = <int, int>{0: defaultTempo};
  for (final TempoRegion region in existing) {
    events[region.startTick] = region.bpm;
  }
  for (final point in additions) {
    events[point.tick] = point.bpm;
  }
  final List<int> ticks = events.keys.toList()..sort();
  final List<TempoRegion> result = <TempoRegion>[];
  var previousTempo = defaultTempo;
  for (var index = 0; index < ticks.length; index++) {
    final int start = ticks[index];
    final int bpm = events[start]!;
    if (bpm == previousTempo) continue;
    previousTempo = bpm;
    final int end = index + 1 < ticks.length ? ticks[index + 1] : endTick;
    if (start >= endTick || end <= start) continue;
    result.add(TempoRegion(startTick: start, endTick: end, bpm: bpm));
  }
  return result;
}

List<TempoRegion> _relocateTempoRegions(
  List<Measure> before,
  List<Measure> after,
  List<TempoRegion> regions, {
  required int defaultTempo,
}) {
  final Map<String, int> newStarts = <String, int>{};
  var nextStart = 0;
  for (final Measure measure in after) {
    newStarts[measure.id] = nextStart;
    nextStart += measure.lengthTicks;
  }
  final List<int> oldStarts = <int>[];
  var oldOffset = 0;
  for (final Measure measure in before) {
    oldStarts.add(oldOffset);
    oldOffset += measure.lengthTicks;
  }
  final List<({int tick, int bpm})> moved = <({int tick, int bpm})>[];
  for (var index = 0; index < before.length; index++) {
    final Measure measure = before[index];
    final int oldStart = oldStarts[index];
    final int oldEnd = oldStart + measure.lengthTicks;
    final int? newStart = newStarts[measure.id];
    if (newStart == null) continue;

    // A tempo region can cross a bar boundary. Capture the effective tempo at
    // every measure start so reordering a section carries the bar's tempo with
    // it instead of inheriting whichever region happened to precede it.
    var tempoAtMeasureStart = defaultTempo;
    for (final TempoRegion region in regions) {
      if (region.startTick > oldStart) break;
      tempoAtMeasureStart = region.bpm;
    }
    moved.add((tick: newStart, bpm: tempoAtMeasureStart));

    for (final TempoRegion region in regions) {
      if (region.startTick <= oldStart) continue;
      if (region.startTick >= oldEnd) break;
      moved.add((
        tick: newStart + region.startTick - oldStart,
        bpm: region.bpm,
      ));
    }
  }
  moved.sort((a, b) => a.tick.compareTo(b.tick));
  final List<({int tick, int bpm})> normalized = <({int tick, int bpm})>[];
  for (final point in moved) {
    if (normalized.isNotEmpty && normalized.last.tick == point.tick) {
      normalized[normalized.length - 1] = point;
    } else if (normalized.isEmpty || normalized.last.bpm != point.bpm) {
      normalized.add(point);
    }
  }
  final List<TempoRegion> result = <TempoRegion>[];
  for (var index = 0; index < normalized.length; index++) {
    final point = normalized[index];
    if (point.tick == 0 && point.bpm == defaultTempo) continue;
    final int end = index + 1 < normalized.length
        ? normalized[index + 1].tick
        : nextStart;
    if (end > point.tick) {
      result.add(
        TempoRegion(startTick: point.tick, endTick: end, bpm: point.bpm),
      );
    }
  }
  return result;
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
    required this.stemDirection,
    this.linearStemDirection,
    this.tieToNext = false,
    required this.dynamicMark,
    this.dynamicGroupId,
    this.dynamicBaseVelocity,
    this.articulationBaseArticulation,
    this.articulationBaseVelocity,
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
  final StemDirection stemDirection;
  final StemDirection? linearStemDirection;
  final bool tieToNext;
  final DynamicMark dynamicMark;
  final String? dynamicGroupId;
  final int? dynamicBaseVelocity;
  final NoteArticulation? articulationBaseArticulation;
  final int? articulationBaseVelocity;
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
        stemDirection: stemDirection,
        linearStemDirection: linearStemDirection,
        tieToNext: tieToNext,
        dynamicMark: dynamicMark,
        dynamicGroupId: dynamicGroupId,
        dynamicBaseVelocity: dynamicBaseVelocity,
        articulationBaseArticulation: articulationBaseArticulation,
        articulationBaseVelocity: articulationBaseVelocity,
        graceGroup: graceGroup,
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
  const _NoteMoveOrigin({
    required this.note,
    required this.absolutePosition,
    required this.dragNote,
  });

  final DrumNote note;
  final MusicalPosition absolutePosition;
  final DrumNote dragNote;
}

final class _ScoreMoveCandidate {
  const _ScoreMoveCandidate({
    required this.note,
    required this.measureId,
    required this.originalNoteId,
  });

  final DrumNote note;
  final String measureId;
  final String originalNoteId;
}
