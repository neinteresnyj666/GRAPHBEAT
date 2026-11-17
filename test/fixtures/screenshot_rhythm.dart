import 'package:ostinato/features/editor/domain/entities/measure.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/domain/entities/pattern.dart';
import 'package:ostinato/features/editor/domain/entities/time_signature.dart';

DrumPattern screenshotRhythm({int graceCount = 1}) {
  DrumNote hit(String instrument, int tick) => DrumNote(
    id: '$instrument-$tick',
    instrumentId: instrument,
    tick: tick,
    durationTicks: 40,
  );
  final notes = [
    hit('snare', 0).copyWith(
      graceGroup: graceCount == 0
          ? null
          : GraceGroup(
              kind: GraceGroupKind.flam,
              hits: [
                for (var i = 0; i < graceCount; i++)
                  GraceHit(
                    id: 'grace-$i',
                    instrumentId: 'snare',
                    delayTicksBefore: 60 * (i + 1),
                  ),
              ],
            ),
    ),
    for (final t in [640, 1280]) hit('crash', t),
    for (final t in [640, 1280, 2560, 3200]) hit('kick', t),
    for (final t in [1920, 2240, 2560, 3200]) hit('snare', t),
    for (final t in [2560, 3200]) hit('low-tom', t),
  ];
  return DrumPattern(
    id: 'mixed-quarter-reference',
    name: 'Mixed quarter triplets',
    tempo: 90,
    measures: [
      Measure(
        id: 'reference',
        timeSignature: TimeSignature.fourFour,
        notes: notes,
      ),
    ],
    createdAt: DateTime.utc(2026),
    modifiedAt: DateTime.utc(2026),
  );
}
