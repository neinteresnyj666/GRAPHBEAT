import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/features/editor/domain/entities/grid_subdivision.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/domain/entities/pattern.dart';
import 'package:ostinato/features/editor/domain/entities/staff_voicing.dart';
import 'package:ostinato/features/editor/domain/services/staff_rhythm.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_controller.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_state.dart';
import 'package:ostinato/features/projects/data/pattern_codec.dart';
import 'package:ostinato/features/projects/data/project_database.dart';
import 'package:ostinato/features/projects/presentation/score_pdf_export.dart';
import 'package:ostinato/features/playback/domain/drum_samples.dart';
import 'package:ostinato/features/playback/domain/pattern_audio.dart';

import 'grace_pair_test.dart' show pairExample;
import '../domain/rhythm_tools_test.dart' show straight, select;
import '../domain/notation_plan_test.dart' show signature;
import 'notation_render_test.dart' as render;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ProviderContainer box;
  late EditorController c;
  EditorState state() => box.read(editorControllerProvider);
  String? drag() => c.createGraceFromSelection(GraceGroupKind.drag);
  void pair() => c.selectNotes(
    {
      const NoteSelection(measureId: 'm', noteId: 'a'),
      const NoteSelection(measureId: 'm', noteId: 'b'),
    },
    origin: SelectionOrigin.gridNotes,
    range: null,
  );
  setUp(() {
    box = ProviderContainer.test();
    c = box.read(editorControllerProvider.notifier)..openPattern(pairExample());
    pair();
  });
  tearDown(() => box.dispose());
  setUpAll(() async {
    for (final font in ['Bravura', 'Inter']) {
      await (FontLoader(font)..addFont(
            rootBundle.load(
              font == 'Bravura'
                  ? 'assets/fonts/Bravura.otf'
                  : 'assets/fonts/InterVariable.ttf',
            ),
          ))
          .load();
    }
  });

  test('moving either drag stroke moves the pair and preserves timing, principal and Undo', () {
    expect(drag(), isNull);
    final before = state().selectedNote!;
    for (final hit in before.graceGroup!.hits) {
      c.beginGraceMoveGesture();
      c.moveGraceHit(
        measureId: state().selectedMeasure.id,
        noteId: before.id,
        graceHitId: hit.id,
        delayTicksBefore: 60,
        instrumentId: 'hi-hat',
      );
      c.endGraceMoveGesture();
      final after = state().selectedMeasure.noteById(before.id)!;
      expect(after.instrumentId, before.instrumentId);
      expect(after.musicalPosition, before.musicalPosition);
      expect(after.graceGroup!.hits.map((h) => h.instrumentId), [
        'hi-hat',
        'hi-hat',
      ]);
      expect(after.graceGroup!.hits.map((h) => h.delayTicksBefore), [80, 160]);
      c.undo();
      expect(
        state().selectedMeasure
            .noteById(before.id)!
            .graceGroup!
            .hits
            .map((h) => h.instrumentId),
        before.graceGroup!.hits.map((h) => h.instrumentId),
      );
    }
  });

  test('drag pair cycles roles and restores exact metadata with undo/redo', () {
    final original = PatternCodec.encode(state().pattern);
    for (var phase = 0; phase < 2; phase++) {
      expect(drag(), isNull);
      final n = state().selectedNote!;
      expect(state().selectedMeasure.notes, hasLength(1));
      expect(n.id, 'a');
      expect(n.tick, 960);
      expect(n.durationTicks, 480);
      expect(n.graceGroup!.kind, GraceGroupKind.drag);
      expect(n.instrumentId, phase == 0 ? 'mid-tom' : 'snare');
      expect(
        n.graceGroup!.hits.map((h) => h.instrumentId),
        List.filled(2, phase == 0 ? 'snare' : 'mid-tom'),
      );
      expect(n.graceGroup!.hits.map((h) => h.delayTicksBefore), [80, 160]);
      final bank = {
        DrumSamples.keyFor(n): Float32List.fromList([.5]),
        for (final h in n.graceGroup!.hits)
          DrumSamples.keyForGrace(h): Float32List.fromList([.25]),
      };
      final wav = ByteData.sublistView(
        PatternAudio.render(state().pattern, bank: bank),
      );
      expect([
        for (var i = 44; i < wav.lengthInBytes; i += 2)
          if (wav.getInt16(i, Endian.little) != 0) (i - 44) ~/ 2,
      ], [800, 880, 960].map((t) => PatternAudio.sampleForTick(t, 120)));
    }
    expect(drag(), isNull);
    expect(PatternCodec.encode(state().pattern), original);
    c.undo();
    expect(state().selectedNote!.graceGroup!.pair!.reversed, isTrue);
    c.undo();
    expect(state().selectedNote!.graceGroup!.pair!.reversed, isFalse);
    c.undo();
    expect(PatternCodec.encode(state().pattern), original);
    c.redo();
    expect(state().selectedNote!.graceGroup!.hits, hasLength(2));
  });

  test(
    'single drag toggles without changing attack, duration or other notes',
    () {
      c.selectNote(measureId: 'm', noteId: 'a');
      final before = PatternCodec.encode(state().pattern);
      expect(drag(), isNull);
      expect(state().selectedNote!.graceGroup!.pair, isNull);
      expect(state().selectedNote!.graceGroup!.hits, hasLength(2));
      expect(state().selectedNote!.tick, 960);
      expect(state().selectedMeasure.notes, hasLength(2));
      expect(drag(), isNull);
      expect(PatternCodec.encode(state().pattern), before);
    },
  );

  test(
    'switching flam and drag preserves originals and current pair roles',
    () {
      final before = PatternCodec.encode(state().pattern);
      expect(drag(), isNull);
      expect(state().selectedNote!.graceGroup!.pair!.reversed, isFalse);
      expect(state().selectedNote!.graceGroup!.hits, hasLength(2));
      c.setGraceGroup(GraceGroupKind.flam, techniqueOnly: true);
      expect(state().selectedNote!.graceGroup!.kind, GraceGroupKind.flam);
      expect(c.createGraceFromSelection(GraceGroupKind.flam), isNull);
      expect(PatternCodec.encode(state().pattern), before);
    },
  );

  test('technique-menu flam conversion keeps a drag pair recoverable', () {
    final before = PatternCodec.encode(state().pattern);
    drag();
    drag();
    c.setGraceGroup(GraceGroupKind.flam, techniqueOnly: true);
    expect(state().selectedNote!.graceGroup!.kind, GraceGroupKind.flam);
    expect(state().selectedNote!.graceGroup!.pair!.reversed, isTrue);
    expect(c.createGraceFromSelection(GraceGroupKind.flam), isNull);
    expect(PatternCodec.encode(state().pattern), before);
  });

  test(
    'deleting one drag stroke leaves a valid flam and undo restores drag',
    () {
      c.selectNote(measureId: 'm', noteId: 'a');
      drag();
      final n = state().selectedNote!;
      c.removeGraceHit(
        measureId: 'm',
        noteId: n.id,
        graceHitId: n.graceGroup!.hits.last.id,
      );
      expect(state().selectedNote!.graceGroup!.kind, GraceGroupKind.flam);
      expect(state().selectedNote!.graceGroup!.hits, hasLength(1));
      c.undo();
      expect(state().selectedNote!.graceGroup!.kind, GraceGroupKind.drag);
      expect(state().selectedNote!.graceGroup!.hits, hasLength(2));
    },
  );

  test(
    'drag .ost and SQLite preserve both strokes and reversible pair',
    () async {
      final before = jsonDecode(PatternCodec.encode(state().pattern));
      drag();
      drag();
      final db = ProjectDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await db.save(state().pattern);
      for (final p in [
        PatternCodec.decode(PatternCodec.encode(state().pattern)),
        await db.load('pair'),
      ]) {
        c.openPattern(p);
        final m = state().selectedMeasure;
        c.selectNote(measureId: m.id, noteId: m.notes.single.id);
        expect(state().selectedNote!.graceGroup!.kind, GraceGroupKind.drag);
        expect(
          state().selectedNote!.graceGroup!.hits.map((h) => h.delayTicksBefore),
          [80, 160],
        );
        expect(drag(), isNull);
        expect(jsonDecode(PatternCodec.encode(state().pattern)), before);
      }
    },
  );

  test(
    'drag retains eighth-distance limit without changing invalid selections',
    () {
      c.openPattern(pairExample(secondTick: 1441));
      pair();
      final before = state().pattern;
      expect(c.canCreateGraceFromSelection, isFalse);
      expect(drag(), isNotNull);
      expect(state().pattern, same(before));
    },
  );

  test('drag screen and PDF are grid-independent in all voicings', () async {
    // Include an opening drag to exercise the leading grace/meter clearance.
    c.openPattern(straight);
    select(c, ['n0']);
    drag();
    final p = state().pattern;
    for (final voice in StaffVoicing.values) {
      final svg = await buildScoreSvg(pattern: p, voicing: voice);
      final plan = signature(StaffRhythm.plan(p.measures.single, voice));
      final raster = await render.raster(p, voice);
      final pixels = (await raster.toByteData())!.buffer.asUint8List();
      raster.dispose();
      for (final grid in GridSubdivision.values) {
        final changed = p.copyWith(grid: grid);
        expect(
          signature(StaffRhythm.plan(changed.measures.single, voice)),
          plan,
        );
        expect(await buildScoreSvg(pattern: changed, voicing: voice), svg);
        final image = await render.raster(changed, voice);
        expect((await image.toByteData())!.buffer.asUint8List(), pixels);
        image.dispose();
      }
    }
    if (const bool.fromEnvironment('NOTATION_REVIEW')) {
      final dir = Directory('build/drag-review')..createSync(recursive: true);
      final samples = <String, DrumPattern>{'drag': p};
      samples['drag-and-roll'] = p.copyWith(
        measures: [
          p.measures.single.copyWith(
            notes: [
              for (final n in p.measures.single.notes)
                n.id == 'n1'
                    ? n.copyWith(
                        roll: const RollSpec(
                          kind: RollKind.doubleStroke,
                          strokeCount: 4,
                        ),
                      )
                    : n,
            ],
          ),
        ],
      );
      c.openPattern(straight);
      select(c, ['n0', 'n1']);
      expect(c.makeSelectedTriplets(), isNull);
      samples['two-note-triplet'] = state().pattern;
      // Browser fixture starts ordinary: buttons must create the features there.
      samples['input'] = straight;
      for (final item in samples.entries) {
        File('${dir.path}/${item.key}.ost')
            .writeAsStringSync(PatternCodec.encode(item.value));
        File('${dir.path}/${item.key}.svg').writeAsStringSync(
          await buildScoreSvg(
            pattern: item.value,
            voicing: StaffVoicing.linear,
          ),
        );
        final image = await render.raster(item.value, StaffVoicing.linear);
        File('${dir.path}/${item.key}.png').writeAsBytesSync(
          (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer
              .asUint8List(),
        );
        image.dispose();
      }
    }
  });
}
