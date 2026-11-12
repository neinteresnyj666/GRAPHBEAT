import '../../editor/domain/entities/measure.dart';
import '../../editor/domain/entities/pattern.dart';
import '../../editor/domain/entities/tempo_region.dart';

/// Returns a self-contained playback view of an inclusive measure range.
/// The source pattern and its measures are never mutated.
DrumPattern patternForPracticeRange(
  DrumPattern source, {
  required int firstMeasure,
  required int lastMeasure,
}) {
  if (source.measures.isEmpty) {
    throw ArgumentError.value(source.measures, 'source.measures');
  }
  final int first = firstMeasure.clamp(0, source.measureCount - 1);
  final int last = lastMeasure.clamp(first, source.measureCount - 1);
  final List<Measure> measures = source.measures.sublist(first, last + 1);
  final int startTick = source.measures
      .take(first)
      .fold<int>(0, (sum, measure) => sum + measure.lengthTicks);
  final int endTick =
      startTick +
      measures.fold<int>(0, (sum, measure) => sum + measure.lengthTicks);
  final int initialTempo = source.tempoAtTick(startTick);
  final List<TempoRegion> regions = <TempoRegion>[
    for (final TempoRegion region in source.tempoRegions)
      if (region.startTick > startTick && region.startTick < endTick)
        TempoRegion(
          startTick: region.startTick - startTick,
          endTick:
              region.endTick.clamp(region.startTick + 1, endTick) - startTick,
          bpm: region.bpm,
        ),
  ];
  return DrumPattern(
    id: source.id,
    name: source.name,
    tempo: initialTempo,
    grid: source.grid,
    kitInstrumentIds: source.effectiveKitInstrumentIds,
    instrumentMix: source.instrumentMix,
    measures: measures,
    tempoRegions: regions,
    createdAt: source.createdAt,
    modifiedAt: source.modifiedAt,
  );
}
