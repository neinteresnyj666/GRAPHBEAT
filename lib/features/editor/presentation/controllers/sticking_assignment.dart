import '../../domain/entities/musical_position.dart';
import '../../domain/entities/note.dart';
import '../../domain/entities/instrument.dart';
import '../../domain/services/staff_rhythm.dart';
import 'editor_state.dart';

final class StickingTarget {
  const StickingTarget(this.ref, this.note, this.position, this.measureIndex);
  final NoteSelection ref;
  final DrumNote note;
  final MusicalPosition position;
  final int measureIndex;
  String get instrumentName => DrumKit.requireById(note.instrumentId).name;
}

/// Stable exact-time targets, either an editor selection or a complete measure.
/// Hand patterns advance once per simultaneous hand onset; feet are independent.
final class StickingAssignment {
  StickingAssignment(EditorState state, {String? measureId}) {
    final refs = state.selectedNotes.isNotEmpty
        ? state.selectedNotes
        : {if (state.selection != null) state.selection!};
    var start = MusicalPosition.fromTicks(0);
    final ordered = <StickingTarget>[];
    for (final (index, measure) in state.pattern.measures.indexed) {
      for (final note in measure.notes) {
        final ref = NoteSelection(measureId: measure.id, noteId: note.id);
        if (measureId != null ? measure.id == measureId : refs.contains(ref)) {
          ordered.add(
            StickingTarget(ref, note, start + note.musicalPosition, index),
          );
        }
      }
      start += MusicalPosition.fromTicks(measure.lengthTicks);
    }
    ordered.sort((a, b) {
      final time = a.position.compareTo(b.position);
      if (time != 0) return time;
      final lane = StaffRhythm.position(a.note.instrumentId)
          .compareTo(StaffRhythm.position(b.note.instrumentId));
      return lane != 0 ? lane : a.note.id.compareTo(b.note.id);
    });
    targets = List.unmodifiable(ordered);
  }
  late final List<StickingTarget> targets;
  Map<NoteSelection, StickingHand?> get current => {
    for (final t in targets) t.ref: t.note.sticking,
  };
  String get instrumentLabel {
    final ids = targets.map((t) => t.note.instrumentId).toSet();
    return ids.length == 1
        ? DrumKit.requireById(ids.single).name.toUpperCase()
        : 'MIXED INSTRUMENTS';
  }

  static StickingHand? pedalMark(String instrumentId) => switch (instrumentId) {
    'kick' || 'kick-f' => StickingHand.kick,
    'pedal-hi-hat' => StickingHand.foot,
    _ => null,
  };

  Map<NoteSelection, StickingHand?> repeating(
    List<StickingHand> pattern, {
    bool reverse = false,
    Set<NoteSelection>? selected,
  }) {
    if (pattern.isEmpty) return current;
    final ordered = reverse ? targets.reversed : targets;
    MusicalPosition? previous;
    var index = -1;
    final assignments = <NoteSelection, StickingHand?>{};
    for (final target in ordered) {
      if (selected != null && !selected.contains(target.ref)) continue;
      final pedal = pedalMark(target.note.instrumentId);
      if (pedal != null) {
        assignments[target.ref] = pedal;
        continue;
      }
      if (target.position != previous) {
        index++;
        previous = target.position;
      }
      assignments[target.ref] = pattern[index % pattern.length];
    }
    return assignments;
  }
}
