import 'dart:typed_data';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ostinato/features/editor/domain/entities/musical_position.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/domain/entities/staff_voicing.dart';
import 'package:ostinato/features/editor/domain/services/staff_rhythm.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_controller.dart';
import 'package:ostinato/features/projects/data/pattern_codec.dart';
import 'package:ostinato/features/playback/domain/pattern_audio.dart';

import 'entered_rests_test.dart' show restFixture;

void main() {
  test(
    'simultaneous rolls with different densities never share a misleading stem',
    () {
      final bar = restFixture(
        notes: const [
          DrumNote(
            id: 'a',
            instrumentId: 'snare',
            tick: 0,
            durationTicks: 960,
            roll: RollSpec(slashes: 1),
          ),
          DrumNote(
            id: 'b',
            instrumentId: 'low-tom',
            tick: 0,
            durationTicks: 960,
            roll: RollSpec(slashes: 3),
          ),
        ],
      ).measures.single;
      for (final mode in StaffVoicing.values) {
        final tokens = StaffRhythm.plan(
          bar,
          mode,
        ).voices.expand((v) => v.tokens).where((t) => !t.isRest);
        expect(
          tokens.every(
            (t) => t.notes.map((n) => n.roll?.slashes).toSet().length == 1,
          ),
          isTrue,
        );
        expect(tokens.expand((t) => t.sourceIds).toSet(), {'a', 'b'});
      }
    },
  );
  test(
    'two half-note rolls remain separate, and tempo changes only seconds',
    () {
      final p = restFixture(
        notes: [
          for (var i = 0; i < 2; i++)
            DrumNote(
              id: 'r$i',
              instrumentId: 'snare',
              tick: i * 1920,
              durationTicks: 1920,
              durationIsExplicit: true,
              roll: const RollSpec(slashes: 2, expanded: true),
            ),
        ],
      );
      final tokens = StaffRhythm.plan(p.measures.single, StaffVoicing.linear)
          .voices
          .expand((v) => v.tokens)
          .where((t) => !t.isRest && !t.isContinuation)
          .toList();
      expect(tokens.where((t) => t.sourceIds.contains('r0')).length, 8);
      expect(tokens.where((t) => t.sourceIds.contains('r1')).length, 8);
      for (final tempo in [60, 120, 180]) {
        final timed = p.copyWith(tempo: tempo);
        expect(timed.measures.single.notes.length, 2);
        final a = timed.secondsAtTick(240);
        expect(a, closeTo(60 / tempo / 4, 1e-9));
      }
    },
  );
  test(
    'PCM contains exactly 32 attacks for a whole-note three-stroke roll',
    () {
      final p = restFixture(
        notes: const [
          DrumNote(
            id: 'r',
            instrumentId: 'snare',
            tick: 0,
            durationTicks: 3840,
            roll: RollSpec(slashes: 3),
          ),
        ],
      ).copyWith(tempo: 120);
      final wav = PatternAudio.render(
        p,
        bank: {'snare': Float32List(32)..fillRange(0, 32, .5)},
      );
      final data = ByteData.sublistView(wav);
      var starts = 0, previous = false;
      for (var frame = 0; frame < (wav.length - 44) ~/ 2; frame++) {
        final active = data.getInt16(44 + frame * 2, Endian.little) != 0;
        if (active && !previous) starts++;
        previous = active;
      }
      expect(starts, 32);
      for (var i = 0; i < 32; i++) {
        final frame = PatternAudio.sampleForPatternTick(p, i * 120);
        expect(
          data.getInt16(44 + (frame + 8) * 2, Endian.little),
          greaterThan(0),
        );
        if (i > 0) {
          expect(data.getInt16(44 + (frame - 1) * 2, Endian.little), 0);
        }
      }
    },
  );
  test(
    'writes optional roll review project without modifying source event counts',
    () {
      if (!const bool.fromEnvironment('ROLL_REVIEW')) return;
      final p =
          restFixture(
            notes: const [
              DrumNote(
                id: 'a',
                instrumentId: 'snare',
                tick: 0,
                durationTicks: 960,
                durationIsExplicit: true,
                roll: RollSpec(slashes: 1),
              ),
              DrumNote(
                id: 'b',
                instrumentId: 'low-tom',
                tick: 960,
                durationTicks: 960,
                durationIsExplicit: true,
                roll: RollSpec(slashes: 2),
              ),
              DrumNote(
                id: 'c',
                instrumentId: 'snare',
                tick: 1920,
                durationTicks: 1920,
                durationIsExplicit: true,
                roll: RollSpec(slashes: 3),
              ),
            ],
          ).copyWith(
            name: 'Measured Rolls 1–2–3',
            tempo: 120,
            kitInstrumentIds: ['snare', 'low-tom'],
          );
      Directory('build/roll-review').createSync(recursive: true);
      File('build/roll-review/measured-rolls.ost')
          .writeAsStringSync(PatternCodec.encode(p));
    },
  );
  test('relative slash steps obey the written 64th ceiling', () {
    const cases = <int, List<int>>{
      3840: [480, 240, 120],
      1920: [480, 240, 120],
      960: [480, 240, 120],
      480: [240, 120, 60],
      240: [120, 60, 60],
      120: [60, 60, 60],
    };
    for (final entry in cases.entries) {
      for (var slashes = 1; slashes <= 3; slashes++) {
        final roll = RollSpec(
          slashes: slashes,
          writtenDurationTicks: entry.key,
        );
        final step = entry.value[slashes - 1];
        expect(roll.strokeOffsets(MusicalPosition.fromTicks(entry.key)), [
          for (var tick = 0; tick < entry.key; tick += step) tick.toDouble(),
        ]);
      }
    }
  });
  test('written triplet value scales exact repeated timing', () {
    const roll = RollSpec(slashes: 1, writtenDurationTicks: 240);
    expect(roll.strokePositions(MusicalPosition.fromTicks(160)), [
      MusicalPosition.fromTicks(0),
      MusicalPosition.fromTicks(80),
    ]);
  });
  test(
    'dotted/fractional tails never stretch the musical step or cross the end',
    () {
      const roll = RollSpec(slashes: 3);
      expect(roll.strokeOffsets(MusicalPosition.fromTicks(720)), [
        for (var tick = 0; tick < 720; tick += 60) tick,
      ]);
      expect(roll.strokePositions(MusicalPosition(1000, 3)), [
        MusicalPosition.fromTicks(0),
        MusicalPosition.fromTicks(120),
        MusicalPosition.fromTicks(240),
      ]);
      expect(roll.strokeOffsets(MusicalPosition.fromTicks(30)), [0]);
    },
  );
  test('expanded notation retains one source event, exact duration, IDs and playback', () {
    for (final duration in [3840, 1920, 960, 720, 480]) {
      for (var slashes = 1; slashes <= 3; slashes++) {
        final note = DrumNote(
          id: 'roll',
          instrumentId: 'snare',
          tick: 0,
          durationTicks: duration,
          durationIsExplicit: true,
          roll: RollSpec(slashes: slashes),
        );
        final compact = restFixture(notes: [note]);
        final expanded = restFixture(
          notes: [note.copyWith(roll: note.roll!.withExpanded(true))],
        );
        expect(expanded.measures.single.notes.length, 1);
        for (final mode in StaffVoicing.values) {
          final tokens = StaffRhythm.plan(expanded.measures.single, mode).voices
              .expand((v) => v.tokens)
              .where((t) => !t.isRest && !t.isContinuation)
              .toList();
          expect(
            tokens.length,
            note.roll!.strokeCountFor(note.musicalDuration),
          );
          expect(tokens.expand((t) => t.sourceIds).toSet(), {'roll'});
          expect(
            StaffRhythm.engravedNoteEndPositions(
              expanded.measures.single,
              mode,
            )['roll'],
            note.musicalEnd,
          );
        }
        final bank = {'snare': Float32List(32)..fillRange(0, 32, .5)};
        expect(
          PatternAudio.render(expanded, bank: bank),
          PatternAudio.render(compact, bank: bank),
        );
        final restored = PatternCodec.decode(PatternCodec.encode(expanded))
            .measures
            .single
            .notes
            .single;
        expect(restored.roll!.slashes, slashes);
        expect(restored.roll!.expanded, isTrue);
        expect(restored.musicalDuration, note.musicalDuration);
      }
    }
  });
  test('duration edits recalculate density and Undo retains the modifier', () {
    final box = ProviderContainer.test();
    addTearDown(box.dispose);
    final c = box.read(editorControllerProvider.notifier);
    c.openPattern(
      restFixture(
        notes: [
          const DrumNote(
            id: 'n',
            instrumentId: 'snare',
            tick: 0,
            durationTicks: 480,
            durationIsExplicit: true,
          ),
        ],
      ),
    );
    c.selectNote(measureId: 'rest-bar', noteId: 'n');
    c.setRollSpec(const RollSpec(slashes: 2));
    expect(
      box
          .read(editorControllerProvider)
          .selectedNote!
          .roll!
          .strokeCountFor(MusicalPosition.fromTicks(480)),
      4,
    );
    c.setPlacementDuration(1920);
    final longer = box.read(editorControllerProvider).selectedNote!;
    expect(longer.roll!.strokeCountFor(longer.musicalDuration), 4);
    expect(longer.tick, 0);
    c.undo();
    expect(box.read(editorControllerProvider).selectedNote!.durationTicks, 480);
    expect(box.read(editorControllerProvider).selectedNote!.roll!.slashes, 2);
  });
}
