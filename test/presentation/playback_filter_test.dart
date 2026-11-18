import 'package:ostinato/features/editor/domain/entities/measure.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/domain/entities/time_signature.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/features/editor/data/initial_pattern.dart';
import 'package:ostinato/features/editor/domain/entities/grid_subdivision.dart';
import 'package:ostinato/features/editor/domain/entities/instrument.dart';
import 'package:ostinato/features/editor/domain/entities/playback_filter.dart';
import 'package:ostinato/features/editor/domain/entities/staff_voicing.dart';
import 'package:ostinato/features/editor/domain/services/staff_rhythm.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_controller.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_state.dart';
import 'package:ostinato/features/editor/presentation/controllers/selection_loop.dart';

String notation(EditorState state) => [
  for (final m in state.scorePattern.measures)
    for (final v in StaffRhythm.plan(m, state.voicing).voices)
      [
        v.profileVoice,
        v.lane,
        v.directions,
        for (final t in v.tokens)
          [t.position, t.length, t.sourceIds, t.tupletId, t.isSpacer],
        for (final b in v.beams) [b.forward, b.backward],
      ],
].toString();

void main() {
  test(
    'categories follow existing voicing definitions for the complete kit',
    () {
      for (final instrument in DrumKit.all) {
        expect(
          PlaybackFilter.hands.includes(instrument),
          StaffVoicing.handsFeet.voiceOf(instrument) == 0,
        );
        expect(
          PlaybackFilter.feet.includes(instrument),
          !PlaybackFilter.hands.includes(instrument),
        );
        expect(
          PlaybackFilter.cymbals.includes(instrument),
          StaffVoicing.drumsCymbals.voiceOf(instrument) == 0,
        );
        expect(
          PlaybackFilter.drums.includes(instrument),
          !PlaybackFilter.cymbals.includes(instrument),
        );
      }
    },
  );
  test(
    'audition projects notes without altering events, kit order or history',
    () {
      final container = ProviderContainer.test();
      addTearDown(container.dispose);
      final editor = container.read(editorControllerProvider.notifier);
      final original = container.read(editorControllerProvider);
      for (final filter in PlaybackFilter.values) {
        editor.setPlaybackFilter(filter);
        final state = container.read(editorControllerProvider);
        final expected = original.pattern.measures
            .expand((m) => m.notes)
            .where((n) => filter.includes(DrumKit.requireById(n.instrumentId)))
            .toList();
        expect(
          state.playbackPattern.measures.expand((m) => m.notes).toList(),
          expected,
        );
        expect(
          state.scorePattern.measures.expand((m) => m.notes).toList(),
          expected,
        );
        expect(identical(state.pattern, original.pattern), isTrue);
        expect(state.visibleInstrumentIds, original.visibleInstrumentIds);
        expect(state.canUndo, original.canUndo);
        expect(state.playbackPattern.totalTicks, original.pattern.totalTicks);
        expect(
          identical(
            state.copyWith(zoomPercent: 110).playbackPattern,
            state.playbackPattern,
          ),
          isTrue,
        );
      }
      expect(
        identical(
          container.read(editorControllerProvider).pattern,
          original.pattern,
        ),
        isTrue,
      );
    },
  );
  test(
    'all filters keep notation deterministic across input grids and voicings',
    () {
      final original = EditorState.initial(pattern: createInitialPattern());
      for (final filter in PlaybackFilter.values) {
        for (final voicing in StaffVoicing.values) {
          final reference = original.copyWith(
            playbackFilter: filter,
            voicing: voicing,
          );
          for (final grid in GridSubdivision.values) {
            final next = reference.copyWith(
              pattern: original.pattern.copyWith(grid: grid),
              grid: grid,
            );
            expect(
              notation(next),
              notation(reference),
              reason: '$filter $voicing $grid',
            );
            expect(
              next.playbackPattern.measures.expand((m) => m.notes),
              reference.playbackPattern.measures.expand((m) => m.notes),
            );
          }
        }
      }
    },
  );
  test('true triplets and explicit durations survive category projection', () {
    final pattern = createInitialPattern().copyWith(
      measures: [
        Measure(
          id: 'triplets',
          timeSignature: TimeSignature.fourFour,
          notes: [
            for (var i = 0; i < 3; i++)
              DrumNote(
                id: 's$i',
                instrumentId: 'snare',
                tick: i * 320,
                durationTicks: 320,
                durationIsExplicit: true,
              ),
            const DrumNote(
              id: 'k',
              instrumentId: 'kick',
              tick: 0,
              durationTicks: 960,
              durationIsExplicit: true,
            ),
            const DrumNote(
              id: 'h',
              instrumentId: 'hi-hat',
              tick: 1920,
              durationTicks: 480,
            ),
          ],
        ),
      ],
    );
    for (final voicing in StaffVoicing.values) {
      final original = EditorState.initial(pattern: pattern)
          .copyWith(voicing: voicing);
      final hands = original.copyWith(playbackFilter: PlaybackFilter.hands);
      final plan = StaffRhythm.plan(
        hands.scorePattern.measures.single,
        voicing,
      );
      expect(
        plan.voices.expand((v) => v.tuplets).expand((t) => t.sourceIds).toSet(),
        containsAll(['s0', 's1', 's2']),
      );
      final exact = hands.playbackPattern.measures.single.notes.where(
        (n) => n.id.startsWith('s'),
      );
      expect(exact.map((n) => n.tick), [0, 320, 640]);
      expect(
        exact.every((n) => n.durationIsExplicit && n.durationTicks == 320),
        isTrue,
      );
      expect(identical(hands.pattern, pattern), isTrue);
      expect(
        notation(hands.copyWith(playbackFilter: PlaybackFilter.all)),
        notation(original),
      );
    }
  });
  test('selection loop follows visible engraved ends and is restored after an empty filter', () {
    final container = ProviderContainer.test();
    addTearDown(container.dispose);
    final editor = container.read(editorControllerProvider.notifier);
    final original = container.read(editorControllerProvider);
    final hands = {
      for (final m in original.pattern.measures)
        for (final n in m.notes)
          if (PlaybackFilter.hands.includes(
            DrumKit.requireById(n.instrumentId),
          ))
            NoteSelection(measureId: m.id, noteId: n.id),
    };
    editor.selectNoteRange(hands, origin: SelectionOrigin.score);
    final fullLoop = container.read(editorControllerProvider).loopRange!;
    editor.setPlaybackFilter(PlaybackFilter.feet);
    expect(container.read(editorControllerProvider).loopRange, isNull);
    editor.setPlaybackFilter(PlaybackFilter.hands);
    final restored = container.read(editorControllerProvider);
    final span = selectedNoteSpan(restored, hands)!;
    expect(restored.loopRange!.startTick, span.loop.startTick);
    expect(restored.loopRange!.endTick, span.loop.endTick);
    editor.setPlaybackFilter(PlaybackFilter.all);
    final end = container.read(editorControllerProvider);
    expect(end.loopRange!.startTick, fullLoop.startTick);
    expect(end.loopRange!.endTick, fullLoop.endTick);
    expect(end.selectedNotes, hands);
  });
}
