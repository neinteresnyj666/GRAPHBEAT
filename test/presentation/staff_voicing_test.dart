import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ostinato/features/editor/domain/entities/staff_voicing.dart';
import 'package:ostinato/features/editor/domain/entities/instrument.dart';
import 'package:ostinato/features/editor/domain/entities/measure.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/domain/entities/time_signature.dart';
import 'package:ostinato/features/editor/domain/entities/grid_subdivision.dart';
import 'package:ostinato/features/editor/domain/services/staff_rhythm.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_controller.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_state.dart';

DrumNote hit(String id, int tick, [String instrument = 'kick']) =>
    DrumNote(id: id, instrumentId: instrument, tick: tick, durationTicks: 40);

void main() {
  test(
    'syncopated gaps use readable notes and rests without long note values',
    () {
      final bar = Measure(
        id: 'm',
        timeSignature: TimeSignature.fourFour,
        notes: [hit('a', 0), hit('b', 1920), hit('c', 2400)],
      );
      final tokens = StaffRhythm.engraved(bar, StaffVoicing.handsFeet, 1);
      expect(tokens.map((t) => t.duration), [960, 960, 480, 480, 960]);
      expect(tokens.map((t) => t.isRest), [false, true, false, false, true]);
      expect(tokens.last.isRest, isTrue);
    },
  );
  test('long rests use half/whole values while sounding notes stay at dotted quarter or shorter', () {
    final one = Measure(
      id: 'one',
      timeSignature: TimeSignature.fourFour,
      notes: [hit('a', 0)],
    );
    final whole = StaffRhythm.engraved(one, StaffVoicing.linear, 0);
    expect(whole.map((t) => t.duration), [960, 960, 1920]);
    expect(whole.first.notes.single.durationTicks, 40);
    expect(whole.last.isRest, isTrue);
    final dotted = Measure(
      id: 'dots',
      timeSignature: TimeSignature.fourFour,
      notes: [hit('a', 0), hit('b', 1440), hit('c', 1920)],
    );
    final tokens = StaffRhythm.engraved(dotted, StaffVoicing.linear, 0);
    expect(tokens.map((t) => t.duration), [1440, 480, 960, 960]);
    expect(tokens.first.dotted, isTrue);
    expect(tokens.last.isRest, isTrue);
  });
  test('leading rests and long post-attack gaps remain explicit', () {
    final bar = Measure(
      id: 'm',
      timeSignature: TimeSignature.fourFour,
      notes: [hit('a', 480)],
    );
    final tokens = StaffRhythm.engraved(bar, StaffVoicing.linear, 0);
    expect(tokens.first.isRest, isTrue);
    expect(tokens.first.duration, 480);
    expect(tokens[1].notes.single.tick, 480);
    expect(tokens.last.isRest, isTrue);
  });
  test('voicing separates pedal hats by limbs or instrument family', () {
    expect(StaffVoicing.handsFeet.voiceOf(DrumKit.pedalHiHat), 1);
    expect(StaffVoicing.drumsCymbals.voiceOf(DrumKit.pedalHiHat), 0);
    expect(StaffVoicing.drumsCymbals.voiceOf(DrumKit.snare), 1);
    expect(StaffVoicing.drumsCymbals.voiceOf(DrumKit.kick), 1);
    expect(StaffVoicing.linear.voiceOf(DrumKit.kick), 0);
  });
  test('equal silent tails share one rest in split percussion voicings', () {
    final Measure bar = Measure(
      id: 'shared-rest-tail',
      timeSignature: TimeSignature.fourFour,
      notes: <DrumNote>[hit('hat', 0, 'hi-hat'), hit('kick', 0, 'kick')],
    );

    for (final StaffVoicing mode in <StaffVoicing>[
      StaffVoicing.handsFeet,
      StaffVoicing.drumsCymbals,
    ]) {
      final NotationPlan plan = StaffRhythm.plan(bar, mode);
      final List<(int, int)> restsBySpan = <(int, int)>[];
      for (final voice in plan.voices) {
        for (final StaffToken token in voice.tokens) {
          if (token.isRest && !token.isSpacer && !token.isMeasureRest) {
            restsBySpan.add((token.tick, token.duration));
          }
        }
      }
      final shared = plan.voices
          .expand((voice) => voice.tokens)
          .where((token) => token.sharedAcrossProfiles)
          .toList();

      expect(shared, isNotEmpty, reason: mode.label);
      for (final StaffToken rest in shared) {
        expect(rest.automaticRestKeys, hasLength(2));
        expect(
          restsBySpan.where((span) => span == (rest.tick, rest.duration)),
          hasLength(1),
          reason: '${mode.label} should not engrave the same rest twice',
        );
      }
    }
  });
  test('engraved note ends follow the currently displayed voicing', () {
    final bar = Measure(
      id: 'voicing-duration',
      timeSignature: TimeSignature.fourFour,
      notes: [
        hit('hand-first', 0, 'hi-hat'),
        hit('foot-between', 240, 'pedal-hi-hat'),
        hit('hand-next', 480, 'hi-hat'),
      ],
    );

    final linearEnds = StaffRhythm.engravedNoteEndTicks(
      bar,
      StaffVoicing.linear,
    );
    final handsFeetEnds = StaffRhythm.engravedNoteEndTicks(
      bar,
      StaffVoicing.handsFeet,
    );

    expect(linearEnds['hand-first'], 240);
    expect(handsFeetEnds['hand-first'], 480);

    final container = ProviderContainer.test();
    final editor = container.read(editorControllerProvider.notifier);
    final initial = container.read(editorControllerProvider).pattern;
    editor.openPattern(
      initial.copyWith(
        kitInstrumentIds: ['hi-hat', 'pedal-hi-hat'],
        measures: [bar],
      ),
    );
    const selection = NoteSelection(
      measureId: 'voicing-duration',
      noteId: 'hand-first',
    );
    editor.setVoicing(StaffVoicing.handsFeet);
    editor.selectNoteRange({selection}, origin: SelectionOrigin.score);
    expect(container.read(editorControllerProvider).loopRange?.endTick, 480);
    editor.setVoicing(StaffVoicing.linear);
    expect(container.read(editorControllerProvider).loopRange?.endTick, 240);
    editor.setVoicing(StaffVoicing.handsFeet);
    final state = container.read(editorControllerProvider);
    expect(state.loopRange?.endTick, 480);
    expect(state.selectedNotes, {selection});
  });
  test('shared beam plan respects directives and rhythmic rests', () {
    final Measure bar = Measure(
      id: 'beam-plan',
      timeSignature: TimeSignature.fourFour,
      notes: <DrumNote>[
        DrumNote(
          id: 'first',
          instrumentId: 'kick',
          tick: 0,
          durationTicks: 40,
          beamDirective: BeamDirective.connect,
        ),
        DrumNote(
          id: 'second',
          instrumentId: 'kick',
          tick: 240,
          durationTicks: 40,
          beamDirective: BeamDirective.breakSecondary,
        ),
        hit('third', 480),
        hit('next-beat', 960),
      ],
    );
    final tokens = StaffRhythm.engraved(bar, StaffVoicing.linear, 0);
    final links = StaffRhythm.beamPlan(tokens, bar.timeSignature);
    final int firstIndex = tokens.indexWhere((token) => token.tick == 0);
    final int secondIndex = tokens.indexWhere((token) => token.tick == 240);
    final int thirdIndex = tokens.indexWhere((token) => token.tick == 480);

    expect(links[firstIndex].forward, 2);
    expect(links[secondIndex].backward, 2);
    expect(links[secondIndex].forward, 1);
    expect(links[thirdIndex].forward, 0);
  });
  test('all meters, subdivisions and voices preserve time and every onset exactly once', () {
    for (final meter in TimeSignature.presets) {
      for (final grid in GridSubdivision.values) {
        final notes = <DrumNote>[];
        for (var tick = 0; tick < meter.measureTicks; tick += grid.tickStep) {
          notes.add(
            DrumNote(
              id: '$tick',
              instrumentId: tick % 2 == 0 ? 'snare' : 'hi-hat',
              tick: tick,
              durationTicks: (meter.measureTicks - tick).clamp(1, 40),
            ),
          );
        }
        notes.add(hit('foot', 0, 'pedal-hi-hat'));
        final bar = Measure(id: 'm', timeSignature: meter, notes: notes);
        for (final mode in StaffVoicing.values) {
          final attacks = <String>[];
          for (var voice = 0; voice < mode.voiceCount; voice++) {
            final tokens = StaffRhythm.engraved(bar, mode, voice);
            var cursor = 0;
            for (final token in tokens) {
              expect(token.tick, cursor);
              expect(token.duration, greaterThan(0));
              cursor += token.duration;
              attacks.addAll(
                token.notes.where((n) => n.tick == token.tick).map((n) => n.id),
              );
            }
            expect(cursor, meter.measureTicks);
          }
          expect(attacks, unorderedEquals(notes.map((n) => n.id)));
        }
      }
    }
  });
  test(
    'voicing is display state and does not modify music or undo history',
    () {
      final container = ProviderContainer.test();
      addTearDown(container.dispose);
      final before = container.read(editorControllerProvider);
      container
          .read(editorControllerProvider.notifier)
          .setVoicing(StaffVoicing.linear);
      final after = container.read(editorControllerProvider);
      expect(after.pattern, same(before.pattern));
      expect(after.canUndo, before.canUndo);
      expect(after.voicing, StaffVoicing.linear);
    },
  );
}
