import 'dart:math' as math;

import '../../domain/services/staff_rhythm.dart';
import 'editor_state.dart';

/// Links the visible selection to its principal notes and engraved duration.
({TimelineRangeSelection onsets, TimelineRangeSelection loop})?
selectedNoteSpan(EditorState state, Set<NoteSelection> selection) {
  if (selection.isEmpty) return null;
  var first = double.infinity;
  var last = double.negativeInfinity;
  var end = double.negativeInfinity;
  var measureStart = 0;
  for (final measure in state.scorePattern.measures) {
    final selected = measure.notes.where(
      (note) => selection.contains(
        NoteSelection(measureId: measure.id, noteId: note.id),
      ),
    );
    if (selected.isNotEmpty) {
      final engravedEnds = StaffRhythm.engravedNoteEndPositions(
        measure,
        state.voicing,
        state.grid,
      );
      for (final note in selected) {
        final onset = measureStart + note.musicalPosition.approximateTicks;
        final engravedEnd =
            (engravedEnds[note.id] ??
                    note.musicalPosition + note.musicalDuration)
                .approximateTicks;
        final lastStroke =
            note.roll?.strokeOffsets(note.musicalDuration).last ?? 0;
        first = math.min(first, onset);
        last = math.max(last, onset);
        end = math.max(
          end,
          math.min(
            (measureStart + measure.lengthTicks).toDouble(),
            math.max(measureStart + engravedEnd, onset + lastStroke + 1),
          ),
        );
      }
    }
    measureStart += measure.lengthTicks;
  }
  if (!first.isFinite) return null;
  return (
    onsets: TimelineRangeSelection(startTick: first, endTick: last),
    loop: TimelineRangeSelection(startTick: first, endTick: end),
  );
}
