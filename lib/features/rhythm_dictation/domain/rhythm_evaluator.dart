import '../../editor/domain/entities/musical_time.dart';
import 'rhythm_exercise.dart';

abstract final class RhythmEvaluator {
  static double toleranceMilliseconds(int tempo, int shortestDurationTicks) =>
      (shortestDurationTicks * 60000 / (tempo * MusicalTime.ppq) * .36).clamp(
        35.0,
        120.0,
      );

  static int? suggestedMidiOffset(
    RhythmEvaluation? evaluation,
    String? deviceId,
  ) {
    if (evaluation == null || deviceId == null) return null;
    final errors = [
      for (final match in evaluation.matches)
        if (match.tap.source == RhythmTapSource.midi &&
            match.tap.midiDeviceId == deviceId)
          match.errorMilliseconds,
    ]..sort();
    if (errors.length < 4) return null;
    final middle = errors.length ~/ 2;
    final median = errors.length.isOdd
        ? errors[middle]
        : (errors[middle - 1] + errors[middle]) / 2;
    return median.round();
  }

  static RhythmEvaluation evaluate({
    required List<int> expectedTicks,
    required List<RhythmTap> taps,
    required int tempo,
    required int shortestDurationTicks,
  }) {
    if (expectedTicks.isEmpty) {
      return RhythmEvaluation(
        scorePercent: 0,
        matches: const <RhythmMatch>[],
        missedTicks: const <int>[],
        extraTaps: List<RhythmTap>.unmodifiable(taps),
        earlyCount: 0,
        lateCount: 0,
        toleranceMilliseconds: 0,
      );
    }

    final List<int> expected = List<int>.of(expectedTicks)..sort();
    final List<RhythmTap> actual = List<RhythmTap>.of(taps)
      ..sort((a, b) {
        final order = a.tick.compareTo(b.tick);
        return order != 0 ? order : a.receivedAt.compareTo(b.receivedAt);
      });
    final toleranceMs = toleranceMilliseconds(tempo, shortestDurationTicks);
    final double toleranceTicks = toleranceMs * tempo * MusicalTime.ppq / 60000;

    // Sequence alignment ensures one tap cannot be assigned to two target
    // notes and avoids greedy matching errors in dense syncopated phrases.
    final int n = expected.length;
    final int m = actual.length;
    const double missCost = 1.0;
    const double extraCost = .9;
    final List<List<double>> costs = List<List<double>>.generate(
      n + 1,
      (_) => List<double>.filled(m + 1, double.infinity),
    );
    final List<List<_Step>> steps = List<List<_Step>>.generate(
      n + 1,
      (_) => List<_Step>.filled(m + 1, _Step.none),
    );
    costs[0][0] = 0;
    for (var i = 0; i <= n; i++) {
      for (var j = 0; j <= m; j++) {
        final double base = costs[i][j];
        if (!base.isFinite) continue;
        if (i < n && base + missCost < costs[i + 1][j]) {
          costs[i + 1][j] = base + missCost;
          steps[i + 1][j] = _Step.missed;
        }
        if (j < m && base + extraCost < costs[i][j + 1]) {
          costs[i][j + 1] = base + extraCost;
          steps[i][j + 1] = _Step.extra;
        }
        if (i < n && j < m) {
          final double error = actual[j].tick - expected[i];
          final double absoluteError = error.abs();
          if (absoluteError <= toleranceTicks) {
            final double matchCost = absoluteError / toleranceTicks * .55;
            if (base + matchCost < costs[i + 1][j + 1]) {
              costs[i + 1][j + 1] = base + matchCost;
              steps[i + 1][j + 1] = _Step.match;
            }
          }
        }
      }
    }

    final List<RhythmMatch> matches = <RhythmMatch>[];
    final List<int> missed = <int>[];
    final List<RhythmTap> extra = <RhythmTap>[];
    var early = 0;
    var late = 0;
    var i = n;
    var j = m;
    while (i > 0 || j > 0) {
      switch (steps[i][j]) {
        case _Step.match:
          final double errorTicks = actual[j - 1].tick - expected[i - 1];
          final double errorMs = errorTicks * 60000 / (tempo * MusicalTime.ppq);
          matches.add(
            RhythmMatch(
              expectedTick: expected[i - 1],
              tap: actual[j - 1],
              errorMilliseconds: errorMs,
            ),
          );
          if (errorMs < -18) early++;
          if (errorMs > 18) late++;
          i--;
          j--;
        case _Step.missed:
          missed.add(expected[i - 1]);
          i--;
        case _Step.extra:
          extra.add(actual[j - 1]);
          j--;
        case _Step.none:
          // Boundary cells are reachable only through the corresponding
          // skip transitions; keep a defensive exit for malformed input.
          if (i > 0) {
            missed.add(expected[--i]);
          } else if (j > 0) {
            extra.add(actual[--j]);
          }
      }
    }

    matches.sort(
      (RhythmMatch a, RhythmMatch b) =>
          a.expectedTick.compareTo(b.expectedTick),
    );
    missed.sort();
    extra.sort((RhythmTap a, RhythmTap b) => a.tick.compareTo(b.tick));
    final double earned = matches.fold<double>(0, (double total, match) {
      final double relativeError = (match.errorMilliseconds.abs() / toleranceMs)
          .clamp(0, 1);
      return total + 1 - relativeError * .45;
    });
    final double penalty = extra.length * .2;
    final int score =
        (((earned - penalty).clamp(0, expected.length) / expected.length) * 100)
            .round();
    return RhythmEvaluation(
      scorePercent: score,
      matches: List<RhythmMatch>.unmodifiable(matches),
      missedTicks: List<int>.unmodifiable(missed),
      extraTaps: List<RhythmTap>.unmodifiable(extra),
      earlyCount: early,
      lateCount: late,
      toleranceMilliseconds: toleranceMs,
    );
  }
}

enum _Step { none, match, missed, extra }
