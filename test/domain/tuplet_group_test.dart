import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/features/editor/data/initial_pattern.dart';
import 'package:ostinato/features/editor/domain/entities/measure.dart';
import 'package:ostinato/features/editor/domain/entities/musical_position.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/domain/entities/pattern.dart';
import 'package:ostinato/features/editor/domain/entities/tuplet_group.dart';
import 'package:ostinato/features/projects/data/pattern_codec.dart';
import 'package:ostinato/features/projects/data/project_database.dart';

void main() {
  test('legacy tuplet JSON defaults to equal slot durations', () {
    final TupletGroup restored = TupletGroup.fromJson(<String, Object>{
      'id': 'legacy',
      'start': <String, Object>{'numerator': 0, 'denominator': 1},
      'actual': 3,
      'normal': 2,
      'unitTicks': 480,
      'members': <String>['n1'],
    });
    expect(restored.durationPolicy, TupletDurationPolicy.slotValues);
  });

  test(
    'tuplet groups retain exact X:Y data and stable member links in JSON',
    () {
      final DrumPattern source = _patternWithTuplet();
      final String encoded = PatternCodec.encode(source);
      final DrumPattern restored = PatternCodec.decode(encoded);
      final TupletGroup group = restored.measures.first.tuplets.single;

      expect(group.actualCount, 7);
      expect(group.normalCount, 4);
      expect(group.normalUnitTicks, 480);
      expect(group.durationPolicy, TupletDurationPolicy.preserveMemberValues);
      expect(group.start, MusicalPosition.fromTicks(0));
      expect(
        group.memberNoteIds.toSet(),
        restored.measures.first.notes.map((DrumNote note) => note.id).toSet(),
      );
      expect(
        restored.measures.first.notes[1].musicalPosition,
        MusicalPosition(1920, 7),
      );
      expect(PatternCodec.encode(restored), encoded);
    },
  );

  test('tuplet groups survive SQLite save and reopen', () async {
    final DrumPattern source = _patternWithTuplet();
    final ProjectDatabase db = ProjectDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await db.save(source);

    final DrumPattern restored = await db.load(source.id);
    expect(restored.measures.first.tuplets.single.id, 't1');
    expect(restored.measures.first.tuplets.single.memberNoteIds, ['n1', 'n2']);
    expect(
      restored.measures.first.tuplets.single.durationPolicy,
      TupletDurationPolicy.preserveMemberValues,
    );
    expect(
      restored.measures.first.notes[1].musicalPosition,
      MusicalPosition(1920, 7),
    );
  });

  test(
    'schema v20 migration adds empty tuplet metadata to existing bars',
    () async {
      final Directory dir = await Directory.systemTemp.createTemp(
        'ostinato-v20-migration-',
      );
      addTearDown(() => dir.delete(recursive: true));
      final File file = File('${dir.path}/projects.sqlite');
      final DrumPattern source = createInitialPattern();
      var db = ProjectDatabase(NativeDatabase(file));
      await db.save(source);
      await db.customStatement('PRAGMA user_version = 20');
      await db.close();

      db = ProjectDatabase(NativeDatabase(file));
      addTearDown(db.close);
      final DrumPattern restored = await db.load(source.id);
      expect(restored.measures.first.tuplets, isEmpty);
    },
  );

  test('measure rejects tuplet events outside exact rhythmic slots', () {
    final DrumPattern source = createInitialPattern();
    final Measure measure = source.measures.first;
    final List<DrumNote> notes = <DrumNote>[
      const DrumNote(
        id: 'n1',
        instrumentId: 'kick',
        tick: 0,
        durationTicks: 100,
      ),
      const DrumNote(
        id: 'n2',
        instrumentId: 'snare',
        tick: 250,
        durationTicks: 100,
      ),
    ];
    expect(
      () => measure.copyWith(
        notes: notes,
        tuplets: <TupletGroup>[
          TupletGroup(
            id: 't1',
            start: MusicalPosition.fromTicks(0),
            actualCount: 3,
            normalCount: 2,
            normalUnitTicks: 480,
            memberNoteIds: const <String>['n1', 'n2'],
          ),
        ],
      ),
      throwsArgumentError,
    );
  });

  test('removing one member drops the now-incomplete tuplet group', () {
    final Measure measure = _patternWithTuplet().measures.first;
    final DrumNote remaining = measure.noteById('n1')!;
    final Measure edited = measure.copyWith(notes: <DrumNote>[remaining]);
    expect(edited.tuplets, isEmpty);
  });
}

DrumPattern _patternWithTuplet() {
  final DrumPattern source = createInitialPattern();
  final Measure template = source.measures.first;
  final DrumNote first = DrumNote(
    id: 'n1',
    instrumentId: 'kick',
    tick: 0,
    durationTicks: 274,
    exactDuration: MusicalPosition(1920, 7),
  );
  final DrumNote second = DrumNote(
    id: 'n2',
    instrumentId: 'snare',
    tick: 274,
    durationTicks: 274,
    exactPosition: MusicalPosition(1920, 7),
    exactDuration: MusicalPosition(1920, 7),
  );
  final Measure measure = template.copyWith(
    notes: <DrumNote>[first, second],
    tuplets: <TupletGroup>[
      TupletGroup(
        id: 't1',
        start: MusicalPosition.fromTicks(0),
        actualCount: 7,
        normalCount: 4,
        normalUnitTicks: 480,
        memberNoteIds: const <String>['n1', 'n2'],
        durationPolicy: TupletDurationPolicy.preserveMemberValues,
      ),
    ],
  );
  return source.copyWith(
    measures: <Measure>[measure, ...source.measures.skip(1)],
  );
}
