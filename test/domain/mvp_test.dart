import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ostinato/features/editor/data/initial_pattern.dart';
import 'package:ostinato/features/editor/domain/entities/grid_subdivision.dart';
import 'package:ostinato/features/editor/domain/entities/instrument.dart';
import 'package:ostinato/features/editor/domain/entities/instrument_mix.dart';
import 'package:ostinato/features/editor/domain/entities/instrument_sample.dart';
import 'package:ostinato/features/editor/domain/entities/measure.dart';
import 'package:ostinato/features/editor/domain/entities/musical_position.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/domain/entities/pattern.dart';
import 'package:ostinato/features/editor/domain/entities/pattern_variation.dart';
import 'package:ostinato/features/editor/domain/entities/tempo_region.dart';
import 'package:ostinato/features/editor/domain/entities/time_signature.dart';
import 'package:ostinato/features/editor/domain/services/staff_rhythm.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_controller.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_state.dart';
import 'package:ostinato/features/playback/domain/pattern_audio.dart';
import 'package:ostinato/features/projects/data/pattern_codec.dart';

void main() {
  test(
    'import rejects incompatible articulation and overlapping durations',
    () {
      final source = jsonDecode(
        PatternCodec.encode(createInitialPattern()),
      ) as Map<String, dynamic>;
      final bar = source['measures'][0];
      final notes = bar['notes'] as List;
      final firstHat = notes.first;
      firstHat['duration'] = 960;
      expect(
        () => PatternCodec.decode(jsonEncode(source)),
        throwsFormatException,
      );
      firstHat['duration'] = 480;
      final kick = notes.firstWhere((n) => n['instrument'] == 'kick');
      kick['articulation'] = 'open';
      expect(
        () => PatternCodec.decode(jsonEncode(source)),
        throwsFormatException,
      );
    },
  );
  test('technique metadata round-trips and validates per instrument', () {
    final Map<String, dynamic> source = jsonDecode(
      PatternCodec.encode(createInitialPattern()),
    ) as Map<String, dynamic>;
    final List<dynamic> notes = source['measures'][0]['notes'] as List<dynamic>;
    final Map<String, dynamic> snare = notes.firstWhere(
      (dynamic note) => note['instrument'] == 'snare',
    ) as Map<String, dynamic>;
    snare['technique'] = DrumTechnique.sideStick.name;
    final restored = PatternCodec.decode(jsonEncode(source));
    expect(
      restored.measures.first.notes
          .firstWhere((DrumNote note) => note.instrumentId == 'snare')
          .technique,
      DrumTechnique.sideStick,
    );

    snare['instrument'] = 'kick';
    expect(
      () => PatternCodec.decode(jsonEncode(source)),
      throwsFormatException,
    );
  });
  test(
    'linked flam grace survives JSON and plays before its principal hit',
    () {
      final DrumPattern source = createInitialPattern();
      final DrumNote principal = source.measures.first
          .noteAt('snare', 960)!
          .copyWith(
            graceGroup: GraceGroup(
              kind: GraceGroupKind.flam,
              hits: <GraceHit>[
                const GraceHit(
                  id: 'grace-a',
                  instrumentId: 'snare',
                  delayTicksBefore: 120,
                  velocity: 60,
                ),
              ],
            ),
          );
      final DrumPattern withGrace = source.copyWith(
        measures: <Measure>[
          source.measures.first.copyWith(
            notes: <DrumNote>[
              for (final DrumNote note in source.measures.first.notes)
                if (note.id == principal.id) principal else note,
            ],
          ),
          ...source.measures.skip(1),
        ],
      );
      final DrumPattern restored = PatternCodec.decode(
        PatternCodec.encode(withGrace),
      );
      final DrumNote restoredPrincipal = restored.measures.first.noteAt(
        'snare',
        principal.tick,
      )!;
      expect(restoredPrincipal.graceGroup?.kind, GraceGroupKind.flam);
      expect(restoredPrincipal.graceGroup?.hits.single.delayTicksBefore, 120);
      expect(restoredPrincipal.graceGroup?.hits.single.id, isNot('grace-a'));
    },
  );
  test('measured rolls survive project JSON and render each stroke', () {
    final DrumPattern source = createInitialPattern();
    final DrumNote principal = source.measures.first
        .noteAt('snare', 960)!
        .copyWith(
          roll: const RollSpec(
            kind: RollKind.doubleStroke,
            strokeCount: 4,
            lead: StickingLead.left,
          ),
          sticking: StickingHand.left,
        );
    final DrumPattern withRoll = source.copyWith(
      measures: <Measure>[
        source.measures.first.copyWith(
          notes: <DrumNote>[
            for (final DrumNote note in source.measures.first.notes)
              if (note.id == principal.id) principal else note,
          ],
        ),
        ...source.measures.skip(1),
      ],
    );
    final String encoded = PatternCodec.encode(withRoll);
    expect(jsonDecode(encoded)['version'], 14);
    final DrumPattern restored = PatternCodec.decode(encoded);
    final DrumNote restoredSnare = restored.measures.first.noteAt(
      'snare',
      principal.tick,
    )!;
    expect(restoredSnare.roll?.kind, RollKind.doubleStroke);
    expect(restoredSnare.roll?.strokeCount, 4);
    expect(restoredSnare.roll?.lead, StickingLead.left);
    expect(restoredSnare.sticking, StickingHand.left);

    final Float32List snareSample = Float32List(64)..fillRange(0, 64, .5);
    final Uint8List wav = PatternAudio.render(
      restored,
      bank: <String, Float32List>{'snare': snareSample},
    );
    final ByteData data = ByteData.sublistView(wav);
    for (var stroke = 0; stroke < 4; stroke++) {
      final int tick = principal.tick + principal.durationTicks * stroke ~/ 4;
      final int sample = PatternAudio.sampleForPatternTick(restored, tick) + 8;
      expect(data.getInt16(44 + sample * 2, Endian.little), greaterThan(0));
    }
  });
  test(
    'free-density rolls survive project JSON and render fixed-rate strokes',
    () {
      final DrumPattern source = createInitialPattern();
      final DrumNote principal = source.measures.first
          .noteAt('snare', 960)!
          .copyWith(
            roll: const RollSpec(
              kind: RollKind.singleStroke,
              strokeCount: 4,
              measured: false,
              strokesPerQuarter: 8,
            ),
          );
      final DrumPattern withRoll = source.copyWith(
        measures: <Measure>[
          source.measures.first.copyWith(
            notes: <DrumNote>[
              for (final DrumNote note in source.measures.first.notes)
                if (note.id == principal.id) principal else note,
            ],
          ),
          ...source.measures.skip(1),
        ],
      );
      final DrumNote restored = PatternCodec.decode(
        PatternCodec.encode(withRoll),
      ).measures.first.noteAt('snare', principal.tick)!;
      expect(restored.roll?.measured, isFalse);
      expect(restored.roll?.strokesPerQuarter, 8);
      expect(restored.roll!.strokeOffsets(restored.musicalDuration), <double>[
        0,
        120,
        240,
        360,
      ]);
    },
  );
  test('triple-stroke roll uses the v12 codec name', () {
    final DrumPattern source = createInitialPattern();
    final Measure first = source.measures.first;
    final DrumNote original = first.noteAt('snare', 960)!;
    final DrumPattern pattern = source.copyWith(
      measures: <Measure>[
        first.copyWith(
          notes: <DrumNote>[
            for (final DrumNote note in first.notes)
              if (note.id == original.id)
                note.copyWith(
                  roll: const RollSpec(
                    kind: RollKind.tripleStroke,
                    strokeCount: 6,
                    lead: StickingLead.left,
                  ),
                )
              else
                note,
          ],
        ),
        ...source.measures.skip(1),
      ],
    );

    final String encoded = PatternCodec.encode(pattern);
    expect(jsonDecode(encoded)['version'], 14);
    final DrumNote restored = PatternCodec.decode(encoded).measures.first
        .noteAt('snare', original.tick)!;
    expect(restored.roll?.kind, RollKind.tripleStroke);
    expect(restored.roll?.strokeCount, 6);
    expect(restored.roll?.lead, StickingLead.left);

    final Map<String, dynamic> incompatible =
        jsonDecode(encoded) as Map<String, dynamic>;
    incompatible['version'] = 11;
    expect(
      () => PatternCodec.decode(jsonEncode(incompatible)),
      throwsFormatException,
    );
  });
  test('fractional PPQ note times round-trip in JSON v14', () {
    final DrumPattern original = createInitialPattern();
    final Measure first = original.measures.first;
    final DrumNote kick = first.notes.firstWhere(
      (DrumNote note) => note.instrumentId == 'kick',
    );
    final DrumNote exact = kick.copyWith(
      tick: 334,
      durationTicks: 320,
      exactPosition: MusicalPosition(1001, 3),
      exactDuration: MusicalPosition(961, 3),
    );
    final DrumPattern withExactTime = original.copyWith(
      measures: <Measure>[
        first.copyWith(
          notes: <DrumNote>[
            for (final DrumNote note in first.notes)
              if (note.id == kick.id) exact else note,
          ],
        ),
        ...original.measures.skip(1),
      ],
    );

    final String encoded = PatternCodec.encode(withExactTime);
    expect(jsonDecode(encoded)['version'], 14);
    final DrumPattern restored = PatternCodec.decode(encoded);
    final DrumNote restoredKick = restored.measures.first.notes.firstWhere(
      (DrumNote note) =>
          note.instrumentId == kick.instrumentId && note.tick == 334,
    );
    expect(restoredKick.tick, 334);
    expect(restoredKick.durationTicks, 320);
    expect(restoredKick.musicalPosition, MusicalPosition(1001, 3));
    expect(restoredKick.musicalDuration, MusicalPosition(961, 3));
    expect(PatternCodec.encode(restored), encoded);
  });
  test('WAV places a fractional-tick onset at its exact sample boundary', () {
    final DrumPattern original = createInitialPattern();
    final Measure first = original.measures.first;
    final DrumNote kick = first.notes.firstWhere(
      (DrumNote note) => note.instrumentId == 'kick',
    );
    final DrumNote exact = kick.copyWith(
      tick: 334,
      durationTicks: 320,
      exactPosition: MusicalPosition(1001, 3),
      exactDuration: MusicalPosition(961, 3),
    );
    final DrumPattern pattern = original.copyWith(
      measures: <Measure>[
        first.copyWith(notes: <DrumNote>[exact]),
        ...original.measures
            .skip(1)
            .map(
              (Measure measure) => measure.copyWith(notes: const <DrumNote>[]),
            ),
      ],
    );
    final Float32List impulse = Float32List.fromList(<double>[1]);
    final Uint8List wav = PatternAudio.render(
      pattern,
      bank: <String, Float32List>{'kick': impulse},
    );
    final int onset = PatternAudio.sampleForPatternPosition(pattern, 1001 / 3);
    final ByteData pcm = ByteData.sublistView(wav);
    expect(pcm.getInt16(44 + onset * 2, Endian.little), greaterThan(0));
    expect(pcm.getInt16(44 + (onset - 1) * 2, Endian.little), 0);
  });
  test(
    'measure rejects unsupported roll targets and impossible roll density',
    () {
      expect(
        () => Measure(
          id: 'invalid-roll-target',
          timeSignature: const TimeSignature(4, 4),
          notes: <DrumNote>[
            DrumNote(
              id: 'kick-roll',
              instrumentId: 'kick',
              tick: 0,
              durationTicks: 120,
              roll: const RollSpec(kind: RollKind.singleStroke, strokeCount: 2),
            ),
          ],
        ),
        throwsArgumentError,
      );
      expect(
        () => Measure(
          id: 'impossible-roll-density',
          timeSignature: const TimeSignature(4, 4),
          notes: <DrumNote>[
            DrumNote(
              id: 'snare-roll',
              instrumentId: 'snare',
              tick: 0,
              durationTicks: 1,
              roll: const RollSpec(kind: RollKind.doubleStroke, strokeCount: 2),
            ),
          ],
        ),
        throwsArgumentError,
      );
    },
  );
  test('a grace group on the opening beat receives a WAV pickup', () {
    final DrumPattern source = createInitialPattern();
    final DrumNote original = source.measures.first.noteAt('snare', 960)!;
    final DrumNote principal = original.copyWith(
      tick: 0,
      durationTicks: 240,
      graceGroup: GraceGroup(
        kind: GraceGroupKind.flam,
        hits: const <GraceHit>[
          GraceHit(
            id: 'opening-grace',
            instrumentId: 'snare',
            delayTicksBefore: 120,
            velocity: 64,
          ),
        ],
      ),
    );
    final DrumPattern withPickup = source.copyWith(
      measures: <Measure>[
        source.measures.first.copyWith(
          notes: <DrumNote>[
            for (final DrumNote note in source.measures.first.notes)
              if (note.id == original.id) principal else note,
          ],
        ),
        ...source.measures.skip(1),
      ],
    );
    final Uint8List wav = PatternAudio.render(
      withPickup,
      bank: <String, Float32List>{
        'snare': Float32List(64)..fillRange(0, 64, .5),
      },
    );
    final int baseLength = PatternAudio.sampleForPatternTick(
      withPickup,
      withPickup.totalTicks,
    );
    expect(wav.length, greaterThan(44 + baseLength * 2));
  });
  test('grace edits are undoable and measure duplication keeps the group', () {
    final ProviderContainer container = ProviderContainer.test();
    addTearDown(container.dispose);
    final EditorController controller = container.read(
      editorControllerProvider.notifier,
    );
    controller.newPattern('Grace editing');
    final String measureId = container
        .read(editorControllerProvider)
        .selectedMeasureId;
    controller.addNote(
      measureId: measureId,
      instrument: DrumKit.snare,
      tick: 960,
    );
    controller.setGraceGroup(GraceGroupKind.drag);
    expect(
      container.read(editorControllerProvider).selectedNote?.graceGroup?.hits,
      hasLength(2),
    );
    controller.duplicateMeasure();
    final List<Measure> measures = container
        .read(editorControllerProvider)
        .pattern
        .measures;
    final DrumNote duplicated = measures.last.noteAt('snare', 960)!;
    expect(duplicated.graceGroup?.kind, GraceGroupKind.drag);
    expect(duplicated.graceGroup?.hits, hasLength(2));
    expect(
      duplicated.graceGroup!.hits.first.id,
      isNot(measures.first.noteAt('snare', 960)!.graceGroup!.hits.first.id),
    );
  });
  test(
    'all meters and subdivisions accept the last cell without overrunning',
    () {
      final container = ProviderContainer.test();
      addTearDown(container.dispose);
      final c = container.read(editorControllerProvider.notifier);
      for (final meter in TimeSignature.presets) {
        for (final grid in GridSubdivision.values) {
          c.newPattern('Test');
          c.setSelectedTimeSignature(meter);
          c.setGrid(grid);
          final id = container.read(editorControllerProvider).selectedMeasureId;
          c.addNote(
            measureId: id,
            instrument: DrumKit.kick,
            tick: meter.measureTicks - 1,
          );
          final note = container.read(editorControllerProvider).selectedNote!;
          expect(note.tick % grid.tickStep, 0);
          expect(note.endTick, lessThanOrEqualTo(meter.measureTicks));
        }
      }
    },
  );

  test('note movement and measure edits are undoable', () {
    final container = ProviderContainer.test();
    addTearDown(container.dispose);
    final c = container.read(editorControllerProvider.notifier);
    c.newPattern('Before');
    c.addNote(
      measureId: container.read(editorControllerProvider).selectedMeasureId,
      instrument: DrumKit.snare,
      tick: 0,
    );
    c.moveSelectedNote(1);
    expect(container.read(editorControllerProvider).selectedNote!.tick, 240);
    // Placement duration is an editing preference. It does not rewrite the
    // selected note or create a musical undo step.
    c.setPlacementDuration(480);
    expect(
      container.read(editorControllerProvider).placementDurationTicks,
      480,
    );
    expect(
      container.read(editorControllerProvider).selectedNote!.durationTicks,
      240,
    );
    c.duplicateMeasure();
    final bars = container.read(editorControllerProvider).pattern.measures;
    expect(bars[0].notes.single.id, isNot(bars[1].notes.single.id));
    c.reorderMeasure(-1);
    expect(container.read(editorControllerProvider).selectedMeasureIndex, 0);
    c.deleteMeasure();
    expect(container.read(editorControllerProvider).pattern.measureCount, 1);
    c.undo();
    expect(container.read(editorControllerProvider).pattern.measureCount, 2);
    c.rename('After');
    c.undo();
    expect(container.read(editorControllerProvider).pattern.name, 'Before');
  });

  test(
    'JSON round trip preserves music but gives imported records fresh IDs',
    () {
      final original = createInitialPattern();
      final restored = PatternCodec.decode(PatternCodec.encode(original));
      expect(PatternCodec.encode(restored), PatternCodec.encode(original));
      expect(restored.id, isNot(original.id));
      expect(
        restored.measures.first.notes.first.id,
        isNot(original.measures.first.notes.first.id),
      );
    },
  );

  test('alternate variations keep separate notes and round trip in .ost', () {
    final container = ProviderContainer.test();
    addTearDown(container.dispose);
    final EditorController controller = container.read(
      editorControllerProvider.notifier,
    );
    controller.newPattern('Variation test');
    final EditorState initial = container.read(editorControllerProvider);
    final String measureId = initial.selectedMeasureId;
    controller.createVariation();
    final EditorState created = container.read(editorControllerProvider);
    expect(created.pattern.variations.map((v) => v.name), <String>[
      'Main',
      'Variation 2',
    ]);
    final String mainId = created.pattern.variations.first.id;
    final String alternateId = created.pattern.activeVariationId!;
    controller.addNote(measureId: measureId, instrument: DrumKit.kick, tick: 0);
    expect(container.read(editorControllerProvider).pattern.totalNotes, 1);
    controller.undo();
    expect(container.read(editorControllerProvider).pattern.totalNotes, 0);
    controller.redo();
    expect(container.read(editorControllerProvider).pattern.totalNotes, 1);
    controller.switchVariation(mainId);
    expect(container.read(editorControllerProvider).pattern.totalNotes, 0);
    controller.switchVariation(alternateId);
    final DrumPattern exported = container
        .read(editorControllerProvider)
        .pattern;
    expect(exported.totalNotes, 1);

    final DrumPattern imported = PatternCodec.decode(
      PatternCodec.encode(exported),
    );
    expect(imported.variations.map((v) => v.name), <String>[
      'Main',
      'Variation 2',
    ]);
    expect(imported.variations[1].notesByMeasureId.values.single, hasLength(1));
    expect(imported.activeVariationId, imported.variations[1].id);
    expect(imported.totalNotes, 1);

    controller.renameVariation(mainId, 'Foundation');
    expect(
      container.read(editorControllerProvider).pattern.variations.first.name,
      'Foundation',
    );
    controller.deleteVariation(alternateId);
    final EditorState afterDelete = container.read(editorControllerProvider);
    expect(afterDelete.pattern.variations, hasLength(1));
    expect(afterDelete.pattern.activeVariationId, mainId);
    expect(afterDelete.pattern.totalNotes, 0);
    controller.undo();
    expect(
      container.read(editorControllerProvider).pattern.activeVariationId,
      alternateId,
    );
    expect(container.read(editorControllerProvider).pattern.totalNotes, 1);
  });

  test('selected-note variation shifts only selected hits and is undoable', () {
    final container = ProviderContainer.test();
    addTearDown(container.dispose);
    final EditorController controller = container.read(
      editorControllerProvider.notifier,
    );
    controller.newPattern('Variation from selection');
    final String measureId = container
        .read(editorControllerProvider)
        .selectedMeasureId;
    controller.setGrid(GridSubdivision.sixteenth);
    controller.addNote(measureId: measureId, instrument: DrumKit.kick, tick: 0);
    controller.addNote(
      measureId: measureId,
      instrument: DrumKit.kick,
      tick: 480,
    );
    controller.addNote(
      measureId: measureId,
      instrument: DrumKit.kick,
      tick: 960,
    );
    final EditorState beforeVariation = container.read(
      editorControllerProvider,
    );
    final Measure sourceMeasure = beforeVariation.pattern.measures.first;
    final Set<NoteSelection> selected = <NoteSelection>{
      NoteSelection(measureId: measureId, noteId: sourceMeasure.notes[0].id),
      NoteSelection(measureId: measureId, noteId: sourceMeasure.notes[2].id),
    };
    controller.selectNotes(
      selected,
      origin: SelectionOrigin.objects,
      range: null,
    );

    controller.createVariationFromSelection();

    final EditorState varied = container.read(editorControllerProvider);
    expect(varied.pattern.variations, hasLength(2));
    expect(varied.pattern.activeVariationId, isNotNull);
    expect(varied.pattern.totalNotes, 3);
    expect(varied.pattern.measures.first.notes.map((note) => note.tick), <int>[
      240,
      480,
      720,
    ]);
    expect(varied.selectedNotes, selected);
    final PatternVariation main = varied.pattern.variations.first;
    expect(
      main.notesFor(varied.pattern.measures.first).map((note) => note.tick),
      <int>[0, 480, 960],
    );

    controller.undo();
    final EditorState undone = container.read(editorControllerProvider);
    expect(undone.pattern.variations, isEmpty);
    expect(undone.pattern.measures.first.notes.map((note) => note.tick), <int>[
      0,
      480,
      960,
    ]);
    controller.redo();
    expect(
      container
          .read(editorControllerProvider)
          .pattern
          .measures
          .first
          .notes
          .map((note) => note.tick),
      <int>[240, 480, 720],
    );
  });

  test(
    'legacy v1 import infers the kit while v2 preserves empty rows/order',
    () {
      final DrumPattern original = createInitialPattern();
      final Map<String, dynamic> legacy =
          jsonDecode(PatternCodec.encode(original)) as Map<String, dynamic>
            ..['version'] = 1
            ..remove('kit');
      final DrumPattern importedLegacy = PatternCodec.decode(
        jsonEncode(legacy),
      );
      expect(
        importedLegacy.kitInstrumentIds,
        containsAll(DrumKit.initialRowIds),
      );
      expect(
        importedLegacy.kitInstrumentIds.toSet(),
        containsAll(
          original.measures
              .expand((m) => m.notes.map((n) => n.instrumentId))
              .toSet(),
        ),
      );

      final DrumPattern customized = original.copyWith(
        kitInstrumentIds: <String>[
          'cowbell',
          'kick',
          'hi-hat',
          'snare',
          'high-tom',
        ],
      );
      final DrumPattern restored = PatternCodec.decode(
        PatternCodec.encode(customized),
      );
      expect(restored.kitInstrumentIds, customized.kitInstrumentIds);
      expect(restored.kitInstrumentIds, contains('cowbell'));
      expect(
        restored.measures.expand((m) => m.notes),
        hasLength(original.totalNotes),
      );
    },
  );

  test('v3 kit must include every instrument referenced by a note', () {
    final Map<String, dynamic> source = jsonDecode(
      PatternCodec.encode(createInitialPattern()),
    ) as Map<String, dynamic>;
    source['kit'] = <String>['snare', 'kick'];
    expect(
      () => PatternCodec.decode(jsonEncode(source)),
      throwsFormatException,
    );
  });

  test('v3 round trip preserves measure section labels', () {
    final DrumPattern original = createInitialPattern().copyWith(
      measures: [
        createInitialPattern().measures.first.copyWith(sectionName: ' Chorus '),
        createInitialPattern().measures.last.copyWith(sectionName: 'Chorus'),
      ],
    );
    final DrumPattern imported = PatternCodec.decode(
      PatternCodec.encode(original),
    );
    expect(imported.measures.map((measure) => measure.sectionName), [
      'Chorus',
      'Chorus',
    ]);
  });

  test(
    'v14 round trip preserves teacher notes and older files default empty',
    () {
      final DrumPattern original = createInitialPattern().copyWith(
        measures: [
          createInitialPattern().measures.first.copyWith(
            teacherNote: 'Keep the hi-hat relaxed.',
          ),
          createInitialPattern().measures.last,
        ],
      );
      final String encoded = PatternCodec.encode(original);
      expect(jsonDecode(encoded)['version'], 14);
      final DrumPattern imported = PatternCodec.decode(encoded);
      expect(imported.measures.first.teacherNote, 'Keep the hi-hat relaxed.');
      expect(imported.measures.last.teacherNote, isNull);

      final Map<String, dynamic> legacy =
          jsonDecode(encoded) as Map<String, dynamic>;
      legacy['version'] = 6;
      for (final dynamic measure in legacy['measures'] as List) {
        (measure as Map<String, dynamic>).remove('teacherNote');
      }
      final DrumPattern restoredLegacy = PatternCodec.decode(
        jsonEncode(legacy),
      );
      expect(
        restoredLegacy.measures.every((measure) => measure.teacherNote == null),
        isTrue,
      );
    },
  );

  test('v9 round trip preserves note-level teacher comments', () {
    final DrumPattern base = createInitialPattern();
    final Measure first = base.measures.first;
    final DrumNote originalNote = first.notes.first;
    final DrumPattern annotated = base.copyWith(
      measures: <Measure>[
        first.copyWith(
          notes: <DrumNote>[
            originalNote.copyWith(teacherComment: 'Play this softly.'),
            ...first.notes.skip(1),
          ],
        ),
        ...base.measures.skip(1),
      ],
    );
    final DrumPattern restored = PatternCodec.decode(
      PatternCodec.encode(annotated),
    );
    expect(
      restored.measures.first.notes.first.teacherComment,
      'Play this softly.',
    );
    expect(restored.measures.first.notes.last.teacherComment, isNull);
  });

  test('project JSON v4 round trip preserves instrument mix', () {
    final DrumPattern pattern = createInitialPattern().copyWith(
      instrumentMix: const <String, InstrumentMixSettings>{
        'kick': InstrumentMixSettings(gain: .75, accentGain: 1.2, muted: true),
        'snare': InstrumentMixSettings(solo: true),
      },
    );
    final DrumPattern restored = PatternCodec.decode(
      PatternCodec.encode(pattern),
    );
    expect(restored.instrumentMix, pattern.instrumentMix);
  });

  test('project JSON v5 embeds portable instrument WAV samples', () {
    final DrumPattern pattern = createInitialPattern().copyWith(
      instrumentSamples: <String, InstrumentSample>{
        'kick': InstrumentSample(
          name: 'kick.wav',
          wavBase64: base64Encode(_tinyPcmWav()),
        ),
      },
    );
    final DrumPattern restored = PatternCodec.decode(
      PatternCodec.encode(pattern),
    );
    expect(restored.instrumentSamples, pattern.instrumentSamples);
  });

  test('project JSON v5 rejects sample overrides outside the project kit', () {
    final Map<String, dynamic> source = jsonDecode(
      PatternCodec.encode(createInitialPattern()),
    ) as Map<String, dynamic>;
    source['samples'] = <String, Object>{
      'cowbell': <String, Object>{
        'name': 'cowbell.wav',
        'wav': base64Encode(_tinyPcmWav()),
      },
    };
    expect(
      () => PatternCodec.decode(jsonEncode(source)),
      throwsFormatException,
    );
  });

  test('project JSON v4 rejects mix entries outside the project kit', () {
    final Map<String, dynamic> source = jsonDecode(
      PatternCodec.encode(createInitialPattern()),
    ) as Map<String, dynamic>;
    source['mix'] = <String, Object>{
      'cowbell': const InstrumentMixSettings().toJson(),
    };
    expect(
      () => PatternCodec.decode(jsonEncode(source)),
      throwsFormatException,
    );
  });

  test(
    'project-file payload round trip retains editor and notation settings',
    () {
      final DrumPattern source = createInitialPattern();
      final Measure firstMeasure = source.measures.first.copyWith(
        notes: <DrumNote>[
          for (final DrumNote note in source.measures.first.notes)
            note.copyWith(
              beamDirective:
                  note.instrumentId == DrumKit.hiHat.id && note.tick == 480
                  ? BeamDirective.connect
                  : note.beamDirective,
            ),
        ],
      );
      final Measure secondMeasure = Measure(
        id: 'measure-six-eight',
        timeSignature: TimeSignature.sixEight,
        notes: const <DrumNote>[
          DrumNote(
            id: 'ghost-triplet',
            instrumentId: 'snare',
            tick: 320,
            durationTicks: 320,
            articulation: NoteArticulation.ghost,
            velocity: 42,
            beamDirective: BeamDirective.breakSecondary,
          ),
        ],
      );
      final DrumPattern transferable = source.copyWith(
        name: 'Project round trip',
        grid: GridSubdivision.thirtySecondTriplet,
        tempoRegions: <TempoRegion>[
          TempoRegion(
            startTick: firstMeasure.lengthTicks,
            endTick: firstMeasure.lengthTicks + secondMeasure.lengthTicks,
            bpm: 112,
          ),
        ],
        measures: <Measure>[firstMeasure, secondMeasure],
      );

      final String fileContents = PatternCodec.encode(transferable);
      final DrumPattern imported = PatternCodec.decode(fileContents);

      expect(PatternCodec.encode(imported), fileContents);
      expect(imported.id, isNot(transferable.id));
      expect(imported.measures.last.id, isNot(secondMeasure.id));
      expect(imported.measures.last.timeSignature, TimeSignature.sixEight);
      expect(imported.tempoAtTick(firstMeasure.lengthTicks), 112);
      expect(imported.grid, GridSubdivision.thirtySecondTriplet);
    },
  );

  test('untrusted JSON rejects out of range and malformed values', () {
    final data = jsonDecode(
      PatternCodec.encode(createInitialPattern()),
    ) as Map<String, dynamic>;
    for (final value in [-1, 0, 301]) {
      expect(
        () => PatternCodec.decode(jsonEncode({...data, 'tempo': value})),
        throwsFormatException,
      );
    }
    expect(
      () => PatternCodec.decode(jsonEncode({...data, 'measures': []})),
      throwsFormatException,
    );
    data['measures'][0]['notes'][0]['tick'] = -1;
    expect(() => PatternCodec.decode(jsonEncode(data)), throwsFormatException);
  });

  test(
    'both engraved voices cover every tick and preserve each note duration',
    () {
      final p = createInitialPattern();
      for (final bar in p.measures) {
        for (final voice in DrumVoice.values) {
          final tokens = StaffRhythm.voice(bar, voice);
          var at = 0;
          for (final token in tokens) {
            expect(token.tick, at);
            at += token.duration;
          }
          expect(at, bar.lengthTicks);
          for (final n in bar.notes.where(
            (n) => DrumKit.requireById(n.instrumentId).voice == voice,
          )) {
            expect(
              tokens
                  .where((t) => t.notes.contains(n))
                  .fold(0, (sum, t) => sum + t.duration),
              n.durationTicks,
            );
          }
        }
      }
    },
  );

  test('WAV contains PCM with exact tempo-derived length and deterministic samples', () {
    final p = createInitialPattern();
    final audio = PatternAudio.render(p);
    final bytes = ByteData.sublistView(audio);
    expect(ascii.decode(audio.sublist(0, 4)), 'RIFF');
    expect(bytes.getUint32(24, Endian.little), PatternAudio.sampleRate);
    expect(
      bytes.getUint32(40, Endian.little),
      PatternAudio.sampleForTick(p.totalTicks, p.tempo) * 2,
    );
    expect(audio.sublist(44).any((v) => v != 0), isTrue);
    expect(PatternAudio.render(p), audio);
    expect(PatternAudio.render(p, click: true), isNot(audio));
    expect(PatternAudio.sampleForTick(960, 120), 24000);
  });
}

Uint8List _tinyPcmWav() {
  final Uint8List bytes = Uint8List(48);
  final ByteData data = ByteData.sublistView(bytes);
  void tag(int offset, String value) {
    for (var i = 0; i < 4; i++) {
      bytes[offset + i] = value.codeUnitAt(i);
    }
  }

  tag(0, 'RIFF');
  data.setUint32(4, 40, Endian.little);
  tag(8, 'WAVE');
  tag(12, 'fmt ');
  data.setUint32(16, 16, Endian.little);
  data.setUint16(20, 1, Endian.little);
  data.setUint16(22, 1, Endian.little);
  data.setUint32(24, 48000, Endian.little);
  data.setUint32(28, 96000, Endian.little);
  data.setUint16(32, 2, Endian.little);
  data.setUint16(34, 16, Endian.little);
  tag(36, 'data');
  data.setUint32(40, 4, Endian.little);
  data.setInt16(44, 0, Endian.little);
  data.setInt16(46, 0, Endian.little);
  return bytes;
}
