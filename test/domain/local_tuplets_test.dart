import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/features/editor/domain/entities/grid_subdivision.dart';
import 'package:ostinato/features/editor/domain/entities/musical_position.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/domain/entities/staff_voicing.dart';
import 'package:ostinato/features/editor/domain/services/staff_rhythm.dart';
import 'package:ostinato/features/editor/domain/services/tuplet_editing.dart';
import 'package:ostinato/features/editor/domain/services/tuplet_grid.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_controller.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_state.dart';
import 'package:ostinato/features/projects/data/pattern_codec.dart';
import 'package:ostinato/features/projects/data/project_database.dart';
import 'package:ostinato/features/playback/domain/pattern_audio.dart';
import 'package:ostinato/features/playback/domain/drum_samples.dart';

import '../presentation/instrument_families_test.dart' show part;
import 'notation_plan_test.dart' show signature;

void main() {
  for (final ratio in [
    (3, 2),
    (5, 4),
    (6, 4),
    (7, 4),
    (9, 8),
    (11, 8),
    (2, 3),
  ]) {
    test(
      '${ratio.$1}:${ratio.$2} has exact attacks, rests and independent notation on every grid/voicing',
      () {
        final source = part([
          for (var i = 0; i < 2; i++)
            DrumNote(
              id: 'n$i',
              instrumentId: 'snare',
              tick: i * 240,
              durationTicks: 240,
            ),
        ]);
        final bar = TupletEditing.apply(
          source.measures.single,
          actual: ratio.$1,
          normal: ratio.$2,
          selectedIds: {'n0', 'n1'},
          instruments: ['snare'],
        );
        final g = bar.notation.tuplets.single;
        expect(
          bar.notes[1].musicalPosition,
          MusicalPosition.fromTicks(240 * ratio.$2).dividedBy(ratio.$1),
        );
        for (final mode in StaffVoicing.values) {
          final plan = StaffRhythm.plan(bar, mode);
          expect(
            plan.voices
                .expand((v) => v.tuplets)
                .any(
                  (t) => t.actualCount == ratio.$1 && t.normalCount == ratio.$2,
                ),
            isTrue,
          );
          final reference = signature(plan);
          for (final grid in GridSubdivision.values) {
            expect(
              signature(
                StaffRhythm.plan(
                  source.copyWith(grid: grid, measures: [bar]).measures.single,
                  mode,
                ),
              ),
              reference,
            );
            final points = TupletGrid.points(bar, 'snare', [
              'snare',
            ], grid).where(g.contains).toList();
            expect(points, [
              for (var i = 0; i < ratio.$1; i++) g.start + g.unit * i,
            ]);
          }
          final tokens = plan.voices
              .expand((v) => v.tokens)
              .where((t) => t.tupletId != null)
              .toList();
          expect(
            tokens.where((t) => !t.isRest).map((t) => t.baseDuration),
            everyElement(240),
          );
          if (ratio.$1 > 2) {
            expect(tokens.any((t) => t.isRest && !t.isSpacer), isTrue);
          }
        }
        final p = source.copyWith(measures: [bar]);
        final wav = ByteData.sublistView(
          PatternAudio.render(
            p,
            bank: {
              DrumSamples.keyFor(bar.notes.first): Float32List.fromList([1]),
            },
          ),
        );
        final samples = [
          for (var i = 44; i < wav.lengthInBytes; i += 2)
            if (wav.getInt16(i, Endian.little) != 0) (i - 44) ~/ 2,
        ];
        expect(samples, [
          for (final n in bar.notes)
            PatternAudio.sampleForPatternPosition(
              p,
              n.musicalPosition.approximateTicks,
            ),
        ]);
      },
    );
  }
  test('overlapping 5:4 and 7:4 on different instruments remain separate in Linear', () {
    var bar = part([
      const DrumNote(
        id: 'h0',
        instrumentId: 'hi-hat',
        tick: 0,
        durationTicks: 240,
      ),
      const DrumNote(
        id: 'h1',
        instrumentId: 'hi-hat',
        tick: 240,
        durationTicks: 240,
      ),
      const DrumNote(
        id: 's0',
        instrumentId: 'snare',
        tick: 0,
        durationTicks: 240,
      ),
      const DrumNote(
        id: 's1',
        instrumentId: 'snare',
        tick: 240,
        durationTicks: 240,
      ),
    ]).measures.single;
    bar = TupletEditing.apply(
      bar,
      actual: 5,
      normal: 4,
      selectedIds: {'h0', 'h1'},
      instruments: ['hi-hat'],
    );
    bar = TupletEditing.apply(
      bar,
      actual: 7,
      normal: 4,
      selectedIds: {'s0', 's1'},
      instruments: ['snare'],
    );
    for (final mode in StaffVoicing.values) {
      final groups = StaffRhythm.plan(
        bar,
        mode,
      ).voices.expand((v) => v.tuplets).toList();
      expect(groups.map((g) => g.actualCount).toSet(), {5, 7});
      expect(groups.firstWhere((g) => g.actualCount == 5).sourceIds, {
        'h0',
        'h1',
      });
      expect(groups.firstWhere((g) => g.actualCount == 7).sourceIds, {
        's0',
        's1',
      });
    }
  });
  test('empty area persists, new input and movement follow its exact grid, undo restores it', () async {
    final box = ProviderContainer.test();
    addTearDown(box.dispose);
    final c = box.read(editorControllerProvider.notifier)
      ..openPattern(part([]));
    c.selectTupletArea(
      const TimelineRangeSelection(startTick: 0, endTick: 960),
      {'snare'},
    );
    expect(c.makeSelectedTuplet(7, 4), isNull);
    var state = box.read(editorControllerProvider);
    expect(state.selectedMeasure.notes, isEmpty);
    final hint = state.selectedMeasure.notation.tuplets.single;
    c.setGrid(GridSubdivision.quarter);
    c.addNote(
      measureId: state.selectedMeasureId,
      instrument: state.visibleInstruments.firstWhere(
        (i) => i.id == 'snare',
        orElse: () => throw StateError('snare row missing'),
      ),
      tick: 137,
    );
    state = box.read(editorControllerProvider);
    expect(state.selectedNote!.musicalPosition, MusicalPosition(960, 7));
    c.beginNoteMoveGesture();
    c.moveNote(
      noteId: state.selectedNote!.id,
      destinationMeasureId: state.selectedMeasureId,
      instrumentId: 'snare',
      tick: 274,
      exactPosition: MusicalPosition(1920, 7),
    );
    c.endNoteMoveGesture();
    expect(
      box.read(editorControllerProvider).selectedNote!.musicalPosition,
      MusicalPosition(1920, 7),
    );
    c.undo();
    expect(
      box.read(editorControllerProvider).selectedNote!.musicalPosition,
      MusicalPosition(960, 7),
    );
    expect(c.editSelectedTuplets(subdivision: 4), isNull);
    state = box.read(editorControllerProvider);
    expect(
      state.selectedMeasure.notation.tuplets.single.step,
      MusicalPosition(240, 7),
    );
    final before = state.selectedNote!.musicalPosition;
    expect(c.editSelectedTuplets(remove: true), isNull);
    expect(
      box.read(editorControllerProvider).selectedNote!.musicalPosition,
      before,
    );
    expect(
      box
          .read(editorControllerProvider)
          .selectedMeasure
          .notation
          .tuplets
          .single
          .localGrid,
      isFalse,
    );
    c.undo();
    final db = ProjectDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    state = box.read(editorControllerProvider);
    await db.save(state.pattern);
    final loaded = await db.load(state.pattern.id);
    expect(
      loaded.measures.single.notation.toJson(),
      state.selectedMeasure.notation.toJson(),
    );
    final decoded = PatternCodec.decode(PatternCodec.encode(state.pattern));
    expect(
      decoded.measures.single.notation.toJson(),
      state.selectedMeasure.notation.toJson(),
    );
    expect(hint.actualCount, 7);
  });
  test('time areas snap only selected notes and conflicts are atomic', () {
    final box = ProviderContainer.test();
    addTearDown(box.dispose);
    final c = box.read(editorControllerProvider.notifier)
      ..openPattern(
        part([
          const DrumNote(
            id: 'a',
            instrumentId: 'snare',
            tick: 20,
            durationTicks: 240,
          ),
          const DrumNote(
            id: 'b',
            instrumentId: 'snare',
            tick: 430,
            durationTicks: 240,
          ),
          const DrumNote(
            id: 'other',
            instrumentId: 'kick',
            tick: 430,
            durationTicks: 240,
          ),
        ]),
      );
    final id = box.read(editorControllerProvider).selectedMeasureId;
    c.selectNotes(
      {
        NoteSelection(measureId: id, noteId: 'a'),
        NoteSelection(measureId: id, noteId: 'b'),
      },
      origin: SelectionOrigin.gridNotes,
      range: null,
    );
    c.selectTupletArea(
      const TimelineRangeSelection(startTick: 0, endTick: 960),
      {'snare'},
    );
    expect(c.makeSelectedTuplet(5, 4), isNull);
    final bar = box.read(editorControllerProvider).selectedMeasure;
    expect(bar.noteById('a')!.tick, 0);
    expect(bar.noteById('b')!.tick, 384);
    expect(bar.noteById('other')!.tick, 430);
    final before = box.read(editorControllerProvider).pattern;
    c.setGrid(GridSubdivision.quarter);
    expect(c.editSelectedTuplets(quantize: true), isNotNull);
    expect(box.read(editorControllerProvider).selectedMeasure.notes, bar.notes);
    expect(
      before.measures.single.notation.toJson(),
      box.read(editorControllerProvider).selectedMeasure.notation.toJson(),
    );
  });

  test(
    'copy/paste retains the whole local span and rational interpretation',
    () {
      final box = ProviderContainer.test();
      addTearDown(box.dispose);
      final source = part([
        for (var i = 0; i < 2; i++)
          DrumNote(
            id: 'n$i',
            instrumentId: 'snare',
            tick: i * 240,
            durationTicks: 240,
          ),
      ]);
      final c = box.read(editorControllerProvider.notifier)
        ..openPattern(source);
      final bar = source.measures.single;
      c.selectNotes(
        {
          for (final n in bar.notes)
            NoteSelection(measureId: bar.id, noteId: n.id),
        },
        origin: SelectionOrigin.gridNotes,
        range: null,
      );
      expect(c.makeSelectedTuplet(7, 4), isNull);
      expect(c.copySelectedNotes(), isTrue);
      expect(c.pasteNotes(), isTrue);
      final after = box.read(editorControllerProvider).selectedMeasure;
      expect(after.notation.tuplets, hasLength(2));
      expect(after.notation.tuplets.last.start, MusicalPosition.fromTicks(960));
      expect(after.notes.map((n) => n.musicalPosition).toSet(), {
        MusicalPosition.fromTicks(0),
        MusicalPosition(960, 7),
        MusicalPosition.fromTicks(960),
        MusicalPosition.fromTicks(960) + MusicalPosition(960, 7),
      });
      c.undo();
      expect(
        box.read(editorControllerProvider).selectedMeasure.notation.tuplets,
        hasLength(1),
      );
    },
  );

  test('manual written durations, dots, rests and technique changes retain tuplet time', () {
    final box = ProviderContainer.test();
    addTearDown(box.dispose);
    final c = box.read(editorControllerProvider.notifier)
      ..openPattern(part([]).copyWith(kitInstrumentIds: ['hi-hat']));
    final id = box.read(editorControllerProvider).selectedMeasureId;
    c.selectTupletArea(
      const TimelineRangeSelection(startTick: 0, endTick: 960),
      {'hi-hat'},
    );
    expect(c.makeSelectedTuplet(7, 4), isNull);
    c.addNote(
      measureId: id,
      instrument: box.read(editorControllerProvider).visibleInstruments.first,
      tick: 0,
    );
    c.setPlacementDuration(480);
    expect(
      box.read(editorControllerProvider).selectedNote!.musicalDuration,
      MusicalPosition(1920, 7),
    );
    expect(c.selectedWrittenDuration, 480);
    c.togglePlacementDot();
    expect(
      box.read(editorControllerProvider).selectedNote!.musicalDuration,
      MusicalPosition(2880, 7),
    );
    expect(c.selectedWrittenDuration, 720);
    c.setTechnique(DrumTechnique.open);
    final note = box.read(editorControllerProvider).selectedNote!;
    expect(note.instrumentId, 'open-hi-hat');
    expect(
      box
          .read(editorControllerProvider)
          .selectedMeasure
          .notation
          .tuplets
          .single
          .instruments,
      contains('open-hi-hat'),
    );
    c.setPlacementRest(true);
    final bar = box.read(editorControllerProvider).selectedMeasure;
    // StaffRest stores integer ticks. The fractional conversion is atomic.
    expect(bar.notes, [note]);
    expect(bar.rests, isEmpty);
    expect(
      StaffRhythm.plan(
        bar,
        StaffVoicing.linear,
      ).voices.expand((v) => v.tuplets).single.actualCount,
      7,
    );
  });

  test('unpinning retains member notation across save, paste and duplicate without capturing new notes', () {
    final box = ProviderContainer.test();
    addTearDown(box.dispose);
    final source = part([
      for (var i = 0; i < 2; i++)
        DrumNote(
          id: 'n$i',
          instrumentId: 'snare',
          tick: i * 240,
          durationTicks: 240,
        ),
    ]);
    final c = box.read(editorControllerProvider.notifier)..openPattern(source);
    final id = source.measures.single.id;
    c.selectNotes(
      {
        for (final n in source.measures.single.notes)
          NoteSelection(measureId: id, noteId: n.id),
      },
      origin: SelectionOrigin.gridNotes,
      range: null,
    );
    expect(c.makeSelectedTuplet(5, 4), isNull);
    // Quintuplet integer times (192 ticks) must pass portable v24 validation.
    var pattern = box.read(editorControllerProvider).pattern;
    expect(
      PatternCodec.decode(PatternCodec.encode(pattern))
          .measures
          .single
          .notes[1]
          .musicalPosition,
      MusicalPosition.fromTicks(192),
    );
    final baseline = signature(
      StaffRhythm.plan(pattern.measures.single, StaffVoicing.linear),
    );
    expect(c.editSelectedTuplets(remove: true), isNull);
    pattern = box.read(editorControllerProvider).pattern;
    expect(
      signature(StaffRhythm.plan(pattern.measures.single, StaffVoicing.linear)),
      baseline,
    );
    final decoded = PatternCodec.decode(PatternCodec.encode(pattern));
    final restored = decoded.measures.single;
    expect(
      restored.notation.tuplets.single.memberIds.toSet(),
      restored.notes.map((n) => n.id).toSet(),
    );
    expect(
      StaffRhythm.plan(
        restored,
        StaffVoicing.linear,
      ).voices.expand((v) => v.tuplets).single.actualCount,
      5,
    );
    expect(c.copySelectedNotes(), isTrue);
    expect(c.pasteNotes(), isTrue);
    var bar = box.read(editorControllerProvider).selectedMeasure;
    final pasted = bar.notation.tuplets.last;
    expect(pasted.memberIds.toSet().intersection({'n0', 'n1'}), isEmpty);
    expect(pasted.memberIds.every((id) => bar.noteById(id) != null), isTrue);
    c.undo();
    c.duplicateMeasure(id);
    bar = box.read(editorControllerProvider).selectedMeasure;
    expect(
      bar.notation.tuplets.single.memberIds.toSet(),
      bar.notes.map((n) => n.id).toSet(),
    );
    c.undo();
    c.setGrid(GridSubdivision.sixteenth);
    c.addNote(
      measureId: id,
      instrument: box
          .read(editorControllerProvider)
          .visibleInstruments
          .firstWhere((i) => i.id == 'snare'),
      tick: 480,
    );
    bar = box.read(editorControllerProvider).selectedMeasure;
    final added = box.read(editorControllerProvider).selectedNote!;
    expect(added.musicalPosition, MusicalPosition.fromTicks(480));
    expect(bar.notation.tuplets.single.includes(added), isFalse);
    final group = StaffRhythm.plan(
      bar,
      StaffVoicing.linear,
    ).voices.expand((v) => v.tuplets).firstWhere((t) => t.actualCount == 5);
    expect(group.sourceIds, {'n0', 'n1'});
  });

  test(
    'ruler grid replacement preserves triplet music and independent new entry',
    () {
      final box = ProviderContainer.test();
      addTearDown(box.dispose);
      final c = box.read(editorControllerProvider.notifier)
        ..openPattern(
          part([
            for (var i = 0; i < 3; i++)
              DrumNote(
                id: 'old$i',
                instrumentId: 'snare',
                tick: i * 240,
                durationTicks: 240,
              ),
          ]),
        );
      final id = box.read(editorControllerProvider).selectedMeasureId;
      c.selectNotes(
        {
          for (var i = 0; i < 3; i++)
            NoteSelection(measureId: id, noteId: 'old$i'),
        },
        origin: SelectionOrigin.gridNotes,
        range: null,
      );
      expect(c.makeSelectedTriplets(), isNull);
      var bar = box.read(editorControllerProvider).selectedMeasure;
      final oldTiming = bar.notes
          .map((n) => (n.id, n.musicalPosition, n.musicalDuration))
          .toList();
      final before = {
        for (final mode in StaffVoicing.values)
          mode: signature(StaffRhythm.plan(bar, mode)),
      };
      c.selectInputGridArea(
        const TimelineRangeSelection(startTick: 0, endTick: 960),
      );
      expect(c.setRulerInputGrid(actual: 5, normal: 4), isNull);
      bar = box.read(editorControllerProvider).selectedMeasure;
      for (final mode in StaffVoicing.values) {
        expect(signature(StaffRhythm.plan(bar, mode)), before[mode]);
      }
      final snare = box
          .read(editorControllerProvider)
          .visibleInstruments
          .firstWhere((i) => i.id == 'snare');
      c.addNote(measureId: id, instrument: snare, tick: 576);
      bar = box.read(editorControllerProvider).selectedMeasure;
      final ratios = StaffRhythm.plan(
        bar,
        StaffVoicing.linear,
      ).voices.expand((v) => v.tuplets).map((g) => g.actualCount).toSet();
      expect(ratios, containsAll([3, 5]));
      final beforeChange = {
        for (final mode in StaffVoicing.values)
          mode: signature(StaffRhythm.plan(bar, mode)),
      };
      c.selectInputGridArea(
        const TimelineRangeSelection(startTick: 0, endTick: 960),
      );
      expect(c.setRulerInputGrid(actual: 7, normal: 4), isNull);
      bar = box.read(editorControllerProvider).selectedMeasure;
      for (final mode in StaffVoicing.values) {
        expect(signature(StaffRhythm.plan(bar, mode)), beforeChange[mode]);
      }
      c.addNote(measureId: id, instrument: snare, tick: 137);
      bar = box.read(editorControllerProvider).selectedMeasure;
      expect(bar.notes.last.musicalPosition, MusicalPosition(960, 7));
      expect(
        bar.notes
            .where((n) => n.id.startsWith('old'))
            .map((n) => (n.id, n.musicalPosition, n.musicalDuration)),
        oldTiming,
      );
      expect(
        StaffRhythm.plan(
          bar,
          StaffVoicing.linear,
        ).voices.expand((v) => v.tuplets).map((g) => g.actualCount).toSet(),
        containsAll([3, 5, 7]),
      );
      final restored = PatternCodec.decode(
        PatternCodec.encode(box.read(editorControllerProvider).pattern),
      ).measures.single;
      expect(
        StaffRhythm.plan(
          restored,
          StaffVoicing.linear,
        ).voices.expand((v) => v.tuplets).map((g) => g.actualCount).toSet(),
        containsAll([3, 5, 7]),
      );
    },
  );

  test('prepare browser input and resulting polyrhythm when requested', () {
    if (!const bool.fromEnvironment('TUPLET_REVIEW')) return;
    final source = part([
      for (var i = 0; i < 4; i++)
        DrumNote(
          id: 'h$i',
          instrumentId: 'hi-hat',
          tick: i * 240,
          durationTicks: 240,
        ),
      const DrumNote(
        id: 's0',
        instrumentId: 'snare',
        tick: 0,
        durationTicks: 240,
      ),
      const DrumNote(
        id: 's1',
        instrumentId: 'snare',
        tick: 240,
        durationTicks: 240,
      ),
    ]).copyWith(name: 'Local tuplets review');
    Directory('build/tuplet-review').createSync(recursive: true);
    File('build/tuplet-review/input.ost')
        .writeAsStringSync(PatternCodec.encode(source));
  });
}
