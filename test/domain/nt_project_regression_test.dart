import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/features/projects/data/pattern_codec.dart';
import 'package:ostinato/features/editor/domain/entities/staff_voicing.dart';
import 'package:ostinato/features/editor/domain/services/staff_rhythm.dart';
import 'package:ostinato/features/editor/domain/entities/measure.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/domain/entities/time_signature.dart';

void main() {
  test(
    'isolated fixed triplet values retain one symbol at each supported scale',
    () {
      for (final duration in [40, 80, 160, 320, 640]) {
        final written = duration * 3 ~/ 2;
        final next = duration == 40 ? 120 : written;
        final bar = Measure(
          id: 'sparse',
          timeSignature: TimeSignature.fourFour,
          notes: [
            DrumNote(
              id: 'fixed',
              instrumentId: 'snare',
              tick: 0,
              durationTicks: duration,
              durationIsExplicit: true,
            ),
            DrumNote(
              id: 'next',
              instrumentId: 'snare',
              tick: next,
              durationTicks: 40,
            ),
          ],
        );
        final tokens = StaffRhythm.plan(bar, StaffVoicing.handsFeet)
            .voices
            .single
            .tokens
            .where((t) => t.sourceIds.contains('fixed'))
            .toList();
        expect(tokens.length, 1, reason: 'duration=$duration');
        expect(tokens.single.duration, duration);
        expect(tokens.single.tupletBaseDuration, written);
        expect(tokens.single.tieToNext, isFalse);
      }
    },
  );
  test('a complete explicit triplet retains its existing larger group', () {
    final bar = Measure(
      id: 'triplet',
      timeSignature: TimeSignature.fourFour,
      notes: [
        for (final tick in [0, 160, 320])
          DrumNote(
            id: 's$tick',
            instrumentId: 'snare',
            tick: tick,
            durationTicks: 160,
            durationIsExplicit: true,
          ),
      ],
    );
    final voice = StaffRhythm.plan(bar, StaffVoicing.handsFeet).voices.single;
    expect(voice.tuplets.single.baseDuration, 240);
    expect(voice.tuplets.single.end.wholeTicks, 480);
    expect(voice.tokens.where((t) => !t.isRest).map((t) => t.duration), [
      160,
      160,
      160,
    ]);
    expect(
      voice.tokens.where((t) => !t.isRest).any((t) => t.tieToNext),
      isFalse,
    );
  });
  test('nt first explicit 160-tick hat is one exact tuplet symbol, not tied crumbs', () {
    final p = PatternCodec.decode(
      File('test/fixtures/nt_duration_regression.ost').readAsStringSync(),
    );
    final bar = p.measures.single;
    final hat = bar.notes.singleWhere(
      (n) => n.instrumentId == 'hi-hat' && n.tick == 0,
    );
    final source = PatternCodec.encode(p);
    for (final mode in StaffVoicing.values) {
      final plan = StaffRhythm.plan(bar, mode);
      final tokens = plan.voices
          .expand((v) => v.tokens)
          .where((t) => t.sourceIds.contains(hat.id))
          .toList();
      expect(
        tokens
            .map((t) => (t.positionTicks, t.duration, t.tupletBaseDuration))
            .toList(),
        [(0.0, 160, 240)],
        reason: mode.name,
      );
      expect(tokens.single.tieToNext, isFalse);
      for (final v in plan.voices) {
        for (final t in v.tokens) {
          expect(
            t.triplet || t.length.wholeTicks % 30 == 0,
            isTrue,
            reason: '${mode.name}: ${t.positionTicks}/${t.duration}',
          );
        }
      }
    }
    expect(PatternCodec.encode(p), source);
  });
}
