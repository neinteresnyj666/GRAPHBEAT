import 'dart:math' as math;

import '../../editor/domain/entities/pattern.dart';
import '../../editor/domain/services/rhythmic_performance.dart';
import '../../editor/presentation/controllers/editor_state.dart';

/// Immutable export snapshot. Selection uses the same onset membership and
/// engraved loop window as transport; input Grid never participates.
final class VideoExportPlan {
  VideoExportPlan(
    EditorState state, {
    required bool selection,
    required this.repetitions,
  }) {
    final total = state.pattern.totalTicks.toDouble();
    final range = selection ? state.loopRange : null;
    start = range == null
        ? 0
        : math.min(range.startTick, range.endTick).clamp(0, total);
    end = range == null
        ? total
        : math.max(range.startTick, range.endTick).clamp(start, total);
    if (end <= start || repetitions < 1 || repetitions > 32) {
      throw ArgumentError('Invalid video range.');
    }
    members =
        selection &&
            range != null &&
            (state.selectedNotes.isNotEmpty ||
                state.selectionOrigin == SelectionOrigin.scoreTime)
        ? {
            for (final n in state.selectedNotes)
              (measureId: n.measureId, noteId: n.noteId),
          }
        : null;
    DrumPattern filter(DrumPattern p) {
      var offset = 0;
      final bars = p.measures.map((m) {
        final at = offset;
        offset += m.lengthTicks;
        return m.copyWith(
          notes: [
            for (final n in m.notes)
              if (at + n.musicalPosition.approximateTicks >= start &&
                  at + n.musicalPosition.approximateTicks < end &&
                  (members == null ||
                      members!.contains((measureId: m.id, noteId: n.id))))
                n,
          ],
        );
      }).toList();
      return p.copyWith(measures: bars);
    }

    score = filter(state.scorePattern);
    audio = state.playbackPattern;
    final performance = RhythmicPerformance(audio);
    startSeconds = performance.secondsAt(audio, start);
    cycleSeconds = performance.secondsAt(audio, end) - startSeconds;
    if (cycleSeconds * repetitions > 600) {
      throw StateError(
        'Video is limited to 10 minutes. Reduce the range or repetitions.',
      );
    }
    var offset = 0;
    for (var i = 0; i < score.measures.length; i++) {
      final next = offset + score.measures[i].lengthTicks;
      if (next > start && offset < end) {
        measures.add((index: i, offset: offset));
      }
      offset = next;
    }
    if (measures.length > 64) {
      throw StateError(
        'Export up to 64 measures at a time. Select a shorter range.',
      );
    }
  }
  final int repetitions;
  late final DrumPattern score, audio;
  late final Set<({String measureId, String noteId})>? members;
  late final double start, end, startSeconds, cycleSeconds;
  final measures = <({int index, int offset})>[];

  /// Invert the shared tempo/feel map, including fractional tuplet positions.
  double tickAtSeconds(double elapsed) {
    final target = startSeconds + elapsed.clamp(0, cycleSeconds);
    final performance = RhythmicPerformance(audio);
    var low = start, high = end;
    for (var i = 0; i < 36; i++) {
      final mid = (low + high) / 2;
      if (performance.secondsAt(audio, mid) < target) {
        low = mid;
      } else {
        high = mid;
      }
    }
    return (low + high) / 2;
  }

  double tickForVideoFrame(int frame, double leadSeconds) {
    final elapsed = math.max(0.0, frame / 60 - leadSeconds);
    return tickAtSeconds(elapsed % cycleSeconds);
  }
}
