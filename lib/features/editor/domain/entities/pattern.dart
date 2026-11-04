import 'measure.dart';
import 'musical_time.dart';
import 'grid_subdivision.dart';

/// A complete drum chart.
///
/// The pattern is the undo unit and the future persistence aggregate. Measures
/// are ordered by their position in [measures].
final class DrumPattern {
  DrumPattern({
    required this.id,
    required this.name,
    required this.tempo,
    this.grid = GridSubdivision.sixteenth,
    required List<Measure> measures,
    required this.createdAt,
    required this.modifiedAt,
  }) : assert(name.trim().isNotEmpty, 'A pattern needs a name.'),
       assert(
         tempo >= MusicalTime.minTempo && tempo <= MusicalTime.maxTempo,
         'Tempo must be between ${MusicalTime.minTempo} and ${MusicalTime.maxTempo} BPM.',
       ),
       assert(measures.isNotEmpty, 'A pattern needs at least one measure.'),
       measures = List<Measure>.unmodifiable(measures);

  final String id;
  final String name;
  final int tempo;
  final GridSubdivision grid;
  final List<Measure> measures;
  final DateTime createdAt;
  final DateTime modifiedAt;

  int get measureCount => measures.length;

  int get totalTicks =>
      measures.fold<int>(0, (int total, Measure m) => total + m.lengthTicks);

  int get totalNotes =>
      measures.fold<int>(0, (int total, Measure m) => total + m.notes.length);

  /// Возвращает позицию такта в партитуре; -1 означает, что ID отсутствует.
  int indexOfMeasure(String measureId) =>
      measures.indexWhere((Measure m) => m.id == measureId);

  /// Ищет такт по стабильному ID, независимо от перестановки.
  Measure? measureById(String measureId) {
    for (final Measure measure in measures) {
      if (measure.id == measureId) return measure;
    }
    return null;
  }

  /// Копирует редактируемые поля, сохраняя ID и createdAt проекта.
  DrumPattern copyWith({
    String? name,
    int? tempo,
    GridSubdivision? grid,
    List<Measure>? measures,
    DateTime? modifiedAt,
  }) {
    return DrumPattern(
      id: id,
      name: name ?? this.name,
      tempo: tempo ?? this.tempo,
      grid: grid ?? this.grid,
      measures: measures ?? this.measures,
      createdAt: createdAt,
      modifiedAt: modifiedAt ?? this.modifiedAt,
    );
  }

  @override
  String toString() =>
      'DrumPattern($id, "$name", $tempo BPM, $measureCount measures)';
}
