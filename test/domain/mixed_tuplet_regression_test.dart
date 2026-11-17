import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/features/editor/domain/entities/measure.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/domain/entities/time_signature.dart';
import 'package:ostinato/features/editor/domain/entities/staff_voicing.dart';
import 'package:ostinato/features/editor/domain/services/staff_rhythm.dart';

Measure example(List<int> positions, {List<StaffRest> rests = const []}) =>
    Measure(
      id: 'reference',
      timeSignature: TimeSignature.fourFour,
      notes: [
        for (final t in positions)
          DrumNote(
            id: 'n$t',
            instrumentId: 'snare',
            tick: t,
            durationTicks: 40,
          ),
      ],
      rests: rests,
    );
void main() {
  test('reference keeps two quarter-triplet groups with a divided first beat in the second', () {
    final measure = example([0, 640, 1280, 1920, 2240, 2560, 3200]);
    final voice = StaffRhythm.plan(measure, StaffVoicing.linear).voices.single;
    expect(voice.tuplets.map((g) => g.baseDuration), [960, 960]);
    expect(voice.tokens.map((t) => t.duration), [
      640,
      640,
      640,
      320,
      320,
      640,
      640,
    ]);
    expect(voice.tokens.any((t) => t.isRest), isFalse);
    expect(voice.tokens.map((t) => t.baseDuration), [
      960,
      960,
      960,
      480,
      480,
      960,
      960,
    ]);
    expect(
      StaffRhythm.engravedNoteEndTicks(measure, StaffVoicing.linear)['n3200'],
      3840,
    );
  });
  test('uniform eighth triplets stay two eighth-triplet groups', () {
    final v = StaffRhythm.plan(
      example([0, 320, 640, 960, 1280, 1600]),
      StaffVoicing.linear,
    ).voices.single;
    expect(v.tuplets.map((g) => g.baseDuration), [480, 480]);
    expect(v.tokens.take(6).map((t) => t.duration), List.filled(6, 320));
  });
  test('a real entered rest inside a mixed triplet is retained', () {
    final v = StaffRhythm.plan(
      example(
        [0, 640, 1280, 1920, 2240, 2560, 3200],
        rests: const [
          StaffRest(
            id: 'intentional',
            instrumentId: 'snare',
            tick: 2880,
            durationTicks: 320,
          ),
        ],
      ),
      StaffVoicing.linear,
    ).voices;
    expect(v.length, 1);
    expect(v.single.tokens.singleWhere((t) => t.tick == 2880).isRest, isTrue);
    expect(v.single.tokens.singleWhere((t) => t.tick == 2560).duration, 320);
  });
}
