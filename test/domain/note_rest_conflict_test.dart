import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/features/editor/domain/entities/measure.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/domain/entities/musical_position.dart';
import 'package:ostinato/features/editor/domain/entities/staff_voicing.dart';
import 'package:ostinato/features/editor/domain/entities/time_signature.dart';
import 'package:ostinato/features/editor/domain/services/pattern_editing.dart';
import 'package:ostinato/features/editor/domain/services/staff_rhythm.dart';
import 'package:ostinato/features/editor/presentation/painters/staff_rest_layout.dart';

import '../fixtures/syncopated_intro.dart';

void main() {
  const rest = StaffRest(
    id: 'rest',
    instrumentId: 'hi-hat',
    tick: 0,
    durationTicks: 1920,
  );
  const note = DrumNote(
    id: 'hat',
    instrumentId: 'hi-hat',
    tick: 480,
    durationTicks: 240,
    durationIsExplicit: true,
  );
  test('adding moving and resizing notes trims only overlapping same-instrument rests', () {
    final p = elevenEightGroove();
    final m = p.measures.single.copyWith(
      notes: [],
      rests: [
        rest,
        const StaffRest(
          id: 'other',
          instrumentId: 'kick',
          tick: 0,
          durationTicks: 1920,
        ),
      ],
    );
    final base = p.copyWith(measures: [m]);
    final added = PatternEditing.addNote(
      pattern: base,
      measureId: m.id,
      note: note,
      now: p.modifiedAt,
    );
    final rests = added.measures.single.rests
        .where((r) => r.instrumentId == 'hi-hat')
        .toList();
    expect(rests.map((r) => (r.tick, r.durationTicks)), [
      (0, 480),
      (720, 1200),
    ]);
    expect(
      added.measures.single.rests
          .singleWhere((r) => r.id == 'other')
          .durationTicks,
      1920,
    );
    expect(base.measures.single.rests.first.durationTicks, 1920);
    final resized = PatternEditing.replaceNote(
      pattern: added,
      measureId: m.id,
      note: note.copyWith(durationTicks: 480),
      now: p.modifiedAt,
    );
    expect(
      resized.measures.single.rests
          .where((r) => r.instrumentId == 'hi-hat')
          .map((r) => (r.tick, r.durationTicks)),
      [(0, 480), (960, 960)],
    );
    final moved = PatternEditing.moveNote(
      pattern: resized,
      sourceMeasureId: m.id,
      destinationMeasureId: m.id,
      note: resized.measures.single.notes.single,
      instrumentId: 'hi-hat',
      tick: 1200,
      now: p.modifiedAt,
    );
    expect(
      moved.measures.single.rests
          .where((r) => r.instrumentId == 'hi-hat')
          .map((r) => (r.tick, r.durationTicks)),
      [(0, 480), (960, 240), (1680, 240)],
    );
  });
  test(
    'legacy overlapping rests are clipped exactly without mutating source',
    () {
      for (final mode in StaffVoicing.values) {
        for (final hit in [
          note,
          note.copyWith(tick: 480, exactPosition: MusicalPosition(1441, 3)),
        ]) {
          final m = Measure(
            id: 'old',
            timeSignature: TimeSignature.fourFour,
            notes: [hit],
            rests: [rest],
          );
          final plan = StaffRhythm.plan(m, mode);
          for (final t
              in plan.voices.expand((v) => v.tokens).where((t) => t.isRest)) {
            expect(
              t.position.compareTo(hit.musicalEnd) >= 0 ||
                  (t.position + t.length).compareTo(hit.musicalPosition) <= 0,
              isTrue,
            );
          }
          expect(m.rests.single, same(rest));
          expect(m.notes.single, same(hit));
        }
      }
    },
  );
  test('legitimate independent voice rests do not cover the hi-hat', () {
    final p = restCollisionGroove();
    final oldPlan = StaffRhythm.plan(p.measures.single, StaffVoicing.handsFeet);
    final upperFootRest = oldPlan.voices
        .singleWhere((v) => v.profileVoice == 1 && v.lane == 0)
        .tokens
        .firstWhere((t) => t.isRest && !t.isSpacer);
    expect(upperFootRest.isRest, isTrue);
    expect(upperFootRest.isSpacer, isFalse);
    for (final mode in StaffVoicing.values) {
      final plan = StaffRhythm.plan(p.measures.single, mode);
      for (final width in [240.0, 608.0, 1200.0]) {
        double x(num t) => 100 + t / 3840 * width;
        final positions = StaffRestLayout.positions(plan, x);
        final visibleRests = plan.voices
            .expand((v) => v.tokens)
            .where((t) => t.isRest && !t.isSpacer && !t.isMeasureRest);
        expect(positions.length, visibleRests.length);
        expect(positions.keys.any((t) => t.isSpacer), isFalse);
        for (final entry in positions.entries) {
          final bounds = StaffRestLayout.inkBounds(entry.key, entry.value);
          for (final token
              in plan.voices.expand((v) => v.tokens).where((t) => !t.isRest)) {
            for (final n in token.notes) {
              final head = Rect.fromCenter(
                center: Offset(
                  x(token.positionTicks),
                  88 + StaffRhythm.position(n.instrumentId) * 5,
                ),
                width: 24,
                height: 12,
              );
              expect(
                bounds.overlaps(head),
                isFalse,
                reason: '$mode width=$width',
              );
            }
          }
        }
      }
    }
  });
}
