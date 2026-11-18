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

DrumPattern elevenEightGroove() {
  DrumNote hit(String instrument, int tick) => DrumNote(
    id: '$instrument-$tick',
    instrumentId: instrument,
    tick: tick,
    durationTicks: 40,
  );
  return DrumPattern(
    id: 'eleven-eight-groove',
    name: '11-8 dotted kicks',
    tempo: 120,
    measures: [
      Measure(
        id: 'eleven',
        timeSignature: const TimeSignature(11, 8),
        notes: [
          for (var t = 0; t < 5280; t += 480) hit('hi-hat', t),
          for (var t = 240; t < 5280; t += 480) hit('snare', t),
          for (final t in [0, 720, 1440, 2160, 2880, 3600, 4320, 4800])
            hit('kick', t),
        ],
      ),
    ],
    createdAt: DateTime.utc(2026),
    modifiedAt: DateTime.utc(2026),
  );
}

DrumPattern restCollisionGroove() {
  final p = syncopatedIntro();
  return DrumPattern(
    id: 'rest-collision',
    name: 'Independent voice rests',
    tempo: p.tempo,
    createdAt: p.createdAt,
    modifiedAt: p.modifiedAt,
    measures: [
      Measure(
        id: 'collision',
        timeSignature: TimeSignature.fourFour,
        notes: [
          for (final t in [0, 480, 960, 1440, 1920, 2400, 2880, 3360])
            DrumNote(
              id: 'h$t',
              instrumentId: 'hi-hat',
              tick: t,
              durationTicks: 40,
            ),
          const DrumNote(
            id: 'kick',
            instrumentId: 'kick',
            tick: 0,
            durationTicks: 1920,
            durationIsExplicit: true,
          ),
          const DrumNote(
            id: 'pedal',
            instrumentId: 'pedal-hi-hat',
            tick: 960,
            durationTicks: 480,
            durationIsExplicit: true,
          ),
        ],
      ),
    ],
  );
}

DrumPattern shortNoteGroove(int duration) {
  final p = elevenEightGroove();
  return DrumPattern(
    id: 'short-note-$duration',
    name: 'Manual short notes $duration',
    tempo: 120,
    createdAt: p.createdAt,
    modifiedAt: p.modifiedAt,
    measures: [
      p.measures.single.copyWith(
        notes: [
          for (final n in p.measures.single.notes)
            if (n.tick == 0 &&
                (n.instrumentId == 'hi-hat' || n.instrumentId == 'kick'))
              n.copyWith(durationTicks: duration, durationIsExplicit: true)
            else
              n,
        ],
      ),
    ],
  );
}
