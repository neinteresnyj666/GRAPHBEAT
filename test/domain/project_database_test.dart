import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ostinato/features/editor/data/initial_pattern.dart';
import 'package:ostinato/features/editor/domain/entities/instrument_mix.dart';
import 'package:ostinato/features/editor/domain/entities/instrument_sample.dart';
import 'package:ostinato/features/editor/domain/entities/instrument.dart';
import 'package:ostinato/features/editor/domain/entities/measure.dart';
import 'package:ostinato/features/editor/domain/entities/musical_position.dart';
import 'package:ostinato/features/editor/domain/entities/note.dart';
import 'package:ostinato/features/editor/domain/entities/pattern.dart';
import 'package:ostinato/features/editor/domain/entities/time_signature.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_controller.dart';
import 'package:ostinato/features/editor/presentation/controllers/editor_state.dart';
import 'package:ostinato/features/projects/data/pattern_codec.dart';
import 'package:ostinato/features/projects/data/project_database.dart';

void main() {
  test('K/F sticking survives database save and reload', () async {
    final db = ProjectDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final source = createInitialPattern();
    final pattern = source.copyWith(
      kitInstrumentIds: ['kick', 'pedal-hi-hat'],
      measures: [
        source.measures.first.copyWith(
          notes: [
            const DrumNote(
              id: 'k',
              instrumentId: 'kick',
              tick: 0,
              durationTicks: 480,
              sticking: StickingHand.kick,
            ),
            const DrumNote(
              id: 'f',
              instrumentId: 'pedal-hi-hat',
              tick: 480,
              durationTicks: 480,
              sticking: StickingHand.foot,
            ),
          ],
        ),
      ],
    );
    await db.save(pattern);
    final loaded = await db.load(pattern.id);
    expect(loaded.measures.single.notes.map((n) => n.sticking), [
      StickingHand.kick,
      StickingHand.foot,
    ]);
    expect(PatternCodec.encode(loaded), PatternCodec.encode(pattern));
  });
  test('rejects a stale save without replacing the winning notes', () async {
    final db = ProjectDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final original = createInitialPattern();
    final first = await db.saveRevision(original, null);
    final snapshot = await db.loadRevision(original.id);
    expect(snapshot.revision, first);
    final winning = original.copyWith(tempo: 101);
    expect(await db.saveRevision(winning, first), first + 1);
    await expectLater(
      db.saveRevision(original.copyWith(tempo: 103), first),
      throwsA(isA<ProjectSaveConflict>()),
    );
    final reloaded = await db.loadRevision(original.id);
    expect(reloaded.revision, first + 1);
    expect(PatternCodec.encode(reloaded.pattern), PatternCodec.encode(winning));
  });

  test(
    'draft codec preserves project identity without changing portable import',
    () {
      final original = createInitialPattern().copyWith(tempo: 101);
      final payload = PatternCodec.encode(original, pretty: false);
      final draft = PatternCodec.decodeDraft(
        payload,
        id: original.id,
        createdAt: original.createdAt,
        modifiedAt: original.modifiedAt,
      );
      expect(draft.id, original.id);
      expect(draft.createdAt, original.createdAt);
      expect(draft.modifiedAt, original.modifiedAt);
      expect(PatternCodec.encode(draft), PatternCodec.encode(original));
      expect(PatternCodec.decode(payload).id, isNot(original.id));
    },
  );

  test('schema v19 migration adds nullable exact-time metadata', () async {
    final Directory dir = await Directory.systemTemp.createTemp(
      'ostinato-v19-migration-',
    );
    addTearDown(() => dir.delete(recursive: true));
    final File file = File('${dir.path}/projects.sqlite');
    final DrumPattern pattern = createInitialPattern();
    var db = ProjectDatabase(NativeDatabase(file));
    await db.save(pattern);
    await db.customStatement('ALTER TABLE hits DROP COLUMN exact_time');
    await db.customStatement('PRAGMA user_version = 19');
    await db.close();

    db = ProjectDatabase(NativeDatabase(file));
    addTearDown(db.close);
    final DrumPattern restored = await db.load(pattern.id);
    expect(
      restored.measures.first.notes.length,
      pattern.measures.first.notes.length,
    );
    expect(
      restored.measures.first.notes.first.musicalPosition,
      MusicalPosition.fromTicks(restored.measures.first.notes.first.tick),
    );
  });

  test('exact note time survives SQLite save and reopen', () async {
    final DrumPattern original = createInitialPattern();
    final Measure first = original.measures.first;
    final DrumNote kick = first.notes.firstWhere(
      (DrumNote note) => note.instrumentId == 'kick',
    );
    final DrumNote exact = kick.copyWith(
      tick: 334,
      durationTicks: 320,
      exactPosition: MusicalPosition(1001, 3),
      exactDuration: MusicalPosition(961, 3),
    );
    final DrumPattern pattern = original.copyWith(
      measures: <Measure>[
        first.copyWith(
          notes: <DrumNote>[
            for (final DrumNote note in first.notes)
              if (note.id == kick.id) exact else note,
          ],
        ),
        ...original.measures.skip(1),
      ],
    );
    final ProjectDatabase db = ProjectDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await db.save(pattern);

    final DrumNote restored = (await db.load(pattern.id)).measures.first
        .noteById(kick.id)!;
    expect(restored.musicalPosition, MusicalPosition(1001, 3));
    expect(restored.musicalDuration, MusicalPosition(961, 3));
  });

  test('schema v18 migration adds sticking metadata safely', () async {
    final Directory dir = await Directory.systemTemp.createTemp(
      'ostinato-v18-migration-',
    );
    addTearDown(() => dir.delete(recursive: true));
    final File file = File('${dir.path}/projects.sqlite');
    final DrumPattern pattern = createInitialPattern();
    var db = ProjectDatabase(NativeDatabase(file));
    await db.save(pattern);
    await db.customStatement('ALTER TABLE hits DROP COLUMN sticking');
    await db.customStatement('PRAGMA user_version = 18');
    await db.close();

    db = ProjectDatabase(NativeDatabase(file));
    addTearDown(db.close);
    final DrumPattern restored = await db.load(pattern.id);
    final DrumNote snare = restored.measures.first.noteAt('snare', 960)!;
    final DrumPattern updated = restored.copyWith(
      measures: [
        restored.measures.first.copyWith(
          notes: [
            for (final DrumNote note in restored.measures.first.notes)
              note.id == snare.id
                  ? note.copyWith(sticking: StickingHand.right)
                  : note,
          ],
        ),
        ...restored.measures.skip(1),
      ],
    );
    await db.save(updated);
    expect(
      (await db.load(pattern.id)).measures.first.noteAt('snare', 960)!.sticking,
      StickingHand.right,
    );
  });

  test('library meter metadata covers mixed-time projects', () async {
    final original = createInitialPattern();
    final pattern = original.copyWith(
      measures: <Measure>[
        original.measures.first,
        original.measures.last.copyWith(
          timeSignature: TimeSignature.sixEight,
          notes: const [],
        ),
      ],
    );
    final ProjectDatabase db = ProjectDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await db.save(pattern);

    expect(await db.listProjectMeters(), <String, Set<String>>{
      pattern.id: <String>{'4/4', '6/8'},
    });
  });

  test('alternate variations survive local database save and reopen', () async {
    final container = ProviderContainer.test();
    addTearDown(container.dispose);
    final controller = container.read(editorControllerProvider.notifier);
    controller.newPattern('Local variations');
    final String measureId = container
        .read(editorControllerProvider)
        .selectedMeasureId;
    controller.createVariation();
    controller.addNote(measureId: measureId, instrument: DrumKit.kick, tick: 0);
    final EditorState state = container.read(editorControllerProvider);
    final pattern = state.pattern;
    final dir = await Directory.systemTemp.createTemp('ostinato-variations-');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/projects.sqlite');
    var db = ProjectDatabase(NativeDatabase(file));
    await db.save(pattern);
    await db.close();
    db = ProjectDatabase(NativeDatabase(file));
    addTearDown(db.close);
    final restored = await db.load(pattern.id);
    expect(PatternCodec.encode(restored), PatternCodec.encode(pattern));
  });

  test(
    'schema v11 migration adds variations without losing project data',
    () async {
      final Directory dir = await Directory.systemTemp.createTemp(
        'ostinato-v11-migration-',
      );
      addTearDown(() => dir.delete(recursive: true));
      final File file = File('${dir.path}/projects.sqlite');
      final pattern = createInitialPattern();
      var db = ProjectDatabase(NativeDatabase(file));
      await db.save(pattern);
      await db.customStatement('ALTER TABLE projects DROP COLUMN variations');
      await db.customStatement('ALTER TABLE projects DROP COLUMN style');
      await db.customStatement('ALTER TABLE projects DROP COLUMN difficulty');
      await db.customStatement('ALTER TABLE bars DROP COLUMN teacher_note');
      await db.customStatement('ALTER TABLE hits DROP COLUMN teacher_comment');
      await db.customStatement(
        "UPDATE hits SET articulation = 'open' WHERE technique = 'open'",
      );
      await db.customStatement('ALTER TABLE hits DROP COLUMN technique');
      await db.customStatement('PRAGMA user_version = 11');
      await db.close();

      db = ProjectDatabase(NativeDatabase(file));
      addTearDown(db.close);
      final restored = await db.load(pattern.id);
      expect(restored.totalNotes, pattern.totalNotes);
      expect(restored.variations, isEmpty);
      expect(PatternCodec.encode(restored), PatternCodec.encode(pattern));
    },
  );

  test('schema v13 migration adds measure teacher notes safely', () async {
    final Directory dir = await Directory.systemTemp.createTemp(
      'ostinato-v13-migration-',
    );
    addTearDown(() => dir.delete(recursive: true));
    final File file = File('${dir.path}/projects.sqlite');
    final DrumPattern pattern = createInitialPattern();
    var db = ProjectDatabase(NativeDatabase(file));
    await db.save(pattern);
    await db.customStatement('ALTER TABLE bars DROP COLUMN teacher_note');
    await db.customStatement('ALTER TABLE hits DROP COLUMN teacher_comment');
    await db.customStatement(
      "UPDATE hits SET articulation = 'open' WHERE technique = 'open'",
    );
    await db.customStatement('ALTER TABLE hits DROP COLUMN technique');
    await db.customStatement('PRAGMA user_version = 13');
    await db.close();

    db = ProjectDatabase(NativeDatabase(file));
    addTearDown(db.close);
    final DrumPattern restored = await db.load(pattern.id);
    expect(restored.totalNotes, pattern.totalNotes);
    expect(
      restored.measures.every((measure) => measure.teacherNote == null),
      isTrue,
    );
  });

  test(
    'normalized SQLite survives closing and reopening, updates and cascades',
    () async {
      final dir = await Directory.systemTemp.createTemp('ostinato-test-');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/projects.sqlite');
      final pattern = createInitialPattern().copyWith(
        measures: [
          createInitialPattern().measures.first.copyWith(
            sectionName: 'Verse',
            teacherNote: 'Play the snare softer here.',
            notes: [
              for (final DrumNote note
                  in createInitialPattern().measures.first.notes)
                note.instrumentId == 'snare'
                    ? note.copyWith(
                        technique: DrumTechnique.sideStick,
                        graceGroup: GraceGroup(
                          kind: GraceGroupKind.flam,
                          hits: <GraceHit>[
                            const GraceHit(
                              id: 'database-grace',
                              instrumentId: 'snare',
                              delayTicksBefore: 120,
                              velocity: 62,
                            ),
                          ],
                        ),
                        roll: const RollSpec(
                          kind: RollKind.doubleStroke,
                          strokeCount: 4,
                          lead: StickingLead.left,
                        ),
                        sticking: StickingHand.right,
                      )
                    : note,
            ],
          ),
          createInitialPattern().measures.last.copyWith(sectionName: 'Verse'),
        ],
        kitInstrumentIds: <String>[
          'cowbell',
          'kick',
          'hi-hat',
          'snare',
          'high-tom',
        ],
        instrumentMix: const <String, InstrumentMixSettings>{
          'kick': InstrumentMixSettings(gain: .85, muted: true),
        },
        instrumentSamples: <String, InstrumentSample>{
          'kick': InstrumentSample(
            name: 'portable-kick.wav',
            wavBase64: base64Encode(_tinyPcmWav()),
          ),
        },
      );
      var db = ProjectDatabase(NativeDatabase(file));
      await db.save(pattern);
      await db.close();
      db = ProjectDatabase(NativeDatabase(file));
      addTearDown(db.close);
      expect(
        PatternCodec.encode(await db.load(pattern.id)),
        PatternCodec.encode(pattern),
      );
      final renamed = pattern.copyWith(
        name: 'Persisted',
        measures: [pattern.measures.first],
      );
      await db.save(renamed);
      expect((await db.listProjects()).single.name, 'Persisted');
      expect((await db.select(db.bars).get()).length, 1);
      expect((await db.select(db.hits).get()).length, renamed.totalNotes);
      await db.remove(pattern.id);
      expect(await db.listProjects(), isEmpty);
      expect(await db.select(db.hits).get(), isEmpty);
    },
  );

  test('favorite and collection metadata survive music saves', () async {
    final db = ProjectDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final pattern = createInitialPattern();
    await db.save(pattern);
    await db.setFavorite(pattern.id, true);
    await db.setCollection(pattern.id, 'Lessons');
    await db.setLibraryMetadata(pattern.id, style: 'Funk', difficulty: 3);
    await db.save(pattern.copyWith(name: 'Updated'));
    final project = (await db.listProjects()).single;
    expect(project.favorite, isTrue);
    expect(project.collection, 'Lessons');
    expect(project.style, 'Funk');
    expect(project.difficulty, 3);
    expect(await db.listProjects(favoritesOnly: true), hasLength(1));
    await db.setFavorite(pattern.id, false);
    expect(await db.listProjects(favoritesOnly: true), isEmpty);
  });

  test(
    'schema v12 adds library classification without losing projects',
    () async {
      final Directory dir = await Directory.systemTemp.createTemp(
        'ostinato-v12-migration-',
      );
      addTearDown(() => dir.delete(recursive: true));
      final File file = File('${dir.path}/projects.sqlite');
      final pattern = createInitialPattern();
      var db = ProjectDatabase(NativeDatabase(file));
      await db.save(pattern);
      await db.customStatement('ALTER TABLE projects DROP COLUMN style');
      await db.customStatement('ALTER TABLE projects DROP COLUMN difficulty');
      await db.customStatement('ALTER TABLE bars DROP COLUMN teacher_note');
      await db.customStatement('ALTER TABLE hits DROP COLUMN teacher_comment');
      await db.customStatement(
        "UPDATE hits SET articulation = 'open' WHERE technique = 'open'",
      );
      await db.customStatement('ALTER TABLE hits DROP COLUMN technique');
      await db.customStatement('PRAGMA user_version = 12');
      await db.close();

      db = ProjectDatabase(NativeDatabase(file));
      addTearDown(db.close);
      final Project restored = (await db.listProjects()).single;
      expect(restored.name, pattern.name);
      expect(restored.style, isNull);
      expect(restored.difficulty, isNull);
      expect((await db.load(pattern.id)).totalNotes, pattern.totalNotes);
    },
  );

  test(
    'dictation history is stored independently and listed newest first',
    () async {
      final db = ProjectDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final DateTime now = DateTime.utc(2026, 11, 12, 12);
      DictationSessionRecord record(String id, DateTime completedAt) =>
          DictationSessionRecord(
            id: id,
            completedAt: completedAt,
            tempo: 92,
            numerator: 4,
            denominator: 4,
            bars: 1,
            repeats: 1,
            scorePercent: 80,
            correctHits: 4,
            expectedHits: 5,
            earlyCount: 1,
            lateCount: 0,
            missedCount: 1,
            extraCount: 0,
            toleranceMilliseconds: 80,
            durations: const <String>['quarter', 'eighth'],
            includeRests: true,
            accentsAndSyncopation: false,
            density: .5,
            targetOnsets: const <int>[0, 960, 1920, 2880, 3840],
            responseOnsets: const <double>[0, 975, 2880, 3840],
          );
      await db.saveDictationSession(record('older', now));
      await db.saveDictationSession(
        record('newer', now.add(const Duration(minutes: 1))),
      );
      final List<DictationSession> sessions = await db.listDictationSessions();
      expect(sessions.map((session) => session.id), <String>['newer', 'older']);
      expect(sessions.first.targetOnsets, '[0,960,1920,2880,3840]');
      expect(sessions.first.responseOnsets, '[0.0,975.0,2880.0,3840.0]');
      expect(sessions.first.scorePercent, 80);
    },
  );

  test(
    'practice sessions persist their range, tempo progress and mutes',
    () async {
      final db = ProjectDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final completed = DateTime.utc(2026, 11, 12, 13);
      await db.savePracticeSession(
        PracticeSessionRecord(
          id: 'practice-one',
          completedAt: completed,
          projectName: 'Test groove',
          firstMeasure: 2,
          lastMeasure: 4,
          startingTempo: 80,
          endingTempo: 92,
          cleanSets: 6,
          repeatsPerSet: 4,
          durationSeconds: 125,
          mutedInstruments: const <String>['kick', 'snare'],
          progressiveReveal: true,
        ),
      );
      final List<PracticeSession> sessions = await db.listPracticeSessions();
      expect(sessions, hasLength(1));
      expect(sessions.single.projectName, 'Test groove');
      expect(sessions.single.firstMeasure, 2);
      expect(sessions.single.endingTempo, 92);
      expect(sessions.single.mutedInstruments, '["kick","snare"]');
      expect(sessions.single.progressiveReveal, isTrue);
    },
  );

  test('note-level teacher comments persist in the project database', () async {
    final ProjectDatabase db = ProjectDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final DrumPattern base = createInitialPattern();
    final Measure first = base.measures.first;
    final DrumPattern annotated = base.copyWith(
      measures: <Measure>[
        first.copyWith(
          notes: <DrumNote>[
            first.notes.first.copyWith(teacherComment: 'Use a lighter touch.'),
            ...first.notes.skip(1),
          ],
        ),
        ...base.measures.skip(1),
      ],
    );
    await db.save(annotated);
    final DrumPattern restored = await db.load(annotated.id);
    expect(
      restored.measures.first.notes.first.teacherComment,
      'Use a lighter touch.',
    );
  });

  test(
    'schema v8 migration adds practice history without changing grooves',
    () async {
      final Directory dir = await Directory.systemTemp.createTemp(
        'ostinato-v8-migration-',
      );
      addTearDown(() => dir.delete(recursive: true));
      final File file = File('${dir.path}/projects.sqlite');
      final pattern = createInitialPattern();
      var db = ProjectDatabase(NativeDatabase(file));
      await db.save(pattern);
      await db.customStatement('DROP TABLE practice_sessions');
      await db.customStatement('ALTER TABLE projects DROP COLUMN mix');
      await db.customStatement('ALTER TABLE projects DROP COLUMN samples');
      await db.customStatement('ALTER TABLE projects DROP COLUMN variations');
      await db.customStatement('ALTER TABLE projects DROP COLUMN style');
      await db.customStatement('ALTER TABLE projects DROP COLUMN difficulty');
      await db.customStatement('ALTER TABLE bars DROP COLUMN teacher_note');
      await db.customStatement('ALTER TABLE hits DROP COLUMN teacher_comment');
      await db.customStatement(
        "UPDATE hits SET articulation = 'open' WHERE technique = 'open'",
      );
      await db.customStatement('ALTER TABLE hits DROP COLUMN technique');
      await db.customStatement('PRAGMA user_version = 8');
      await db.close();

      db = ProjectDatabase(NativeDatabase(file));
      addTearDown(db.close);
      expect((await db.load(pattern.id)).totalNotes, pattern.totalNotes);
      expect(await db.listPracticeSessions(), isEmpty);
    },
  );

  test(
    'schema v4 migrates without discarding projects or their notes',
    () async {
      final Directory dir = await Directory.systemTemp.createTemp(
        'ostinato-v4-migration-',
      );
      addTearDown(() => dir.delete(recursive: true));
      final File file = File('${dir.path}/projects.sqlite');
      final pattern = createInitialPattern();
      var db = ProjectDatabase(NativeDatabase(file));
      await db.save(pattern);
      // Re-create the exact v4 shape: preserve project data but remove the v5
      // and v6 columns and reset SQLite's schema marker before reopening.
      await db.customStatement('ALTER TABLE projects DROP COLUMN kit');
      await db.customStatement('ALTER TABLE bars DROP COLUMN section_name');
      await db.customStatement('ALTER TABLE projects DROP COLUMN favorite');
      await db.customStatement('ALTER TABLE projects DROP COLUMN collection');
      await db.customStatement('ALTER TABLE projects DROP COLUMN mix');
      await db.customStatement('ALTER TABLE projects DROP COLUMN samples');
      await db.customStatement('ALTER TABLE projects DROP COLUMN variations');
      await db.customStatement('ALTER TABLE projects DROP COLUMN style');
      await db.customStatement('ALTER TABLE projects DROP COLUMN difficulty');
      await db.customStatement('ALTER TABLE bars DROP COLUMN teacher_note');
      await db.customStatement('ALTER TABLE hits DROP COLUMN teacher_comment');
      await db.customStatement(
        "UPDATE hits SET articulation = 'open' WHERE technique = 'open'",
      );
      await db.customStatement('ALTER TABLE hits DROP COLUMN technique');
      await db.customStatement('PRAGMA user_version = 4');
      await db.close();

      db = ProjectDatabase(NativeDatabase(file));
      addTearDown(db.close);
      final restored = await db.load(pattern.id);
      expect(restored.totalNotes, pattern.totalNotes);
      expect(restored.kitInstrumentIds, containsAll(pattern.kitInstrumentIds));
      expect(PatternCodec.encode(restored), PatternCodec.encode(pattern));
    },
  );
}

Uint8List _tinyPcmWav() {
  final Uint8List bytes = Uint8List(48);
  final ByteData data = ByteData.sublistView(bytes);
  void tag(int offset, String value) {
    for (var i = 0; i < 4; i++) {
      bytes[offset + i] = value.codeUnitAt(i);
    }
  }

  tag(0, 'RIFF');
  data.setUint32(4, 40, Endian.little);
  tag(8, 'WAVE');
  tag(12, 'fmt ');
  data.setUint32(16, 16, Endian.little);
  data.setUint16(20, 1, Endian.little);
  data.setUint16(22, 1, Endian.little);
  data.setUint32(24, 48000, Endian.little);
  data.setUint32(28, 96000, Endian.little);
  data.setUint16(32, 2, Endian.little);
  data.setUint16(34, 16, Endian.little);
  tag(36, 'data');
  data.setUint32(40, 4, Endian.little);
  data.setInt16(44, 0, Endian.little);
  data.setInt16(46, 0, Endian.little);
  return bytes;
}
