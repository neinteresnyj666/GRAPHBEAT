import 'package:ostinato/features/editor/domain/entities/measure.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/domain/entities/pattern.dart';
import 'package:ostinato/features/editor/domain/entities/time_signature.dart';

// Reconstructed attack pattern from the supplied images, not an imported
// copy of the user's original project (its saved data was not attached).
DrumPattern syncopatedIntro() {
  DrumNote hit(String instrument, int tick) => DrumNote(
    id: '$instrument-$tick',
    instrumentId: instrument,
    tick: tick,
    durationTicks: 40,
  );
  return DrumPattern(
    id: 'syncopated-intro',
    name: 'Syncopated intro',
    tempo: 100,
    measures: [
      Measure(
        id: 'intro',
        timeSignature: TimeSignature.fourFour,
        notes: [
          hit('crash', 0),
          for (final t in [240, 720, 1200, 1440, 1920, 2880, 3360])
            hit('hi-hat', t),
          for (final t in [0, 720, 1440, 3120]) hit('kick', t),
          hit('pedal-hi-hat', 960),
          hit('snare', 1920),
          hit('high-tom', 2400),
          for (final t in [3360, 3600]) hit('snare', t),
        ],
      ),
    ],
    createdAt: DateTime.utc(2026),
    modifiedAt: DateTime.utc(2026),
  );
}
