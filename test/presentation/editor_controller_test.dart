import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/features/editor/domain/entities/grid_subdivision.dart';
import 'package:ostinato/features/editor/domain/entities/instrument.dart';
import 'package:ostinato/features/editor/domain/entities/instrument_mix.dart';
import 'package:ostinato/features/editor/domain/entities/instrument_sample.dart';
import 'package:ostinato/features/editor/domain/entities/measure.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/domain/entities/pattern.dart';
import 'package:ostinato/features/editor/domain/entities/time_signature.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_controller.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_state.dart';

void main() {
  late ProviderContainer container;
  late EditorController controller;

  setUp(() {
    container = ProviderContainer.test();
    controller = container.read(editorControllerProvider.notifier);
  });

  tearDown(() => container.dispose());

  EditorState state() => container.read(editorControllerProvider);

  test('starts with the seeded two-bar groove and no history', () {
    final EditorState initial = state();
    expect(initial.pattern.measureCount, 2);
    expect(initial.pattern.totalNotes, 25);
    expect(initial.selectedMeasureId, 'measure-1');
    expect(initial.selection, isNull);
    expect(initial.canUndo, isFalse);
    expect(initial.canRedo, isFalse);
  });

  test('writes, removes, undoes, and redoes a note', () {
    final int initialNotes = state().pattern.totalNotes;

    controller.addNote(
      measureId: 'measure-1',
      instrument: DrumKit.kick,
      tick: 250,
    );

    EditorState afterAdd = state();
    expect(afterAdd.pattern.totalNotes, initialNotes + 1);
    expect(
      afterAdd.pattern.measureById('measure-1')!.noteAt('kick', 240),
      isNotNull,
    );
    expect(afterAdd.selection, isNotNull);
    expect(afterAdd.canUndo, isTrue);
    expect(afterAdd.canRedo, isFalse);

    final String addedId = afterAdd.selection!.noteId;
    controller.removeNote(measureId: 'measure-1', noteId: addedId);
    expect(state().pattern.totalNotes, initialNotes);
    expect(state().selection, isNull);

    controller.undo();
    afterAdd = state();
    expect(afterAdd.pattern.totalNotes, initialNotes + 1);
    expect(afterAdd.canRedo, isTrue);

    controller.redo();
    expect(state().pattern.totalNotes, initialNotes);
  });

  test(
    'new instrument rows follow staff height regardless of addition order',
    () {
      for (final id in ['low-tom', 'ride', 'high-tom', 'crash', 'mid-tom']) {
        controller.toggleInstrument(id);
      }
      const expected = [
        'crash',
        'hi-hat',
        'ride',
        'high-tom',
        'mid-tom',
        'snare',
        'low-tom',
        'kick',
      ];
      expect(state().visibleInstrumentIds, expected);
      expect(state().pattern.kitInstrumentIds, expected);
      controller.undo();
      expect(state().visibleInstrumentIds, isNot(contains('mid-tom')));
      controller.redo();
      expect(state().visibleInstrumentIds, expected);
    },
  );
  test('adding a row preserves manual ordering and hidden rows return to their saved place', () {
    controller.moveInstrument('kick', 'hi-hat');
    final manual = [...state().visibleInstrumentIds];
    controller.toggleInstrument('ride');
    expect(state().visibleInstrumentIds.where((id) => id != 'ride'), manual);
    controller.moveInstrument('ride', 'kick');
    final saved = [...state().visibleInstrumentIds];
    controller.toggleInstrument('ride');
    controller.toggleInstrument('ride');
    expect(state().visibleInstrumentIds, saved);
    expect(state().pattern.kitInstrumentIds, saved);
  });
  test(
    'a new instrument entered on the score retains staff order on reopen',
    () {
      controller.addScoreNote(
        measureId: 'measure-1',
        instrument: DrumKit.highTom,
        tick: 480,
        durationTicks: 240,
      );
      const expected = ['hi-hat', 'high-tom', 'snare', 'kick'];
      expect(state().visibleInstrumentIds, expected);
      expect(state().pattern.kitInstrumentIds, expected);
      controller.openPattern(state().pattern);
      expect(state().visibleInstrumentIds, expected);
    },
  );
  test('new edits clear the redo stack', () {
    controller.addNote(
      measureId: 'measure-1',
      instrument: DrumKit.kick,
      tick: 240,
    );
    controller.undo();
    expect(state().canRedo, isTrue);

    controller.incrementTempo(1);
    expect(state().canRedo, isFalse);
    expect(state().pattern.tempo, 91);
  });

  test('kit rows are ordered project data and participate in undo/redo', () {
    final List<String> originalKit = state().pattern.kitInstrumentIds;

    controller.moveInstrument('snare', 'kick');
    expect(state().pattern.kitInstrumentIds, state().visibleInstrumentIds);
    expect(state().pattern.kitInstrumentIds.indexOf('kick'), 1);
    expect(state().canUndo, isTrue);

    controller.undo();
    expect(state().pattern.kitInstrumentIds, originalKit);

    controller.toggleInstrument('cowbell');
    expect(state().pattern.kitInstrumentIds, [
      'hi-hat',
      'cowbell',
      'snare',
      'kick',
    ]);
    controller.undo();
    expect(state().pattern.kitInstrumentIds, originalKit);

    controller.toggleInstrument('cowbell');
    controller.deleteInstrument('cowbell');
    expect(state().pattern.kitInstrumentIds, isNot(contains('cowbell')));
    controller.undo();
    expect(state().pattern.kitInstrumentIds, contains('cowbell'));
  });

  test(
    'deleting an instrument removes its mix and sample and undo restores them',
    () {
      final InstrumentSample sample = InstrumentSample(
        name: 'Kick.wav',
        wavBase64: 'UklGRg==',
      );
      controller.setInstrumentMix(
        'kick',
        const InstrumentMixSettings(gain: .7, accentGain: 1.2),
      );
      controller.setInstrumentSample('kick', sample);
      expect(state().pattern.instrumentMix, contains('kick'));
      expect(state().pattern.instrumentSamples['kick'], sample);

      controller.deleteInstrument('kick');
      expect(state().pattern.instrumentMix, isNot(contains('kick')));
      expect(state().pattern.instrumentSamples, isNot(contains('kick')));
      expect(
        state().pattern.measures.every(
          (measure) =>
              measure.notes.every((note) => note.instrumentId != 'kick'),
        ),
        isTrue,
      );

      controller.undo();
      expect(state().pattern.instrumentMix['kick']?.gain, .7);
      expect(state().pattern.instrumentSamples['kick'], sample);
      expect(
        state().pattern.measures.any(
          (measure) => measure.notes.any((note) => note.instrumentId == 'kick'),
        ),
        isTrue,
      );
    },
  );

  test(
    'measure sections are undoable and flow to appended or duplicate bars',
    () {
      controller.setMeasureSection('measure-1', 'Verse');
      expect(state().pattern.measures.first.sectionName, 'Verse');
      controller.addMeasureAfter('measure-1');
      expect(state().selectedMeasure.sectionName, 'Verse');

      controller.duplicateMeasure();
      expect(state().selectedMeasure.sectionName, 'Verse');
      controller.undo();
      expect(state().pattern.measures[1].sectionName, 'Verse');
      controller.undo();
      expect(state().pattern.measureCount, 2);
      controller.undo();
      expect(state().pattern.measures.first.sectionName, isNull);
    },
  );

  test('measure teacher notes are undoable and normalized', () {
    controller.setMeasureTeacherNote(
      'measure-1',
      '  Emphasize the backbeat.  ',
    );
    expect(
      state().pattern.measures.first.teacherNote,
      'Emphasize the backbeat.',
    );
    controller.undo();
    expect(state().pattern.measures.first.teacherNote, isNull);
    controller.redo();
    expect(
      state().pattern.measures.first.teacherNote,
      'Emphasize the backbeat.',
    );

    controller.setMeasureTeacherNote('measure-1', '   ');
    expect(state().pattern.measures.first.teacherNote, isNull);
  });

  test('context duplication targets the requested measure, not selection', () {
    final String originalSelection = state().selectedMeasureId;
    final source = state().pattern.measureById('measure-2')!;
    controller.duplicateMeasure('measure-2');

    expect(state().pattern.measureCount, 3);
    final copy = state().pattern.measures[2];
    expect(copy.timeSignature, source.timeSignature);
    expect(copy.sectionName, source.sectionName);
    expect(copy.notes, hasLength(source.notes.length));
    for (var index = 0; index < source.notes.length; index++) {
      final originalNote = source.notes[index];
      final copiedNote = copy.notes[index];
      expect(copiedNote.id, isNot(originalNote.id));
      expect(copiedNote.instrumentId, originalNote.instrumentId);
      expect(copiedNote.tick, originalNote.tick);
      expect(copiedNote.durationTicks, originalNote.durationTicks);
      expect(copiedNote.articulation, originalNote.articulation);
      expect(copiedNote.technique, originalNote.technique);
      expect(copiedNote.velocity, originalNote.velocity);
      expect(copiedNote.beamDirective, originalNote.beamDirective);
    }
    expect(state().selectedMeasureId, state().pattern.measures[2].id);
    expect(state().selectedMeasureId, isNot(originalSelection));

    controller.undo();
    expect(state().pattern.measureCount, 2);
    expect(state().selectedMeasureId, originalSelection);
    controller.redo();
    expect(state().pattern.measureCount, 3);
  });

  test('duplicate section copies the full contiguous passage with new IDs', () {
    controller.setMeasureSection('measure-1', 'Verse');
    controller.setMeasureSection('measure-2', 'Verse');
    controller.duplicateSection('measure-1');
    final measures = state().pattern.measures;
    expect(measures, hasLength(4));
    expect(measures.map((measure) => measure.sectionName), [
      'Verse',
      'Verse',
      'Verse Copy',
      'Verse Copy',
    ]);
    expect(
      measures[0].notes
          .map((note) => note.id)
          .toSet()
          .intersection(measures[2].notes.map((note) => note.id).toSet()),
      isEmpty,
    );
    controller.undo();
    expect(state().pattern.measureCount, 2);
    controller.redo();
    expect(state().pattern.measureCount, 4);
  });

  test('undo and redo retain a multi-note selection for beam edits', () {
    final DrumNote first = state().pattern
        .measureById('measure-1')!
        .noteAt('hi-hat', 0)!;
    final DrumNote second = state().pattern
        .measureById('measure-1')!
        .noteAt('hi-hat', 480)!;
    final Set<NoteSelection> selection = <NoteSelection>{
      NoteSelection(measureId: 'measure-1', noteId: first.id),
      NoteSelection(measureId: 'measure-1', noteId: second.id),
    };

    controller.selectNotes(
      selection,
      origin: SelectionOrigin.objects,
      range: null,
    );
    controller.setBeamDirective(BeamDirective.connect);
    expect(
      state().pattern
          .measureById('measure-1')!
          .noteById(first.id)!
          .beamDirective,
      BeamDirective.connect,
    );

    controller.undo();
    expect(state().selectedNotes, selection);
    expect(
      state().pattern
          .measureById('measure-1')!
          .noteById(first.id)!
          .beamDirective,
      BeamDirective.automatic,
    );

    controller.redo();
    expect(state().selectedNotes, selection);
    expect(
      state().pattern
          .measureById('measure-1')!
          .noteById(first.id)!
          .beamDirective,
      BeamDirective.connect,
    );
  });

  test('articulation updates velocity and preserves unsupported choices', () {
    final DrumNote snare = state().pattern
        .measureById('measure-1')!
        .noteAt('snare', 960)!;
    controller.selectNote(measureId: 'measure-1', noteId: snare.id);
    controller.setArticulation(NoteArticulation.ghost);

    expect(state().selectedNote!.articulation, NoteArticulation.ghost);
    expect(
      state().selectedNote!.velocity,
      NoteArticulation.ghost.defaultVelocity,
    );

    final DrumNote snareHit = state().pattern
        .measureById('measure-1')!
        .noteAt('snare', 960)!;
    controller.selectNote(measureId: 'measure-1', noteId: snareHit.id);
    final NoteArticulation previousArticulation =
        state().selectedNote!.articulation;
    final int previousVelocity = state().selectedNote!.velocity;
    controller.setArticulation(NoteArticulation.open);
    expect(state().selectedNote!.articulation, previousArticulation);
    expect(state().selectedNote!.velocity, previousVelocity);
  });

  test(
    'playing techniques apply to selection, reset and undo independently',
    () {
      final DrumNote snare = state().pattern
          .measureById('measure-1')!
          .noteAt('snare', 960)!;
      controller.selectNote(measureId: 'measure-1', noteId: snare.id);
      final int velocity = snare.velocity;

      controller.setTechnique(DrumTechnique.sideStick);
      expect(state().selectedNote!.technique, DrumTechnique.sideStick);
      expect(state().selectedNote!.velocity, velocity);

      controller.setTechnique(DrumTechnique.standard);
      expect(state().selectedNote!.technique, DrumTechnique.standard);
      controller.undo();
      expect(state().selectedNote!.technique, DrumTechnique.sideStick);
    },
  );

  test('R/L sticking applies to a multi-note selection and is undoable', () {
    final DrumNote kick = state().pattern
        .measureById('measure-1')!
        .noteAt('kick', 0)!;
    final DrumNote hat = state().pattern
        .measureById('measure-1')!
        .noteAt('hi-hat', 0)!;
    controller.selectNote(measureId: 'measure-1', noteId: kick.id);
    controller.toggleNoteSelection(measureId: 'measure-1', noteId: hat.id);

    controller.setSticking(StickingHand.left);
    expect(
      state().pattern.measures.first.notes
          .where((DrumNote note) => <String>{kick.id, hat.id}.contains(note.id))
          .map((DrumNote note) => note.sticking),
      everyElement(StickingHand.left),
    );

    controller.undo();
    expect(state().pattern.measures.first.noteById(kick.id)!.sticking, isNull);
    expect(state().pattern.measures.first.noteById(hat.id)!.sticking, isNull);
  });

  test('adding flam preserves selected hits as separate principal notes', () {
    controller.selectNote(measureId: 'measure-1', noteId: 'note-hh-1-1');
    controller.toggleNoteSelection(
      measureId: 'measure-1',
      noteId: 'note-snare-1-1',
    );

    controller.createGraceFromSelection(GraceGroupKind.flam);

    final Measure measure = state().pattern.measures.first;
    final DrumNote hat = measure.noteById('note-hh-1-1')!;
    final DrumNote snare = measure.noteById('note-snare-1-1')!;
    expect(hat.graceGroup?.kind, GraceGroupKind.flam);
    expect(snare.graceGroup?.kind, GraceGroupKind.flam);
    expect(hat.graceGroup!.hits.single.instrumentId, 'hi-hat');
    expect(snare.graceGroup!.hits.single.instrumentId, 'snare');
    expect(hat.graceGroup!.hits.single.delayTicksBefore, 60);

    controller.undo();
    expect(state().pattern.measures.first.noteById('note-hh-1-1'), isNotNull);
    expect(
      state().pattern.measures.first.noteById('note-snare-1-1')!.graceGroup,
      isNull,
    );
    expect(
      state().pattern.measures.first.noteById('note-hh-1-1')!.graceGroup,
      isNull,
    );
  });

  test('meter changes are undoable and drop notes outside the new bar', () {
    controller.selectMeasure('measure-2');
    expect(
      controller.notesOutsideSelectedMeasure(TimeSignature.twoFour),
      greaterThan(0),
    );

    controller.setSelectedTimeSignature(TimeSignature.twoFour);

    expect(state().selectedMeasure.lengthTicks, 1920);
    expect(
      state().selectedMeasure.notes.every((note) => note.endTick <= 1920),
      isTrue,
    );

    controller.undo();
    expect(state().selectedMeasure.lengthTicks, 3840);
  });

  test('Add measure appends and selects a new bar', () {
    controller.addMeasure();
    expect(state().pattern.measureCount, 3);
    expect(state().selectedMeasureIndex, 2);
    expect(state().canUndo, isTrue);

    controller.undo();
    expect(state().pattern.measureCount, 2);
    expect(state().selectedMeasureIndex, 0);
  });

  test(
    'Add measure after inserts next to the target bar and keeps its meter',
    () {
      final first = state().pattern.measures.first;
      final second = state().pattern.measures[1];

      controller.addMeasureAfter(first.id);

      final measures = state().pattern.measures;
      expect(measures.length, 3);
      expect(measures[0].id, first.id);
      expect(measures[2].id, second.id);
      expect(measures[1].notes, isEmpty);
      expect(measures[1].timeSignature, first.timeSignature);
      expect(state().selectedMeasureId, measures[1].id);

      controller.undo();
      expect(state().pattern.measures.map((m) => m.id), <String>[
        first.id,
        second.id,
      ]);
    },
  );

  test('Add measure after unknown bar is ignored', () {
    final before = state().pattern;
    controller.addMeasureAfter('missing-measure');
    expect(state().pattern, same(before));
    expect(state().canUndo, isFalse);
  });

  test('Sheet measure range selection deletes as one undoable edit', () {
    controller.addMeasure();
    controller.addMeasure();
    final List<String> measureIds = state().pattern.measures
        .map((Measure measure) => measure.id)
        .toList();
    controller.selectMeasures(measureIds[1]);
    controller.selectMeasures(measureIds[3], extend: true);
    expect(state().selectedMeasureIds, <String>{
      measureIds[1],
      measureIds[2],
      measureIds[3],
    });

    controller.deleteSelectedMeasures();
    expect(state().pattern.measures.map((Measure item) => item.id), <String>[
      measureIds.first,
    ]);
    controller.undo();
    expect(state().pattern.measureCount, 4);
    expect(state().pattern.totalNotes, 25);
  });

  test('moving Sheet sections preserves measure data and local tempo', () {
    controller.setMeasureSection('measure-1', 'Intro');
    controller.setMeasureSection('measure-2', 'Verse');
    controller.createSectionAfter(
      afterMeasureId: 'measure-2',
      name: 'Chorus',
      measureCount: 1,
      timeSignature: TimeSignature.fourFour,
    );
    controller.setTempoForMeasure('measure-2', 100);

    final String originalNoteId = state().pattern
        .measureById('measure-2')!
        .notes
        .first
        .id;
    final String chorusId = state().pattern.sections.last.firstMeasureId;
    controller.moveSection('measure-2', 0);

    expect(state().pattern.measures.map((Measure item) => item.id), <String>[
      'measure-2',
      'measure-1',
      chorusId,
    ]);
    expect(
      state().pattern.measureById('measure-2')!.notes.first.id,
      originalNoteId,
    );
    expect(state().pattern.tempoAtTick(0), 100);
    expect(state().pattern.tempoAtTick(3840), 90);
    expect(state().pattern.sections.map((section) => section.name), <String>[
      'Verse',
      'Intro',
      'Chorus',
    ]);

    controller.undo();
    expect(state().pattern.measures.first.id, 'measure-1');
    expect(state().pattern.tempoAtTick(3840), 100);
  });

  test('grid and zoom are view state and clamp at their limits', () {
    controller.setGrid(GridSubdivision.eighthTriplet);
    expect(state().grid, GridSubdivision.eighthTriplet);
    expect(state().canUndo, isFalse);

    controller.setZoomPercent(500);
    expect(state().zoomPercent, 160);
    controller.setZoomPercent(0);
    expect(state().zoomPercent, 65);
  });

  test(
    'structure apply preserves variation data and tempo across insert and move',
    () {
      controller.createVariation();
      controller.setMeasureTeacherNote('measure-2', 'Keep this');
      controller.setTempoForMeasure('measure-2', 110);
      final before = state().pattern;
      final first = before.measures.first;
      final second = before.measures.last;
      final inserted = Measure(
        id: 'draft-intro',
        sectionName: 'Intro',
        timeSignature: TimeSignature.threeFour,
      );
      final accepted = controller.applyStructure(before, [
        inserted,
        second.copyWith(sectionName: 'Verse'),
        first,
      ], selectedMeasureId: inserted.id);
      expect(accepted, isTrue);
      final applied = state().pattern;
      expect(applied.tempoAtTick(0), before.tempo);
      expect(applied.tempoAtTick(inserted.lengthTicks), 110);
      expect(
        applied.tempoAtTick(inserted.lengthTicks + second.lengthTicks),
        before.tempo,
      );
      expect(applied.measures[1].teacherNote, 'Keep this');
      expect(applied.measures[1].notes, second.notes);
      expect(
        applied.variations.map((v) => v.notesFor(second)),
        before.variations.map((v) => v.notesFor(second)),
      );
      expect(
        applied.variations.every((v) => v.notesFor(inserted).isEmpty),
        isTrue,
      );
      expect(
        controller.applyStructure(
          before,
          before.measures,
          selectedMeasureId: first.id,
        ),
        isFalse,
      );
      controller.undo();
      expect(state().pattern.measures, before.measures);
    },
  );

  test('duplicating a section copies variations and local tempos', () {
    controller.setMeasureSection('measure-1', 'Verse');
    // Naming the initial untitled section names both bars; delimit the source.
    controller.setMeasureSection('measure-2', 'Outro');
    controller.setTempoForMeasure('measure-1', 100);
    controller.setTempoForMeasure('measure-2', 80);
    controller.createVariation();
    final DrumNote original = state().pattern.measures.first.notes.first;
    final String variationId = state().pattern.activeVariationId!;

    controller.duplicateSection('measure-1');

    final applied = state().pattern;
    expect(applied.measureCount, 3);
    final Measure copy = applied.measures[1];
    expect(copy.sectionName, 'Verse Copy');
    expect(copy.notes.map((note) => note.instrumentId), <String>[
      for (final DrumNote note in applied.measures.first.notes)
        note.instrumentId,
    ]);
    expect(copy.notes.first.id, isNot(original.id));
    final variation = applied.variations.firstWhere(
      (item) => item.id == variationId,
    );
    expect(variation.notesByMeasureId.length, 3);
    expect(
      variation.notesFor(copy).first.id,
      isNot(variation.notesFor(applied.measures.first).first.id),
    );
    expect(applied.activeVariationId, variationId);
    expect(applied.tempoAtTick(0), 100);
    expect(applied.tempoAtTick(copy.lengthTicks), 100);
    expect(applied.tempoAtTick(copy.lengthTicks * 2), 80);

    controller.undo();
    expect(state().pattern.measureCount, 2);
    expect(state().pattern.activeVariationId, variationId);
  });

  test('deleting a section removes it from variations and is one undo', () {
    controller.setMeasureSection('measure-1', 'Intro');
    controller.setMeasureSection('measure-2', 'Verse');
    controller.createVariation();
    final DrumPattern before = state().pattern;

    controller.deleteSection('measure-1');

    expect(state().pattern.measureCount, 1);
    expect(state().pattern.measures.single.id, 'measure-2');
    expect(
      state().pattern.variations.every(
        (variation) =>
            variation.notesByMeasureId.length == 1 &&
            variation.notesByMeasureId.containsKey('measure-2'),
      ),
      isTrue,
    );
    controller.undo();
    expect(state().pattern.measures, before.measures);
    expect(state().pattern.variations, before.variations);
  });

  test('section from a selection covers the intersecting whole measures', () {
    controller.createSectionFromRange(
      'Bridge',
      const TimelineRangeSelection(startTick: 3500, endTick: 4100),
    );

    expect(state().pattern.measures.map((measure) => measure.sectionName), [
      'Bridge',
      'Bridge',
    ]);
    expect(state().pattern.sections, hasLength(1));
    controller.undo();
    expect(
      state().pattern.measures.every((measure) => measure.sectionName == null),
      isTrue,
    );
  });

  test('selecting an existing cell selects rather than duplicates', () {
    final int initialNotes = state().pattern.totalNotes;
    controller.addNote(
      measureId: 'measure-1',
      instrument: DrumKit.snare,
      tick: 960,
    );
    expect(state().pattern.totalNotes, initialNotes);
    expect(state().selectedNote?.instrumentId, 'snare');
  });

  test('left and right arrow movement follows the selected grid step', () {
    final DrumNote kick = state().pattern
        .measureById('measure-1')!
        .noteAt('kick', 0)!;
    controller.selectNote(measureId: 'measure-1', noteId: kick.id);
    controller.setGrid(GridSubdivision.eighth);

    controller.moveSelectedNote(1);

    expect(state().selectedNote?.tick, 480);
  });

  test('arrow row movement can target an instrument not yet in the kit', () {
    final DrumNote hiHat = state().pattern
        .measureById('measure-1')!
        .noteAt('hi-hat', 0)!;
    controller.selectNote(measureId: 'measure-1', noteId: hiHat.id);

    controller.moveSelectedNoteRow(1);
    expect(state().selectedNote?.instrumentId, 'closed-hi-hat');
    final int kitSizeAfterFirstMove = state().visibleInstrumentIds.length;

    controller.moveSelectedNoteRow(1);
    expect(state().selectedNote?.instrumentId, 'open-hi-hat');
    expect(state().visibleInstrumentIds, isNot(contains('closed-hi-hat')));
    expect(state().visibleInstrumentIds.length, kitSizeAfterFirstMove);

    controller.moveSelectedNoteRow(1);
    expect(state().selectedNote?.instrumentId, 'cowbell');
    expect(state().visibleInstrumentIds, isNot(contains('open-hi-hat')));
    expect(state().visibleInstrumentIds.length, kitSizeAfterFirstMove);

    controller.undo();
    expect(state().selectedNote?.instrumentId, 'open-hi-hat');
    expect(state().visibleInstrumentIds, contains('open-hi-hat'));
    expect(state().visibleInstrumentIds, isNot(contains('cowbell')));
  });

  test(
    'step-sequencer row movement only moves to the adjacent visible row',
    () {
      final DrumNote hiHat = state().pattern
          .measureById('measure-1')!
          .noteAt('hi-hat', 480)!;
      final List<String> rowsBefore = state().visibleInstrumentIds;
      controller.selectNote(measureId: 'measure-1', noteId: hiHat.id);

      controller.moveSelectedNoteGridRow(1);
      expect(state().selectedNote?.instrumentId, 'snare');
      expect(state().selectedNote?.tick, 480);
      expect(state().visibleInstrumentIds, rowsBefore);

      controller.moveSelectedNoteGridRow(1);
      expect(state().selectedNote?.instrumentId, 'kick');
      expect(state().selectedNote?.tick, 480);
      expect(state().visibleInstrumentIds, rowsBefore);
    },
  );
}
