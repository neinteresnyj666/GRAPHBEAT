import 'dart:math' as math;

import '../../domain/entities/grid_subdivision.dart';
import '../../domain/entities/instrument.dart';
import '../../domain/entities/measure.dart';
import '../../domain/entities/note.dart';
import '../../domain/entities/pattern.dart';
import '../../domain/entities/time_signature.dart';
import '../../domain/entities/staff_voicing.dart';
import '../../domain/entities/playback_filter.dart';

final class NoteSelection {
  const NoteSelection({required this.measureId, required this.noteId});

  final String measureId;
  final String noteId;

  @override
  bool operator ==(Object other) =>
      other is NoteSelection &&
      other.measureId == measureId &&
      other.noteId == noteId;

  @override
  int get hashCode => Object.hash(measureId, noteId);

  @override
  String toString() => 'NoteSelection($measureId/$noteId)';
}

enum SelectionOrigin {
  grid,
  gridNotes,
  score,
  scoreTime,
  scoreObjects,
  objects,
}

enum CursorSurface { score, grid }

final class TimelineRangeSelection {
  const TimelineRangeSelection({
    required this.startTick,
    required this.endTick,
  });

  final double startTick;
  final double endTick;
}

/// Presentation-side editor state. Musical material and the project grid live
/// in [pattern]; zoom, voicing, and selection remain view concerns.
final class EditorState {
  EditorState({
    required this.pattern,
    required List<String> visibleInstrumentIds,
    required this.grid,
    required this.zoomPercent,
    required this.selectedMeasureId,
    this.expandedInstrumentFamilies = const {},
    Set<String> selectedMeasureIds = const <String>{},
    this.measureSelectionAnchorId,
    required this.selection,
    this.insertionCursorTick,
    this.insertionCursorSurface = CursorSurface.grid,
    Set<NoteSelection> selectedNotes = const <NoteSelection>{},
    this.selectionOrigin,
    this.selectionRange,
    this.loopRange,
    required this.canUndo,
    required this.canRedo,
    this.voicing = StaffVoicing.handsFeet,
    this.playbackFilter = PlaybackFilter.all,
    this.placementDurationTicks = 240,
    this.placementDurationRevision = 0,
    this.placementIsRest = false,
    this.tupletArea,
    this.tupletAreaInstruments = const {},
    this.inputGridArea,
  }) : _instrumentFamilies = List<String>.unmodifiable(
         DrumKit.families([
           for (final id in visibleInstrumentIds)
             if (!DrumKit.summaries.containsKey(id))
               id
             else if (DrumKit.rowGroupId(id) != 'toms')
               DrumKit.rowGroupId(id),
           if (visibleInstrumentIds.contains('toms-summary')) ...DrumKit.tomIds,
         ]),
       ),
       selectedNotes = Set<NoteSelection>.unmodifiable(selectedNotes),
       selectedMeasureIds = Set<String>.unmodifiable(selectedMeasureIds),
       assert(
         visibleInstrumentIds.isNotEmpty,
         'At least one instrument row must be visible.',
       );

  factory EditorState.initial({required DrumPattern pattern}) {
    return EditorState(
      pattern: pattern,
      visibleInstrumentIds: DrumKit.initialRowIds,
      grid: pattern.grid,
      zoomPercent: 100,
      selectedMeasureId: pattern.measures.first.id,
      selectedMeasureIds: <String>{pattern.measures.first.id},
      measureSelectionAnchorId: pattern.measures.first.id,
      selection: null,
      insertionCursorTick: null,
      selectedNotes: const <NoteSelection>{},
      selectionOrigin: null,
      selectionRange: null,
      loopRange: null,
      canUndo: false,
      canRedo: false,
    );
  }

  final TimelineRangeSelection? tupletArea;
  final Set<String> tupletAreaInstruments;
  final TimelineRangeSelection? inputGridArea;
  final DrumPattern pattern;
  final List<String> _instrumentFamilies;
  final Set<String> expandedInstrumentFamilies;
  List<String> get instrumentFamilies => _instrumentFamilies;
  late final List<String> visibleInstrumentIds = List.unmodifiable([
    for (var index = 0; index < _instrumentFamilies.length; index++)
      if (DrumKit.tomIds.contains(_instrumentFamilies[index])) ...[
        if (_instrumentFamilies
            .take(index)
            .every((id) => !DrumKit.tomIds.contains(id)))
          if (expandedInstrumentFamilies.contains('toms'))
            ...DrumKit.expandedRailRows('toms')
          else
            'toms-summary',
      ] else if (const {
        'hi-hat',
        'crash',
        'ride',
        'kick',
      }.contains(_instrumentFamilies[index])) ...[
        if (expandedInstrumentFamilies.contains(_instrumentFamilies[index]))
          ...DrumKit.expandedRailRows(_instrumentFamilies[index])
        else
          '${_instrumentFamilies[index]}-summary',
      ] else if (expandedInstrumentFamilies.contains(
            _instrumentFamilies[index],
          ) &&
          DrumKit.expandedRailRows(_instrumentFamilies[index]).isNotEmpty)
        ...DrumKit.expandedRailRows(_instrumentFamilies[index])
      else
        _instrumentFamilies[index],
  ]);
  Set<String> get visibleNoteInstrumentIds => {
    for (final id in _instrumentFamilies) ...DrumKit.members(id),
    if (_instrumentFamilies.any(DrumKit.tomIds.contains)) ...DrumKit.tomIds,
  };
  String rowIdFor(DrumNote note) {
    final family = DrumKit.familyId(note.instrumentId);
    if (DrumKit.tomIds.contains(note.instrumentId)) {
      return expandedInstrumentFamilies.contains('toms')
          ? note.instrumentId
          : 'toms-summary';
    }
    if (family == 'hi-hat') {
      return expandedInstrumentFamilies.contains(family)
          ? DrumKit.expandedRowId(note.instrumentId, note.technique)
          : 'hi-hat-summary';
    }
    if (family == 'crash') {
      return expandedInstrumentFamilies.contains(family)
          ? DrumKit.expandedRowId(note.instrumentId, note.technique)
          : 'crash-summary';
    }
    if (family == 'kick') {
      return expandedInstrumentFamilies.contains(family)
          ? note.instrumentId
          : 'kick-summary';
    }
    if (family == 'ride') {
      if (!expandedInstrumentFamilies.contains(family) ||
          note.instrumentId == 'ride-choked') {
        return 'ride-summary';
      }
      return DrumKit.expandedRowId(note.instrumentId, note.technique);
    }
    return expandedInstrumentFamilies.contains(family)
        ? DrumKit.expandedRowId(note.instrumentId, note.technique)
        : family;
  }

  String rowIdForInstrument(String instrumentId) {
    if (visibleInstrumentIds.contains(instrumentId)) return instrumentId;
    final group = DrumKit.rowGroupId(instrumentId);
    final summaryId = switch (group) {
      'hi-hat' => 'hi-hat-summary',
      'crash' => 'crash-summary',
      'ride' => 'ride-summary',
      'toms' => 'toms-summary',
      'kick' => 'kick-summary',
      _ => null,
    };
    if (summaryId != null && visibleInstrumentIds.contains(summaryId)) {
      return summaryId;
    }
    return DrumKit.familyId(instrumentId);
  }

  bool rowContains(String rowId, DrumNote note) =>
      rowIdFor(note) == rowId ||
      (DrumKit.summaries.containsKey(rowId) &&
          DrumKit.rowGroupId(note.instrumentId) == DrumKit.rowGroupId(rowId));
  final GridSubdivision grid;
  final int zoomPercent;
  final String selectedMeasureId;
  final Set<String> selectedMeasureIds;
  final String? measureSelectionAnchorId;
  final NoteSelection? selection;
  final int? insertionCursorTick;
  final CursorSurface insertionCursorSurface;
  final Set<NoteSelection> selectedNotes;
  final SelectionOrigin? selectionOrigin;
  final TimelineRangeSelection? selectionRange;
  final TimelineRangeSelection? loopRange;
  final bool canUndo;
  final bool canRedo;
  final StaffVoicing voicing;
  final PlaybackFilter playbackFilter;
  final int placementDurationTicks;
  final int placementDurationRevision;
  final bool placementIsRest;

  static final _scoreProjections =
      Expando<
        ({Set<String> visible, PlaybackFilter filter, DrumPattern score})
      >();

  /// Share the filtered score across selection, zoom and other view changes.
  late final DrumPattern scorePattern = _projectVisibleScore();

  static final _filteredMeasures = Expando<Map<String, Measure>>();

  DrumPattern _projectVisibleScore() {
    final visible = visibleNoteInstrumentIds
        .where((id) => playbackFilter.includes(DrumKit.requireById(id)))
        .toSet();
    final cached = _scoreProjections[pattern];
    if (cached != null &&
        cached.filter == playbackFilter &&
        cached.visible.length == visible.length &&
        cached.visible.containsAll(visible)) {
      return cached.score;
    }

    final measures = <Measure>[];
    final visibilityKey =
        '${playbackFilter.name}:${(visible.toList()..sort()).join('|')}';
    // Entered rests are score symbols, not hits on a visible grid row. Their
    // instrument anchor chooses a voice but must not make them disappear when
    // that instrument has no row in the kit. Audition filtering still applies.
    bool includesRest(StaffRest rest) =>
        playbackFilter.includes(DrumKit.requireById(rest.instrumentId));
    var filtered = false;
    for (final measure in pattern.measures) {
      if (measure.notes.every((note) => visible.contains(note.instrumentId)) &&
          measure.rests.every(includesRest)) {
        measures.add(measure);
      } else {
        filtered = true;
        measures.add(
          (_filteredMeasures[measure] ??= {}).putIfAbsent(
            visibilityKey,
            () => measure.copyWith(
              notes: measure.notes
                  .where((note) => visible.contains(note.instrumentId))
                  .toList(),
              rests: measure.rests.where(includesRest).toList(),
            ),
          ),
        );
      }
    }
    final score = filtered ? pattern.copyWith(measures: measures) : pattern;
    _scoreProjections[pattern] = (
      visible: visible,
      filter: playbackFilter,
      score: score,
    );
    return score;
  }

  List<DrumInstrument> get visibleInstruments => <DrumInstrument>[
    for (final String id in visibleInstrumentIds) DrumKit.requireById(id),
  ];

  static final _auditions = Expando<Map<PlaybackFilter, DrumPattern>>();

  /// Audio categories are independent of the user's visible grid rows.
  late final DrumPattern playbackPattern = playbackFilter == PlaybackFilter.all
      ? pattern
      : (_auditions[pattern] ??= {}).putIfAbsent(
          playbackFilter,
          () => pattern.copyWith(
            measures: [
              for (final measure in pattern.measures)
                measure.copyWith(
                  notes: measure.notes
                      .where(
                        (n) => playbackFilter.includes(
                          DrumKit.requireById(n.instrumentId),
                        ),
                      )
                      .toList(),
                  rests: measure.rests
                      .where(
                        (r) => playbackFilter.includes(
                          DrumKit.requireById(r.instrumentId),
                        ),
                      )
                      .toList(),
                ),
            ],
          ),
        );

  double get zoom => zoomPercent / 100;

  Measure get selectedMeasure {
    return pattern.measureById(selectedMeasureId) ?? pattern.measures.first;
  }

  int get selectedMeasureIndex => pattern.indexOfMeasure(selectedMeasureId);

  TimeSignature get selectedTimeSignature => selectedMeasure.timeSignature;

  int get tempoControlValue => pattern.tempoAtTick(
    pattern.measures
        .take(math.max(0, selectedMeasureIndex))
        .fold(0, (int ticks, measure) => ticks + measure.lengthTicks),
  );

  Measure? get selectionMeasure {
    final NoteSelection? current = selection;
    if (current == null) return null;
    return pattern.measureById(current.measureId);
  }

  DrumNote? get selectedNote {
    final NoteSelection? current = selection;
    if (current == null) return null;
    return pattern.measureById(current.measureId)?.noteById(current.noteId);
  }

  DrumInstrument? get selectedInstrument {
    final DrumNote? note = selectedNote;
    if (note == null) return null;
    return DrumKit.byId(note.instrumentId);
  }

  int? get selectedNoteRowIndex {
    final DrumNote? note = selectedNote;
    if (note == null) return null;
    return visibleInstrumentIds.indexOf(rowIdFor(note));
  }

  bool isMeasureSelected(String measureId) => measureId == selectedMeasureId;

  EditorState copyWith({
    DrumPattern? pattern,
    List<String>? visibleInstrumentIds,
    Set<String>? expandedInstrumentFamilies,
    GridSubdivision? grid,
    int? zoomPercent,
    String? selectedMeasureId,
    Set<String>? selectedMeasureIds,
    String? measureSelectionAnchorId,
    NoteSelection? selection,
    int? insertionCursorTick,
    CursorSurface? insertionCursorSurface,
    bool clearInsertionCursor = false,
    bool clearTupletArea = false,
    Set<NoteSelection>? selectedNotes,
    SelectionOrigin? selectionOrigin,
    TimelineRangeSelection? selectionRange,
    TimelineRangeSelection? loopRange,
    bool clearSelectionOrigin = false,
    bool clearSelection = false,
    bool clearLoopRange = false,
    bool? canUndo,
    bool? canRedo,
    StaffVoicing? voicing,
    PlaybackFilter? playbackFilter,
    int? placementDurationTicks,
    int? placementDurationRevision,
    bool? placementIsRest,
    TimelineRangeSelection? tupletArea,
    Set<String>? tupletAreaInstruments,
    TimelineRangeSelection? inputGridArea,
    bool clearInputGridArea = false,
  }) {
    return EditorState(
      tupletArea: clearSelection || clearTupletArea || selection != null
          ? null
          : tupletArea ?? this.tupletArea,
      tupletAreaInstruments: clearSelection
          ? const {}
          : tupletAreaInstruments ?? this.tupletAreaInstruments,
      inputGridArea: clearInputGridArea
          ? null
          : inputGridArea ?? this.inputGridArea,
      pattern: pattern ?? this.pattern,
      visibleInstrumentIds: visibleInstrumentIds ?? _instrumentFamilies,
      expandedInstrumentFamilies:
          expandedInstrumentFamilies ?? this.expandedInstrumentFamilies,
      grid: grid ?? this.grid,
      zoomPercent: zoomPercent ?? this.zoomPercent,
      selectedMeasureId: selectedMeasureId ?? this.selectedMeasureId,
      selectedMeasureIds: selectedMeasureIds ?? this.selectedMeasureIds,
      measureSelectionAnchorId:
          measureSelectionAnchorId ?? this.measureSelectionAnchorId,
      selection: clearSelection
          ? null
          : (selection ??
                (selectedNotes != null && selectedNotes.isEmpty
                    ? null
                    : this.selection)),
      insertionCursorTick: clearInsertionCursor
          ? null
          : insertionCursorTick ?? this.insertionCursorTick,
      insertionCursorSurface: clearInsertionCursor
          ? CursorSurface.grid
          : insertionCursorSurface ?? this.insertionCursorSurface,
      selectedNotes: clearSelection
          ? const <NoteSelection>{}
          : selectedNotes ??
                (selection != null
                    ? <NoteSelection>{selection}
                    : this.selectedNotes),
      selectionOrigin:
          selectionOrigin ??
          (clearSelection || clearSelectionOrigin
              ? null
              : this.selectionOrigin),
      selectionRange:
          selectionRange ??
          (clearSelection || clearSelectionOrigin ? null : this.selectionRange),
      loopRange: clearLoopRange ? null : loopRange ?? this.loopRange,
      canUndo: canUndo ?? this.canUndo,
      canRedo: canRedo ?? this.canRedo,
      voicing: voicing ?? this.voicing,
      playbackFilter: playbackFilter ?? this.playbackFilter,
      placementDurationTicks:
          placementDurationTicks ?? this.placementDurationTicks,
      placementDurationRevision:
          placementDurationRevision ?? this.placementDurationRevision,
      placementIsRest: placementIsRest ?? this.placementIsRest,
    );
  }

  @override
  String toString() =>
      'EditorState(${pattern.name}, ${pattern.measures.length} measures, grid=${grid.label})';
}
