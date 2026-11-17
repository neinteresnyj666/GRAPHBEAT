import 'package:ostinato/features/editor/domain/entities/measure.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/domain/entities/notation_settings.dart';
import 'package:ostinato/features/editor/domain/entities/time_signature.dart';
import 'package:ostinato/features/editor/domain/entities/pattern.dart';

List<DrumPattern> notationExamples() {
  DrumNote n(
    String id,
    String instrument,
    int tick, {
    int duration = 40,
    bool explicit = false,
  }) => DrumNote(
    id: id,
    instrumentId: instrument,
    tick: tick,
    durationTicks: duration,
    durationIsExplicit: explicit,
  );
  final bars = <Measure>[
    Measure(
      id: 'rock',
      sectionName: 'Rock groove',
      timeSignature: TimeSignature.fourFour,
      notes: [
        for (final t in [0, 480, 960, 1440, 1920, 2400, 2880, 3360])
          n('h$t', 'hi-hat', t),
        for (final t in [0, 1920, 2640]) n('k$t', 'kick', t),
        for (final t in [960, 2880]) n('s$t', 'snare', t),
      ],
    ),
    Measure(
      id: 'syncopation',
      sectionName: 'Syncopated sixteenths',
      timeSignature: TimeSignature.fourFour,
      notes: [
        for (final t in [0, 720, 960, 1680, 1920, 2160, 2880])
          n('k$t', 'kick', t),
        for (final t in [0, 240, 720, 960, 1440, 1920, 2640, 2880, 3360])
          n('h$t', 'hi-hat', t),
      ],
    ),
    Measure(
      id: 'eighth-triplets',
      sectionName: 'Eighth triplets',
      timeSignature: TimeSignature.fourFour,
      notes: [
        for (final t in [
          0,
          320,
          640,
          960,
          1600,
          1920,
          2240,
          2560,
          2880,
          3200,
          3520,
        ])
          n('s$t', 'snare', t),
      ],
    ),
    Measure(
      id: 'mixed',
      sectionName: 'Straight and triplet',
      timeSignature: TimeSignature.fourFour,
      notes: [
        for (final t in [
          0,
          240,
          480,
          720,
          960,
          1120,
          1280,
          1440,
          1600,
          1760,
          1920,
          2400,
          2880,
          3360,
        ])
          n('s$t', 'snare', t),
      ],
    ),
    Measure(
      id: 'compound',
      sectionName: 'Ordinary eighths in 6/8',
      timeSignature: TimeSignature.sixEight,
      notes: [
        for (final t in [0, 480, 960, 1440, 1920, 2400]) n('h$t', 'hi-hat', t),
        for (final t in [0, 1440]) n('k$t', 'kick', t),
      ],
    ),
    Measure(
      id: 'additive',
      sectionName: '7/8 grouped 2+3+2',
      timeSignature: TimeSignature.sevenEight,
      notation: const NotationSettings(beatGroups: [2, 3, 2]),
      notes: [
        for (final t in [0, 480, 960, 1440, 1920, 2400, 2880])
          n('s$t', 'snare', t),
      ],
    ),
    Measure(
      id: 'durations',
      sectionName: 'Independent written lengths',
      timeSignature: TimeSignature.fourFour,
      notes: [
        n('long', 'snare', 0, duration: 1920, explicit: true),
        n('short', 'kick', 0, duration: 480, explicit: true),
        n('next', 'kick', 480),
        n('sync', 'snare', 2400, duration: 960, explicit: true),
      ],
    ),
    Measure(
      id: 'ornaments',
      sectionName: 'Ghost / accent / flam / roll',
      timeSignature: TimeSignature.fourFour,
      notes: [
        n('ghost', 'snare', 0).copyWith(
          articulation: NoteArticulation.ghost,
          dynamicMark: DynamicMark.crescendo,
        ),
        n('accent', 'snare', 480).copyWith(
          articulation: NoteArticulation.accent,
          sticking: StickingHand.right,
          dynamicMark: DynamicMark.crescendo,
        ),
        n('flam', 'snare', 960).copyWith(
          graceGroup: GraceGroup(
            kind: GraceGroupKind.flam,
            hits: const [
              GraceHit(id: 'g', instrumentId: 'snare', delayTicksBefore: 60),
            ],
          ),
        ),
        n('roll', 'snare', 1920, duration: 960, explicit: true).copyWith(
          roll: const RollSpec(kind: RollKind.doubleStroke, strokeCount: 8),
        ),
        n('hat', 'hi-hat', 2880).copyWith(technique: DrumTechnique.open),
      ],
    ),
  ];
  return [
    for (final m in bars)
      DrumPattern(
        id: 'review-${m.id}',
        name: m.sectionName!,
        tempo: 90,
        measures: [m],
        createdAt: DateTime.utc(2026),
        modifiedAt: DateTime.utc(2026),
      ),
  ];
}
