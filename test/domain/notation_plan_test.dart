import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/features/editor/domain/entities/grid_subdivision.dart';
import 'package:ostinato/features/editor/domain/entities/measure.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/domain/entities/notation_settings.dart';
import 'package:ostinato/features/editor/domain/entities/musical_position.dart';
import 'package:ostinato/features/editor/domain/entities/pattern.dart';
import 'package:ostinato/features/editor/domain/entities/staff_voicing.dart';
import 'package:ostinato/features/editor/domain/entities/time_signature.dart';
import 'package:ostinato/features/editor/domain/services/staff_rhythm.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_controller.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_state.dart';
import 'package:ostinato/features/editor/presentation/controllers/selection_loop.dart';

DrumNote hit(
  String id,
  int tick, {
  String instrument = 'snare',
  int duration = 40,
  bool explicit = false,
  MusicalPosition? exact,
  RollSpec? roll,
}) => DrumNote(
  id: id,
  instrumentId: instrument,
  tick: tick,
  durationTicks: duration,
  durationIsExplicit: explicit,
  exactPosition: exact,
  roll: roll,
);
Measure rhythm(
  List<int> onsets, {
  TimeSignature meter = TimeSignature.fourFour,
  NotationSettings notation = const NotationSettings(),
}) => Measure(
  id: 'bar',
  timeSignature: meter,
  notation: notation,
  notes: [for (final tick in onsets) hit('s$tick', tick)],
);
DrumPattern score(Measure m) => DrumPattern(
  id: 'audit',
  name: 'Notation',
  tempo: 90,
  measures: [m],
  createdAt: DateTime.utc(2026),
  modifiedAt: DateTime.utc(2026),
);
String signature(NotationPlan plan) => jsonEncode([
  for (final v in plan.voices)
    {
      'voice': v.profileVoice,
      'lane': v.lane,
      'tokens': [
        for (final t in v.tokens)
          {
            'p': t.position.toJson(),
            'd': t.length.toJson(),
            'ids': t.sourceIds.toList(),
            'continuation': t.isContinuation,
            'tie': t.tieToNext,
            'base': t.baseDuration,
            'tuplet': t.tupletId,
            'rest': t.isMeasureRest,
          },
      ],
      'tuplets': [
        for (final t in v.tuplets)
          {
            's': t.start.toJson(),
            'e': t.end.toJson(),
            'base': t.baseDuration,
            'ids': t.sourceIds.toList(),
          },
      ],
      'beams': [
        for (final b in v.beams) [b.forward, b.backward],
      ],
    },
]);
void main() {
  test(
    '0,320,640 is one eighth triplet with one beam and no internal rests',
    () {
      final v = StaffRhythm.plan(
        rhythm([0, 320, 640]),
        StaffVoicing.linear,
      ).voices.single;
      expect(v.tuplets.single.baseDuration, 480);
      expect(v.tokens.take(3).map((t) => t.duration), [320, 320, 320]);
      expect(v.tokens.take(3).every((t) => !t.isRest), isTrue);
      expect(v.beams.take(3).map((b) => b.forward), [1, 1, 0]);
    },
  );
  for (final base in [960, 480, 240]) {
    test('triplet base $base is explicit and includes silent slots', () {
      final unit = base * 2 ~/ 3;
      final v = StaffRhythm.plan(
        rhythm([0, unit * 2, unit * 3]),
        StaffVoicing.linear,
      ).voices.single;
      expect(v.tuplets.single.baseDuration, base);
      expect(v.tokens.take(3).map((t) => t.duration), [unit, unit, unit]);
      expect(v.tokens.take(3).map((t) => t.isRest), [false, true, false]);
    });
  }
  test(
    'binary subdivisions and compound eighths never acquire false tuplets',
    () {
      for (final meter in [
        TimeSignature.threeFour,
        TimeSignature.fourFour,
        TimeSignature.sixEight,
        TimeSignature.twelveEight,
      ]) {
        for (final step in [480, 240, 120, 60]) {
          final m = rhythm([
            for (var t = 0; t < meter.measureTicks; t += step) t,
          ], meter: meter);
          expect(
            StaffRhythm.plan(m, StaffVoicing.linear).voices.single.tuplets,
            isEmpty,
            reason: '$meter / $step',
          );
        }
      }
    },
  );
  test(
    'straight and triplet passages in the same bar retain distinct groups',
    () {
      final v = StaffRhythm.plan(
        rhythm([0, 240, 480, 720, 960, 1280, 1600, 1920, 2400]),
        StaffVoicing.linear,
      ).voices.single;
      expect(v.tuplets.map((g) => g.start.wholeTicks), [960]);
      expect(v.tuplets.single.baseDuration, 480);
      expect(
        v.tokens.where((t) => t.tick < 960).every((t) => !t.triplet),
        isTrue,
      );
    },
  );
  test('saved additive grouping controls beams and validates the meter', () {
    for (final groups in [
      [2, 2, 3],
      [2, 3, 2],
      [3, 2, 2],
    ]) {
      final m = rhythm(
        [0, 480, 960, 1440, 1920, 2400, 2880],
        meter: TimeSignature.sevenEight,
        notation: NotationSettings(beatGroups: groups),
      );
      final v = StaffRhythm.plan(m, StaffVoicing.linear).voices.single;
      var tick = 0;
      for (final g in groups) {
        tick += g * 480;
        if (tick < m.lengthTicks) {
          final i = v.tokens.indexWhere((t) => t.tick == tick - 480);
          expect(v.beams[i].forward, 0);
        }
      }
    }
    expect(
      () => rhythm(
        [0],
        meter: TimeSignature.sevenEight,
        notation: const NotationSettings(beatGroups: [3, 3]),
      ),
      throwsArgumentError,
    );
  });
  test('explicit simultaneous lengths retain independent source durations', () {
    final m = Measure(
      id: 'bar',
      timeSignature: TimeSignature.fourFour,
      notes: [
        hit('long', 0, duration: 1920, explicit: true),
        hit('short', 0, instrument: 'kick', duration: 480, explicit: true),
        hit('next', 480, instrument: 'kick'),
      ],
    );
    final plan = StaffRhythm.plan(m, StaffVoicing.linear);
    expect(plan.voices.length, 2);
    final ends = StaffRhythm.engravedNoteEndPositions(m, StaffVoicing.linear);
    expect(ends['long'], MusicalPosition.fromTicks(1920));
    expect(ends['short'], MusicalPosition.fromTicks(480));
  });
  test('a sixteenth triplet resolves to a quarter followed by eighth and half rests', () {
    final m = Measure(
      id: 'triplet-resolution',
      timeSignature: TimeSignature.fourFour,
      notes: [
        for (final tick in [0, 160, 320, 480])
          DrumNote(
            id: 'hat-$tick',
            instrumentId: 'hi-hat',
            tick: tick,
            durationTicks: 120,
          ),
        for (final tick in [0, 480])
          DrumNote(
            id: 'kick-$tick',
            instrumentId: 'kick',
            tick: tick,
            durationTicks: 120,
          ),
      ],
    );
    for (final mode in StaffVoicing.values) {
      final voices = StaffRhythm.plan(m, mode).voices;
      expect(voices.expand((v) => v.tuplets).single.baseDuration, 240);
      final after = voices
          .expand((v) => v.tokens)
          .where((t) => t.tick >= 480 && !t.isSpacer);
      expect(
        after
            .where((t) => !t.isRest)
            .map((t) => (t.tick, t.duration, t.tieToNext))
            .toSet(),
        {(480, 960, false)},
      );
      expect(after.where((t) => t.isRest).map((t) => (t.tick, t.duration)), [
        (1440, 480),
        (1920, 1920),
      ]);
    }
  });
  test('an exact half note off the beat uses one symbol', () {
    final m = Measure(
      id: 'bar',
      timeSignature: TimeSignature.fourFour,
      notes: [hit('held', 480, duration: 1920, explicit: true)],
    );
    final token = StaffRhythm.plan(
      m,
      StaffVoicing.linear,
    ).voices.single.tokens.singleWhere((t) => t.sourceIds.contains('held'));
    expect(token.duration, 1920);
    expect(token.tieToNext, isFalse);
  });
  test(
    'a legacy duration without a single glyph keeps its ties and one attack',
    () {
      final m = Measure(
        id: 'bar',
        timeSignature: TimeSignature.fourFour,
        notes: [hit('held', 480, duration: 1200, explicit: true)],
      );
      final symbols = StaffRhythm.plan(m, StaffVoicing.linear)
          .voices
          .single
          .tokens
          .where((t) => t.sourceIds.contains('held'))
          .toList();
      expect(symbols.length, greaterThan(1));
      expect(symbols.where((t) => !t.isContinuation).length, 1);
      expect(
        symbols.take(symbols.length - 1).every((t) => t.tieToNext),
        isTrue,
      );
      expect(
        symbols.fold(
          MusicalPosition.fromTicks(0),
          (MusicalPosition a, t) => a + t.length,
        ),
        MusicalPosition.fromTicks(1200),
      );
    },
  );
  test('exact fractional attacks survive the notation plan', () {
    final m = Measure(
      id: 'bar',
      timeSignature: TimeSignature.fourFour,
      notes: [hit('exact', 320, exact: MusicalPosition(961, 3))],
    );
    final t = StaffRhythm.plan(
      m,
      StaffVoicing.linear,
    ).voices.single.tokens.firstWhere((t) => !t.isRest);
    expect(t.position, MusicalPosition(961, 3));
  });
  test(
    'explicit intent can force an ambiguous group or disable automatic tuplets',
    () {
      final no = StaffRhythm.plan(
        rhythm([
          0,
          320,
          640,
        ], notation: const NotationSettings(detectTuplets: false)),
        StaffVoicing.linear,
      );
      expect(no.voices.single.tuplets, isEmpty);
      final yes = StaffRhythm.plan(
        rhythm(
          [0],
          notation: NotationSettings(
            detectTuplets: false,
            tuplets: [
              TupletHint(
                start: MusicalPosition.fromTicks(0),
                baseDuration: 480,
              ),
            ],
          ),
        ),
        StaffVoicing.linear,
      );
      expect(yes.voices.single.tuplets.single.baseDuration, 480);
    },
  );
  test('every active lane fills the measure exactly without overlap or duplicate attacks', () {
    final cases = [
      rhythm([0, 320, 640]),
      rhythm([0, 160, 320, 480, 640, 800]),
      rhythm([0, 240, 960, 1680, 1920]),
      rhythm([0, 480, 960], meter: TimeSignature.sixEight),
    ];
    for (final m in cases) {
      for (final mode in StaffVoicing.values) {
        final plan = StaffRhythm.plan(m, mode);
        final attacks = <String>[];
        for (final voice in plan.voices) {
          var end = MusicalPosition.fromTicks(0);
          for (final t in voice.tokens) {
            expect(t.position, end);
            end = t.position + t.length;
            if (!t.isContinuation) attacks.addAll(t.sourceIds);
          }
          expect(end, MusicalPosition.fromTicks(m.lengthTicks));
        }
        expect(attacks.toSet(), m.notes.map((n) => n.id).toSet());
        expect(attacks.length, m.notes.length);
      }
    }
  });
  test('unchanged musical examples are invariant across ALL input grids and voicings', () {
    final examples = [
      rhythm([0, 480, 960, 1440, 1920, 2400, 2880, 3360]),
      rhythm([0, 720, 1680, 1920, 2640]),
      rhythm([0, 240, 720, 960, 1440]),
      rhythm([0, 640, 1280]),
      rhythm([0, 320, 640]),
      rhythm([0, 160, 320]),
      rhythm([0, 640]),
      rhythm([0, 240, 480, 720, 960, 1280, 1600]),
      rhythm([0, 480, 960], meter: TimeSignature.threeFour),
      rhythm([0, 480, 960, 1440, 1920, 2400], meter: TimeSignature.sixEight),
      rhythm([0, 480, 960, 2880, 3360], meter: TimeSignature.twelveEight),
      rhythm(
        [0, 480, 960, 1440, 1920],
        meter: const TimeSignature(5, 8),
        notation: const NotationSettings(beatGroups: [2, 3]),
      ),
      rhythm(
        [0, 480, 960, 1440, 1920, 2400, 2880],
        meter: TimeSignature.sevenEight,
        notation: const NotationSettings(beatGroups: [3, 2, 2]),
      ),
    ];
    for (final m in examples) {
      for (final mode in StaffVoicing.values) {
        final p = score(m);
        final reference = signature(StaffRhythm.plan(m, mode));
        for (final grid in GridSubdivision.values) {
          final state = EditorState.initial(pattern: p.copyWith(grid: grid))
              .copyWith(voicing: mode);
          expect(
            signature(StaffRhythm.plan(state.pattern.measures.single, mode)),
            reference,
          );
          expect(
            identical(
              StaffRhythm.plan(m, mode),
              StaffRhythm.plan(state.pattern.measures.single, mode),
            ),
            isTrue,
          );
        }
      }
    }
  });
  test('compound beats fill dotted quarters without tiny rests', () {
    final m = Measure(
      id: 'bar',
      timeSignature: TimeSignature.sixEight,
      notes: [
        hit('a', 0, instrument: 'kick'),
        hit('b', 1440, instrument: 'kick'),
      ],
    );
    final v = StaffRhythm.plan(m, StaffVoicing.handsFeet).voices.single;
    expect(v.tokens.map((t) => t.duration), [1440, 1440]);
    expect(v.tokens.every((t) => !t.isRest), isTrue);
  });
  test('grid changes preserve selected loop, source data and undo; notation settings undo', () {
    final container = ProviderContainer.test();
    addTearDown(container.dispose);
    final editor = container.read(editorControllerProvider.notifier);
    editor.openPattern(score(rhythm([0, 320, 640])));
    editor.setVoicing(StaffVoicing.linear);
    const selected = NoteSelection(measureId: 'bar', noteId: 's640');
    editor.selectNoteRange({selected}, origin: SelectionOrigin.score);
    final before = container.read(editorControllerProvider);
    for (final grid in GridSubdivision.values) {
      editor.setGrid(grid);
      final after = container.read(editorControllerProvider);
      expect(after.loopRange?.endTick, before.loopRange?.endTick);
      expect(selectedNoteSpan(after, {selected})!.loop.endTick, 960);
      expect(
        identical(
          after.pattern.measures.single,
          before.pattern.measures.single,
        ),
        isTrue,
      );
      expect(after.canUndo, before.canUndo);
    }
    editor.setMeasureNotation(
      'bar',
      const NotationSettings(detectTuplets: false),
    );
    expect(
      container
          .read(editorControllerProvider)
          .pattern
          .measures
          .single
          .notation
          .detectTuplets,
      isFalse,
    );
    editor.undo();
    expect(
      container
          .read(editorControllerProvider)
          .pattern
          .measures
          .single
          .notation
          .detectTuplets,
      isTrue,
    );
    editor.redo();
    expect(
      container
          .read(editorControllerProvider)
          .pattern
          .measures
          .single
          .notation
          .detectTuplets,
      isFalse,
    );
  });
  test('hidden-instrument projection reuses notation across grid changes', () {
    final p = score(
      Measure(
        id: 'bar',
        timeSignature: TimeSignature.fourFour,
        notes: [
          hit('s', 0),
          hit('h', 0, instrument: 'hi-hat'),
        ],
        rests: const [
          StaffRest(
            id: 'r',
            instrumentId: 'hi-hat',
            tick: 960,
            durationTicks: 960,
          ),
        ],
      ),
    );
    final before = EditorState.initial(pattern: p)
        .copyWith(visibleInstrumentIds: ['snare']);
    final first = before.scorePattern.measures.single;
    // Hiding a hit row must not discard authored score rests anchored there.
    expect(first.rests.single.id, 'r');
    expect(first.notes.map((n) => n.instrumentId), ['snare']);
    for (final grid in GridSubdivision.values) {
      final after = before.copyWith(
        pattern: p.copyWith(grid: grid),
        grid: grid,
      );
      expect(identical(first, after.scorePattern.measures.single), isTrue);
    }
  });
}
