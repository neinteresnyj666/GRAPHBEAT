import 'package:ostinato/features/editor/domain/entities/musical_position.dart';

import 'dart:convert';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/features/editor/domain/entities/grid_subdivision.dart';
import 'package:ostinato/features/editor/domain/entities/instrument.dart';
import 'package:ostinato/features/editor/domain/entities/measure.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/domain/entities/pattern.dart';
import 'package:ostinato/features/editor/domain/entities/staff_voicing.dart';
import 'package:ostinato/features/editor/domain/entities/time_signature.dart';
import 'package:ostinato/features/editor/domain/services/staff_rhythm.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_controller.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_state.dart';
import 'package:ostinato/features/projects/data/pattern_codec.dart';
import 'package:ostinato/features/projects/data/project_database.dart';
import 'package:ostinato/features/playback/domain/pattern_audio.dart';
import 'package:ostinato/features/playback/domain/drum_samples.dart';

DrumPattern pairExample({
  String first = 'mid-tom',
  String second = 'snare',
  int secondTick = 960,
}) => DrumPattern(
  id: 'pair',
  name: 'Flam pair',
  tempo: 120,
  createdAt: DateTime.utc(2026),
  modifiedAt: DateTime.utc(2026),
  measures: [
    Measure(
      id: 'm',
      timeSignature: TimeSignature.fourFour,
      notes: [
        DrumNote(
          id: 'a',
          instrumentId: first,
          tick: 960,
          durationTicks: 480,
          durationIsExplicit: true,
          velocity: 99,
          sticking: StickingHand.left,
          beamDirective: BeamDirective.breakSecondary,
          linearStemDirection: StemDirection.down,
          teacherComment: 'keep original',
        ),
        DrumNote(
          id: 'b',
          instrumentId: second,
          tick: secondTick,
          durationTicks: 240,
          durationIsExplicit: true,
          velocity: 71,
          sticking: StickingHand.right,
        ),
      ],
    ),
  ],
);

void main() {
  late ProviderContainer container;
  late EditorController editor;
  EditorState state() => container.read(editorControllerProvider);
  void selectPair() => editor.selectNotes(
    {
      const NoteSelection(measureId: 'm', noteId: 'a'),
      const NoteSelection(measureId: 'm', noteId: 'b'),
    },
    origin: SelectionOrigin.objects,
    range: null,
  );
  String? press() => editor.createGraceFromSelection(GraceGroupKind.flam);
  setUp(() {
    container = ProviderContainer.test();
    editor = container.read(editorControllerProvider.notifier);
    editor.openPattern(pairExample());
    selectPair();
  });
  tearDown(() => container.dispose());

  test('new flam pairs require at most an eighth between exact onsets on every grid', () {
    for (final grid in GridSubdivision.values) {
      for (final tempo in [60, 120, 240]) {
        for (final distance in [
          MusicalPosition.fromTicks(0),
          MusicalPosition.fromTicks(320),
          MusicalPosition.fromTicks(480),
          MusicalPosition(1441, 3),
          MusicalPosition.fromTicks(960),
          MusicalPosition.fromTicks(1920),
        ]) {
          final p = pairExample().copyWith(grid: grid, tempo: tempo);
          final position = MusicalPosition.fromTicks(960) + distance;
          final notes = p.measures.single.notes;
          editor.openPattern(
            p.copyWith(
              measures: [
                p.measures.single.copyWith(
                  notes: [
                    notes[0],
                    notes[1].copyWith(
                      tick: position.approximateTicks.round(),
                      exactPosition: position,
                    ),
                  ],
                ),
              ],
            ),
          );
          selectPair();
          final before = state().pattern;
          final allowed =
              distance.compareTo(MusicalPosition.fromTicks(480)) <= 0;
          expect(editor.canCreateGraceFromSelection, allowed);
          expect(
            press(),
            allowed ? isNull : isNotNull,
            reason: '$grid $tempo $distance',
          );
          if (allowed) {
            expect(state().selectedMeasure.notes, hasLength(1));
          } else {
            expect(identical(state().pattern, before), isTrue);
            expect(state().selectedNotes, hasLength(2));
            expect(state().canUndo, isFalse);
          }
        }
      }
    }
  });
  test(
    'joining a marquee-selected pair retains its loop through all phases',
    () {
      editor.selectNoteRange({
        const NoteSelection(measureId: 'm', noteId: 'a'),
        const NoteSelection(measureId: 'm', noteId: 'b'),
      }, origin: SelectionOrigin.gridNotes);
      expect(state().loopRange, isNotNull);
      for (var phase = 0; phase < 3; phase++) {
        expect(press(), isNull);
        expect(state().loopRange, isNotNull);
        expect(state().loopRange!.startTick, 960);
        expect(state().loopRange!.endTick, greaterThan(960));
      }
    },
  );
  test('technique command does not add grace notes to an ineligible selected instrument', () {
    editor.openPattern(pairExample(first: 'mid-tom', second: 'kick'));
    selectPair();
    editor.setGraceGroup(GraceGroupKind.flam, techniqueOnly: true);
    expect(state().selectedMeasure.noteById('a')!.graceGroup, isNotNull);
    expect(state().selectedMeasure.noteById('b')!.graceGroup, isNull);
  });
  test(
    'three presses join, reverse, restore all metadata and original IDs',
    () {
      final before = PatternCodec.encode(state().pattern);
      expect(press(), isNull);
      var n = state().pattern.measures.single.notes.single;
      expect(n.instrumentId, 'mid-tom');
      expect(n.graceGroup!.hits.single.instrumentId, 'snare');
      expect(n.id, 'a');
      expect(state().selectedNotes, {
        const NoteSelection(measureId: 'm', noteId: 'a'),
      });
      expect(press(), isNull);
      n = state().pattern.measures.single.notes.single;
      expect(n.instrumentId, 'snare');
      expect(n.graceGroup!.hits.single.instrumentId, 'mid-tom');
      expect(n.tick, 960);
      expect(n.durationTicks, 480);
      expect(n.graceGroup!.pair!.reversed, isTrue);
      expect(press(), isNull);
      expect(PatternCodec.encode(state().pattern), before);
      expect(state().pattern.measures.single.notes.map((n) => n.id).toSet(), {
        'a',
        'b',
      });
      expect(state().selectedNotes, hasLength(2));
      editor.undo();
      expect(
        state().pattern.measures.single.notes.single.graceGroup!.pair!.reversed,
        isTrue,
      );
      editor.undo();
      expect(
        state().pattern.measures.single.notes.single.instrumentId,
        'mid-tom',
      );
      editor.undo();
      expect(PatternCodec.encode(state().pattern), before);
      editor.redo();
      expect(state().pattern.measures.single.notes, hasLength(1));
    },
  );
  test(
    'panel accepts cymbals, feet and percussion without duplicating hits',
    () {
      for (final ids in [
        ('kick', 'crash'),
        ('cowbell', 'ride'),
        ('hi-hat', 'snare'),
      ]) {
        editor.openPattern(pairExample(first: ids.$1, second: ids.$2));
        selectPair();
        final before = PatternCodec.encode(state().pattern);
        expect(press(), isNull);
        expect(
          state()
              .pattern
              .measures
              .single
              .notes
              .single
              .graceGroup!
              .hits
              .single
              .instrumentId,
          ids.$2,
        );
        expect(press(), isNull);
        expect(
          state().pattern.measures.single.notes.single.instrumentId,
          ids.$2,
        );
        expect(press(), isNull);
        expect(PatternCodec.encode(state().pattern), before);
      }
    },
  );
  test('later onset anchors the pair and restoration retains both original positions', () {
    editor.openPattern(pairExample(secondTick: 1440));
    selectPair();
    final before = PatternCodec.encode(state().pattern);
    expect(press(), isNull);
    final n = state().pattern.measures.single.notes.single;
    expect(n.id, 'b');
    expect(n.tick, 1440);
    expect(n.graceGroup!.hits.single.instrumentId, 'mid-tom');
    expect(press(), isNull);
    expect(press(), isNull);
    // Original list order is not musical data; compare the two keyed events.
    final after = state().pattern.measures.single.notes;
    expect(after.singleWhere((n) => n.id == 'a').tick, 960);
    expect(after.singleWhere((n) => n.id == 'b').tick, 1440);
    List<dynamic> sortedNotes(String encoded) =>
        (jsonDecode(encoded)['measures'][0]['notes'] as List<dynamic>).toList()
          ..sort(
            (a, b) => (a['instrument'] as String).compareTo(
              b['instrument'] as String,
            ),
          );
    expect(
      sortedNotes(PatternCodec.encode(state().pattern)),
      sortedNotes(before),
    );
  });
  test('pair and cycle survive .ost import with independent recovery IDs', () {
    final before = PatternCodec.encode(state().pattern);
    expect(press(), isNull);
    final joined = state().pattern;
    for (final reversed in [false, true]) {
      if (reversed) press();
      final imported = PatternCodec.decode(
        PatternCodec.encode(state().pattern),
      );
      editor.openPattern(imported);
      final n = state().pattern.measures.single.notes.single;
      editor.selectNote(measureId: state().selectedMeasureId, noteId: n.id);
      expect(n.graceGroup!.pair!.reversed, reversed);
      if (!reversed) expect(press(), isNull);
      expect(press(), isNull);
      expect(PatternCodec.encode(state().pattern), before);
      editor.openPattern(joined);
      editor.selectNote(measureId: 'm', noteId: 'a');
    }
  });
  test('SQLite preserves reverse phase and originals', () async {
    final before = PatternCodec.encode(state().pattern);
    press();
    press();
    final db = ProjectDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await db.save(state().pattern);
    editor.openPattern(await db.load('pair'));
    editor.selectNote(measureId: 'm', noteId: 'a');
    expect(state().selectedNote!.graceGroup!.pair!.reversed, isTrue);
    expect(press(), isNull);
    expect(PatternCodec.encode(state().pattern), before);
  });
  test('unchanged pair engraving is grid independent for all voicings', () {
    press();
    final source = state();
    for (final voicing in StaffVoicing.values) {
      String signature(EditorState value) => [
        for (final v in StaffRhythm.plan(
          value.pattern.measures.single,
          voicing,
        ).voices)
          for (final t in v.tokens)
            [t.position, t.length, t.sourceIds, t.tupletId],
      ].toString();
      final reference = signature(source);
      for (final grid in GridSubdivision.values) {
        expect(
          signature(
            source.copyWith(
              pattern: source.pattern.copyWith(grid: grid),
              grid: grid,
            ),
          ),
          reference,
        );
        expect(
          source
              .copyWith(grid: grid)
              .pattern
              .measures
              .single
              .notes
              .single
              .graceGroup!
              .hits
              .single
              .delayTicksBefore,
          60,
        );
      }
    }
  });
  test('PCM contains exactly one grace attack and one main attack in both directions', () {
    for (var phase = 0; phase < 2; phase++) {
      expect(press(), isNull);
      final pattern = state().pattern;
      final n = pattern.measures.single.notes.single;
      final bank = {
        DrumSamples.keyFor(n): Float32List.fromList([.5]),
        DrumSamples.keyForGrace(n.graceGroup!.hits.single):
            Float32List.fromList([.25]),
      };
      final wav = ByteData.sublistView(
        PatternAudio.render(pattern, bank: bank),
      );
      final nonzero = <int>[];
      for (var i = 44; i < wav.lengthInBytes; i += 2) {
        if (wav.getInt16(i, Endian.little) != 0) nonzero.add((i - 44) ~/ 2);
      }
      expect(nonzero, [
        PatternAudio.sampleForTick(900, 120),
        PatternAudio.sampleForTick(960, 120),
      ]);
    }
  });
  test(
    'single hit retains ordinary flam toggle and techniques are snare/tom only',
    () {
      editor.selectNote(measureId: 'm', noteId: 'a');
      press();
      expect(state().selectedNote!.graceGroup!.pair, isNull);
      press();
      expect(state().selectedNote!.graceGroup, isNull);
      for (final instrument in DrumKit.all) {
        expect(
          instrument.supportsGraceTechnique,
          instrument.family == InstrumentFamily.snare ||
              instrument.family == InstrumentFamily.tom,
        );
      }
    },
  );
  test(
    'an unselected hit blocks reversal atomically instead of being overwritten',
    () {
      final p = pairExample(secondTick: 480);
      editor.openPattern(
        p.copyWith(
          measures: [
            p.measures.single.copyWith(
              notes: [
                ...p.measures.single.notes,
                const DrumNote(
                  id: 'other',
                  instrumentId: 'snare',
                  tick: 960,
                  durationTicks: 240,
                ),
              ],
            ),
          ],
        ),
      );
      selectPair();
      expect(press(), isNull);
      final joined = state().pattern;
      expect(press(), isNotNull);
      expect(identical(state().pattern, joined), isTrue);
      expect(state().pattern.measures.single.noteById('other'), isNotNull);
      editor.undo();
      expect(state().pattern.measures.single.notes, hasLength(3));
    },
  );
  test('more than two selected hits are left untouched', () {
    final p = pairExample();
    editor.openPattern(
      p.copyWith(
        measures: [
          p.measures.single.copyWith(
            notes: [
              ...p.measures.single.notes,
              const DrumNote(
                id: 'c',
                instrumentId: 'kick',
                tick: 0,
                durationTicks: 240,
              ),
            ],
          ),
        ],
      ),
    );
    editor.selectNotes(
      {
        for (final n in state().selectedMeasure.notes)
          NoteSelection(measureId: 'm', noteId: n.id),
      },
      origin: SelectionOrigin.objects,
      range: null,
    );
    final before = state().pattern;
    expect(press(), isNotNull);
    expect(identical(state().pattern, before), isTrue);
    expect(state().canUndo, isFalse);
  });
  test('copying a pair does not restore duplicate original IDs', () {
    press();
    editor.duplicateMeasure();
    final m = state().selectedMeasure;
    final n = m.notes.single;
    editor.selectNote(measureId: m.id, noteId: n.id);
    press();
    press();
    expect(state().selectedMeasure.notes, hasLength(2));
    final ids = state().pattern.measures
        .expand((m) => m.notes)
        .map((n) => n.id)
        .toList();
    expect(ids.toSet().length, ids.length);
  });
}
