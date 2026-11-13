import 'dart:math';

import '../../editor/domain/entities/grid_subdivision.dart';
import '../../editor/domain/entities/instrument.dart';
import '../../editor/domain/entities/measure.dart';
import '../../editor/domain/entities/note.dart';
import '../../editor/domain/entities/pattern.dart';
import 'rhythm_exercise.dart';

abstract final class RhythmExerciseGenerator {
  static RhythmExercise generate(
    RhythmDictationSettings settings, {
    int? seed,
  }) {
    final Random random = Random(seed);
    final int tempo =
        settings.minTempo +
        random.nextInt(settings.maxTempo - settings.minTempo + 1);
    final int measureTicks = settings.timeSignature.measureTicks;
    final int phraseTicks = measureTicks * settings.bars;
    final List<_GeneratedBar> bars = <_GeneratedBar>[
      for (var index = 0; index < settings.bars; index++)
        _generateBar(settings, random, measureTicks),
    ];
    final int shortestDuration = settings.durations
        .map((RhythmDuration duration) => duration.ticks)
        .reduce((int a, int b) => a < b ? a : b);
    final List<int> targetOnsets = <int>[
      for (var bar = 0; bar < bars.length; bar++)
        for (final int tick in bars[bar].onsets) bar * measureTicks + tick,
    ];

    final int phraseStart = settings.countInBars * measureTicks;
    final int responseCountInStart =
        phraseStart + phraseTicks * settings.repeats;
    final int responseStart = responseCountInStart + measureTicks;
    final int endTick = responseStart + phraseTicks;
    final List<Measure> measures = <Measure>[];
    final DateTime now = DateTime.now();
    var id = 0;
    for (var index = 0; index < settings.countInBars; index++) {
      measures.add(
        Measure(
          id: 'rhythm-count-in-$index',
          timeSignature: settings.timeSignature,
        ),
      );
    }
    for (var repeat = 0; repeat < settings.repeats; repeat++) {
      for (var bar = 0; bar < bars.length; bar++) {
        final List<DrumNote> repeatedNotes = <DrumNote>[];
        for (final DrumNote note in bars[bar].notes) {
          id++;
          repeatedNotes.add(
            DrumNote(
              id: 'rhythm-hit-$id',
              instrumentId: note.instrumentId,
              tick: note.tick,
              durationTicks: note.durationTicks,
              articulation: note.articulation,
              technique: note.technique,
              velocity: note.velocity,
            ),
          );
        }
        measures.add(
          Measure(
            id: 'rhythm-prompt-$repeat-$bar',
            timeSignature: settings.timeSignature,
            notes: repeatedNotes,
          ),
        );
      }
    }
    measures.add(
      Measure(
        id: 'rhythm-response-count-in',
        timeSignature: settings.timeSignature,
      ),
    );
    for (var index = 0; index < settings.bars; index++) {
      measures.add(
        Measure(
          id: 'rhythm-answer-$index',
          timeSignature: settings.timeSignature,
        ),
      );
    }

    final DrumPattern pattern = DrumPattern(
      id: 'rhythm-dictation-${seed ?? now.microsecondsSinceEpoch}',
      name: 'Rhythm Dictation',
      tempo: tempo,
      grid: GridSubdivision.sixteenth,
      measures: measures,
      createdAt: now,
      modifiedAt: now,
    );
    return RhythmExercise(
      pattern: pattern,
      tempo: tempo,
      targetOnsets: List<int>.unmodifiable(targetOnsets),
      phraseStartTick: phraseStart,
      responseCountInStartTick: responseCountInStart,
      responseStartTick: responseStart,
      endTick: endTick,
      measureTicks: measureTicks,
      shortestDurationTicks: shortestDuration,
    );
  }

  static _GeneratedBar _generateBar(
    RhythmDictationSettings settings,
    Random random,
    int measureTicks,
  ) {
    final List<RhythmDuration> choices = settings.durations.toList()
      ..sort(
        (RhythmDuration a, RhythmDuration b) => b.ticks.compareTo(a.ticks),
      );
    final List<DrumNote> notes = <DrumNote>[];
    final List<int> onsets = <int>[];
    var tick = 0;
    var index = 0;
    while (tick < measureTicks) {
      final int remaining = measureTicks - tick;
      final List<RhythmDuration> fitting = choices
          .where((RhythmDuration choice) => choice.ticks <= remaining)
          .toList();
      final RhythmDuration duration = fitting.isEmpty
          ? RhythmDuration.sixteenth
          : _chooseDuration(fitting, settings.density, random);
      final int actualDuration = duration.ticks <= remaining
          ? duration.ticks
          : remaining;
      final bool first = index == 0;
      final bool finalSlot = tick + actualDuration >= measureTicks;
      final double restChance = settings.includeRests
          ? (0.10 + (1 - settings.density) * .32)
          : 0;
      final bool rest =
          !first && !finalSlot && random.nextDouble() < restChance;
      if (!rest) {
        final bool offPulse = tick % settings.timeSignature.pulseTicks != 0;
        final bool accent =
            settings.accentsAndSyncopation &&
            offPulse &&
            random.nextDouble() < .42;
        onsets.add(tick);
        notes.add(
          DrumNote(
            id: 'rhythm-generated-$index',
            instrumentId: DrumKit.snare.id,
            tick: tick,
            durationTicks: actualDuration,
            articulation: accent
                ? NoteArticulation.accent
                : NoteArticulation.normal,
            velocity: accent ? 118 : 88,
          ),
        );
      }
      tick += actualDuration;
      index++;
    }
    if (onsets.length < 2 && measureTicks > 240) {
      final int tick = (measureTicks ~/ 2 ~/ 240) * 240;
      if (!onsets.contains(tick)) {
        onsets.add(tick);
        notes.add(
          DrumNote(
            id: 'rhythm-generated-fallback',
            instrumentId: DrumKit.snare.id,
            tick: tick,
            durationTicks: (measureTicks - tick).clamp(1, 240).toInt(),
            velocity: 88,
          ),
        );
      }
    }
    notes.sort((DrumNote a, DrumNote b) => a.tick.compareTo(b.tick));
    onsets.sort();
    return _GeneratedBar(notes: notes, onsets: onsets);
  }

  static RhythmDuration _chooseDuration(
    List<RhythmDuration> choices,
    double density,
    Random random,
  ) {
    if (choices.length == 1) return choices.single;
    // Lower density favors longer note values, while high density gives
    // shorter values more weight without violating the user's duration set.
    final double draw = random.nextDouble();
    final List<RhythmDuration> longestFirst = choices;
    final int index = (draw * (1.4 - density * .7) * longestFirst.length)
        .floor()
        .clamp(0, longestFirst.length - 1);
    return longestFirst[index];
  }
}

final class _GeneratedBar {
  const _GeneratedBar({required this.notes, required this.onsets});

  final List<DrumNote> notes;
  final List<int> onsets;
}
