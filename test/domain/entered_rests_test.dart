import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/features/editor/data/initial_pattern.dart';
import 'package:ostinato/features/editor/domain/entities/measure.dart';
import 'package:ostinato/features/editor/domain/entities/instrument.dart';
import 'package:ostinato/features/editor/domain/entities/playback_filter.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/domain/entities/pattern.dart';
import 'package:ostinato/features/editor/domain/entities/staff_voicing.dart';
import 'package:ostinato/features/editor/domain/entities/time_signature.dart';
import 'package:ostinato/features/editor/domain/services/staff_rhythm.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_controller.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_state.dart';
import 'package:ostinato/features/editor/presentation/painters/staff_rest_layout.dart';
import 'package:ostinato/features/projects/data/pattern_codec.dart';

DrumPattern restFixture({
  List<DrumNote> notes = const [],
  List<StaffRest> rests = const [],
}) => createInitialPattern().copyWith(
  measures: [
    Measure(
      id: 'rest-bar',
      timeSignature: const TimeSignature(4, 4),
      notes: notes,
      rests: rests,
    ),
  ],
  kitInstrumentIds: ['hi-hat', 'snare', 'kick'],
);

List<StaffToken> entered(Measure m, StaffVoicing mode) =>
    StaffRhythm.plan(m, mode).voices
        .expand((v) => v.tokens)
        .where((t) => t.restSourceIds.isNotEmpty && !t.isSpacer)
        .toList();

void main() {
  test(
    'rest-only writing survives score projection without a matching kit row',
    () {
      for (final duration in [480, 240]) {
        final box = ProviderContainer.test();
        final c = box.read(editorControllerProvider.notifier);
        c.openPattern(restFixture());
        for (var tick = 0; tick < 3840; tick += duration) {
          expect(
            c.addScoreRest(
              measureId: 'rest-bar',
              voiceAnchor: DrumKit.requireById('low-tom'),
              tick: tick,
              durationTicks: duration,
            ),
            isTrue,
          );
        }
        final state = box.read(editorControllerProvider);
        expect(state.visibleNoteInstrumentIds, isNot(contains('low-tom')));
        expect(
          state.scorePattern.measures.single.rests.length,
          3840 ~/ duration,
        );
        for (final mode in StaffVoicing.values) {
          expect(
            entered(state.scorePattern.measures.single, mode).length,
            3840 ~/ duration,
          );
        }
        c.setPlaybackFilter(PlaybackFilter.cymbals);
        expect(
          box.read(editorControllerProvider).scorePattern.measures.single.rests,
          isEmpty,
        );
        c.setPlaybackFilter(PlaybackFilter.all);
        expect(
          box
              .read(editorControllerProvider)
              .scorePattern
              .measures
              .single
              .rests
              .length,
          3840 ~/ duration,
        );
        expect(state.pattern.kitInstrumentIds, ['hi-hat', 'snare', 'kick']);
        box.dispose();
      }
    },
  );
  test('bars without attacks print only authored rests, preserving silent coverage', () {
    for (final mode in StaffVoicing.values) {
      for (final rests in <List<StaffRest>>[
        [],
        [
          const StaffRest(
            id: 'manual',
            instrumentId: 'hi-hat',
            tick: 240,
            durationTicks: 240,
          ),
        ],
      ]) {
        final bar = restFixture(rests: rests).measures.single;
        final plan = StaffRhythm.plan(bar, mode);
        final visible = plan.voices
            .expand((v) => v.tokens)
            .where((t) => !t.isSpacer);
        expect(visible.length, rests.length);
        if (rests.isNotEmpty) {
          expect(visible.single.tick, 240);
          expect(visible.single.duration, 240);
        }
        expect(
          plan.voices.first.tokens.fold<int>(0, (sum, t) => sum + t.duration),
          bar.lengthTicks,
        );
      }
    }
  });
  test(
    'removing a shared chord-rest glyph removes its sources in one Undo step',
    () {
      final box = ProviderContainer.test();
      addTearDown(box.dispose);
      final c = box.read(editorControllerProvider.notifier);
      c.openPattern(
        restFixture(
          rests: const [
            StaffRest(
              id: 'hat',
              instrumentId: 'hi-hat',
              tick: 0,
              durationTicks: 480,
            ),
            StaffRest(
              id: 'snare',
              instrumentId: 'snare',
              tick: 0,
              durationTicks: 480,
            ),
          ],
        ),
      );
      expect(
        entered(
          box.read(editorControllerProvider).selectedMeasure,
          StaffVoicing.handsFeet,
        ).single.restSourceIds,
        {'hat', 'snare'},
      );
      expect(
        c.removeScoreRestAt(
          measureId: 'rest-bar',
          voiceAnchor: DrumKit.requireById('hi-hat'),
          tick: 0,
          durationTicks: 480,
        ),
        isTrue,
      );
      expect(box.read(editorControllerProvider).selectedMeasure.rests, isEmpty);
      c.undo();
      expect(
        box.read(editorControllerProvider).selectedMeasure.rests.length,
        2,
      );
    },
  );
  test(
    'one or two authored sixteenths retain their values in every voicing',
    () {
      for (final count in [1, 2]) {
        final bar = restFixture(
          rests: [
            for (var i = 0; i < count; i++)
              StaffRest(
                id: 'r$i',
                instrumentId: 'hi-hat',
                tick: i * 240,
                durationTicks: 240,
              ),
          ],
        ).measures.single;
        for (final mode in StaffVoicing.values) {
          expect(entered(bar, mode).map((t) => (t.tick, t.duration)).toList(), [
            for (var i = 0; i < count; i++) (i * 240, 240),
          ]);
          expect(
            StaffRhythm.plan(bar, mode).voices
                .expand((v) => v.tokens)
                .any((t) => t.isRest && t.duration == 3840),
            isFalse,
          );
        }
      }
    },
  );
  test('authored dotted and off-beat values remain explicit rather than filling the bar', () {
    final bar = restFixture(
      rests: const [
        StaffRest(
          id: 'r',
          instrumentId: 'snare',
          tick: 240,
          durationTicks: 720,
        ),
      ],
    ).measures.single;
    for (final mode in StaffVoicing.values) {
      final token = entered(bar, mode).single;
      expect(
        (token.tick, token.duration, token.baseDuration, token.dotted),
        (240, 720, 480, true),
      );
    }
  });
  test(
    'matching chord rests share one glyph but separate correctly by voicing',
    () {
      final bar = restFixture(
        rests: const [
          StaffRest(
            id: 'hat',
            instrumentId: 'hi-hat',
            tick: 0,
            durationTicks: 240,
          ),
          StaffRest(
            id: 'snare',
            instrumentId: 'snare',
            tick: 0,
            durationTicks: 240,
          ),
        ],
      ).measures.single;
      final sameVoice = entered(bar, StaffVoicing.handsFeet).single;
      expect(sameVoice.restSourceIds, {'hat', 'snare'});
      final plan = StaffRhythm.plan(bar, StaffVoicing.drumsCymbals);
      final separate = entered(bar, StaffVoicing.drumsCymbals);
      expect(separate.length, 2);
      final positions = StaffRestLayout.positions(
        plan,
        (tick) => 100 + tick * .1,
      );
      // No attacks: authored rests share the central writing row, regardless
      // of the source instrument profile. Collision layout separates their ink.
      expect(positions[separate[0]]!.dy, positions[separate[1]]!.dy);
      expect(
        StaffRestLayout.inkBounds(
          separate[0],
          positions[separate[0]]!,
        ).overlaps(
          StaffRestLayout.inkBounds(separate[1], positions[separate[1]]!),
        ),
        isFalse,
      );
    },
  );
  test('toolbar converts selected values even when rest input is already active; Undo and save retain them', () {
    final box = ProviderContainer.test();
    addTearDown(box.dispose);
    final c = box.read(editorControllerProvider.notifier);
    c.openPattern(
      restFixture(
        notes: const [
          DrumNote(
            id: 'a',
            instrumentId: 'snare',
            tick: 0,
            durationTicks: 480,
            durationIsExplicit: true,
          ),
          DrumNote(
            id: 'b',
            instrumentId: 'snare',
            tick: 480,
            durationTicks: 480,
            durationIsExplicit: true,
          ),
        ],
      ),
    );
    c.toggleRestInput();
    c.selectNotes(
      {
        const NoteSelection(measureId: 'rest-bar', noteId: 'a'),
        const NoteSelection(measureId: 'rest-bar', noteId: 'b'),
      },
      origin: SelectionOrigin.score,
      range: null,
    );
    c.toggleRest();
    final bar = box.read(editorControllerProvider).selectedMeasure;
    expect(bar.notes, isEmpty);
    expect(bar.rests.map((r) => (r.tick, r.durationTicks)), [
      (0, 480),
      (480, 480),
    ]);
    expect(entered(bar, StaffVoicing.handsFeet).map((t) => t.duration), [
      480,
      480,
    ]);
    c.undo();
    expect(box.read(editorControllerProvider).selectedMeasure.notes.length, 2);
    c.redo();
    expect(box.read(editorControllerProvider).selectedMeasure.rests.length, 2);
    final saved = PatternCodec.decode(
      PatternCodec.encode(box.read(editorControllerProvider).pattern),
    );
    expect(saved.measures.single.rests.map((r) => (r.tick, r.durationTicks)), [
      (0, 480),
      (480, 480),
    ]);
    expect(
      entered(
        saved.measures.single,
        StaffVoicing.handsFeet,
      ).map((t) => t.duration),
      [480, 480],
    );
  });
  test('quarter-note conversion leaves a quarter rest, and R itself does not delete a note', () {
    final box = ProviderContainer.test();
    addTearDown(box.dispose);
    final c = box.read(editorControllerProvider.notifier);
    c.openPattern(
      restFixture(
        notes: const [
          DrumNote(
            id: 'q',
            instrumentId: 'kick',
            tick: 0,
            durationTicks: 960,
            durationIsExplicit: true,
          ),
        ],
      ),
    );
    c.selectNote(measureId: 'rest-bar', noteId: 'q');
    c.toggleRestInput();
    expect(
      box.read(editorControllerProvider).selectedMeasure.notes.single.id,
      'q',
    );
    c.toggleRest();
    final bar = box.read(editorControllerProvider).selectedMeasure;
    expect(bar.rests.single.durationTicks, 960);
    expect(entered(bar, StaffVoicing.handsFeet).single.duration, 960);
  });
}
