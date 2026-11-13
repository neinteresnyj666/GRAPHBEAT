import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ostinato/features/editor/domain/entities/staff_voicing.dart';
import 'package:ostinato/features/editor/domain/entities/instrument.dart';
import 'package:ostinato/features/editor/domain/entities/measure.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/domain/entities/time_signature.dart';
import 'package:ostinato/features/editor/domain/entities/grid_subdivision.dart';
import 'package:ostinato/features/editor/domain/entities/musical_position.dart';
import 'package:ostinato/features/editor/domain/entities/tuplet_group.dart';
import 'package:ostinato/features/editor/domain/services/staff_rhythm.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_controller.dart';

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
      expect(tokens.map((t) => t.duration), [960, 960, 480, 1440]);
      expect(tokens.map((t) => t.isRest), [false, true, false, false]);
      expect(tokens.last.dotted, isTrue);
    },
  );
  test('long rests use half/whole values while sounding notes stay at dotted quarter or shorter', () {
    final one = Measure(
      id: 'one',
      timeSignature: TimeSignature.fourFour,
      notes: [hit('a', 0)],
    );
    final whole = StaffRhythm.engraved(one, StaffVoicing.linear, 0);
    expect(whole.map((t) => t.duration), [960, 2880]);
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
  });
  test('explicit custom tuplets drive note slots and written values', () {
    final MusicalPosition slot = MusicalPosition(1920, 7);
    final Measure bar = Measure(
      id: 'custom-tuplet',
      timeSignature: TimeSignature.fourFour,
      notes: <DrumNote>[
        DrumNote(
          id: 'first',
          instrumentId: 'kick',
          tick: 0,
          durationTicks: 160,
          exactDuration: MusicalPosition.fromTicks(160),
        ),
        DrumNote(
          id: 'second',
          instrumentId: 'snare',
          tick: 274,
          durationTicks: 274,
          exactPosition: slot,
          exactDuration: slot,
        ),
      ],
      tuplets: <TupletGroup>[
        TupletGroup(
          id: 'seven-in-four',
          start: MusicalPosition.fromTicks(0),
          actualCount: 7,
          normalCount: 4,
          normalUnitTicks: 480,
          memberNoteIds: const <String>['first', 'second'],
          durationPolicy: TupletDurationPolicy.preserveMemberValues,
        ),
      ],
    );
    final List<StaffToken> tokens = StaffRhythm.engraved(
      bar,
      StaffVoicing.linear,
      0,
    );
    final StaffToken second = tokens.firstWhere(
      (StaffToken token) =>
          token.notes.any((DrumNote note) => note.id == 'second'),
    );

    expect(second.positionTicks, slot.approximateTicks);
    expect(second.tupletGroupId, 'seven-in-four');
    expect(second.duration, 274);
    expect(second.baseDuration, 274);
    expect(second.beams, 2);
    final StaffToken first = tokens.firstWhere(
      (StaffToken token) =>
          token.notes.any((DrumNote note) => note.id == 'first'),
    );
    expect(first.duration, 160);
    expect(
      StaffRhythm.engravedNoteEndPositions(bar, StaffVoicing.linear)['second'],
      MusicalPosition(3840, 7),
    );
  });
  test('tuplet beam policy controls group connections', () {
    List<StaffToken> tokensFor(
      TupletBeamPolicy policy, {
      int actualCount = 3,
      int normalCount = 2,
    }) {
      final int slot = normalCount * 480 ~/ actualCount;
      final Measure bar = Measure(
        id: 'beam-policy-${policy.name}',
        timeSignature: TimeSignature.fourFour,
        notes: <DrumNote>[
          for (var index = 0; index < actualCount; index++)
            DrumNote(
              id: 'n$index',
              instrumentId: 'kick',
              tick: index * slot,
              durationTicks: slot,
            ),
        ],
        tuplets: <TupletGroup>[
          TupletGroup(
            id: 't1',
            start: MusicalPosition.fromTicks(0),
            actualCount: actualCount,
            normalCount: normalCount,
            normalUnitTicks: 480,
            memberNoteIds: <String>[
              for (var index = 0; index < actualCount; index++) 'n$index',
            ],
            beamPolicy: policy,
          ),
        ],
      );
      return StaffRhythm.engraved(bar, StaffVoicing.linear, 0);
    }

    final List<StaffToken> separate = tokensFor(TupletBeamPolicy.separate);
    final List<StaffBeamLink> separatedLinks = StaffRhythm.beamPlan(
      separate,
      TimeSignature.fourFour,
      GridSubdivision.sixteenth,
    );
    expect(separatedLinks.every((link) => link.forward == 0), isTrue);

    final List<StaffToken> automatic = tokensFor(TupletBeamPolicy.automatic);
    final List<StaffBeamLink> automaticLinks = StaffRhythm.beamPlan(
      automatic,
      TimeSignature.fourFour,
      GridSubdivision.sixteenth,
    );
    expect(automaticLinks.any((link) => link.forward > 0), isTrue);

    final List<StaffToken> joined = tokensFor(
      TupletBeamPolicy.join,
      actualCount: 6,
      normalCount: 4,
    );
    final List<StaffBeamLink> joinedLinks = StaffRhythm.beamPlan(
      joined,
      TimeSignature.fourFour,
      GridSubdivision.sixteenth,
    );
    expect(joinedLinks[2].forward, greaterThan(0));

    final List<StaffToken> automaticAcrossBeat = tokensFor(
      TupletBeamPolicy.automatic,
      actualCount: 6,
      normalCount: 4,
    );
    final List<StaffBeamLink> automaticAcrossBeatLinks = StaffRhythm.beamPlan(
      automaticAcrossBeat,
      TimeSignature.fourFour,
      GridSubdivision.sixteenth,
    );
    expect(automaticAcrossBeatLinks[2].forward, 0);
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
    final tokens = StaffRhythm.engraved(
      bar,
      StaffVoicing.linear,
      0,
      GridSubdivision.sixteenth,
    );
    final links = StaffRhythm.beamPlan(
      tokens,
      bar.timeSignature,
      GridSubdivision.sixteenth,
    );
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
          notes.add(hit('$tick', tick, tick % 2 == 0 ? 'snare' : 'hi-hat'));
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
