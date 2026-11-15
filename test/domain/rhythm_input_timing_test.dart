import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/features/playback/data/audio_output_clock.dart';
import 'package:ostinato/features/rhythm_dictation/domain/rhythm_evaluator.dart';
import 'package:ostinato/features/rhythm_dictation/domain/rhythm_exercise.dart';
import 'package:ostinato/features/rhythm_dictation/domain/rhythm_exercise_generator.dart';
import 'package:ostinato/features/rhythm_dictation/domain/rhythm_input_window.dart';

void main() {
  test('one output clock maps original and compensated input times', () {
    final clock = AudioOutputClock(
      nowMs: 5030,
      renderTime: 1.15,
      reportedLatency: .08,
      outputPerformanceMs: 5020,
      outputAudioTime: 1,
    );
    expect(clock.audioTimeAt(5000), closeTo(.98, 1e-10));
    expect(clock.audioTimeAt(4982), closeTo(.962, 1e-10));
  });

  test('zero, stale and invalid output clocks use reported latency', () {
    for (final (timestamp, outputTime) in <(double, double)>[
      (0, 0),
      (4000, .1),
      (5030, double.nan),
      (5030, 2),
      (5040, 1),
    ]) {
      final clock = AudioOutputClock(
        nowMs: 5030,
        renderTime: 1.15,
        reportedLatency: .08,
        outputPerformanceMs: timestamp,
        outputAudioTime: outputTime,
      );
      expect(clock.audioTimeAt(5000), closeTo(1.04, 1e-10));
    }
  });

  test('original event tick governs the boundary and the final count-in', () {
    final exercise = RhythmExerciseGenerator.generate(
      const RhythmDictationSettings(minTempo: 120, maxTempo: 120),
    );
    final window = RhythmInputWindow(exercise);
    final end = exercise.endTick.toDouble();
    final start = exercise.responseStartTick.toDouble();
    expect(window.scoreTick(raw: end - 1, corrected: end + 2), end + 2);
    expect(window.scoreTick(raw: end, corrected: end - 20), isNull);
    expect(window.scoreTick(raw: end + 1, corrected: end - 20), isNull);
    expect(window.scoreTick(raw: start, corrected: start - 10), start - 10);
    final lastClick = start - window.beatTicks;
    expect(
      window.scoreTick(raw: lastClick, corrected: lastClick - 8),
      start - 8,
    );
    expect(
      window.scoreTick(raw: lastClick - window.beatTicks, corrected: start),
      isNull,
    );
  });

  test('MIDI calibration requires four matched notes from the chosen port', () {
    final offsets = [30, 18, 6, 22, -25, -25, -25, -25, -30];
    final expected = List<int>.generate(offsets.length, (i) => i * 960);
    final taps = List<RhythmTap>.generate(
      offsets.length,
      (i) => RhythmTap(
        tick: expected[i] + offsets[i] * 1.92,
        receivedAt: Duration(milliseconds: i * 500),
        source: i < 4 || i == 8 ? RhythmTapSource.midi : RhythmTapSource.space,
        midiDeviceId: i < 4
            ? 'A'
            : i == 8
            ? 'B'
            : null,
      ),
    );
    final evaluation = RhythmEvaluator.evaluate(
      expectedTicks: expected,
      taps: taps,
      tempo: 120,
      shortestDurationTicks: 240,
    );
    expect(evaluation.correctHits, taps.length);
    expect(RhythmEvaluator.suggestedMidiOffset(evaluation, 'A'), 20);
    expect(RhythmEvaluator.suggestedMidiOffset(evaluation, 'B'), isNull);
    expect(RhythmEvaluator.suggestedMidiOffset(evaluation, null), isNull);
  });
}
