import 'measure.dart';
import 'note.dart';
import 'tuplet_group.dart';

/// An alternate note arrangement for the shared measure structure of a project.
/// Meter, sections, tempo, kit and mix remain properties of the project itself.
final class PatternVariation {
  PatternVariation({
    required this.id,
    required String name,
    required Map<String, List<DrumNote>> notesByMeasureId,
    Map<String, List<TupletGroup>> tupletsByMeasureId = const {},
  }) : name = name.trim(),
       notesByMeasureId = Map<String, List<DrumNote>>.unmodifiable({
         for (final MapEntry<String, List<DrumNote>> entry
             in notesByMeasureId.entries)
           entry.key: List<DrumNote>.unmodifiable(entry.value),
       }),
       tupletsByMeasureId = Map<String, List<TupletGroup>>.unmodifiable({
         for (final MapEntry<String, List<TupletGroup>> entry
             in tupletsByMeasureId.entries)
           entry.key: List<TupletGroup>.unmodifiable(entry.value),
       }) {
    if (id.isEmpty) throw ArgumentError.value(id, 'id', 'Cannot be empty.');
    if (this.name.isEmpty || this.name.length > 32) {
      throw ArgumentError.value(name, 'name', 'Must contain 1–32 characters.');
    }
  }

  final String id;
  final String name;
  final Map<String, List<DrumNote>> notesByMeasureId;
  final Map<String, List<TupletGroup>> tupletsByMeasureId;

  List<DrumNote> notesFor(Measure measure) =>
      notesByMeasureId[measure.id] ?? const <DrumNote>[];

  List<TupletGroup> tupletsFor(Measure measure) =>
      tupletsByMeasureId[measure.id] ?? const <TupletGroup>[];

  PatternVariation copyWith({
    String? name,
    Map<String, List<DrumNote>>? notesByMeasureId,
    Map<String, List<TupletGroup>>? tupletsByMeasureId,
  }) => PatternVariation(
    id: id,
    name: name ?? this.name,
    notesByMeasureId: notesByMeasureId ?? this.notesByMeasureId,
    tupletsByMeasureId: tupletsByMeasureId ?? this.tupletsByMeasureId,
  );
}
