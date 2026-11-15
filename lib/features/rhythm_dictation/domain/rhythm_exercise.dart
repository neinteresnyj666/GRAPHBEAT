import 'package:flutter/foundation.dart';

import '../../editor/domain/entities/pattern.dart';
import '../../editor/domain/entities/time_signature.dart';

enum RhythmDuration {
  quarter('Quarter', 960),
  eighth('Eighth', 480),
  sixteenth('Sixteenth', 240);

  const RhythmDuration(this.label, this.ticks);

  final String label;
  final int ticks;
}

enum RhythmExercisePhase {
  ready,
  loading,
  countIn,
  listening,
  responseCountIn,
  answering,
  result,
}

@immutable
final class RhythmDictationSettings {
  const RhythmDictationSettings({
    this.timeSignature = TimeSignature.fourFour,
    this.minTempo = 60,
    this.maxTempo = 120,
    this.durations = const <RhythmDuration>{
      RhythmDuration.quarter,
      RhythmDuration.eighth,
      RhythmDuration.sixteenth,
    },
    this.includeRests = true,
    this.density = .48,
    this.accentsAndSyncopation = false,
    this.adaptiveDifficulty = false,
    this.bars = 1,
    this.repeats = 1,
    this.countInBars = 1,
  });

  final TimeSignature timeSignature;
  final int minTempo;
  final int maxTempo;
  final Set<RhythmDuration> durations;
  final bool includeRests;
  final double density;
  final bool accentsAndSyncopation;
  final bool adaptiveDifficulty;
  final int bars;
  final int repeats;
  final int countInBars;

  RhythmDictationSettings copyWith({
    TimeSignature? timeSignature,
    int? minTempo,
    int? maxTempo,
    Set<RhythmDuration>? durations,
    bool? includeRests,
    double? density,
    bool? accentsAndSyncopation,
    bool? adaptiveDifficulty,
    int? bars,
    int? repeats,
    int? countInBars,
  }) => RhythmDictationSettings(
    timeSignature: timeSignature ?? this.timeSignature,
    minTempo: minTempo ?? this.minTempo,
    maxTempo: maxTempo ?? this.maxTempo,
    durations: durations ?? this.durations,
    includeRests: includeRests ?? this.includeRests,
    density: density ?? this.density,
    accentsAndSyncopation: accentsAndSyncopation ?? this.accentsAndSyncopation,
    adaptiveDifficulty: adaptiveDifficulty ?? this.adaptiveDifficulty,
    bars: bars ?? this.bars,
    repeats: repeats ?? this.repeats,
    countInBars: countInBars ?? this.countInBars,
  );
}

/// Nudges enabled adaptive settings after a completed exercise, with hard
/// bounds so successive exercises cannot drift into impractical values.
RhythmDictationSettings adaptRhythmDifficulty(
  RhythmDictationSettings settings,
  int scorePercent,
) {
  if (!settings.adaptiveDifficulty) return settings;
  if (scorePercent >= 85) {
    final Set<RhythmDuration> durations = Set<RhythmDuration>.of(
      settings.durations,
    );
    if (durations.contains(RhythmDuration.quarter)) {
      durations.add(RhythmDuration.eighth);
    } else if (durations.contains(RhythmDuration.eighth)) {
      durations.add(RhythmDuration.sixteenth);
    }
    return settings.copyWith(
      density: (settings.density + .06).clamp(.15, .9).toDouble(),
      durations: durations,
    );
  }
  if (scorePercent < 60) {
    final Set<RhythmDuration> durations = Set<RhythmDuration>.of(
      settings.durations,
    );
    if (durations.length > 1) durations.remove(durations.last);
    return settings.copyWith(
      density: (settings.density - .06).clamp(.15, .9).toDouble(),
      durations: durations,
    );
  }
  return settings;
}

@immutable
final class RhythmExercise {
  const RhythmExercise({
    required this.pattern,
    required this.tempo,
    required this.targetOnsets,
    required this.phraseStartTick,
    required this.responseCountInStartTick,
    required this.responseStartTick,
    required this.endTick,
    required this.measureTicks,
    required this.shortestDurationTicks,
  });

  final DrumPattern pattern;
  final int tempo;
  final List<int> targetOnsets;
  final int phraseStartTick;
  final int responseCountInStartTick;
  final int responseStartTick;
  final int endTick;
  final int measureTicks;
  final int shortestDurationTicks;

  int get phraseTicks => endTick - responseStartTick;

  List<int> get responseOnsets => <int>[
    for (final int tick in targetOnsets) responseStartTick + tick,
  ];
}

enum RhythmTapSource { space, midi }

@immutable
final class RhythmTap {
  const RhythmTap({
    required this.tick,
    required this.receivedAt,
    this.source = RhythmTapSource.space,
    this.midiDeviceId,
  });

  final RhythmTapSource source;
  final String? midiDeviceId;

  /// Fractional song tick mapped from the input event to audible Web Audio time.
  final double tick;

  /// Monotonic receipt time for diagnostics; never used as the beat clock.
  final Duration receivedAt;
}

@immutable
final class RhythmMatch {
  const RhythmMatch({
    required this.expectedTick,
    required this.tap,
    required this.errorMilliseconds,
  });

  final int expectedTick;
  final RhythmTap tap;
  double get actualTick => tap.tick;
  final double errorMilliseconds;
}

@immutable
final class RhythmEvaluation {
  const RhythmEvaluation({
    required this.scorePercent,
    required this.matches,
    required this.missedTicks,
    required this.extraTaps,
    required this.earlyCount,
    required this.lateCount,
    required this.toleranceMilliseconds,
  });

  final int scorePercent;
  final List<RhythmMatch> matches;
  final List<int> missedTicks;
  final List<RhythmTap> extraTaps;
  final int earlyCount;
  final int lateCount;
  final double toleranceMilliseconds;

  int get correctHits => matches.length;
}
