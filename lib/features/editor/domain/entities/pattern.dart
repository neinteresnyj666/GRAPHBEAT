import 'measure.dart';
import 'musical_time.dart';
import 'grid_subdivision.dart';
import 'tempo_region.dart';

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
    List<TempoRegion> tempoRegions = const <TempoRegion>[],
    required List<Measure> measures,
    required this.createdAt,
    required this.modifiedAt,
  }) : assert(name.trim().isNotEmpty, 'A pattern needs a name.'),
       assert(
         tempo >= MusicalTime.minTempo && tempo <= MusicalTime.maxTempo,
         'Tempo must be between ${MusicalTime.minTempo} and ${MusicalTime.maxTempo} BPM.',
       ),
       assert(measures.isNotEmpty, 'A pattern needs at least one measure.'),
       measures = List<Measure>.unmodifiable(measures),
       tempoRegions = List<TempoRegion>.unmodifiable(
         [...tempoRegions]..sort((a, b) => a.startTick.compareTo(b.startTick)),
       ) {
    assert(
      this.tempoRegions.every((region) => region.endTick <= totalTicks),
      'Tempo regions must fit inside the pattern.',
    );
    for (var index = 1; index < this.tempoRegions.length; index++) {
      assert(
        this.tempoRegions[index - 1].endTick <=
            this.tempoRegions[index].startTick,
        'Tempo regions cannot overlap.',
      );
    }
  }

  final String id;
  final String name;
  final int tempo;
  final GridSubdivision grid;
  final List<TempoRegion> tempoRegions;
  final List<Measure> measures;
  final DateTime createdAt;
  final DateTime modifiedAt;

  int get measureCount => measures.length;

  int get totalTicks =>
      measures.fold<int>(0, (int total, Measure m) => total + m.lengthTicks);

  int get totalNotes =>
      measures.fold<int>(0, (int total, Measure m) => total + m.notes.length);

  int tempoAtTick(int tick) {
    var activeTempo = tempo;
    for (final TempoRegion region in tempoRegions) {
      if (region.startTick > tick) break;
      activeTempo = region.bpm;
    }
    return activeTempo;
  }

  List<TempoMark> get tempoMarks {
    return <TempoMark>[
      TempoMark(tick: 0, bpm: tempoAtTick(0)),
      for (final TempoRegion region in tempoRegions)
        if (region.startTick > 0 &&
            region.startTick < totalTicks &&
            region.bpm != tempoAtTick(region.startTick - 1))
          TempoMark(tick: region.startTick, bpm: region.bpm),
    ];
  }

  /// Elapsed seconds from the start of the pattern to an absolute tick.
  double secondsAtTick(num targetTick) {
    final double target = targetTick.toDouble().clamp(0, totalTicks).toDouble();
    var cursor = 0.0;
    var seconds = 0.0;
    var activeTempo = tempoAtTick(0);
    for (final TempoRegion region in tempoRegions) {
      final double start = region.startTick.toDouble();
      if (start <= cursor) {
        activeTempo = region.bpm;
        continue;
      }
      if (start >= target) break;
      seconds += (start - cursor) * 60 / (activeTempo * 960);
      cursor = start;
      activeTempo = region.bpm;
    }
    if (cursor < target) {
      seconds += (target - cursor) * 60 / (activeTempo * 960);
    }
    return seconds;
  }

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
    List<TempoRegion>? tempoRegions,
    List<Measure>? measures,
    DateTime? modifiedAt,
  }) {
    return DrumPattern(
      id: id,
      name: name ?? this.name,
      tempo: tempo ?? this.tempo,
      grid: grid ?? this.grid,
      tempoRegions: tempoRegions ?? this.tempoRegions,
      measures: measures ?? this.measures,
      createdAt: createdAt,
      modifiedAt: modifiedAt ?? this.modifiedAt,
    );
  }

  @override
  String toString() =>
      'DrumPattern($id, "$name", $tempo BPM, $measureCount measures)';
}
