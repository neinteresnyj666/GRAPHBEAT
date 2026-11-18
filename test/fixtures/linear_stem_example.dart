import 'package:ostinato/features/editor/domain/entities/measure.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/domain/entities/pattern.dart';
import 'package:ostinato/features/editor/domain/entities/time_signature.dart';

DrumPattern linearStemExample({bool flipped = false, bool chord = false}) =>
    DrumPattern(
      id: 'linear-stems-${flipped ? 'down' : 'up'}',
      name: 'Linear stem regression',
      tempo: 120,
      createdAt: DateTime.utc(2026, 11, 18),
      modifiedAt: DateTime.utc(2026, 11, 18),
      measures: [
        Measure(
          id: 'stem-bar',
          timeSignature: TimeSignature.fourFour,
          notes: [
            const DrumNote(
              id: 'eighth',
              instrumentId: 'hi-hat',
              tick: 0,
              durationTicks: 480,
              durationIsExplicit: true,
            ),
            DrumNote(
              id: 'sixteenth-a',
              instrumentId: 'snare',
              tick: 480,
              durationTicks: 240,
              durationIsExplicit: true,
              linearStemDirection: flipped ? StemDirection.down : null,
            ),
            if (chord)
              DrumNote(
                id: 'chord',
                instrumentId: 'high-tom',
                tick: 480,
                durationTicks: 240,
                durationIsExplicit: true,
                linearStemDirection: flipped ? StemDirection.down : null,
              ),
            DrumNote(
              id: 'sixteenth-b',
              instrumentId: 'kick',
              tick: 720,
              durationTicks: 240,
              durationIsExplicit: true,
              linearStemDirection: flipped ? StemDirection.down : null,
            ),
          ],
        ),
      ],
    );
