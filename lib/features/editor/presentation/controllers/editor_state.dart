import '../../domain/entities/grid_subdivision.dart';
import '../../domain/entities/instrument.dart';
import '../../domain/entities/measure.dart';
import '../../domain/entities/note.dart';
import '../../domain/entities/pattern.dart';
import '../../domain/entities/time_signature.dart';
import '../../domain/entities/staff_voicing.dart';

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

/// Presentation-side editor state. Musical material lives in [pattern]; zoom,
/// grid choice, and selection are view concerns and intentionally do not enter
/// the persisted domain model.
final class EditorState {
  EditorState({
    required this.pattern,
    required List<String> visibleInstrumentIds,
    required this.grid,
    required this.zoomPercent,
    required this.selectedMeasureId,
    required this.selection,
    required this.canUndo,
    required this.canRedo,
    this.voicing = StaffVoicing.handsFeet,
  }) : visibleInstrumentIds = List<String>.unmodifiable(visibleInstrumentIds),
       assert(
         visibleInstrumentIds.isNotEmpty,
         'At least one instrument row must be visible.',
       );

  factory EditorState.initial({required DrumPattern pattern}) {
    return EditorState(
      pattern: pattern,
      visibleInstrumentIds: DrumKit.initialRowIds,
      grid: GridSubdivision.sixteenth,
      zoomPercent: 100,
      selectedMeasureId: pattern.measures.first.id,
      selection: null,
      canUndo: false,
      canRedo: false,
    );
  }

  final DrumPattern pattern;
  final List<String> visibleInstrumentIds;
  final GridSubdivision grid;
  final int zoomPercent;
  final String selectedMeasureId;
  final NoteSelection? selection;
  final bool canUndo;
  final bool canRedo;
  final StaffVoicing voicing;

  /// The score and its export follow Kit visibility without deleting music.
  /// Cache per immutable state so playback repaints reuse rhythmic layouts.
  late final DrumPattern scorePattern = pattern.copyWith(
    measures: [
      for (final measure in pattern.measures)
        measure.notes.every(
              (note) => visibleInstrumentIds.contains(note.instrumentId),
            )
            ? measure
            : measure.copyWith(
                notes: [
                  for (final note in measure.notes)
                    if (visibleInstrumentIds.contains(note.instrumentId)) note,
                ],
              ),
    ],
  );

  List<DrumInstrument> get visibleInstruments => <DrumInstrument>[
    for (final String id in visibleInstrumentIds) DrumKit.requireById(id),
  ];

  double get zoom => zoomPercent / 100;

  Measure get selectedMeasure {
    return pattern.measureById(selectedMeasureId) ?? pattern.measures.first;
  }

  int get selectedMeasureIndex => pattern.indexOfMeasure(selectedMeasureId);

  TimeSignature get selectedTimeSignature => selectedMeasure.timeSignature;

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
    return visibleInstrumentIds.indexOf(note.instrumentId);
  }

  bool isMeasureSelected(String measureId) => measureId == selectedMeasureId;

  EditorState copyWith({
    DrumPattern? pattern,
    List<String>? visibleInstrumentIds,
    GridSubdivision? grid,
    int? zoomPercent,
    String? selectedMeasureId,
    NoteSelection? selection,
    bool clearSelection = false,
    bool? canUndo,
    bool? canRedo,
    StaffVoicing? voicing,
  }) {
    return EditorState(
      pattern: pattern ?? this.pattern,
      visibleInstrumentIds: visibleInstrumentIds ?? this.visibleInstrumentIds,
      grid: grid ?? this.grid,
      zoomPercent: zoomPercent ?? this.zoomPercent,
      selectedMeasureId: selectedMeasureId ?? this.selectedMeasureId,
      selection: clearSelection ? null : (selection ?? this.selection),
      canUndo: canUndo ?? this.canUndo,
      canRedo: canRedo ?? this.canRedo,
      voicing: voicing ?? this.voicing,
    );
  }

  @override
  String toString() =>
      'EditorState(${pattern.name}, ${pattern.measures.length} measures, grid=${grid.label})';
}
