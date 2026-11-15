import '../../editor/domain/entities/musical_time.dart';
import 'rhythm_evaluator.dart';
import 'rhythm_exercise.dart';

/// The uncorrected clock decides admission. Compensation only affects scoring.
final class RhythmInputWindow {
  RhythmInputWindow(RhythmExercise exercise)
    : endTick = exercise.endTick,
      responseStartTick = exercise.responseStartTick,
      beatTicks = exercise.pattern.measures.first.timeSignature.pulseTicks,
      toleranceTicks =
          RhythmEvaluator.toleranceMilliseconds(
            exercise.tempo,
            exercise.shortestDurationTicks,
          ) *
          exercise.tempo *
          MusicalTime.ppq /
          60000;

  final int endTick;
  final int responseStartTick;
  final int beatTicks;
  final double toleranceTicks;

  double? scoreTick({required double raw, required double corrected}) {
    if (!raw.isFinite || !corrected.isFinite || raw >= endTick) return null;
    final lastCue = responseStartTick - beatTicks;
    if ((raw - lastCue).abs() <= toleranceTicks) return corrected + beatTicks;
    return raw >= responseStartTick - toleranceTicks ? corrected : null;
  }
}
