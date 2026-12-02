import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/features/editor/domain/entities/grid_subdivision.dart';
import 'package:ostinato/features/editor/domain/entities/instrument.dart';
import 'package:ostinato/features/editor/domain/entities/musical_position.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/domain/entities/measure.dart';
import 'package:ostinato/features/editor/domain/entities/pattern.dart';
import 'package:ostinato/features/editor/domain/entities/notation_settings.dart';
import 'package:ostinato/features/editor/domain/entities/staff_voicing.dart';
import 'package:ostinato/features/editor/domain/entities/tempo_region.dart';
import 'package:ostinato/features/editor/domain/entities/triplet_feel.dart';
import 'package:ostinato/features/editor/domain/services/rhythmic_performance.dart';
import 'package:ostinato/features/editor/domain/services/staff_rhythm.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_controller.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_state.dart';
import 'package:ostinato/features/projects/data/pattern_codec.dart';
import 'package:ostinato/features/projects/data/project_database.dart';
import 'package:ostinato/features/playback/domain/drum_samples.dart';
import 'package:ostinato/features/playback/domain/pattern_audio.dart';

import '../fixtures/linear_stem_example.dart';
import 'notation_plan_test.dart' show signature;

final straight = linearStemExample().copyWith(
  measures: [
    linearStemExample().measures.single.copyWith(
      notes: [
        for (var i = 0; i < 3; i++)
          DrumNote(
            id: 'n$i',
            instrumentId: 'snare',
            tick: i * 480,
            durationTicks: 480,
            durationIsExplicit: true,
          ),
      ],
    ),
  ],
);
void select(
  EditorController c,
  Iterable<String> ids, {
  String bar = 'stem-bar',
}) => c.selectNotes(
  [for (final id in ids) NoteSelection(measureId: bar, noteId: id)],
  origin: SelectionOrigin.scoreObjects,
  range: null,
);
List<int> pcmAttacks(DrumPattern p) {
  final wav = PatternAudio.render(
    p,
    bank: {
      DrumSamples.keyFor(p.measures.first.notes.first): Float32List.fromList([
        1,
        0,
      ]),
    },
  );
  final data = ByteData.sublistView(wav);
  return [
    for (var i = 44; i < wav.length; i += 2)
      if (data.getInt16(i, Endian.little) != 0) (i - 44) ~/ 2,
  ];
}

void main() {
  test(
    'deleting the last triplet member restores straight note and rest entry',
    () {
      final box = ProviderContainer.test();
      final c = box.read(editorControllerProvider.notifier)
        ..openPattern(straight.copyWith(grid: GridSubdivision.sixteenth));
      final snare = DrumKit.requireById('snare');
      final barId = straight.measures.single.id;
      Measure bar() => box.read(editorControllerProvider).selectedMeasure;
      select(c, ['n0', 'n1']);
      expect(c.makeSelectedTriplets(), isNull);
      expect(bar().notation.tuplets.single.memberIds, ['n0', 'n1']);
      c.removeNote(measureId: barId, noteId: 'n1');
      expect(bar().notation.tuplets, hasLength(1));
      c.removeNote(measureId: barId, noteId: 'n0');
      expect(bar().notation.tuplets, isEmpty);
      c.undo();
      expect(bar().notation.tuplets, hasLength(1));
      c.redo();
      c.addScoreNote(
        measureId: barId,
        instrument: snare,
        tick: 240,
        durationTicks: 240,
      );
      expect(
        bar().notes.singleWhere((note) => note.id != 'n2').musicalPosition,
        MusicalPosition.fromTicks(240),
      );
      expect(
        c.addScoreRest(
          measureId: barId,
          voiceAnchor: snare,
          tick: 480,
          durationTicks: 240,
        ),
        isTrue,
      );
      expect(bar().rests.single.durationTicks, 240);
      for (final mode in StaffVoicing.values) {
        expect(
          StaffRhythm.plan(bar(), mode).voices.expand((v) => v.tuplets),
          isEmpty,
        );
      }
    },
  );

  test(
    'retiring a legacy musical entry grid leaves separate local grids intact',
    () {
      final box = ProviderContainer.test();
      final c = box.read(editorControllerProvider.notifier)
        ..openPattern(straight);
      select(c, ['n0', 'n1', 'n2']);
      expect(c.makeSelectedTuplet(3, 2), isNull);
      final bar = box.read(editorControllerProvider).selectedMeasure;
      final grid = TupletHint(
        start: MusicalPosition.fromTicks(1920),
        baseDuration: 480,
        localGrid: true,
      );
      final edited = bar.copyWith(
        notation: bar.notation.copyWith(inputGrids: [grid]),
      );
      final cleared = edited.copyWith(notes: []);
      expect(cleared.notation.tuplets, isEmpty);
      expect(cleared.notation.inputGrids, [grid]);
      expect(
        StaffRhythm.plan(
          cleared,
          StaffVoicing.linear,
        ).voices.expand((v) => v.tuplets),
        isEmpty,
      );
    },
  );

  test('triplet command changes real events and audio, survives all grids and undo', () {
    final box = ProviderContainer.test();
    final c = box.read(editorControllerProvider.notifier)
      ..openPattern(straight);
    select(c, ['n0', 'n1', 'n2']);
    expect(c.makeSelectedTriplets(), isNull);
    final p = box.read(editorControllerProvider).pattern;
    expect(p.measures.single.notes.map((n) => n.tick), [0, 320, 640]);
    expect(p.measures.single.notes.map((n) => n.durationTicks), [
      320,
      320,
      320,
    ]);
    expect(pcmAttacks(p), [0, 8000, 16000]);
    for (final voice in StaffVoicing.values) {
      final original = signature(StaffRhythm.plan(p.measures.single, voice));
      for (final grid in GridSubdivision.values) {
        expect(
          signature(
            StaffRhythm.plan(p.copyWith(grid: grid).measures.single, voice),
          ),
          original,
        );
      }
    }
    c.undo();
    expect(
      box
          .read(editorControllerProvider)
          .pattern
          .measures
          .single
          .notes
          .map((n) => n.tick),
      [0, 480, 960],
    );
    c.redo();
    expect(
      box.read(editorControllerProvider).pattern.measures.single.notes[1].tick,
      320,
    );
  });
  test('one attack is invalid and leaves neighbours untouched', () {
    final box = ProviderContainer.test();
    final c = box.read(editorControllerProvider.notifier)
      ..openPattern(straight);
    select(c, ['n0']);
    final before = box.read(editorControllerProvider).pattern;
    expect(c.makeSelectedTriplets(), isNotNull);
    expect(box.read(editorControllerProvider).pattern, same(before));
  });
  test('two attacks become a real triplet with a final rest on every grid and voice', () {
    final box = ProviderContainer.test();
    addTearDown(box.dispose);
    final c = box.read(editorControllerProvider.notifier)
      ..openPattern(straight);
    select(c, ['n0', 'n1']);
    expect(c.makeSelectedTriplets(), isNull);
    final p = box.read(editorControllerProvider).pattern;
    expect(p.measures.single.notes.map((n) => n.tick), [0, 320, 960]);
    expect(p.measures.single.notes.take(2).map((n) => n.durationTicks), [
      320,
      320,
    ]);
    expect(
      p.measures.single.notes.last,
      same(straight.measures.single.notes.last),
    );
    expect(pcmAttacks(p), [0, 8000, 24000]);
    for (final voice in StaffVoicing.values) {
      final plan = StaffRhythm.plan(p.measures.single, voice);
      final rests = plan.voices
          .expand((v) => v.tokens)
          .where((t) => t.triplet && t.isRest && !t.isSpacer);
      expect(
        rests.any(
          (t) => t.tick == 640 && t.duration == 320 && t.baseDuration == 480,
        ),
        isTrue,
      );
      final reference = signature(plan);
      for (final grid in GridSubdivision.values) {
        expect(
          signature(
            StaffRhythm.plan(p.copyWith(grid: grid).measures.single, voice),
          ),
          reference,
        );
      }
    }
    c.undo();
    expect(
      box
          .read(editorControllerProvider)
          .pattern
          .measures
          .single
          .notes
          .map((n) => n.tick),
      [0, 480, 960],
    );
    c.redo();
    expect(
      box.read(editorControllerProvider).pattern.measures.single.notes[1].tick,
      320,
    );
  });
  test('two-note triplet cannot overwrite the final silent slot', () {
    final box = ProviderContainer.test();
    addTearDown(box.dispose);
    final p = straight.copyWith(
      measures: [
        straight.measures.single.copyWith(
          notes: [
            ...straight.measures.single.notes.take(2),
            straight.measures.single.notes.last.copyWith(
              tick: 640,
              durationTicks: 320,
            ),
          ],
        ),
      ],
    );
    final c = box.read(editorControllerProvider.notifier)..openPattern(p);
    select(c, ['n0', 'n1']);
    final before = box.read(editorControllerProvider).pattern;
    expect(c.makeSelectedTriplets(), isNotNull);
    expect(box.read(editorControllerProvider).pattern, same(before));
  });
  test(
    'score time and audio time agree across tempo boundaries inside swing',
    () {
      final p = straight.copyWith(
        tempo: 120,
        tempoRegions: const [
          TempoRegion(startTick: 240, endTick: 3840, bpm: 60),
        ],
        measures: [
          straight.measures.single.copyWith(
            notation: const NotationSettings(
              tripletFeel: TripletFeel.triplet8th,
            ),
          ),
        ],
      );
      final timing = RhythmicPerformance(p);
      expect(timing.secondsAt(p, 240), closeTo(1 / 6, 1e-8));
      expect(timing.secondsAt(p, 480), closeTo(1 / 2, 1e-8));
      for (final tick in [-40, 0, 120, 239, 240, 241, 480, 960, 3840, 4000]) {
        expect(
          timing.tickAtSeconds(timing.secondsAt(p, tick)),
          closeTo(tick, 1e-8),
        );
      }
    },
  );
  test('all six feels have exact ratios, inverse and unchanged notation', () {
    for (final feel in TripletFeel.values) {
      final p = straight.copyWith(
        measures: [
          straight.measures.single.copyWith(
            notation: NotationSettings(tripletFeel: feel),
          ),
        ],
      );
      final performance = RhythmicPerformance(p);
      expect(
        performance.performedTick(feel.unit),
        closeTo(feel.division, 1e-8),
      );
      expect(performance.performedTick(feel.unit * 2), feel.unit * 2);
      for (final t in [0, 60, 120, 240, 360, 480, 720, 960, 1440]) {
        expect(
          performance.scoreTick(performance.performedTick(t)),
          closeTo(t, 1e-8),
        );
      }
      expect(
        signature(StaffRhythm.plan(p.measures.single, StaffVoicing.linear)),
        signature(
          StaffRhythm.plan(straight.measures.single, StaffVoicing.linear),
        ),
      );
      expect(
        performance.secondsAt(p, feel.unit),
        closeTo(feel.division * 60 / (120 * 960), 1e-8),
      );
    }
    final p = straight.copyWith(
      measures: [
        straight.measures.single.copyWith(
          notation: const NotationSettings(tripletFeel: TripletFeel.triplet8th),
        ),
      ],
    );
    expect(pcmAttacks(p), [0, 16000, 24000]);
  });
  test('explicit triplets are not swung again', () {
    final box = ProviderContainer.test();
    final c = box.read(editorControllerProvider.notifier)
      ..openPattern(straight);
    select(c, ['n0', 'n1', 'n2']);
    c.makeSelectedTriplets();
    c.setTripletFeel(TripletFeel.dotted8th);
    final p = box.read(editorControllerProvider).pattern;
    expect(
      [
        for (final n in p.measures.single.notes)
          RhythmicPerformance(p).performedTick(n.tick),
      ],
      [0, 320, 640],
    );
    expect(pcmAttacks(p), [0, 8000, 16000]);
  });
  test('ties retain separate notation but suppress repeated attacks and toggle undoably', () {
    final box = ProviderContainer.test();
    final c = box.read(editorControllerProvider.notifier)
      ..openPattern(straight);
    select(c, ['n0', 'n1', 'n2']);
    expect(c.toggleSelectedTies(), isNull);
    final p = box.read(editorControllerProvider).pattern;
    expect(RhythmicPerformance(p).ties, hasLength(2));
    expect(pcmAttacks(p), [0]);
    expect(p.measures.single.notes.map((n) => n.durationTicks), [
      480,
      480,
      480,
    ]);
    expect(
      StaffRhythm.plan(
        p.measures.single,
        StaffVoicing.linear,
      ).voices.single.tokens.where((t) => !t.isRest).length,
      3,
    );
    expect(c.toggleSelectedTies(), isNull);
    expect(pcmAttacks(box.read(editorControllerProvider).pattern), [
      0,
      12000,
      24000,
    ]);
    c.undo();
    expect(
      RhythmicPerformance(box.read(editorControllerProvider).pattern).ties,
      hasLength(2),
    );
  });
  test('links become inactive after moving a continuation or inserting an intervening hit', () {
    final p = straight.copyWith(
      measures: [
        straight.measures.single.copyWith(
          notes: [
            straight.measures.single.notes[0].copyWith(tieToNext: true),
            straight.measures.single.notes[1].copyWith(tick: 600),
            straight.measures.single.notes[2],
          ],
        ),
      ],
    );
    expect(RhythmicPerformance(p).ties, isEmpty);
    expect(RhythmicPerformance(p).continuations, isEmpty);
  });
  test('feel range restores following measure and single marker inherits', () {
    final p = straight.copyWith(
      measures: [
        for (var i = 0; i < 3; i++)
          Measure(
            id: 'bar$i',
            timeSignature: straight.measures.single.timeSignature,
          ),
      ],
    );
    final box = ProviderContainer.test();
    final c = box.read(editorControllerProvider.notifier)..openPattern(p);
    c.selectMeasure('bar1');
    c.setTripletFeel(TripletFeel.dotted8th);
    var music = box.read(editorControllerProvider).pattern;
    expect(
      [for (var i = 0; i < 3; i++) RhythmicPerformance(music).feelAtMeasure(i)],
      [TripletFeel.none, TripletFeel.dotted8th, TripletFeel.dotted8th],
    );
    c.undo();
    c.selectMeasureSet({'bar0', 'bar1'});
    c.setTripletFeel(TripletFeel.scottish8th);
    music = box.read(editorControllerProvider).pattern;
    expect(
      [for (var i = 0; i < 3; i++) RhythmicPerformance(music).feelAtMeasure(i)],
      [TripletFeel.scottish8th, TripletFeel.scottish8th, TripletFeel.none],
    );
  });
  test('ties and feel survive codec/database', () async {
    final p = PatternCodec.decode(PatternCodec.encode(straight));
    final box = ProviderContainer.test();
    final c = box.read(editorControllerProvider.notifier)..openPattern(p);
    c.setTripletFeel(TripletFeel.scottish16th);
    final ids = box
        .read(editorControllerProvider)
        .pattern
        .measures
        .single
        .notes
        .map((n) => n.id)
        .toList();
    select(
      c,
      ids,
      bar: box.read(editorControllerProvider).pattern.measures.single.id,
    );
    expect(c.toggleSelectedTies(), isNull);
    final saved = box.read(editorControllerProvider).pattern;
    final decoded = PatternCodec.decode(PatternCodec.encode(saved));
    expect(
      decoded.measures.single.notation.tripletFeel,
      TripletFeel.scottish16th,
    );
    expect(RhythmicPerformance(decoded).ties, hasLength(2));
    final db = ProjectDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await db.save(saved);
    final loaded = await db.load(saved.id);
    expect(
      loaded.measures.single.notation.tripletFeel,
      TripletFeel.scottish16th,
    );
    expect(RhythmicPerformance(loaded).ties, hasLength(2));
  });
  test(
    'clipboard preserves complete ties but does not copy an orphan link',
    () {
      final box = ProviderContainer.test();
      final c = box.read(editorControllerProvider.notifier)
        ..openPattern(straight);
      select(c, ['n0', 'n1', 'n2']);
      c.toggleSelectedTies();
      expect(c.copySelectedNotes(), isTrue);
      c.setGridInsertionCursor(measureId: 'stem-bar', tick: 1920);
      expect(c.pasteNotes(), isTrue);
      var p = box.read(editorControllerProvider).pattern;
      expect(RhythmicPerformance(p).ties, hasLength(4));
      c.duplicateMeasure('stem-bar');
      p = box.read(editorControllerProvider).pattern;
      expect(RhythmicPerformance(p).ties, hasLength(8));
      c.openPattern(straight);
      select(c, ['n0', 'n1']);
      c.toggleSelectedTies();
      select(c, ['n0']);
      c.copySelectedNotes();
      c.setGridInsertionCursor(measureId: 'stem-bar', tick: 1920);
      c.pasteNotes();
      expect(
        box
            .read(editorControllerProvider)
            .pattern
            .measures
            .single
            .notes
            .singleWhere((n) => n.tick == 1920)
            .tieToNext,
        isFalse,
      );
    },
  );
  test('forced triplets work with detection disabled without changing another voice', () {
    final bar = straight.measures.single;
    final p = straight.copyWith(
      measures: [
        bar.copyWith(
          notation: const NotationSettings(detectTuplets: false),
          notes: [
            ...bar.notes,
            const DrumNote(
              id: 'foot',
              instrumentId: 'kick',
              tick: 0,
              durationTicks: 960,
              durationIsExplicit: true,
            ),
          ],
        ),
      ],
    );
    final box = ProviderContainer.test();
    final c = box.read(editorControllerProvider.notifier)..openPattern(p);
    select(c, ['n0', 'n1', 'n2']);
    expect(c.makeSelectedTriplets(), isNull);
    final converted = box
        .read(editorControllerProvider)
        .pattern
        .measures
        .single;
    expect(
      converted.noteById('foot'),
      same(p.measures.single.noteById('foot')),
    );
    final plan = StaffRhythm.plan(converted, StaffVoicing.handsFeet);
    expect(plan.voices.first.tuplets, hasLength(1));
    expect(plan.voices.last.tuplets, isEmpty);
  });
}
