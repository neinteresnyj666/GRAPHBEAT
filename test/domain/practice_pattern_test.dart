import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/features/editor/data/initial_pattern.dart';
import 'package:ostinato/features/editor/domain/entities/measure.dart';
import 'package:ostinato/features/editor/domain/entities/pattern.dart';
import 'package:ostinato/features/editor/domain/entities/tempo_region.dart';
import 'package:ostinato/features/practice/domain/practice_pattern.dart';

void main() {
  test('practice range keeps source measures and clips its tempo map', () {
    final DrumPattern initial = createInitialPattern(
      now: DateTime.utc(2026, 11, 12),
    );
    final source = DrumPattern(
      id: initial.id,
      name: initial.name,
      tempo: 90,
      kitInstrumentIds: initial.effectiveKitInstrumentIds,
      measures: <Measure>[
        for (var i = 0; i < 4; i++)
          Measure(
            id: 'practice-measure-$i',
            timeSignature: initial.measures[i % 2].timeSignature,
            notes: initial.measures[i % 2].notes,
          ),
      ],
      tempoRegions: const <TempoRegion>[
        TempoRegion(startTick: 3840, endTick: 7680, bpm: 110),
        TempoRegion(startTick: 7680, endTick: 15360, bpm: 100),
      ],
      createdAt: initial.createdAt,
      modifiedAt: initial.modifiedAt,
    );

    final DrumPattern practice = patternForPracticeRange(
      source,
      firstMeasure: 1,
      lastMeasure: 2,
    );

    expect(practice.measures, hasLength(2));
    expect(practice.totalTicks, 7680);
    expect(practice.tempo, 110);
    expect(practice.tempoRegions, hasLength(1));
    expect(practice.tempoRegions.single.startTick, 3840);
    expect(practice.tempoRegions.single.endTick, 7680);
    expect(practice.tempoRegions.single.bpm, 100);
    expect(source.measures, hasLength(4));
    expect(source.tempoRegions.first.startTick, 3840);
  });

  test('practice range clamps indices and never returns an empty range', () {
    final source = createInitialPattern(now: DateTime.utc(2026, 11, 12));
    final DrumPattern practice = patternForPracticeRange(
      source,
      firstMeasure: 100,
      lastMeasure: -1,
    );

    expect(practice.measures, hasLength(1));
    expect(practice.measures.single.id, source.measures.last.id);
  });
}
