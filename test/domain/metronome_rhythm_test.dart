import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/features/playback/domain/metronome_program.dart';
import 'package:ostinato/features/editor/domain/entities/time_signature.dart';
import 'package:ostinato/features/playback/presentation/standalone_metronome_controller.dart';

void main() {
  test(
    'workout uses a continuous audio clock across ramps and repeated laps',
    () {
      final clock = MetronomeTempoClock(MetronomeStage.workout, 3840, 1, 960);
      expect(clock.length, 64 * 3840);
      expect(clock.stageAt(8 * 3840), 1);
      expect(clock.tempoAt(32 * 3840), 100);
      expect(clock.tempoAt(40 * 3840), 110);
      final slow = MetronomeTempoClock(MetronomeStage.workout, 3840, .8, 960);
      expect(slow.duration, closeTo(clock.duration / .8, 1e-8));
      for (final bar in [0, 7.5, 8, 24, 31.7, 40, 56, 64, 72.3, 128]) {
        final tick = bar * 3840.0;
        expect(clock.tickAt(clock.secondsAt(tick)), closeTo(tick, 1e-7));
      }
    },
  );

  test('training presets preserve the ramp, voice mix and gap seed', () {
    final workout = MetronomeTraining.workout.copyWith(
      gap: true,
      gapStyle: MetronomeGapStyle.random,
      gapTarget: MetronomeGapTarget.b,
      seed: 130,
      aMute: true,
      speed: 80,
    );
    final restored = MetronomeTraining.fromJson(workout.toJson());
    expect(restored.toJson(), workout.toJson());
    expect(restored.totalBars, 64);
  });

  test('7/8 triplets follow the grouped pulse lengths and keep silent groups silent', () {
    const state = StandaloneMetronomeState(
      timeSignature: TimeSignature.sevenEight,
      beatsPerMeasure: 3,
      mode: MetronomeClickMode.triplets,
      pulses: [
        MetronomePulse.accent,
        MetronomePulse.silent,
        MetronomePulse.quiet,
      ],
    );
    expect(state.pulseLengths, [960, 960, 1440]);
    expect(state.clicks.map((click) => click.tick), [
      0,
      320,
      640,
      1920,
      2400,
      2880,
    ]);
    expect(state.clicks.where((click) => click.accent).single.tick, 0);
    expect(state.clicks[3].gain, .34);
  });

  test('swing delays only the second click of each binary pair', () {
    const state = StandaloneMetronomeState(
      mode: MetronomeClickMode.sixteenths,
      swing: .625,
    );
    expect(state.clicks.take(5).map((click) => click.tick), [
      0,
      300,
      480,
      780,
      960,
    ]);
  });
}
