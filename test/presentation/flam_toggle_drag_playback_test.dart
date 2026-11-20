import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/domain/entities/musical_position.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_controller.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_state.dart';
import 'package:ostinato/features/playback/domain/drum_samples.dart';
import 'package:ostinato/features/playback/domain/pattern_audio.dart';
import 'package:ostinato/features/projects/data/pattern_codec.dart';

import 'grace_pair_test.dart' show pairExample;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('pre-roll timing uses the opening tempo before tick zero', () {
    final pattern = pairExample().copyWith(tempo: 120);
    expect(
      PatternAudio.secondsForPreRollTicks(pattern, 160),
      closeTo(160 * 60 / (120 * 960), 1e-12),
    );
    final slower = pattern.copyWith(tempo: 60);
    expect(
      PatternAudio.secondsForPreRollTicks(slower, 160),
      closeTo(160 * 60 / (60 * 960), 1e-12),
    );
  });

  test('flam toggles on and off in two presses, restoring paired notes', () {
    final box = ProviderContainer.test();
    addTearDown(box.dispose);
    final editor = box.read(editorControllerProvider.notifier)
      ..openPattern(pairExample());
    editor.selectNote(measureId: 'm', noteId: 'a');

    expect(editor.createGraceFromSelection(GraceGroupKind.flam), isNull);
    expect(
      box.read(editorControllerProvider).selectedNote!.graceGroup,
      isNotNull,
    );
    expect(editor.createGraceFromSelection(GraceGroupKind.flam), isNull);
    expect(box.read(editorControllerProvider).pattern.totalNotes, 2);
    expect(
      box
          .read(editorControllerProvider)
          .pattern
          .measures
          .single
          .notes
          .every((note) => note.graceGroup == null),
      isTrue,
    );

    editor.selectNotes(
      {
        const NoteSelection(measureId: 'm', noteId: 'a'),
        const NoteSelection(measureId: 'm', noteId: 'b'),
      },
      origin: SelectionOrigin.objects,
      range: null,
    );
    expect(editor.createGraceFromSelection(GraceGroupKind.flam), isNull);
    expect(box.read(editorControllerProvider).pattern.totalNotes, 1);
    expect(editor.createGraceFromSelection(GraceGroupKind.flam), isNull);
    final restored = box.read(editorControllerProvider).pattern.measures.single;
    expect(restored.notes.map((note) => note.id).toSet(), {'a', 'b'});
    expect(restored.notes.every((note) => note.graceGroup == null), isTrue);
  });

  test(
    'generated drag has two pickups plus principal at expected ticks and gain',
    () {
      final box = ProviderContainer.test();
      addTearDown(box.dispose);
      final editor = box.read(editorControllerProvider.notifier)
        ..openPattern(pairExample());
      editor.selectNote(measureId: 'm', noteId: 'a');
      expect(editor.createGraceFromSelection(GraceGroupKind.drag), isNull);

      final note = box.read(editorControllerProvider).selectedNote!;
      final group = note.graceGroup!;
      expect(group.hits, hasLength(2));
      expect(group.hits.map((hit) => hit.delayTicksBefore), [80, 160]);
      expect(
        group.hits.map((hit) => hit.velocity),
        everyElement(note.velocity),
      );

      final impulse = Float32List.fromList([.5]);
      final wav = ByteData.sublistView(
        PatternAudio.render(
          box
              .read(editorControllerProvider)
              .pattern
              .copyWith(
                measures: [
                  box
                      .read(editorControllerProvider)
                      .selectedMeasure
                      .copyWith(notes: [note]),
                ],
              ),
          bank: {
            DrumSamples.keyFor(note): impulse,
            for (final hit in group.hits) DrumSamples.keyForGrace(hit): impulse,
          },
        ),
      );
      final attacks = <({int sample, int amplitude})>[];
      for (var byte = 44; byte < wav.lengthInBytes; byte += 2) {
        final amplitude = wav.getInt16(byte, Endian.little).abs();
        if (amplitude > 0) {
          attacks.add((sample: (byte - 44) ~/ 2, amplitude: amplitude));
        }
      }
      expect(attacks.map((attack) => attack.sample), [
        PatternAudio.sampleForTick(800, 120),
        PatternAudio.sampleForTick(880, 120),
        PatternAudio.sampleForTick(960, 120),
      ]);
      expect(
        attacks.map((attack) => attack.amplitude),
        everyElement(attacks.last.amplitude),
      );
    },
  );

  test('drag PCM matches the same three ordinary hits at the same positions', () {
    final source = pairExample(
      first: 'kick',
      second: 'kick',
      secondTick: 1920,
    );
    final measure = source.measures.single;
    final principal = measure.notes.first.copyWith(
      tick: 160,
      exactPosition: MusicalPosition.fromTicks(160),
      velocity: 90,
      graceGroup: GraceGroup(
        kind: GraceGroupKind.drag,
        hits: [
          for (final delay in [80, 160])
            GraceHit(
              id: 'grace-$delay',
              instrumentId: 'kick',
              delayTicksBefore: delay,
              // Older saved Drag groups kept this reduced velocity. Playback
              // must still match ordinary hits after the gain rule changed.
              velocity: 64,
            ),
        ],
      ),
    );
    final dragPattern = source.copyWith(
      measures: [measure.copyWith(notes: [principal])],
    );
    final ordinaryPattern = source.copyWith(
      measures: [
        measure.copyWith(
          notes: [
            for (final tick in [0, 80, 160])
              principal.copyWith(
                id: 'ordinary-$tick',
                tick: tick,
                exactPosition: MusicalPosition.fromTicks(tick),
                clearGraceGroup: true,
              ),
          ],
        ),
      ],
    );
    final impulse = Float32List.fromList([.5]);
    final bank = {'kick': impulse};
    final dragWav = PatternAudio.render(dragPattern, bank: bank);
    final ordinaryWav = PatternAudio.render(ordinaryPattern, bank: bank);
    expect(dragWav, orderedEquals(ordinaryWav));
  });

  test('legacy flam placement is ignored and omitted on save', () {
    final box = ProviderContainer.test();
    addTearDown(box.dispose);
    final editor = box.read(editorControllerProvider.notifier)
      ..openPattern(pairExample());
    editor.selectNote(measureId: 'm', noteId: 'a');
    editor.createGraceFromSelection(GraceGroupKind.flam);

    final payload = jsonDecode(
      PatternCodec.encode(box.read(editorControllerProvider).pattern),
    ) as Map<String, dynamic>;
    final measures = payload['measures'] as List<dynamic>;
    final notes =
        (measures.single as Map<String, dynamic>)['notes'] as List<dynamic>;
    final note = notes.cast<Map<String, dynamic>>().singleWhere(
      (item) => item['graceGroup'] != null,
    );
    (note['graceGroup'] as Map<String, dynamic>)['placement'] = 'onBeat';

    final decoded = PatternCodec.decode(jsonEncode(payload));
    expect(
      decoded.measures.single.notes
          .singleWhere((note) => note.graceGroup != null)
          .graceGroup,
      isNotNull,
    );
    expect(PatternCodec.encode(decoded), isNot(contains('placement')));
  });
}
