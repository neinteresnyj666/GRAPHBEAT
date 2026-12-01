import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/features/editor/domain/entities/staff_voicing.dart';
import 'package:ostinato/features/editor/domain/services/staff_rhythm.dart';
import 'package:ostinato/features/editor/presentation/painters/staff_rest_layout.dart';

import '../fixtures/syncopated_intro.dart';

void main() {
  test('each voice keeps one horizontal row with ordered, non-overlapping rests', () {
    for (final p in [
      shortNoteGroove(60),
      shortNoteGroove(120),
      restCollisionGroove(),
      syncopatedIntro(),
    ]) {
      for (final mode in StaffVoicing.values) {
        final m = p.measures.single;
        final plan = StaffRhythm.plan(m, mode);
        for (final width in [160.0, 240.0, 608.0, 1200.0]) {
          double x(num tick) => 100 + tick / m.lengthTicks * width;
          for (final exclusions in [
            <Rect>[],
            [const Rect.fromLTRB(70, 10, 160, 44)],
          ]) {
            final positions = StaffRestLayout.positions(
              plan,
              x,
              exclusions: exclusions,
            );
            for (final voice in plan.voices) {
              final rests = voice.tokens
                  .where((t) => t.isRest && !t.isMeasureRest && !t.isSpacer)
                  .toList();
              if (rests.isEmpty) continue;
              // Common silence belongs to the centre of the staff, not
              // to the independent upper/lower rest row of its host voice.
              for (final shared in [false, true]) {
                final row = rests
                    .where((r) => r.sharedAcrossProfiles == shared)
                    .map((r) => positions[r]!.dy)
                    .toSet();
                expect(
                  row.length,
                  lessThanOrEqualTo(1),
                  reason:
                      '${p.id} $mode width=$width lane=${voice.index} shared=$shared',
                );
              }
              Rect? previous;
              for (final rest in rests) {
                final origin = positions[rest]!;
                expect(origin.dx, greaterThanOrEqualTo(x(rest.positionTicks)));
                final bounds = StaffRestLayout.inkBounds(rest, origin);
                if (previous != null) {
                  expect(bounds.left, greaterThan(previous.right));
                }
                for (final token
                    in plan.voices
                        .expand((v) => v.tokens)
                        .where((t) => !t.isRest)) {
                  for (final note in token.notes) {
                    final head = Rect.fromCenter(
                      center: Offset(
                        x(token.positionTicks),
                        88 + StaffRhythm.position(note.instrumentId) * 5,
                      ),
                      width: 24,
                      height: 12,
                    );
                    expect(bounds.overlaps(head), isFalse);
                  }
                }
                previous = bounds;
              }
            }
          }
        }
      }
    }
  });
}
