import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:ostinato/features/projects/data/project_database.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/domain/entities/measure.dart';
import 'package:ostinato/features/editor/domain/entities/time_signature.dart';
import 'package:ostinato/features/editor/domain/entities/musical_position.dart';
import 'package:ostinato/features/editor/domain/entities/staff_voicing.dart';
import 'package:ostinato/features/editor/domain/services/staff_rhythm.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_controller.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_state.dart';
import 'package:ostinato/features/projects/data/pattern_codec.dart';
import 'package:ostinato/features/playback/domain/pattern_audio.dart';

import 'entered_rests_test.dart' show restFixture;

void main() {
  test('automatic density is per selected written value, cycles, and resets on resize', () {
    final box = ProviderContainer.test();
    addTearDown(box.dispose);
    final c = box.read(editorControllerProvider.notifier);
    c.openPattern(
      restFixture(
        notes: [
          for (final (i, d, tick) in [
            (0, 960, 0),
            (1, 480, 960),
            (2, 240, 1440),
          ])
            DrumNote(
              id: 'n$i',
              instrumentId: 'snare',
              tick: tick,
              durationTicks: d,
              durationIsExplicit: true,
            ),
        ],
      ),
    );
    c.selectNotes(
      {
        for (var i = 0; i < 3; i++)
          NoteSelection(measureId: 'rest-bar', noteId: 'n$i'),
      },
      origin: SelectionOrigin.score,
      range: null,
    );
    c.cycleSelectedRolls();
    if (const bool.fromEnvironment('ROLL_REVIEW')) {
      Directory('build/auto-roll-review').createSync(recursive: true);
      File('build/auto-roll-review/automatic-rolls.ost').writeAsStringSync(
        PatternCodec.encode(
          box
              .read(editorControllerProvider)
              .pattern
              .copyWith(name: 'Automatic rolls', tempo: 120),
        ),
      );
    }
    expect(
      box
          .read(editorControllerProvider)
          .selectedMeasure
          .notes
          .map((n) => n.roll!.slashes),
      [1, 1, 1],
    );
    c.cycleSelectedRolls();
    expect(
      box
          .read(editorControllerProvider)
          .selectedMeasure
          .notes
          .map((n) => n.roll!.slashes),
      [2, 2, 2],
    );
    c.selectNote(measureId: 'rest-bar', noteId: 'n2');
    c.setPlacementDuration(480);
    expect(box.read(editorControllerProvider).selectedNote!.roll!.slashes, 1);
  });
  test(
    'four 16ths and two eighths retain source values and double attacks',
    () {
      final box = ProviderContainer.test();
      addTearDown(box.dispose);
      final c = box.read(editorControllerProvider.notifier);
      c.openPattern(
        restFixture(
          notes: [
            for (var i = 0; i < 4; i++)
              DrumNote(
                id: 's$i',
                instrumentId: 'snare',
                tick: i * 240,
                durationTicks: 240,
                durationIsExplicit: true,
              ),
            for (var i = 0; i < 2; i++)
              DrumNote(
                id: 'e$i',
                instrumentId: 'snare',
                tick: 960 + i * 480,
                durationTicks: 480,
                durationIsExplicit: true,
              ),
            const DrumNote(
              id: 'h',
              instrumentId: 'snare',
              tick: 1920,
              durationTicks: 1920,
              durationIsExplicit: true,
            ),
          ],
        ),
      );
      c.selectNotes(
        {
          for (final n
              in box.read(editorControllerProvider).selectedMeasure.notes)
            NoteSelection(measureId: 'rest-bar', noteId: n.id),
        },
        origin: SelectionOrigin.score,
        range: null,
      );
      c.cycleSelectedRolls();
      final pattern = box
          .read(editorControllerProvider)
          .pattern
          .copyWith(tempo: 120, name: 'Relative measured rolls');
      final notes = pattern.measures.single.notes;
      expect(notes.map((n) => n.durationTicks), [
        240,
        240,
        240,
        240,
        480,
        480,
        1920,
      ]);
      expect(notes.map((n) => n.roll!.slashes), everyElement(1));
      expect(
        notes.expand(
          (n) => n.roll!
              .strokeOffsets(n.musicalDuration)
              .map((offset) => n.tick + offset),
        ),
        [
          0,
          120,
          240,
          360,
          480,
          600,
          720,
          840,
          960,
          1200,
          1440,
          1680,
          1920,
          2400,
          2880,
          3360,
        ],
      );
      for (final mode in StaffVoicing.values) {
        final tokens = StaffRhythm.plan(pattern.measures.single, mode).voices
            .expand((v) => v.tokens)
            .where((t) => !t.isRest && !t.isContinuation);
        expect(tokens.map((t) => t.duration), [
          240,
          240,
          240,
          240,
          480,
          480,
          1920,
        ]);
      }
      if (const bool.fromEnvironment('ROLL_REVIEW')) {
        Directory('build/auto-roll-review').createSync(recursive: true);
        File('build/auto-roll-review/relative-rolls.ost')
            .writeAsStringSync(PatternCodec.encode(pattern));
      }
    },
  );
  test('inferred eighths retain their visible value when rolled', () {
    final box = ProviderContainer.test();
    addTearDown(box.dispose);
    final c = box.read(editorControllerProvider.notifier);
    c.openPattern(
      restFixture(
        notes: [
          for (var i = 0; i < 8; i++)
            DrumNote(
              id: 'n$i',
              instrumentId: 'snare',
              tick: i * 480,
              durationTicks: 60,
            ),
        ],
      ),
    );
    c.selectNote(measureId: 'rest-bar', noteId: 'n0');
    c.cycleSelectedRolls();
    final n = box.read(editorControllerProvider).selectedNote!;
    expect(n.roll!.writtenDurationTicks, 480);
    expect(n.roll!.strokeOffsets(n.musicalDuration), [0, 240]);
    c.undo();
    expect(
      box
          .read(editorControllerProvider)
          .selectedMeasure
          .noteById('n0')!
          .durationTicks,
      60,
    );
  });
  test('32nds stay separate and cycle never exceeds 64ths', () {
    final box = ProviderContainer.test();
    addTearDown(box.dispose);
    final c = box.read(editorControllerProvider.notifier);
    c.openPattern(
      restFixture(
        notes: [
          for (var i = 0; i < 2; i++)
            DrumNote(
              id: 'n$i',
              instrumentId: 'snare',
              tick: i * 120,
              durationTicks: 120,
              durationIsExplicit: true,
            ),
        ],
      ),
    );
    c.selectNotes(
      {
        for (var i = 0; i < 2; i++)
          NoteSelection(measureId: 'rest-bar', noteId: 'n$i'),
      },
      origin: SelectionOrigin.score,
      range: null,
    );
    for (var pass = 0; pass < 4; pass++) {
      c.cycleSelectedRolls();
      final notes = box.read(editorControllerProvider).selectedMeasure.notes;
      expect(notes.length, 2);
      for (final n in notes) {
        expect(n.roll!.slashes, 1);
        expect(
          n.roll!.stepFor(n.musicalDuration),
          MusicalPosition.fromTicks(60),
        );
      }
    }
  });
  test('adjacent 64ths join losslessly, retain velocity and restore after save/load', () async {
    final box = ProviderContainer.test();
    addTearDown(box.dispose);
    final c = box.read(editorControllerProvider.notifier);
    final source = restFixture(
      notes: const [
        DrumNote(
          id: 'a',
          instrumentId: 'snare',
          tick: 0,
          durationTicks: 60,
          velocity: 70,
          durationIsExplicit: true,
        ),
        DrumNote(
          id: 'b',
          instrumentId: 'snare',
          tick: 60,
          durationTicks: 60,
          velocity: 110,
          durationIsExplicit: true,
        ),
        DrumNote(
          id: 'c',
          instrumentId: 'snare',
          tick: 960,
          durationTicks: 60,
          durationIsExplicit: true,
        ),
      ],
    );
    c.openPattern(source);
    c.selectNotes(
      {
        for (final id in ['a', 'b', 'c'])
          NoteSelection(measureId: 'rest-bar', noteId: id),
      },
      origin: SelectionOrigin.score,
      range: null,
    );
    c.cycleSelectedRolls();
    final grouped = box.read(editorControllerProvider).pattern;
    expect(grouped.measures.single.notes.length, 2);
    expect(grouped.measures.single.noteById('a')!.durationTicks, 120);
    expect(grouped.measures.single.noteById('a')!.roll!.slashes, 1);
    expect(grouped.measures.single.noteById('c')!.roll, isNull);
    final bank = {'snare': Float32List(64)..fillRange(0, 64, .5)};
    expect(
      PatternAudio.render(grouped, bank: bank),
      PatternAudio.render(source, bank: bank),
    );
    expect(PatternAudio.render(grouped), PatternAudio.render(source));
    final db = ProjectDatabase(NativeDatabase.memory());
    await db.save(grouped);
    final loaded = await db.load(grouped.id);
    expect(
      loaded.measures.single.notes.first.roll!.sourcePair!.second.velocity,
      110,
    );
    expect(loaded.measures.single.notes.first.roll!.writtenDurationTicks, 120);
    await db.close();
    final restored = PatternCodec.decode(PatternCodec.encode(grouped));
    c.openPattern(restored);
    final note = restored.measures.single.notes.firstWhere(
      (n) => n.roll != null,
    );
    c.selectNote(measureId: restored.measures.single.id, noteId: note.id);
    c.setRollSpec(null);
    final notes = box.read(editorControllerProvider).selectedMeasure.notes;
    expect(notes.map((n) => (n.tick, n.durationTicks, n.velocity)), [
      (0, 60, 70),
      (60, 60, 110),
      (960, 60, 96),
    ]);
    c.undo();
    expect(box.read(editorControllerProvider).selectedMeasure.notes.length, 2);
  });
  test('drag matches two ordinary 32nd-triplet hits before the principal', () {
    final drag = restFixture(
      notes: [
        DrumNote(
          id: 'main',
          instrumentId: 'kick',
          tick: 240,
          durationTicks: 960,
          graceGroup: GraceGroup(
            kind: GraceGroupKind.drag,
            hits: const [
              GraceHit(
                id: 'near',
                instrumentId: 'snare',
                delayTicksBefore: 80,
                velocity: 96,
              ),
              GraceHit(
                id: 'far',
                instrumentId: 'snare',
                delayTicksBefore: 160,
                velocity: 96,
              ),
            ],
          ),
        ),
      ],
    );
    final ordinary = restFixture(
      notes: const [
        DrumNote(id: 'far', instrumentId: 'snare', tick: 80, durationTicks: 80),
        DrumNote(
          id: 'near',
          instrumentId: 'snare',
          tick: 160,
          durationTicks: 80,
        ),
        DrumNote(
          id: 'main',
          instrumentId: 'kick',
          tick: 240,
          durationTicks: 960,
        ),
      ],
    );
    final bank = {
      for (final id in ['snare', 'kick'])
        id: Float32List(64)..fillRange(0, 64, .5),
    };
    for (final tempo in [60, 90, 120, 180]) {
      expect(
        PatternAudio.render(drag.copyWith(tempo: tempo), bank: bank),
        PatternAudio.render(ordinary.copyWith(tempo: tempo), bank: bank),
      );
    }
    if (const bool.fromEnvironment('ROLL_REVIEW')) {
      final p = ordinary.copyWith(
        name: 'Drag vs 32nd triplets',
        tempo: 60,
        kitInstrumentIds: ['snare', 'kick'],
        measures: [
          ordinary.measures.single,
          Measure(
            id: 'drag',
            timeSignature: const TimeSignature(4, 4),
            notes: drag.measures.single.notes,
          ),
        ],
      );
      Directory('build/auto-roll-review').createSync(recursive: true);
      File('build/auto-roll-review/drag-comparison.ost')
          .writeAsStringSync(PatternCodec.encode(p));
    }
  });
}
