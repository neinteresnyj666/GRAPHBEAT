import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/features/editor/domain/entities/measure.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/domain/entities/notation_settings.dart';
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
  test(
    '11/8 repeated dotted eighth kicks have consistent compact spelling',
    () {
      final m = Measure(
        id: 'eleven',
        timeSignature: const TimeSignature(11, 8),
        notes: [
          for (final t in [0, 720, 1440, 2160, 2880, 3600, 4320, 4800]) hit(t),
        ],
      );
      final tokens = StaffRhythm.plan(
        m,
        StaffVoicing.handsFeet,
      ).voices.single.tokens;
      expect(tokens.where((t) => t.isRest), isEmpty);
      expect(tokens.map((t) => t.duration), [
        720,
        720,
        720,
        720,
        720,
        720,
        480,
        480,
      ]);
    },
  );
  test(
    'adjacent entered rests compact inside a group without moving attacks',
    () {
      final m = Measure(
        id: 'rests',
        timeSignature: const TimeSignature(11, 8),
        notes: [hit(0, explicit: true, duration: 240), hit(720)],
        rests: const [
          StaffRest(
            id: 'a',
            instrumentId: 'kick',
            tick: 240,
            durationTicks: 240,
          ),
          StaffRest(
            id: 'b',
            instrumentId: 'kick',
            tick: 480,
            durationTicks: 240,
          ),
        ],
      );
      final tokens = StaffRhythm.plan(
        m,
        StaffVoicing.handsFeet,
      ).voices.single.tokens;
      expect(tokens.first.duration, 240);
      expect(tokens[1].isRest, isTrue);
      expect((tokens[1].tick, tokens[1].duration), (240, 480));
      expect(tokens[2].tick, 720);
      expect(m.rests.length, 2);
    },
  );
  test('saved 11/8 beat grouping retains priority over the default style', () {
    final m = Measure(
      id: 'custom',
      timeSignature: const TimeSignature(11, 8),
      notation: const NotationSettings(beatGroups: [2, 3, 3, 3]),
      notes: [hit(0), hit(720), hit(1440)],
    );
    final plan = StaffRhythm.plan(m, StaffVoicing.handsFeet);
    expect(plan.meter.groups, [960, 1440, 1440, 1440]);
    expect(
      plan.voices.single.tokens.firstWhere((t) => t.tick == 720).duration,
      240,
    );
  });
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
        unorderedEquals([120, 240]),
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
