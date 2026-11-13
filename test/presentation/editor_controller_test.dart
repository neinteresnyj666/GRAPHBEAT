import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/features/editor/domain/entities/grid_subdivision.dart';
import 'package:ostinato/features/editor/domain/entities/instrument.dart';
import 'package:ostinato/features/editor/domain/entities/instrument_mix.dart';
import 'package:ostinato/features/editor/domain/entities/instrument_sample.dart';
import 'package:ostinato/features/editor/domain/entities/measure.dart';
import 'package:ostinato/features/editor/domain/entities/musical_position.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/domain/entities/time_signature.dart';
import 'package:ostinato/features/editor/domain/entities/tuplet_group.dart';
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

  test('creates an exact tuplet from selected notes with atomic undo/redo', () {
    final Set<NoteSelection> selection = <NoteSelection>{
      const NoteSelection(measureId: 'measure-1', noteId: 'note-hh-1-0'),
      const NoteSelection(measureId: 'measure-1', noteId: 'note-hh-1-1'),
    };
    controller.selectNotes(
      selection,
      origin: SelectionOrigin.objects,
      range: null,
    );
    expect(state().selectedNotes, selection);
    expect(
      state().pattern
          .measureById('measure-1')!
          .notes
          .where(
            (DrumNote note) =>
                selection.any((NoteSelection ref) => ref.noteId == note.id),
          )
          .length,
      2,
    );

    expect(
      controller.createTupletFromSelection(
        actualCount: 3,
        normalCount: 1,
        normalUnitTicks: 960,
      ),
      isTrue,
    );
    final Measure edited = state().pattern.measureById('measure-1')!;
    final TupletGroup group = edited.tuplets.single;
    expect(group.actualCount, 3);
    expect(group.normalCount, 1);
    expect(
      group.memberNoteIds,
      containsAll(<String>['note-hh-1-0', 'note-hh-1-1']),
    );
    expect(
      edited.noteById('note-hh-1-1')!.musicalPosition.toString(),
      '640 ticks',
    );
    expect(
      edited.noteById('note-hh-1-1')!.musicalDuration.toString(),
      '320 ticks',
    );
    expect(state().selectedNotes, selection);

    controller.undo();
    final Measure undone = state().pattern.measureById('measure-1')!;
    expect(undone.tuplets, isEmpty);
    expect(
      undone.noteById('note-hh-1-1')!.musicalPosition.toString(),
      '480 ticks',
    );

    controller.redo();
    expect(state().pattern.measureById('measure-1')!.tuplets, hasLength(1));
  });

  test('dragging a tuplet member moves the complete group atomically', () {
    const String measureId = 'measure-1';
    const String firstId = 'note-kick-1-1';
    controller.addNote(
      measureId: measureId,
      instrument: DrumKit.kick,
      tick: 480,
    );
    final String secondId = state().selection!.noteId;
    controller.selectNotes(
      <NoteSelection>{
        NoteSelection(measureId: measureId, noteId: firstId),
        NoteSelection(measureId: measureId, noteId: secondId),
      },
      origin: SelectionOrigin.objects,
      range: null,
    );
    expect(
      controller.createTupletFromSelection(
        actualCount: 3,
        normalCount: 2,
        normalUnitTicks: 480,
      ),
      isTrue,
    );
    final TupletGroup before = state().pattern
        .measureById(measureId)!
        .tuplets
        .single;
    expect(before.start, MusicalPosition.fromTicks(0));
    controller.beginNoteMoveGesture();
    controller.moveNote(
      noteId: firstId,
      destinationMeasureId: measureId,
      instrumentId: 'kick',
      tick: 240,
    );
    controller.endNoteMoveGesture();
    final Measure movedMeasure = state().pattern.measureById(measureId)!;
    expect(movedMeasure.tuplets.single.start, MusicalPosition.fromTicks(240));
    expect(
      movedMeasure.noteById(firstId)!.musicalPosition,
      MusicalPosition.fromTicks(240),
    );
    expect(
      movedMeasure.noteById(secondId)!.musicalPosition,
      MusicalPosition.fromTicks(880),
    );

    controller.undo();
    final Measure restored = state().pattern.measureById(measureId)!;
    expect(restored.tuplets.single.start, MusicalPosition.fromTicks(0));
    expect(
      restored.noteById(firstId)!.musicalPosition,
      MusicalPosition.fromTicks(0),
    );
    expect(
      restored.noteById(secondId)!.musicalPosition,
      MusicalPosition.fromTicks(640),
    );

    controller.beginNoteMoveGesture();
    controller.moveNote(
      noteId: firstId,
      destinationMeasureId: measureId,
      instrumentId: 'kick',
      tick: 3600,
    );
    controller.endNoteMoveGesture();
    expect(
      state().pattern.measureById(measureId)!.tuplets.single.start,
      MusicalPosition.fromTicks(0),
    );
  });

  test('dragging a fractional tuplet anchor preserves exact group timing', () {
    const String measureId = 'measure-1';
    const String firstId = 'note-kick-1-1';
    controller.addNote(
      measureId: measureId,
      instrument: DrumKit.kick,
      tick: 480,
    );
    final String secondId = state().selection!.noteId;
    controller.selectNotes(
      <NoteSelection>{
        NoteSelection(measureId: measureId, noteId: firstId),
        NoteSelection(measureId: measureId, noteId: secondId),
      },
      origin: SelectionOrigin.objects,
      range: null,
    );
    expect(
      controller.createTupletFromSelection(
        actualCount: 7,
        normalCount: 4,
        normalUnitTicks: 480,
      ),
      isTrue,
    );
    final Measure before = state().pattern.measureById(measureId)!;
    final MusicalPosition fractionalAnchor = before
        .noteById(secondId)!
        .musicalPosition;
    expect(fractionalAnchor.isWholeTick, isFalse);

    controller.beginNoteMoveGesture();
    controller.moveNote(
      noteId: secondId,
      destinationMeasureId: measureId,
      instrumentId: 'kick',
      tick: 960,
    );
    controller.endNoteMoveGesture();

    final Measure moved = state().pattern.measureById(measureId)!;
    final MusicalPosition expectedStart = MusicalPosition(2880, 7);
    expect(moved.tuplets.single.start, expectedStart);
    expect(moved.noteById(firstId)!.musicalPosition, expectedStart);
    expect(
      moved.noteById(secondId)!.musicalPosition,
      MusicalPosition.fromTicks(960),
    );
    controller.undo();
    final Measure restored = state().pattern.measureById(measureId)!;
    expect(restored.tuplets.single.start, MusicalPosition.fromTicks(0));
    expect(restored.noteById(secondId)!.musicalPosition, fractionalAnchor);
  });

  test('copy and paste retains exact timing and complete tuplet metadata', () {
    const String sourceMeasureId = 'measure-1';
    const String firstId = 'note-kick-1-1';
    controller.addNote(
      measureId: sourceMeasureId,
      instrument: DrumKit.kick,
      tick: 480,
    );
    final String secondId = state().selection!.noteId;
    controller.selectNotes(
      <NoteSelection>{
        NoteSelection(measureId: sourceMeasureId, noteId: firstId),
        NoteSelection(measureId: sourceMeasureId, noteId: secondId),
      },
      origin: SelectionOrigin.objects,
      range: null,
    );
    expect(
      controller.createTupletFromSelection(
        actualCount: 7,
        normalCount: 4,
        normalUnitTicks: 480,
        preserveDurations: true,
        beamPolicy: TupletBeamPolicy.separate,
      ),
      isTrue,
    );
    final Measure source = state().pattern.measureById(sourceMeasureId)!;
    final List<DrumNote> sourceMembers = <DrumNote>[
      source.noteById(firstId)!,
      source.noteById(secondId)!,
    ];
    final MusicalPosition expectedFractionalPosition = source
        .noteById(secondId)!
        .musicalPosition;
    controller.selectNotes(
      <NoteSelection>{
        NoteSelection(measureId: sourceMeasureId, noteId: firstId),
      },
      origin: SelectionOrigin.objects,
      range: null,
    );
    expect(controller.copySelectedNotes(), isTrue);

    controller.addMeasure();
    final String destinationMeasureId = state().selectedMeasureId;
    controller.setGridInsertionCursor(measureId: destinationMeasureId, tick: 0);
    expect(controller.pasteNotes(), isTrue);

    final Measure pasted = state().pattern.measureById(destinationMeasureId)!;
    expect(pasted.notes, hasLength(2));
    expect(pasted.tuplets, hasLength(1));
    expect(pasted.tuplets.single.actualCount, 7);
    expect(pasted.tuplets.single.beamPolicy, TupletBeamPolicy.separate);
    expect(
      pasted.tuplets.single.durationPolicy,
      TupletDurationPolicy.preserveMemberValues,
    );
    final DrumNote pastedFractional = pasted.notes.singleWhere(
      (DrumNote note) => !note.musicalPosition.isWholeTick,
    );
    expect(pastedFractional.musicalPosition, expectedFractionalPosition);
    expect(
      pastedFractional.musicalDuration,
      sourceMembers.last.musicalDuration,
    );
    expect(
      pasted.tuplets.single.memberNoteIds.toSet(),
      pasted.notes.map((DrumNote note) => note.id).toSet(),
    );

    controller.selectNotes(
      <NoteSelection>{
        NoteSelection(measureId: sourceMeasureId, noteId: firstId),
      },
      origin: SelectionOrigin.objects,
      range: null,
    );
    expect(controller.cutSelectedNotes(), isTrue);
    final Measure cutSource = state().pattern.measureById(sourceMeasureId)!;
    expect(cutSource.tuplets, isEmpty);
    expect(cutSource.noteById(firstId), isNull);
    expect(cutSource.noteById(secondId), isNull);
    controller.undo();
    expect(state().pattern.measureById(sourceMeasureId)!.tuplets, hasLength(1));
  });

  test('preserves mixed note lengths inside a tuplet when requested', () {
    controller.addScoreNote(
      measureId: 'measure-1',
      instrument: DrumKit.kick,
      tick: 480,
      durationTicks: 240,
    );
    final String sixteenthKickId = state().selection!.noteId;
    final Set<NoteSelection> selection = <NoteSelection>{
      const NoteSelection(measureId: 'measure-1', noteId: 'note-hh-1-0'),
      const NoteSelection(measureId: 'measure-1', noteId: 'note-hh-1-1'),
      NoteSelection(measureId: 'measure-1', noteId: sixteenthKickId),
    };
    controller.selectNotes(
      selection,
      origin: SelectionOrigin.objects,
      range: null,
    );
    expect(
      controller.createTupletFromSelection(
        actualCount: 3,
        normalCount: 4,
        normalUnitTicks: 480,
        preserveDurations: true,
      ),
      isTrue,
    );

    Measure measure = state().pattern.measureById('measure-1')!;
    expect(measure.tuplets.single.duration.toString(), '1920 ticks');
    expect(
      measure.noteById('note-hh-1-0')!.musicalDuration.toString(),
      '480 ticks',
    );
    expect(
      measure.noteById('note-hh-1-1')!.musicalDuration.toString(),
      '480 ticks',
    );
    expect(
      measure.noteById(sixteenthKickId)!.musicalDuration.toString(),
      '240 ticks',
    );
    expect(
      measure.tuplets.single.durationPolicy,
      TupletDurationPolicy.preserveMemberValues,
    );

    expect(
      controller.updateTupletGroupForSelection(
        actualCount: 5,
        normalCount: 4,
        normalUnitTicks: 480,
        preserveDurations: true,
        beamPolicy: TupletBeamPolicy.separate,
      ),
      isTrue,
    );
    measure = state().pattern.measureById('measure-1')!;
    expect(measure.tuplets.single.actualCount, 5);
    expect(measure.tuplets.single.beamPolicy, TupletBeamPolicy.separate);
    expect(
      measure.noteById('note-hh-1-0')!.musicalDuration.toString(),
      '480 ticks',
    );
    expect(
      measure.noteById('note-hh-1-1')!.musicalDuration.toString(),
      '480 ticks',
    );
    expect(
      measure.noteById(sixteenthKickId)!.musicalDuration.toString(),
      '240 ticks',
    );
  });

  test(
    'refuses cross-measure tuplet selection without changing the pattern',
    () {
      final Set<NoteSelection> selection = <NoteSelection>{
        const NoteSelection(measureId: 'measure-1', noteId: 'note-hh-1-0'),
        const NoteSelection(measureId: 'measure-2', noteId: 'note-hh-2-0'),
      };
      controller.selectNotes(
        selection,
        origin: SelectionOrigin.objects,
        range: null,
      );
      final Object before = state().pattern;

      expect(
        controller.createTupletFromSelection(
          actualCount: 3,
          normalCount: 2,
          normalUnitTicks: 480,
        ),
        isFalse,
      );
      expect(state().pattern, same(before));
      expect(state().canUndo, isFalse);
    },
  );

  test('edits and ungroups tuplets without losing note events', () {
    final Set<NoteSelection> selection = <NoteSelection>{
      const NoteSelection(measureId: 'measure-1', noteId: 'note-hh-1-0'),
      const NoteSelection(measureId: 'measure-1', noteId: 'note-hh-1-1'),
    };
    controller.selectNotes(
      selection,
      origin: SelectionOrigin.objects,
      range: null,
    );
    expect(
      controller.createTupletFromSelection(
        actualCount: 3,
        normalCount: 1,
        normalUnitTicks: 960,
      ),
      isTrue,
    );

    expect(
      controller.updateTupletGroupForSelection(
        actualCount: 5,
        normalCount: 1,
        normalUnitTicks: 960,
      ),
      isTrue,
    );
    final Measure edited = state().pattern.measureById('measure-1')!;
    expect(edited.tuplets.single.actualCount, 5);
    expect(
      edited.noteById('note-hh-1-1')!.musicalPosition.toString(),
      '576 ticks',
    );
    expect(
      edited.noteById('note-hh-1-1')!.musicalDuration.toString(),
      '192 ticks',
    );

    expect(controller.removeTupletGroupForSelection(), isTrue);
    final Measure ungrouped = state().pattern.measureById('measure-1')!;
    expect(ungrouped.tuplets, isEmpty);
    expect(ungrouped.notes, hasLength(edited.notes.length));
    expect(
      ungrouped.noteById('note-hh-1-1')!.musicalPosition,
      edited.noteById('note-hh-1-1')!.musicalPosition,
    );
    controller.undo();
    expect(state().pattern.measureById('measure-1')!.tuplets, hasLength(1));
  });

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
    expect(state().pattern.kitInstrumentIds.last, 'cowbell');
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

  test('selected hits can become cross-instrument grace notes', () {
    controller.selectNote(measureId: 'measure-1', noteId: 'note-hh-1-1');
    controller.toggleNoteSelection(
      measureId: 'measure-1',
      noteId: 'note-snare-1-1',
    );

    controller.createGraceFromSelection(GraceGroupKind.flam);

    final Measure measure = state().pattern.measures.first;
    expect(measure.noteById('note-hh-1-1'), isNull);
    final DrumNote principal = measure.noteById('note-snare-1-1')!;
    expect(principal.graceGroup?.kind, GraceGroupKind.flam);
    expect(principal.graceGroup?.hits, hasLength(1));
    expect(principal.graceGroup!.hits.single.instrumentId, 'hi-hat');
    expect(principal.graceGroup!.hits.single.delayTicksBefore, 480);

    controller.undo();
    expect(state().pattern.measures.first.noteById('note-hh-1-1'), isNotNull);
    expect(
      state().pattern.measures.first.noteById('note-snare-1-1')!.graceGroup,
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

  test('grid and zoom are view state and clamp at their limits', () {
    controller.setGrid(GridSubdivision.eighthTriplet);
    expect(state().grid, GridSubdivision.eighthTriplet);
    expect(state().canUndo, isFalse);

    controller.setZoomPercent(500);
    expect(state().zoomPercent, 160);
    controller.setZoomPercent(0);
    expect(state().zoomPercent, 65);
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
