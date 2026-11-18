import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/domain/entities/pattern.dart';
import 'package:ostinato/features/editor/domain/entities/measure.dart';
import 'package:ostinato/features/editor/domain/entities/time_signature.dart';
import 'package:ostinato/features/editor/domain/entities/pattern_variation.dart';
import 'package:ostinato/features/editor/domain/entities/staff_voicing.dart';
import 'package:ostinato/features/editor/domain/services/staff_rhythm.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_controller.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_state.dart';
import 'package:ostinato/features/editor/presentation/controllers/selection_loop.dart';
import 'package:ostinato/features/projects/data/pattern_codec.dart';
import 'package:ostinato/features/projects/data/project_database.dart';
import 'package:ostinato/features/playback/domain/pattern_audio.dart';

import '../fixtures/linear_stem_example.dart';
import 'notation_plan_test.dart' show signature;

void choose(EditorController c, Iterable<String> ids) => c.selectNotes(
  ids.map((id) => NoteSelection(measureId: 'stem-bar', noteId: id)),
  origin: SelectionOrigin.scoreObjects,
  range: null,
);
void verifySplit(DrumPattern p) {
  final v = StaffRhythm.plan(
    p.measures.single,
    StaffVoicing.linear,
  ).voices.single;
  expect(v.tokens.take(3).map((t) => t.duration), [480, 240, 240]);
  expect(v.directions.take(3), [true, false, false]);
  expect(v.beams.take(3).map((b) => (b.backward, b.forward)), [
    (0, 0),
    (0, 2),
    (2, 0),
  ]);
}

void main() {
  test('triplet counts, tied durations and selected loop stay intact', () {
    final base = linearStemExample();
    final p = base.copyWith(
      measures: [
        Measure(
          id: 'stem-bar',
          timeSignature: TimeSignature.fourFour,
          notes: [
            for (final tick in [0, 320, 640])
              DrumNote(
                id: 't$tick',
                instrumentId: 'snare',
                tick: tick,
                durationTicks: 320,
                durationIsExplicit: true,
              ),
          ],
        ),
      ],
    );
    final ctn = ProviderContainer.test();
    addTearDown(ctn.dispose);
    final c = ctn.read(editorControllerProvider.notifier);
    c.openPattern(p);
    c.setVoicing(StaffVoicing.linear);
    final refs = [
      for (final n in p.measures.single.notes)
        NoteSelection(measureId: 'stem-bar', noteId: n.id),
    ];
    final original = StaffRhythm.plan(
      p.measures.single,
      StaffVoicing.linear,
    ).voices.single;
    final before = selectedNoteSpan(
      ctn.read(editorControllerProvider),
      refs.toSet(),
    )!;
    choose(c, ['t0', 't320', 't640']);
    c.setSelectedStemDirection(StemDirection.down);
    final s = ctn.read(editorControllerProvider),
        v = StaffRhythm.plan(
          s.pattern.measures.single,
          StaffVoicing.linear,
        ).voices.single;
    expect(v.tuplets.single.baseDuration, original.tuplets.single.baseDuration);
    expect(
      v.tokens.map((t) => (t.position, t.length, t.tieToNext)),
      original.tokens.map((t) => (t.position, t.length, t.tieToNext)),
    );
    expect(v.directions.take(3), [false, false, false]);
    expect(v.tupletUp(v.tuplets.single), isFalse);
    final after = selectedNoteSpan(s, refs.toSet())!;
    expect(after.loop.startTick, before.loop.startTick);
    expect(after.loop.endTick, before.loop.endTick);
  });
  test('duplicate and clipboard preserve the isolated manual setting', () {
    final ctn = ProviderContainer.test();
    addTearDown(ctn.dispose);
    final c = ctn.read(editorControllerProvider.notifier);
    c.openPattern(linearStemExample(flipped: true));
    c.setVoicing(StaffVoicing.linear);
    choose(c, ['sixteenth-a', 'sixteenth-b']);
    expect(c.copySelectedNotes(), isTrue);
    c.setGridInsertionCursor(measureId: 'stem-bar', tick: 1440);
    expect(c.pasteNotes(), isTrue);
    final pasted = ctn
        .read(editorControllerProvider)
        .pattern
        .measures
        .single
        .notes
        .where((n) => n.tick == 1440 || n.tick == 1680);
    expect(pasted.length, 2);
    expect(
      pasted.every((n) => n.linearStemDirection == StemDirection.down),
      isTrue,
    );
    c.duplicateMeasure('stem-bar');
    final second = ctn.read(editorControllerProvider).pattern.measures.last;
    expect(
      second.notes
          .where((n) => n.linearStemDirection == StemDirection.down)
          .length,
      4,
    );
  });
  test(
    'inactive variations retain Linear settings in JSON and local storage',
    () async {
      final original = linearStemExample(flipped: true);
      final p = original.copyWith(
        activeVariationId: 'main',
        variations: [
          PatternVariation(
            id: 'main',
            name: 'Main',
            notesByMeasureId: {'stem-bar': original.measures.single.notes},
          ),
          PatternVariation(
            id: 'alternate',
            name: 'Alternate',
            notesByMeasureId: {'stem-bar': original.measures.single.notes},
          ),
        ],
      );
      final decoded = PatternCodec.decode(PatternCodec.encode(p));
      expect(
        decoded.variations
            .singleWhere((v) => v.name == 'Alternate')
            .notesByMeasureId
            .values
            .single
            .where((n) => n.linearStemDirection == StemDirection.down)
            .length,
        2,
      );
      final db = ProjectDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await db.save(p);
      final loaded = await db.load(p.id);
      expect(
        loaded.variations
            .singleWhere((v) => v.name == 'Alternate')
            .notesByMeasureId
            .values
            .single
            .where((n) => n.linearStemDirection == StemDirection.down)
            .length,
        2,
      );
    },
  );
  test('only Linear manual buttons partition the original beam and preserve rhythm', () {
    final container = ProviderContainer.test();
    addTearDown(container.dispose);
    final c = container.read(editorControllerProvider.notifier);
    final original = linearStemExample();
    c.openPattern(original);
    choose(c, ['sixteenth-a', 'sixteenth-b']);
    c.setSelectedStemDirection(StemDirection.down);
    expect(
      PatternCodec.encode(container.read(editorControllerProvider).pattern),
      PatternCodec.encode(original),
    );
    c.setVoicing(StaffVoicing.linear);
    c.setSelectedStemDirection(StemDirection.down);
    final changed = container.read(editorControllerProvider).pattern;
    verifySplit(changed);
    final v = StaffRhythm.plan(
      changed.measures.single,
      StaffVoicing.linear,
    ).voices.single;
    final before = StaffRhythm.plan(
      original.measures.single,
      StaffVoicing.linear,
    ).voices.single;
    expect(
      v.tokens.map(
        (t) => (
          t.position,
          t.length,
          t.tupletId,
          t.isRest,
          t.isContinuation,
          t.tieToNext,
        ),
      ),
      before.tokens.map(
        (t) => (
          t.position,
          t.length,
          t.tupletId,
          t.isRest,
          t.isContinuation,
          t.tieToNext,
        ),
      ),
    );
    expect(PatternAudio.render(changed), PatternAudio.render(original));
    for (final mode in [StaffVoicing.handsFeet, StaffVoicing.drumsCymbals]) {
      final a = StaffRhythm.plan(original.measures.single, mode),
          b = StaffRhythm.plan(changed.measures.single, mode);
      expect(signature(b), signature(a));
      expect(
        b.voices.map((v) => v.directions.toString()),
        a.voices.map((v) => v.directions.toString()),
      );
      c.setVoicing(mode);
      c.setSelectedStemDirection(StemDirection.up);
      expect(
        PatternCodec.encode(container.read(editorControllerProvider).pattern),
        PatternCodec.encode(changed),
      );
    }
    c.setVoicing(StaffVoicing.linear);
    c.undo();
    expect(
      PatternCodec.encode(container.read(editorControllerProvider).pattern),
      PatternCodec.encode(original),
    );
    c.redo();
    verifySplit(container.read(editorControllerProvider).pattern);
    c.setSelectedStemDirection(StemDirection.automatic);
    final restored = StaffRhythm.plan(
      container.read(editorControllerProvider).pattern.measures.single,
      StaffVoicing.linear,
    ).voices.single;
    expect(restored.directions, before.directions);
    expect(
      restored.beams.map((b) => (b.forward, b.backward)),
      before.beams.map((b) => (b.forward, b.backward)),
    );
  });
  test('one chord member flips its shared stem without flipping neighbouring attacks', () {
    final container = ProviderContainer.test();
    addTearDown(container.dispose);
    final c = container.read(editorControllerProvider.notifier);
    c.openPattern(linearStemExample(chord: true));
    c.setVoicing(StaffVoicing.linear);
    choose(c, ['sixteenth-a']);
    c.setSelectedStemDirection(StemDirection.down);
    final bar = container
        .read(editorControllerProvider)
        .pattern
        .measures
        .single;
    expect(bar.noteById('chord')!.linearStemDirection, StemDirection.down);
    expect(bar.noteById('sixteenth-b')!.linearStemDirection, isNull);
    final v = StaffRhythm.plan(bar, StaffVoicing.linear).voices.single;
    expect(v.directions.take(3), [true, false, true]);
    expect(
      v.beams.take(3).every((b) => b.forward == 0 && b.backward == 0),
      isTrue,
    );
  });
  test('Linear directions persist through file and SQLite; schema 29 remains compatible', () async {
    final p = linearStemExample(flipped: true);
    verifySplit(PatternCodec.decode(PatternCodec.encode(p)));
    final dir = await Directory.systemTemp.createTemp('linear-stems-');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/score.sqlite');
    var db = ProjectDatabase(NativeDatabase(file));
    await db.save(p);
    verifySplit(await db.load(p.id));
    await db.customStatement(
      'ALTER TABLE hits DROP COLUMN linear_stem_direction',
    );
    await db.customStatement('PRAGMA user_version = 29');
    await db.close();
    db = ProjectDatabase(NativeDatabase(file));
    addTearDown(db.close);
    final old = await db.load(p.id);
    expect(
      old.measures.single.notes.every((n) => n.linearStemDirection == null),
      isTrue,
    );
    await db.save(p);
    verifySplit(await db.load(p.id));
    final raw = jsonDecode(PatternCodec.encode(p)) as Map<String, dynamic>;
    raw['version'] = 20;
    final legacy = PatternCodec.decode(jsonEncode(raw));
    expect(
      legacy.measures.single.notes.every((n) => n.linearStemDirection == null),
      isTrue,
    );
  });
}
