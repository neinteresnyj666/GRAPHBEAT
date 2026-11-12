import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:ostinato/features/editor/domain/entities/time_signature.dart';
import 'package:ostinato/features/rhythm_dictation/domain/rhythm_evaluator.dart';
import 'package:ostinato/features/rhythm_dictation/domain/rhythm_exercise.dart';
import 'package:ostinato/features/rhythm_dictation/domain/rhythm_exercise_generator.dart';
import 'package:ostinato/features/rhythm_dictation/presentation/rhythm_space_input.dart';

void main() {
  group('RhythmExerciseGenerator', () {
    test('creates a hidden phrase, count-in, repeats, and response window', () {
      final RhythmExercise exercise = RhythmExerciseGenerator.generate(
        const RhythmDictationSettings(
          timeSignature: TimeSignature.fourFour,
          minTempo: 90,
          maxTempo: 90,
          bars: 2,
          repeats: 2,
          countInBars: 1,
        ),
        seed: 7,
      );

      expect(exercise.tempo, 90);
      expect(exercise.phraseStartTick, 3840);
      expect(exercise.phraseTicks, 7680);
      expect(exercise.responseCountInStartTick, 3840 + 7680 * 2);
      expect(exercise.responseStartTick, 3840 + 7680 * 2 + 3840);
      expect(exercise.endTick, exercise.responseStartTick + 7680);
      expect(exercise.targetOnsets, isNotEmpty);
      expect(exercise.targetOnsets, everyElement(inInclusiveRange(0, 7679)));
      expect(exercise.responseOnsets.length, exercise.targetOnsets.length);
      expect(
        exercise.pattern.measures
            .where((measure) => measure.id.startsWith('rhythm-count-in'))
            .every((measure) => measure.notes.isEmpty),
        isTrue,
      );
      final responseCountInIndex =
          exercise.responseCountInStartTick ~/ exercise.measureTicks;
      expect(
        exercise.pattern.measures[responseCountInIndex].id,
        'rhythm-response-count-in',
      );
      expect(exercise.pattern.measures[responseCountInIndex].notes, isEmpty);
    });

    test('respects allowed note durations and tempo limits', () {
      final RhythmExercise exercise = RhythmExerciseGenerator.generate(
        const RhythmDictationSettings(
          timeSignature: TimeSignature.fourFour,
          minTempo: 72,
          maxTempo: 108,
          durations: <RhythmDuration>{RhythmDuration.eighth},
          includeRests: false,
          bars: 1,
          countInBars: 0,
        ),
        seed: 19,
      );

      expect(exercise.tempo, inInclusiveRange(72, 108));
      expect(
        exercise.pattern.measures
            .expand((measure) => measure.notes)
            .every((note) => note.durationTicks == RhythmDuration.eighth.ticks),
        isTrue,
      );
    });
  });

  group('RhythmEvaluator', () {
    test('matches accurately timed key presses one to one', () {
      final RhythmEvaluation result = RhythmEvaluator.evaluate(
        expectedTicks: const <int>[0, 480, 960, 1440],
        taps: const <RhythmTap>[
          RhythmTap(tick: 0, receivedAt: Duration.zero),
          RhythmTap(tick: 480, receivedAt: Duration(milliseconds: 250)),
          RhythmTap(tick: 960, receivedAt: Duration(milliseconds: 500)),
          RhythmTap(tick: 1440, receivedAt: Duration(milliseconds: 750)),
        ],
        tempo: 120,
        shortestDurationTicks: 480,
      );

      expect(result.scorePercent, 100);
      expect(result.correctHits, 4);
      expect(result.missedTicks, isEmpty);
      expect(result.extraTaps, isEmpty);
    });

    test('does not reuse a press and reports missed and extra hits', () {
      final RhythmEvaluation result = RhythmEvaluator.evaluate(
        expectedTicks: const <int>[0, 480, 960],
        taps: const <RhythmTap>[
          RhythmTap(tick: 10, receivedAt: Duration.zero),
          RhythmTap(tick: 450, receivedAt: Duration(milliseconds: 200)),
          RhythmTap(tick: 2800, receivedAt: Duration(milliseconds: 1400)),
        ],
        tempo: 120,
        shortestDurationTicks: 480,
      );

      expect(result.correctHits, 2);
      expect(result.missedTicks, <int>[960]);
      expect(result.extraTaps, hasLength(1));
    });
  });

  group('adaptive dictation difficulty', () {
    test('raises density and duration complexity after a strong score', () {
      const settings = RhythmDictationSettings(
        adaptiveDifficulty: true,
        density: .5,
        durations: <RhythmDuration>{RhythmDuration.quarter},
      );
      final adapted = adaptRhythmDifficulty(settings, 90);
      expect(adapted.density, closeTo(.56, .0001));
      expect(adapted.durations, <RhythmDuration>{
        RhythmDuration.quarter,
        RhythmDuration.eighth,
      });
    });

    test('reduces density and duration complexity after a low score', () {
      const settings = RhythmDictationSettings(
        adaptiveDifficulty: true,
        density: .5,
        durations: <RhythmDuration>{
          RhythmDuration.quarter,
          RhythmDuration.eighth,
        },
      );
      final adapted = adaptRhythmDifficulty(settings, 40);
      expect(adapted.density, closeTo(.44, .0001));
      expect(adapted.durations, <RhythmDuration>{RhythmDuration.quarter});
    });

    test('does not modify manual settings or mid-range scores', () {
      const settings = RhythmDictationSettings(
        density: .4,
        durations: <RhythmDuration>{RhythmDuration.eighth},
      );
      final manual = adaptRhythmDifficulty(settings, 99);
      expect(manual.density, settings.density);
      expect(manual.durations, settings.durations);
      final enabled = settings.copyWith(adaptiveDifficulty: true);
      final midRange = adaptRhythmDifficulty(enabled, 70);
      expect(midRange.density, enabled.density);
      expect(midRange.durations, enabled.durations);
    });
  });

  test('Space is consumed but only a physical key-down records one press', () {
    var presses = 0;
    final KeyEventResult downResult = handleRhythmSpaceKeyEvent(
      event: const KeyDownEvent(
        physicalKey: PhysicalKeyboardKey.space,
        logicalKey: LogicalKeyboardKey.space,
        timeStamp: Duration(milliseconds: 10),
      ),
      onSpaceDown: () => presses++,
    );
    final KeyEventResult repeatResult = handleRhythmSpaceKeyEvent(
      event: const KeyRepeatEvent(
        physicalKey: PhysicalKeyboardKey.space,
        logicalKey: LogicalKeyboardKey.space,
        timeStamp: Duration(milliseconds: 20),
      ),
      onSpaceDown: () => presses++,
    );
    final KeyEventResult upResult = handleRhythmSpaceKeyEvent(
      event: const KeyUpEvent(
        physicalKey: PhysicalKeyboardKey.space,
        logicalKey: LogicalKeyboardKey.space,
        timeStamp: Duration(milliseconds: 30),
      ),
      onSpaceDown: () => presses++,
    );

    expect(downResult, KeyEventResult.handled);
    expect(repeatResult, KeyEventResult.handled);
    expect(upResult, KeyEventResult.handled);
    expect(presses, 1);
  });
}
