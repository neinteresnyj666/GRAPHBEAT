import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/features/editor/domain/entities/measure.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/domain/entities/staff_voicing.dart';
import 'package:ostinato/features/editor/domain/entities/time_signature.dart';
import 'package:ostinato/features/editor/domain/services/staff_rhythm.dart';

DrumNote hit(
  int tick, {
  String instrument = 'kick',
  bool explicit = false,
  int duration = 40,
}) => DrumNote(
  id: '$instrument-$tick',
  instrumentId: instrument,
  tick: tick,
  durationTicks: duration,
  durationIsExplicit: explicit,
);

void main() {
  test('offbeat final kick fills the beat without a cascade of tiny rests', () {
    final m = Measure(
      id: 'intro',
      timeSignature: TimeSignature.fourFour,
      notes: [
        for (final t in [0, 720, 960, 1440, 3120]) hit(t),
      ],
    );
    final tokens = StaffRhythm.plan(
      m,
      StaffVoicing.handsFeet,
    ).voices.single.tokens;
    final tail = tokens.where((t) => t.tick >= 3120).toList();
    expect(tail.length, 1);
    expect(tail.single.isRest, isFalse);
    expect(tail.single.duration, 720);
    // Silence between the previous beat and the final attack remains silence.
    expect(tokens.where((t) => t.isRest).map((t) => (t.tick, t.duration)), [
      (1920, 960),
      (2880, 240),
    ]);
  });
  test(
    'syncopated eighth within a beat does not become dotted sixteenth and rest',
    () {
      final m = Measure(
        id: 'intro',
        timeSignature: TimeSignature.fourFour,
        notes: [
          for (final t in [
            0,
            240,
            720,
            1200,
            1440,
            1920,
            2400,
            2880,
            3360,
            3600,
          ])
            hit(t, instrument: 'hi-hat'),
        ],
      );
      final tokens = StaffRhythm.plan(
        m,
        StaffVoicing.linear,
      ).voices.single.tokens;
      expect(tokens.firstWhere((t) => t.tick == 240).duration, 480);
      expect(
        tokens.any((t) => t.isRest && t.tick > 240 && t.tick < 720),
        isFalse,
      );
    },
  );
  test(
    'explicit short notes retain their exact duration and following silence',
    () {
      final m = Measure(
        id: 'explicit',
        timeSignature: TimeSignature.fourFour,
        notes: [hit(3120, explicit: true, duration: 360)],
      );
      final tokens = StaffRhythm.plan(
        m,
        StaffVoicing.linear,
      ).voices.single.tokens;
      expect(tokens.singleWhere((t) => !t.isRest).duration, 360);
      expect(
        tokens.where((t) => t.isRest && t.tick >= 3480).map((t) => t.duration),
        [120, 240],
      );
      expect(
        tokens
            .where((t) => t.isRest && t.tick >= 3480)
            .fold<int>(0, (sum, t) => sum + t.duration),
        360,
      );
    },
  );
}
