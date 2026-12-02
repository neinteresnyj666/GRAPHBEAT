import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/features/editor/data/initial_pattern.dart';
import 'package:ostinato/features/editor/domain/entities/instrument.dart';
import 'package:ostinato/features/editor/domain/entities/measure.dart';
import 'package:ostinato/features/editor/domain/entities/musical_position.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/domain/entities/pattern.dart';
import 'package:ostinato/features/editor/domain/entities/time_signature.dart';
import 'package:ostinato/features/editor/domain/services/staff_rhythm.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_controller.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_state.dart';

DrumPattern _keyboardPattern() {
  final DrumPattern seed = createInitialPattern();
  return seed.copyWith(
    kitInstrumentIds: const <String>['kick', 'snare'],
    measures: <Measure>[
      Measure(
        id: 'keyboard-measure',
        timeSignature: const TimeSignature(4, 4),
        notes: const <DrumNote>[
          DrumNote(
            id: 'kick-a',
            instrumentId: 'kick',
            tick: 0,
            durationTicks: 240,
            durationIsExplicit: true,
            stemDirection: StemDirection.up,
            sticking: StickingHand.right,
          ),
          DrumNote(
            id: 'kick-b',
            instrumentId: 'kick',
            tick: 960,
            durationTicks: 120,
          ),
          DrumNote(
            id: 'snare-a',
            instrumentId: 'snare',
            tick: 480,
            durationTicks: 240,
          ),
        ],
      ),
    ],
  );
}

void main() {
  late ProviderContainer container;
  late EditorController controller;

  setUp(() {
    container = ProviderContainer.test();
    controller = container.read(editorControllerProvider.notifier);
    controller.openPattern(_keyboardPattern());
  });

  tearDown(() => container.dispose());

  EditorState state() => container.read(editorControllerProvider);

  test(
    'cymbal notation uses distinct reference positions and MIDI identities',
    () {
      expect(StaffRhythm.position('crash'), -2);
      expect(StaffRhythm.position('crash-2'), -1);
      expect(StaffRhythm.position('splash'), -2);
      expect(StaffRhythm.position('ride-edge'), StaffRhythm.position('ride'));
      expect(DrumKit.requireById('ride-edge').midiNote, 93);
      expect(DrumKit.requireById('crash').midiNote, 49);
      expect(DrumKit.requireById('crash-2').midiNote, 57);
    },
  );

  test('score move uses exact 1/64 steps and preserves authored notation', () {
    final Map<NoteSelection, ScoreNoteMoveTarget> destination =
        <NoteSelection, ScoreNoteMoveTarget>{
          const NoteSelection(
            measureId: 'keyboard-measure',
            noteId: 'kick-a',
          ): ScoreNoteMoveTarget(
            instrumentId: 'kick',
            position: MusicalPosition.fromTicks(60),
          ),
        };

    controller.commitScoreNoteMove(destination);

    final DrumNote moved = state().pattern
        .measureById('keyboard-measure')!
        .noteById('kick-a')!;
    expect(moved.musicalPosition, MusicalPosition.fromTicks(60));
    expect(moved.durationIsExplicit, isTrue);
    expect(moved.stemDirection, StemDirection.up);
    expect(moved.sticking, StickingHand.right);
    expect(state().canUndo, isTrue);

    controller.undo();
    expect(
      state().pattern
          .measureById('keyboard-measure')!
          .noteById('kick-a')!
          .musicalPosition,
      MusicalPosition.fromTicks(0),
    );
  });

  test(
    'an occupied destination keeps both notes and creates no history entry',
    () {
      const NoteSelection moving = NoteSelection(
        measureId: 'keyboard-measure',
        noteId: 'kick-a',
      );
      final Map<NoteSelection, ScoreNoteMoveTarget> destination =
          <NoteSelection, ScoreNoteMoveTarget>{
            moving: ScoreNoteMoveTarget(
              instrumentId: 'kick',
              position: MusicalPosition.fromTicks(960),
            ),
          };

      final DrumPattern preview = controller.previewScoreNoteMove(
        state().pattern,
        destination,
      );
      expect(
        preview.measureById('keyboard-measure')!.allowTransientNoteOverlaps,
        isTrue,
      );
      expect(
        preview
            .measureById('keyboard-measure')!
            .notes
            .where(
              (DrumNote note) =>
                  note.instrumentId == 'kick' && note.tick == 960,
            )
            .length,
        2,
      );
      expect(
        state().pattern.totalNotes,
        3,
        reason: 'preview is not model state',
      );

      controller.commitScoreNoteMove(destination);
      final Measure afterMove = state().pattern.measureById(
        'keyboard-measure',
      )!;
      expect(afterMove.noteById('kick-a')!.tick, 0);
      expect(afterMove.noteById('kick-b')!.tick, 960);
      expect(state().pattern.totalNotes, 3);
      expect(state().canUndo, isFalse);
    },
  );

  test('a move to a new cymbal keeps the event visible and undoable', () {
    const moving = NoteSelection(
      measureId: 'keyboard-measure',
      noteId: 'snare-a',
    );
    expect(state().visibleInstrumentIds, isNot(contains('china')));
    controller.commitScoreNoteMove({
      moving: ScoreNoteMoveTarget(
        instrumentId: 'china',
        position: MusicalPosition.fromTicks(480),
      ),
    });
    expect(state().visibleInstrumentIds, contains('china'));
    expect(
      state().scorePattern.measures.single.noteById('snare-a')?.instrumentId,
      'china',
    );
    expect(state().pattern.totalNotes, 3);
    controller.undo();
    expect(
      state().scorePattern.measures.single.noteById('snare-a')?.instrumentId,
      'snare',
    );
  });

  test('committing a score move preserves the collapsed Toms row', () {
    controller.openPattern(
      _keyboardPattern().copyWith(
        kitInstrumentIds: ['kick', 'snare', 'high-tom'],
      ),
    );
    expect(state().visibleInstrumentIds, contains('toms-summary'));
    final families = state().instrumentFamilies;
    const moving = NoteSelection(
      measureId: 'keyboard-measure',
      noteId: 'snare-a',
    );

    controller.commitScoreNoteMove({
      moving: ScoreNoteMoveTarget(
        instrumentId: 'snare',
        position: MusicalPosition.fromTicks(720),
      ),
    });

    expect(state().instrumentFamilies, families);
    expect(state().visibleInstrumentIds, contains('toms-summary'));
    expect(
      state().visibleInstruments.map((instrument) => instrument.id),
      contains('toms-summary'),
    );
    expect(state().scorePattern.measures.single.noteById('snare-a')?.tick, 720);
    controller.undo();
    expect(state().scorePattern.measures.single.noteById('snare-a')?.tick, 480);
  });

  test('simultaneous notes on different instruments remain valid', () {
    controller.commitScoreNoteMove(<NoteSelection, ScoreNoteMoveTarget>{
      const NoteSelection(
        measureId: 'keyboard-measure',
        noteId: 'snare-a',
      ): ScoreNoteMoveTarget(
        instrumentId: 'snare',
        position: MusicalPosition.fromTicks(0),
      ),
    });

    final Measure measure = state().pattern.measureById('keyboard-measure')!;
    expect(measure.noteAt('kick', 0), isNotNull);
    expect(measure.noteAt('snare', 0), isNotNull);
    expect(measure.notes, hasLength(3));
  });

  test('multi-note move preserves relative timing in one undo step', () {
    controller.commitScoreNoteMove(<NoteSelection, ScoreNoteMoveTarget>{
      const NoteSelection(
        measureId: 'keyboard-measure',
        noteId: 'kick-a',
      ): ScoreNoteMoveTarget(
        instrumentId: 'kick',
        position: MusicalPosition.fromTicks(60),
      ),
      const NoteSelection(
        measureId: 'keyboard-measure',
        noteId: 'snare-a',
      ): ScoreNoteMoveTarget(
        instrumentId: 'snare',
        position: MusicalPosition.fromTicks(540),
      ),
    });
    final Measure moved = state().pattern.measureById('keyboard-measure')!;
    expect(moved.noteById('kick-a')!.tick, 60);
    expect(moved.noteById('snare-a')!.tick, 540);

    controller.undo();
    final Measure restored = state().pattern.measureById('keyboard-measure')!;
    expect(restored.noteById('kick-a')!.tick, 0);
    expect(restored.noteById('snare-a')!.tick, 480);
    expect(restored.noteById('kick-b')!.tick, 960);
  });
}
