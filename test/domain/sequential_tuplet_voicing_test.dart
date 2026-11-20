import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/features/editor/domain/entities/pattern.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/domain/entities/notation_settings.dart';
import 'package:ostinato/features/editor/domain/entities/musical_position.dart';
import 'package:ostinato/features/editor/domain/entities/staff_voicing.dart';
import 'package:ostinato/features/editor/domain/entities/grid_subdivision.dart';
import 'package:ostinato/features/editor/domain/services/staff_rhythm.dart';
import 'package:ostinato/features/projects/data/pattern_codec.dart';

import '../presentation/instrument_families_test.dart' show part;
import 'notation_plan_test.dart' show signature;

DrumPattern sequentialTupletPart({bool alternateInstruments = false}) {
  final notes = <DrumNote>[
    for (var i = 0; i < 5; i++)
      DrumNote(
        id: 'five$i',
        instrumentId: alternateInstruments ? 'snare' : 'hi-hat',
        tick: i * 192,
        durationTicks: 192,
      ),
    for (var i = 0; i < 3; i++)
      DrumNote(
        id: 'three$i',
        instrumentId: 'hi-hat',
        tick: 1200 + i * 160,
        durationTicks: 160,
      ),
    for (final tick in [1920, 2160, 2880])
      DrumNote(
        id: 'plain$tick',
        instrumentId: 'hi-hat',
        tick: tick,
        durationTicks: 240,
      ),
  ];
  final p = part(notes);
  return p.copyWith(
    name: 'Sequential 5 3 straight',
    measures: [
      p.measures.single.copyWith(
        notation: NotationSettings(
          tuplets: [
            TupletHint(
              start: MusicalPosition.fromTicks(0),
              baseDuration: 240,
              actualCount: 5,
              normalCount: 4,
              independent: true,
              instruments: [alternateInstruments ? 'snare' : 'hi-hat'],
              memberIds: [for (var i = 0; i < 5; i++) 'five$i'],
            ),
            TupletHint(
              start: MusicalPosition.fromTicks(1200),
              baseDuration: 240,
              independent: true,
              instruments: ['hi-hat'],
              memberIds: [for (var i = 0; i < 3; i++) 'three$i'],
            ),
          ],
        ),
      ),
    ],
  );
}

void main() {
  for (final alternate in [false, true]) {
    test(
      'sequential tuplets share normal profile voices (alternate=$alternate)',
      () {
        final p = sequentialTupletPart(alternateInstruments: alternate);
        for (final mode in StaffVoicing.values) {
          final bar = p.measures.single;
          final plan = StaffRhythm.plan(bar, mode);
          expect(
            plan.voices.length,
            alternate && mode == StaffVoicing.drumsCymbals ? 2 : 1,
          );
          expect(plan.voices.map((v) => v.engravingLevel), everyElement(0));
          expect(
            plan.voices
                .expand((v) => v.tuplets)
                .map((g) => g.actualCount)
                .toSet(),
            {3, 5},
          );
          final sourceIds = plan.voices
              .expand((v) => v.tokens)
              .where((t) => !t.isRest)
              .expand((t) => t.notes)
              .map((n) => n.id)
              .toList();
          expect(sourceIds.toSet(), bar.notes.map((n) => n.id).toSet());
          expect(sourceIds.length, bar.notes.length);
          if (!alternate) {
            final rests = plan.voices.single.tokens
                .where((t) => t.isRest && !t.isSpacer)
                .toList();
            expect(rests.map((t) => t.position).toList(), [
              MusicalPosition.fromTicks(960),
              MusicalPosition.fromTicks(1680),
            ]);
            expect(
              rests.map((t) => t.length),
              everyElement(MusicalPosition.fromTicks(240)),
            );
          }
          final reference = signature(plan);
          for (final grid in GridSubdivision.values) {
            expect(
              signature(
                StaffRhythm.plan(p.copyWith(grid: grid).measures.single, mode),
              ),
              reference,
            );
          }
          final decoded = PatternCodec.decode(PatternCodec.encode(p));
          expect(
            StaffRhythm.plan(decoded.measures.single, mode).voices.length,
            plan.voices.length,
          );
        }
      },
    );
  }

  test('compatible concurrent groups share a beam voice instead of splitting chords', () {
    final p = part([
      for (final id in ['hi-hat', 'snare'])
        for (var i = 0; i < 5; i++)
          DrumNote(
            id: '$id$i',
            instrumentId: id,
            tick: i * 192,
            durationTicks: 192,
          ),
    ]);
    final bar = p.measures.single.copyWith(
      notation: NotationSettings(
        tuplets: [
          for (final id in ['hi-hat', 'snare'])
            TupletHint(
              start: MusicalPosition.fromTicks(0),
              baseDuration: 240,
              actualCount: 5,
              normalCount: 4,
              independent: true,
              instruments: [id],
              memberIds: [for (var i = 0; i < 5; i++) '$id$i'],
            ),
        ],
      ),
    );
    for (final mode in [StaffVoicing.linear, StaffVoicing.handsFeet]) {
      final plan = StaffRhythm.plan(bar, mode);
      expect(plan.voices, hasLength(1));
      expect(
        plan.voices.single.tokens
            .where((t) => !t.isRest)
            .map((t) => t.notes.length),
        everyElement(2),
      );
      expect(plan.voices.single.tuplets, hasLength(1));
    }
  });
}
