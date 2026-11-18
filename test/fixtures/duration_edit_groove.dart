import 'package:ostinato/features/editor/domain/entities/measure.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/domain/entities/pattern.dart';
import 'package:ostinato/features/editor/domain/entities/time_signature.dart';

DrumPattern durationEditGroove({
  int? duration,
  StemDirection stem = StemDirection.automatic,
}) {
  DrumNote hit(String instrument, int tick) => DrumNote(
    id: '$instrument-$tick',
    instrumentId: instrument,
    tick: tick,
    durationTicks: 40,
  );
  final snare = hit('snare', 480).copyWith(
    durationTicks: duration ?? 40,
    durationIsExplicit: duration != null,
    stemDirection: stem,
  );
  return DrumPattern(
    id: 'duration-edit-${duration ?? 'auto'}-${stem.name}',
    name: 'Duration edit regression',
    tempo: 120,
    measures: [
      Measure(
        id: 'edit',
        timeSignature: const TimeSignature(11, 8),
        notes: [
          for (final t in [
            0,
            480,
            960,
            1440,
            1920,
            2400,
            2880,
            3360,
            3840,
            4320,
            4800,
          ])
            hit('hi-hat', t),
          snare,
          for (final t in [
            240,
            960,
            1200,
            1680,
            2160,
            2640,
            3120,
            3360,
            3840,
            4080,
            4560,
            5040,
          ])
            hit('snare', t),
          for (final t in [0, 720, 1440, 2160, 2880, 3600, 4320, 4800])
            hit('kick', t),
        ],
      ),
    ],
    createdAt: DateTime.utc(2026),
    modifiedAt: DateTime.utc(2026),
  );
}
