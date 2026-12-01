import 'package:flutter_test/flutter_test.dart';

import 'dart:ui';

import 'package:ostinato/features/editor/domain/entities/staff_voicing.dart';
import 'package:ostinato/features/editor/domain/entities/grid_subdivision.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_state.dart';
import 'package:ostinato/features/editor/presentation/controllers/selection_loop.dart';
import 'package:ostinato/features/editor/presentation/painters/staff_rest_layout.dart';
import 'package:ostinato/features/editor/domain/services/staff_rhythm.dart';

import '../fixtures/syncopated_intro.dart';

void main() {
  for (final duration in [60, 120]) {
    test(
      'manual $duration-tick note preserves exact silence including shared rests',
      () {
        final p = shortNoteGroove(duration);
        final plan = StaffRhythm.plan(
          p.measures.single,
          StaffVoicing.handsFeet,
        );
        final feet = plan.voices.singleWhere((v) => v.profileVoice == 1).tokens;
        final silence = feet
            .where((t) => t.isRest && t.tick >= duration && t.tick < 720)
            .toList();
        // In the 120-tick case, the last eighth of the foot's silence is
        // common with the hands. Its boundary splits the independent foot
        // padding, and the duplicate becomes a non-printing spacer.
        expect(silence.length, duration == 120 ? 3 : 2);
        expect(
          silence.fold<int>(0, (sum, t) => sum + t.duration),
          720 - duration,
        );
        expect(feet.first.duration, duration);
        expect(feet.first.notes.single.durationIsExplicit, isTrue);
        final hands = plan.voices
            .singleWhere((v) => v.profileVoice == 0)
            .tokens;
        expect(hands.where((t) => t.isRest && t.tick < 240).length, 1);
        final attacks = plan.voices
            .expand((v) => v.tokens)
            .where((t) => !t.isRest && !t.isContinuation)
            .expand((t) => t.sourceIds)
            .toList();
        expect(
          attacks.toSet(),
          p.measures.single.notes.map((n) => n.id).toSet(),
        );
        expect(attacks.length, p.measures.single.notes.length);
        const tempoBounds = Rect.fromLTRB(70, 10, 160, 44);
        final restPositions = StaffRestLayout.positions(
          plan,
          (tick) => 100 + tick * .1,
          exclusions: [tempoBounds],
        );
        for (final entry in restPositions.entries) {
          expect(
            StaffRestLayout.inkBounds(
              entry.key,
              entry.value,
            ).overlaps(tempoBounds),
            isFalse,
          );
        }
        for (final mode in StaffVoicing.values) {
          for (final grid in GridSubdivision.values) {
            final state = EditorState.initial(pattern: p.copyWith(grid: grid))
                .copyWith(voicing: mode);
            final end = selectedNoteSpan(state, {
              const NoteSelection(measureId: 'eleven', noteId: 'kick-0'),
            })!.loop.endTick;
            expect(end, duration);
          }
        }
      },
    );
  }
}
