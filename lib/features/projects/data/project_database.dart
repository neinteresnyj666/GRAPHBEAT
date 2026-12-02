import 'grace_pair_codec.dart';
import '../../editor/domain/entities/notation_settings.dart';

import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import '../../editor/domain/entities/pattern.dart';
import '../../editor/domain/entities/measure.dart';
import '../../editor/domain/entities/note.dart';
import '../../editor/domain/entities/musical_position.dart';
import '../../editor/domain/entities/time_signature.dart';
import '../../editor/domain/entities/instrument.dart';
import '../../editor/domain/entities/grid_subdivision.dart';
import '../../editor/domain/entities/tempo_region.dart';
import '../../editor/domain/entities/instrument_mix.dart';
import '../../editor/domain/entities/instrument_sample.dart';
import '../../editor/domain/entities/pattern_variation.dart';

part 'project_database.g.dart';

final class ProjectSaveConflict implements Exception {
  const ProjectSaveConflict();

  @override
  String toString() =>
      'A newer version of this project is in the library. '
      'Export this draft as a project file to keep a separate copy.';
}

/// Метаданные проекта; музыка хранится отдельно в Bars и Hits.
class Projects extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  IntColumn get tempo => integer()();
  TextColumn get grid => text().withDefault(const Constant('sixteenth'))();
  TextColumn get tempoRegions => text().withDefault(const Constant('[]'))();
  TextColumn get kit => text().withDefault(const Constant('[]'))();
  TextColumn get mix => text().withDefault(const Constant('{}'))();
  TextColumn get samples => text().withDefault(const Constant('{}'))();
  TextColumn get variations => text().withDefault(const Constant('[]'))();
  BoolColumn get favorite => boolean().withDefault(const Constant(false))();
  TextColumn get collection => text().nullable()();
  TextColumn get style => text().nullable()();
  IntColumn get difficulty => integer().nullable()();
  DateTimeColumn get created => dateTime()();
  DateTimeColumn get modified => dateTime()();
  IntColumn get revision => integer().withDefault(const Constant(0))();
  @override
  Set<Column> get primaryKey => {id};
}

/// Порядок тактов хранится в position, а не кодируется в ID.
class Bars extends Table {
  TextColumn get notation => text().withDefault(const Constant('{}'))();
  TextColumn get id => text()();
  TextColumn get projectId =>
      text().references(Projects, #id, onDelete: KeyAction.cascade)();
  IntColumn get position => integer()();
  IntColumn get numerator => integer()();
  IntColumn get denominator => integer()();
  TextColumn get sectionName => text().nullable()();
  TextColumn get teacherNote => text().nullable()();
  @override
  Set<Column> get primaryKey => {id};
}

/// События такта: instrument ID, относительные тики и выразительность.
class Hits extends Table {
  TextColumn get id => text()();
  TextColumn get barId =>
      text().references(Bars, #id, onDelete: KeyAction.cascade)();
  TextColumn get instrument => text()();
  IntColumn get tick => integer()();
  IntColumn get duration => integer()();
  IntColumn get velocity => integer()();
  TextColumn get articulation => text()();
  TextColumn get technique => text().withDefault(const Constant('standard'))();
  TextColumn get graceGroup => text().nullable()();
  TextColumn get rollSpec => text().nullable()();
  TextColumn get sticking => text().nullable()();
  TextColumn get beamDirective =>
      text().withDefault(const Constant('automatic'))();
  TextColumn get dynamicMark => text().nullable()();
  TextColumn get dynamicGroupId => text().nullable()();
  IntColumn get dynamicBaseVelocity => integer().nullable()();
  IntColumn get articulationBaseVelocity => integer().nullable()();
  TextColumn get articulationBaseArticulation => text().nullable()();
  TextColumn get stemDirection => text().nullable()();
  IntColumn get importedVoice => integer().nullable()();
  IntColumn get importedStaffPosition => integer().nullable()();
  TextColumn get linearStemDirection => text().nullable()();
  BoolColumn get tieToNext => boolean().withDefault(const Constant(false))();
  TextColumn get teacherComment => text().nullable()();
  TextColumn get exactTime => text().nullable()();
  BoolColumn get durationIsExplicit =>
      boolean().withDefault(const Constant(false))();
  @override
  Set<Column> get primaryKey => {id};
}

class RestEvents extends Table {
  TextColumn get id => text()();
  TextColumn get barId =>
      text().references(Bars, #id, onDelete: KeyAction.cascade)();
  TextColumn get instrument => text()();
  IntColumn get tick => integer()();
  IntColumn get duration => integer()();
  @override
  Set<Column> get primaryKey => {id};
}

/// Local learning history, kept separate from editable music projects.
class DictationSessions extends Table {
  TextColumn get id => text()();
  DateTimeColumn get completedAt => dateTime()();
  IntColumn get tempo => integer()();
  IntColumn get numerator => integer()();
  IntColumn get denominator => integer()();
  IntColumn get bars => integer()();
  IntColumn get repeats => integer()();
  IntColumn get scorePercent => integer()();
  IntColumn get correctHits => integer()();
  IntColumn get expectedHits => integer()();
  IntColumn get earlyCount => integer()();
  IntColumn get lateCount => integer()();
  IntColumn get missedCount => integer()();
  IntColumn get extraCount => integer()();
  RealColumn get toleranceMilliseconds => real()();
  TextColumn get durations => text()();
  BoolColumn get includeRests => boolean()();
  BoolColumn get accentsAndSyncopation => boolean()();
  RealColumn get density => real()();
  TextColumn get targetOnsets => text()();
  TextColumn get responseOnsets => text()();
  @override
  Set<Column> get primaryKey => {id};
}

/// A completed groove-practice visit; kept outside the editable project.
class PracticeSessions extends Table {
  TextColumn get id => text()();
  DateTimeColumn get completedAt => dateTime()();
  TextColumn get projectName => text()();
  IntColumn get firstMeasure => integer()();
  IntColumn get lastMeasure => integer()();
  IntColumn get startingTempo => integer()();
  IntColumn get endingTempo => integer()();
  IntColumn get cleanSets => integer()();
  IntColumn get repeatsPerSet => integer()();
  IntColumn get durationSeconds => integer()();
  TextColumn get mutedInstruments => text()();
  BoolColumn get progressiveReveal => boolean()();
  @override
  Set<Column> get primaryKey => {id};
}

/// A compact, immutable snapshot of one completed rhythm exercise.
class DictationSessionRecord {
  const DictationSessionRecord({
    required this.id,
    required this.completedAt,
    required this.tempo,
    required this.numerator,
    required this.denominator,
    required this.bars,
    required this.repeats,
    required this.scorePercent,
    required this.correctHits,
    required this.expectedHits,
    required this.earlyCount,
    required this.lateCount,
    required this.missedCount,
    required this.extraCount,
    required this.toleranceMilliseconds,
    required this.durations,
    required this.includeRests,
    required this.accentsAndSyncopation,
    required this.density,
    required this.targetOnsets,
    required this.responseOnsets,
  });

  final String id;
  final DateTime completedAt;
  final int tempo;
  final int numerator;
  final int denominator;
  final int bars;
  final int repeats;
  final int scorePercent;
  final int correctHits;
  final int expectedHits;
  final int earlyCount;
  final int lateCount;
  final int missedCount;
  final int extraCount;
  final double toleranceMilliseconds;
  final List<String> durations;
  final bool includeRests;
  final bool accentsAndSyncopation;
  final double density;
  final List<int> targetOnsets;
  final List<double> responseOnsets;
}

class PracticeSessionRecord {
  const PracticeSessionRecord({
    required this.id,
    required this.completedAt,
    required this.projectName,
    required this.firstMeasure,
    required this.lastMeasure,
    required this.startingTempo,
    required this.endingTempo,
    required this.cleanSets,
    required this.repeatsPerSet,
    required this.durationSeconds,
    required this.mutedInstruments,
    required this.progressiveReveal,
  });

  final String id;
  final DateTime completedAt;
  final String projectName;
  final int firstMeasure;
  final int lastMeasure;
  final int startingTempo;
  final int endingTempo;
  final int cleanSets;
  final int repeatsPerSet;
  final int durationSeconds;
  final List<String> mutedInstruments;
  final bool progressiveReveal;
}

/// Нормализованная библиотека с транзакционным сохранением и schema version.
@DriftDatabase(
  tables: [
    Projects,
    Bars,
    Hits,
    RestEvents,
    DictationSessions,
    PracticeSessions,
  ],
)
class ProjectDatabase extends _$ProjectDatabase {
  ProjectDatabase([QueryExecutor? executor])
    : super(
        executor ??
            driftDatabase(
              name: 'ostinato',
              web: DriftWebOptions(
                sqlite3Wasm: Uri.parse('sqlite3.wasm'),
                driftWorker: Uri.parse('drift_worker.js'),
                onResult: (result) {
                  if (result.chosenImplementation ==
                      WasmStorageImplementation.inMemory) {
                    throw StateError(
                      'Persistent storage is unavailable in this browser. Open a regular browser window with local storage enabled.',
                    );
                  }
                },
              ),
            ),
      );

  @override
  int get schemaVersion => 33;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    onUpgrade: (m, from, to) async {
      if (from < 2) await m.addColumn(projects, projects.grid);
      if (from < 3) await m.addColumn(hits, hits.beamDirective);
      if (from < 4) await m.addColumn(projects, projects.tempoRegions);
      if (from < 5) await m.addColumn(projects, projects.kit);
      if (from < 6) await m.addColumn(bars, bars.sectionName);
      if (from < 7) {
        await m.addColumn(projects, projects.favorite);
        await m.addColumn(projects, projects.collection);
      }
      if (from < 8) await m.createTable(dictationSessions);
      if (from < 9) await m.createTable(practiceSessions);
      if (from < 10) await m.addColumn(projects, projects.mix);
      if (from < 11) await m.addColumn(projects, projects.samples);
      if (from < 12) await m.addColumn(projects, projects.variations);
      if (from < 13) {
        await m.addColumn(projects, projects.style);
        await m.addColumn(projects, projects.difficulty);
      }
      if (from < 14) await m.addColumn(bars, bars.teacherNote);
      if (from < 15) await m.addColumn(hits, hits.teacherComment);
      if (from < 16) await m.addColumn(hits, hits.technique);
      if (from < 17 && !await _hasColumn('hits', 'grace_group')) {
        await m.addColumn(hits, hits.graceGroup);
      }
      if (from < 18 && !await _hasColumn('hits', 'roll_spec')) {
        await m.addColumn(hits, hits.rollSpec);
      }
      if (from < 19 && !await _hasColumn('hits', 'sticking')) {
        await m.addColumn(hits, hits.sticking);
      }
      if (from < 20 && !await _hasColumn('hits', 'exact_time')) {
        await m.addColumn(hits, hits.exactTime);
      }
      // Remove the unused column left by an earlier experimental build while
      // preserving the user's existing bars and notes.
      if (from < 22 && await _hasColumn('bars', 'tuplets')) {
        await customStatement('ALTER TABLE bars DROP COLUMN tuplets');
      }
      if (from < 24 && !await _hasColumn('hits', 'dynamic_mark')) {
        await m.addColumn(hits, hits.dynamicMark);
      }
      if (from < 25 && !await _hasColumn('hits', 'stem_direction')) {
        await m.addColumn(hits, hits.stemDirection);
      }
      if (from < 27 && !await _hasColumn('bars', 'notation')) {
        await m.addColumn(bars, bars.notation);
      }
      if (from < 28) {
        if (!await _hasColumn('hits', 'dynamic_group_id')) {
          await m.addColumn(hits, hits.dynamicGroupId);
        }
        if (!await _hasColumn('hits', 'dynamic_base_velocity')) {
          await m.addColumn(hits, hits.dynamicBaseVelocity);
        }
        if (!await _hasColumn('hits', 'articulation_base_velocity')) {
          await m.addColumn(hits, hits.articulationBaseVelocity);
        }
      }
      if (from < 29 &&
          !await _hasColumn('hits', 'articulation_base_articulation')) {
        await m.addColumn(hits, hits.articulationBaseArticulation);
      }
      if (from < 33 && !await _hasColumn('hits', 'imported_voice')) {
        await m.addColumn(hits, hits.importedVoice);
      }
      if (from < 32 && !await _hasColumn('hits', 'imported_staff_position')) {
        await m.addColumn(hits, hits.importedStaffPosition);
      }
      if (from < 31 && !await _hasColumn('hits', 'tie_to_next')) {
        await m.addColumn(hits, hits.tieToNext);
      }
      if (from < 30 && !await _hasColumn('hits', 'linear_stem_direction')) {
        await m.addColumn(hits, hits.linearStemDirection);
      }
      if (from < 26) {
        if (!await _hasColumn('hits', 'duration_is_explicit')) {
          await m.addColumn(hits, hits.durationIsExplicit);
        }
        if ((await customSelect(
          "SELECT name FROM sqlite_master WHERE type='table' AND name='rest_events'",
        ).get()).isEmpty) {
          await m.createTable(restEvents);
        }
      }
      if (from < 23 && !await _hasColumn('projects', 'revision')) {
        await m.addColumn(projects, projects.revision);
      }
    },
    beforeOpen: (_) => customStatement('PRAGMA foreign_keys = ON'),
  );

  /// Возвращает метаданные библиотеки по убыванию modified, без загрузки всех нот.
  Future<List<Project>> listProjects({bool favoritesOnly = false}) {
    final query = select(projects)
      ..orderBy([(p) => OrderingTerm.desc(p.modified)]);
    if (favoritesOnly) query.where((p) => p.favorite);
    return query.get();
  }

  /// Returns meters per library project without decoding its notes or samples.
  Future<Map<String, Set<String>>> listProjectMeters() async {
    final rows = await customSelect(
      'SELECT project_id, numerator, denominator FROM bars '
      'ORDER BY project_id, position',
    ).get();
    final Map<String, Set<String>> meters = <String, Set<String>>{};
    for (final row in rows) {
      final String projectId = row.read<String>('project_id');
      final int numerator = row.read<int>('numerator');
      final int denominator = row.read<int>('denominator');
      meters
          .putIfAbsent(projectId, () => <String>{})
          .add('$numerator/$denominator');
    }
    return Map<String, Set<String>>.unmodifiable(<String, Set<String>>{
      for (final MapEntry<String, Set<String>> entry in meters.entries)
        entry.key: Set<String>.unmodifiable(entry.value),
    });
  }

  Future<void> setFavorite(String id, bool favorite) =>
      (update(projects)..where((p) => p.id.equals(id))).write(
        ProjectsCompanion(favorite: Value(favorite)),
      );

  Future<void> setCollection(String id, String? collection) {
    final String? normalized = collection?.trim();
    return (update(projects)..where((p) => p.id.equals(id))).write(
      ProjectsCompanion(
        collection: Value(
          normalized == null || normalized.isEmpty ? null : normalized,
        ),
      ),
    );
  }

  Future<void> setLibraryMetadata(
    String id, {
    required String? style,
    required int? difficulty,
  }) {
    final String? normalized = style?.trim();
    return (update(projects)..where((p) => p.id.equals(id))).write(
      ProjectsCompanion(
        style: Value(normalized?.isEmpty ?? true ? null : normalized),
        difficulty: Value(difficulty?.clamp(1, 5)),
      ),
    );
  }

  Future<void> saveDictationSession(DictationSessionRecord record) async {
    await into(dictationSessions).insert(
      DictationSessionsCompanion.insert(
        id: record.id,
        completedAt: record.completedAt,
        tempo: record.tempo,
        numerator: record.numerator,
        denominator: record.denominator,
        bars: record.bars,
        repeats: record.repeats,
        scorePercent: record.scorePercent,
        correctHits: record.correctHits,
        expectedHits: record.expectedHits,
        earlyCount: record.earlyCount,
        lateCount: record.lateCount,
        missedCount: record.missedCount,
        extraCount: record.extraCount,
        toleranceMilliseconds: record.toleranceMilliseconds,
        durations: jsonEncode(record.durations),
        includeRests: record.includeRests,
        accentsAndSyncopation: record.accentsAndSyncopation,
        density: record.density,
        targetOnsets: jsonEncode(record.targetOnsets),
        responseOnsets: jsonEncode(record.responseOnsets),
      ),
    );
  }

  Future<List<DictationSession>> listDictationSessions({int limit = 50}) =>
      (select(dictationSessions)
            ..orderBy([(s) => OrderingTerm.desc(s.completedAt)])
            ..limit(limit.clamp(1, 200)))
          .get();

  Future<void> savePracticeSession(PracticeSessionRecord record) =>
      into(practiceSessions).insert(
        PracticeSessionsCompanion.insert(
          id: record.id,
          completedAt: record.completedAt,
          projectName: record.projectName,
          firstMeasure: record.firstMeasure,
          lastMeasure: record.lastMeasure,
          startingTempo: record.startingTempo,
          endingTempo: record.endingTempo,
          cleanSets: record.cleanSets,
          repeatsPerSet: record.repeatsPerSet,
          durationSeconds: record.durationSeconds,
          mutedInstruments: jsonEncode(record.mutedInstruments),
          progressiveReveal: record.progressiveReveal,
        ),
      );

  Future<List<PracticeSession>> listPracticeSessions({int limit = 50}) =>
      (select(practiceSessions)
            ..orderBy([(s) => OrderingTerm.desc(s.completedAt)])
            ..limit(limit.clamp(1, 200)))
          .get();

  /// Атомарно upsert проекта и заменяет его такты/ноты. При ошибке транзакция откатывается.
  Future<void> save(DrumPattern pattern) async {
    await _save(pattern);
  }

  Future<int> saveRevision(DrumPattern pattern, int? expectedRevision) =>
      _save(pattern, verifyRevision: true, expectedRevision: expectedRevision);

  Future<int> _save(
    DrumPattern pattern, {
    bool verifyRevision = false,
    int? expectedRevision,
  }) => transaction(() async {
    final Project? current = await (select(
      projects,
    )..where((project) => project.id.equals(pattern.id))).getSingleOrNull();
    if (verifyRevision && current?.revision != expectedRevision) {
      throw const ProjectSaveConflict();
    }
    final int revision = (current?.revision ?? 0) + 1;
    await into(projects).insertOnConflictUpdate(
      ProjectsCompanion.insert(
        id: pattern.id,
        name: pattern.name,
        tempo: pattern.tempo,
        grid: Value(pattern.grid.name),
        tempoRegions: Value(
          jsonEncode([
            for (final TempoRegion region in pattern.tempoRegions)
              {
                'startTick': region.startTick,
                'endTick': region.endTick,
                'bpm': region.bpm,
              },
          ]),
        ),
        kit: Value(jsonEncode(pattern.effectiveKitInstrumentIds)),
        mix: Value(
          jsonEncode(<String, Object>{
            for (final entry in pattern.instrumentMix.entries)
              if (entry.value != InstrumentMixSettings.defaults)
                entry.key: entry.value.toJson(),
          }),
        ),
        samples: Value(
          jsonEncode(<String, Object>{
            for (final entry in pattern.instrumentSamples.entries)
              entry.key: entry.value.toJson(),
          }),
        ),
        variations: Value(
          jsonEncode({
            'activeId': pattern.activeVariationId,
            'items': [
              for (final PatternVariation variation in pattern.variations)
                {
                  'id': variation.id,
                  'name': variation.name,
                  'notesByMeasure': <String, Object>{
                    for (final MapEntry<String, List<DrumNote>> entry
                        in variation.notesByMeasureId.entries)
                      entry.key: [
                        for (final DrumNote note in entry.value)
                          {
                            'id': note.id,
                            'instrument': note.instrumentId,
                            'tick': note.tick,
                            'duration': note.durationTicks,
                            if (note.durationIsExplicit)
                              'durationIsExplicit': true,
                            if (_encodeExactTimeMap(note)
                                case final Map<String, Object> exactTime)
                              'exactTime': exactTime,
                            'velocity': note.velocity,
                            'articulation': note.articulation.name,
                            'technique': note.technique.name,
                            if (note.sticking != null)
                              'sticking': note.sticking!.name,
                            if (note.graceGroup != null)
                              'graceGroup': _encodeGraceGroup(note.graceGroup!),
                            if (note.roll != null)
                              'roll': _encodeRollSpec(note.roll!),
                            'beamDirective': note.beamDirective.name,
                            if (note.stemDirection != StemDirection.automatic)
                              'stemDirection': note.stemDirection.name,
                            if (note.tieToNext) 'tieToNext': true,
                            if (note.importedVoice != null)
                              'importedVoice': note.importedVoice,
                            if (note.importedStaffPosition != null)
                              'importedStaffPosition':
                                  note.importedStaffPosition,
                            if (note.linearStemDirection != null)
                              'linearStemDirection':
                                  note.linearStemDirection!.name,
                            if (note.dynamicMark != DynamicMark.none)
                              'dynamicMark': note.dynamicMark.name,
                            if (note.dynamicGroupId != null)
                              'dynamicGroupId': note.dynamicGroupId,
                            if (note.dynamicBaseVelocity != null)
                              'dynamicBaseVelocity': note.dynamicBaseVelocity,
                            if (note.articulationBaseVelocity != null)
                              'articulationBaseVelocity':
                                  note.articulationBaseVelocity,
                            if (note.articulationBaseArticulation != null)
                              'articulationBaseArticulation':
                                  note.articulationBaseArticulation!.name,
                            if (note.teacherComment != null)
                              'teacherComment': note.teacherComment,
                          },
                      ],
                  },
                },
            ],
          }),
        ),
        created: pattern.createdAt,
        modified: pattern.modifiedAt,
        revision: Value(revision),
      ),
    );
    await (delete(bars)..where((b) => b.projectId.equals(pattern.id))).go();
    for (var i = 0; i < pattern.measures.length; i++) {
      final bar = pattern.measures[i];
      await into(bars).insert(
        BarsCompanion.insert(
          id: bar.id,
          projectId: pattern.id,
          position: i,
          notation: Value(jsonEncode(bar.notation.toJson())),
          numerator: bar.timeSignature.numerator,
          denominator: bar.timeSignature.denominator,
          sectionName: Value(bar.sectionName),
          teacherNote: Value(bar.teacherNote),
        ),
      );
      await batch(
        (b) => b.insertAll(hits, [
          for (final n in bar.notes)
            HitsCompanion.insert(
              id: n.id,
              barId: bar.id,
              instrument: n.instrumentId,
              tick: n.tick,
              duration: n.durationTicks,
              durationIsExplicit: Value(n.durationIsExplicit),
              exactTime: Value(_encodeExactNoteTime(n)),
              velocity: n.velocity,
              articulation: n.articulation.name,
              technique: Value(n.technique.name),
              graceGroup: Value(
                n.graceGroup == null
                    ? null
                    : jsonEncode(_encodeGraceGroup(n.graceGroup!)),
              ),
              rollSpec: Value(
                n.roll == null ? null : jsonEncode(_encodeRollSpec(n.roll!)),
              ),
              sticking: Value(n.sticking?.name),
              beamDirective: Value(n.beamDirective.name),
              dynamicMark: Value(
                n.dynamicMark == DynamicMark.none ? null : n.dynamicMark.name,
              ),
              dynamicGroupId: Value(n.dynamicGroupId),
              dynamicBaseVelocity: Value(n.dynamicBaseVelocity),
              articulationBaseVelocity: Value(n.articulationBaseVelocity),
              articulationBaseArticulation: Value(
                n.articulationBaseArticulation?.name,
              ),
              stemDirection: Value(
                n.stemDirection == StemDirection.automatic
                    ? null
                    : n.stemDirection.name,
              ),
              linearStemDirection: Value(n.linearStemDirection?.name),
              tieToNext: Value(n.tieToNext),
              importedStaffPosition: Value(n.importedStaffPosition),
              importedVoice: Value(n.importedVoice),
              teacherComment: Value(n.teacherComment),
            ),
        ]),
      );
      if (bar.rests.isNotEmpty) {
        await batch(
          (b) => b.insertAll(restEvents, [
            for (final StaffRest rest in bar.rests)
              RestEventsCompanion.insert(
                id: rest.id,
                barId: bar.id,
                instrument: rest.instrumentId,
                tick: rest.tick,
                duration: rest.durationTicks,
              ),
          ]),
        );
      }
    }
    return revision;
  });

  /// Читает согласованный снимок в транзакции; отсутствующий ID вызывает ошибку getSingle.
  Future<DrumPattern> load(String id) async => (await loadRevision(id)).pattern;

  Future<({DrumPattern pattern, int revision})> loadRevision(
    String id,
  ) => transaction(() async {
    final p = await (select(
      projects,
    )..where((p) => p.id.equals(id))).getSingle();
    final rows =
        await (select(bars)
              ..where((b) => b.projectId.equals(id))
              ..orderBy([(b) => OrderingTerm.asc(b.position)]))
            .get();
    final hitsByBar = <String, List<Hit>>{};
    final restsByBar = <String, List<RestEvent>>{};
    if (rows.isNotEmpty) {
      final barIds = rows.map((bar) => bar.id).toList(growable: false);
      final noteRows = await (select(
        hits,
      )..where((hit) => hit.barId.isIn(barIds))).get();
      for (final note in noteRows) {
        hitsByBar.putIfAbsent(note.barId, () => <Hit>[]).add(note);
      }
      final restRows = await (select(
        restEvents,
      )..where((rest) => rest.barId.isIn(barIds))).get();
      for (final rest in restRows) {
        restsByBar.putIfAbsent(rest.barId, () => <RestEvent>[]).add(rest);
      }
    }
    final measures = <Measure>[];
    for (final b in rows) {
      final List<Hit> notes = hitsByBar[b.id] ?? const <Hit>[];
      measures.add(
        Measure(
          id: b.id,
          timeSignature: TimeSignature(b.numerator, b.denominator),
          notation: NotationSettings.fromJson(jsonDecode(b.notation)),
          sectionName: b.sectionName,
          teacherNote: b.teacherNote,
          notes: [
            for (final n in notes)
              DrumNote(
                id: n.id,
                instrumentId: DrumKit.canonicalId(n.instrument),
                tick: n.tick,
                durationTicks: n.duration,
                exactPosition: _decodeExactNoteTime(n.exactTime)?.$1,
                exactDuration: _decodeExactNoteTime(n.exactTime)?.$2,
                durationIsExplicit: n.durationIsExplicit,
                velocity: n.velocity,
                articulation: _decodeStoredArticulation(
                  n.articulation,
                  DrumKit.canonicalId(n.instrument),
                ),
                technique: _decodeStoredTechnique(
                  n.technique,
                  instrumentId: DrumKit.canonicalId(n.instrument),
                  legacyArticulation: n.articulation,
                ),
                graceGroup: _decodeStoredGraceGroup(n.graceGroup),
                roll: _decodeStoredRollSpec(n.rollSpec),
                sticking: n.sticking == null
                    ? null
                    : StickingHand.values.byName(n.sticking!),
                beamDirective: BeamDirective.values.byName(n.beamDirective),
                dynamicMark: n.dynamicMark == null
                    ? DynamicMark.none
                    : DynamicMark.values.byName(n.dynamicMark!),
                dynamicGroupId: n.dynamicGroupId,
                dynamicBaseVelocity: n.dynamicBaseVelocity,
                articulationBaseVelocity: n.articulationBaseVelocity,
                articulationBaseArticulation:
                    n.articulationBaseArticulation == null
                    ? null
                    : NoteArticulation.values.byName(
                        n.articulationBaseArticulation!,
                      ),
                stemDirection: n.stemDirection == null
                    ? StemDirection.automatic
                    : StemDirection.values.byName(n.stemDirection!),
                tieToNext: n.tieToNext,
                importedStaffPosition: n.importedStaffPosition,
                importedVoice: n.importedVoice,
                linearStemDirection: n.linearStemDirection == null
                    ? null
                    : StemDirection.values.byName(n.linearStemDirection!),
                teacherComment: n.teacherComment,
              ),
          ],
          rests: [
            for (final RestEvent rest
                in restsByBar[b.id] ?? const <RestEvent>[])
              StaffRest(
                id: rest.id,
                instrumentId: DrumKit.canonicalId(rest.instrument),
                tick: rest.tick,
                durationTicks: rest.duration,
              ),
          ],
        ),
      );
    }
    final List<dynamic> tempoRows = jsonDecode(p.tempoRegions) as List<dynamic>;
    final List<TempoRegion> tempoRegions = <TempoRegion>[
      for (final dynamic row in tempoRows)
        TempoRegion(
          startTick: row['startTick'] as int,
          endTick: row['endTick'] as int,
          bpm: row['bpm'] as int,
        ),
    ];
    final List<String>? kitInstrumentIds;
    if (p.kit == '[]' || p.kit.isEmpty) {
      kitInstrumentIds = null;
    } else {
      final dynamic decodedKit = jsonDecode(p.kit);
      if (decodedKit is! List ||
          decodedKit.any((dynamic id) => id is! String)) {
        throw const FormatException('Invalid stored project kit.');
      }
      kitInstrumentIds = decodedKit
          .cast<String>()
          .map(DrumKit.canonicalId)
          .toSet()
          .toList();
    }
    final Map<String, InstrumentMixSettings> instrumentMix =
        <String, InstrumentMixSettings>{};
    final dynamic decodedMix = jsonDecode(p.mix);
    if (decodedMix is! Map) {
      throw const FormatException('Invalid stored project mix.');
    }
    for (final entry in decodedMix.entries) {
      if (entry.key is! String ||
          DrumKit.byId(DrumKit.canonicalId(entry.key as String)) == null) {
        throw const FormatException('Invalid stored project mix instrument.');
      }
      instrumentMix[DrumKit.canonicalId(entry.key as String)] =
          InstrumentMixSettings.fromJson(entry.value);
    }
    final Map<String, InstrumentSample> instrumentSamples =
        <String, InstrumentSample>{};
    final dynamic decodedSamples = jsonDecode(p.samples);
    if (decodedSamples is! Map) {
      throw const FormatException('Invalid stored project samples.');
    }
    for (final entry in decodedSamples.entries) {
      if (entry.key is! String ||
          DrumKit.byId(DrumKit.canonicalId(entry.key as String)) == null ||
          !(kitInstrumentIds ?? const <String>[]).contains(
            DrumKit.canonicalId(entry.key as String),
          )) {
        throw const FormatException(
          'Invalid stored project sample instrument.',
        );
      }
      instrumentSamples[DrumKit.canonicalId(entry.key as String)] =
          InstrumentSample.fromJson(entry.value);
    }
    final dynamic decodedVariationPayload = jsonDecode(p.variations);
    final dynamic decodedVariations = decodedVariationPayload is List
        ? decodedVariationPayload
        : decodedVariationPayload is Map
        ? decodedVariationPayload['items']
        : null;
    if (decodedVariations is! List) {
      throw const FormatException('Invalid stored project variations.');
    }
    final List<PatternVariation> variations = <PatternVariation>[];
    for (final dynamic rawVariation in decodedVariations) {
      if (rawVariation is! Map ||
          rawVariation['id'] is! String ||
          rawVariation['name'] is! String ||
          rawVariation['notesByMeasure'] is! Map) {
        throw const FormatException('Invalid stored project variation.');
      }
      final Map<String, List<DrumNote>> notesByMeasure =
          <String, List<DrumNote>>{};
      for (final MapEntry<dynamic, dynamic> entry
          in (rawVariation['notesByMeasure'] as Map).entries) {
        if (entry.key is! String || entry.value is! List) {
          throw const FormatException('Invalid stored variation notes.');
        }
        notesByMeasure[entry.key as String] = <DrumNote>[
          for (final dynamic rawNote in entry.value as List)
            if (rawNote is Map &&
                rawNote['id'] is String &&
                rawNote['instrument'] is String &&
                rawNote['tick'] is int &&
                rawNote['duration'] is int &&
                rawNote['velocity'] is int &&
                rawNote['articulation'] is String &&
                rawNote['beamDirective'] is String)
              DrumNote(
                id: rawNote['id'] as String,
                instrumentId: DrumKit.canonicalId(
                  rawNote['instrument'] as String,
                ),
                tick: rawNote['tick'] as int,
                durationTicks: rawNote['duration'] as int,
                exactPosition: _decodeExactTimeMap(rawNote['exactTime'])?.$1,
                exactDuration: _decodeExactTimeMap(rawNote['exactTime'])?.$2,
                velocity: rawNote['velocity'] as int,
                articulation: _decodeStoredArticulation(
                  rawNote['articulation'] as String,
                  DrumKit.canonicalId(rawNote['instrument'] as String),
                ),
                technique: _decodeStoredTechnique(
                  rawNote['technique'] as String? ?? 'standard',
                  instrumentId: DrumKit.canonicalId(
                    rawNote['instrument'] as String,
                  ),
                  legacyArticulation: rawNote['articulation'] as String?,
                ),
                graceGroup: _decodeStoredGraceGroup(rawNote['graceGroup']),
                roll: _decodeStoredRollSpec(rawNote['roll']),
                sticking: rawNote['sticking'] is String
                    ? StickingHand.values.byName(rawNote['sticking'] as String)
                    : null,
                beamDirective: BeamDirective.values.byName(
                  rawNote['beamDirective'] as String,
                ),
                dynamicMark: rawNote['dynamicMark'] is String
                    ? DynamicMark.values.byName(
                        rawNote['dynamicMark'] as String,
                      )
                    : DynamicMark.none,
                dynamicGroupId: rawNote['dynamicGroupId'] as String?,
                dynamicBaseVelocity: rawNote['dynamicBaseVelocity'] as int?,
                articulationBaseVelocity:
                    rawNote['articulationBaseVelocity'] as int?,
                articulationBaseArticulation:
                    rawNote['articulationBaseArticulation'] is String
                    ? NoteArticulation.values.byName(
                        rawNote['articulationBaseArticulation'] as String,
                      )
                    : null,
                stemDirection: rawNote['stemDirection'] is String
                    ? StemDirection.values.byName(
                        rawNote['stemDirection'] as String,
                      )
                    : StemDirection.automatic,
                tieToNext: rawNote['tieToNext'] == true,
                importedStaffPosition: rawNote['importedStaffPosition'] as int?,
                importedVoice: rawNote['importedVoice'] as int?,
                linearStemDirection: rawNote['linearStemDirection'] is String
                    ? StemDirection.values.byName(
                        rawNote['linearStemDirection'] as String,
                      )
                    : null,
                teacherComment: rawNote['teacherComment'] as String?,
              )
            else
              (throw const FormatException('Invalid stored variation note.')),
        ];
      }
      variations.add(
        PatternVariation(
          id: rawVariation['id'] as String,
          name: rawVariation['name'] as String,
          notesByMeasureId: notesByMeasure,
        ),
      );
    }
    final String? activeVariationId = decodedVariationPayload is Map
        ? decodedVariationPayload['activeId'] as String?
        : null;
    final pattern = DrumPattern(
      id: p.id,
      name: p.name,
      tempo: p.tempo,
      grid: GridSubdivision.values.byName(p.grid),
      tempoRegions: tempoRegions,
      kitInstrumentIds: kitInstrumentIds,
      instrumentMix: instrumentMix,
      instrumentSamples: instrumentSamples,
      variations: variations,
      activeVariationId: activeVariationId,
      measures: measures,
      createdAt: p.created,
      modifiedAt: p.modified,
    );
    return (pattern: pattern, revision: p.revision);
  });

  /// Удаляет проект и зависимые строки через foreign-key cascade. В текущем UI не вызывается.
  Future<void> remove(String id) async {
    await (delete(projects)..where((p) => p.id.equals(id))).go();
  }

  Future<bool> _hasColumn(String table, String column) async {
    final rows = await customSelect('PRAGMA table_info($table)').get();
    return rows.any((row) => row.read<String>('name') == column);
  }
}

String? _encodeExactNoteTime(DrumNote note) {
  final Map<String, Object>? value = _encodeExactTimeMap(note);
  return value == null ? null : jsonEncode(value);
}

Map<String, Object>? _encodeExactTimeMap(DrumNote note) {
  if (note.musicalPosition.isWholeTick && note.musicalDuration.isWholeTick) {
    return null;
  }
  return <String, Object>{
    'position': note.musicalPosition.toJson(),
    'duration': note.musicalDuration.toJson(),
  };
}

(MusicalPosition, MusicalPosition)? _decodeExactNoteTime(String? encoded) {
  if (encoded == null || encoded.isEmpty) return null;
  return _decodeExactTimeMap(jsonDecode(encoded));
}

(MusicalPosition, MusicalPosition)? _decodeExactTimeMap(Object? encoded) {
  if (encoded == null) return null;
  if (encoded is String) return _decodeExactNoteTime(encoded);
  if (encoded is! Map ||
      encoded['position'] == null ||
      encoded['duration'] == null) {
    throw const FormatException('Invalid stored exact note time.');
  }
  final MusicalPosition position = MusicalPosition.fromJson(
    encoded['position'],
  );
  final MusicalPosition duration = MusicalPosition.fromJson(
    encoded['duration'],
  );
  if (position.numerator < 0 || duration.numerator <= 0) {
    throw const FormatException('Invalid stored exact note time.');
  }
  return (position, duration);
}

Object _encodeGraceGroup(GraceGroup group) => <String, Object>{
  'kind': group.kind.name,
  if (group.gainScale != null) 'gainScale': group.gainScale!,
  if (group.useHitVelocity) 'useHitVelocity': true,
  if (group.principalDelayTicks != 0)
    'principalDelayTicks': group.principalDelayTicks,
  if (group.pair != null) 'pair': GracePairCodec.encode(group.pair!),
  'hits': <Object>[
    for (final GraceHit hit in group.hits)
      <String, Object>{
        'id': hit.id,
        'instrument': hit.instrumentId,
        'delay': hit.delayTicksBefore,
        'velocity': hit.velocity,
        if (hit.sticking != null) 'sticking': hit.sticking!.name,
        'articulation': hit.articulation.name,
        'technique': hit.technique.name,
      },
  ],
};

Object? _encodeRollSpec(RollSpec? roll) => roll == null
    ? null
    : <String, Object>{
        'kind': roll.kind.name,
        'slashes': roll.slashes,
        'expanded': roll.expanded,
        if (roll.writtenDurationTicks != null)
          'writtenDuration': roll.writtenDurationTicks!,
        'lead': roll.lead.name,
        if (roll.sourcePair != null)
          'sourcePair': GracePairCodec.encode(roll.sourcePair!),
      };

RollSpec? _decodeStoredRollSpec(Object? encoded) {
  if (encoded == null || encoded == '') return null;
  final dynamic raw = encoded is String ? jsonDecode(encoded) : encoded;
  if (raw is! Map ||
      raw['slashes'] is! int ||
      raw['slashes'] < 1 ||
      raw['slashes'] > 3 ||
      (raw['expanded'] != null && raw['expanded'] is! bool) ||
      (raw['writtenDuration'] != null &&
          (raw['writtenDuration'] is! int || raw['writtenDuration'] <= 0))) {
    throw const FormatException('Invalid measured roll specification.');
  }
  return RollSpec(
    kind: RollKind.values.byName(raw['kind'] as String? ?? 'doubleStroke'),
    slashes: raw['slashes'] as int,
    expanded: raw['expanded'] == true,
    writtenDurationTicks: raw['writtenDuration'] as int?,
    sourcePair: GracePairCodec.decode(raw['sourcePair']),
    lead: raw['lead'] == 'left' ? StickingLead.left : StickingLead.right,
  );
}

GraceGroup? _decodeStoredGraceGroup(Object? encoded) {
  if (encoded == null || encoded == '') return null;
  final dynamic raw = encoded is String ? jsonDecode(encoded) : encoded;
  if (raw is! Map || raw['kind'] is! String || raw['hits'] is! List) {
    throw const FormatException('Invalid stored grace group.');
  }
  final kinds = GraceGroupKind.values.where((kind) => kind.name == raw['kind']);
  if (kinds.isEmpty) return null;
  final kind = kinds.single;
  final List<GraceHit> hits = <GraceHit>[
    for (final dynamic item in raw['hits'] as List<dynamic>)
      if (item is Map &&
          item['instrument'] is String &&
          item['delay'] is int &&
          item['velocity'] is int)
        GraceHit(
          id:
              item['id'] as String? ??
              'grace-${item['instrument']}-${item['delay']}',
          instrumentId: DrumKit.canonicalId(item['instrument'] as String),
          delayTicksBefore: item['delay'] as int,
          velocity: item['velocity'] as int,
          sticking: item['sticking'] == null
              ? null
              : StickingHand.values.byName(item['sticking'] as String),
          articulation: _decodeStoredArticulation(
            item['articulation'] as String? ?? 'normal',
            DrumKit.canonicalId(item['instrument'] as String),
          ),
          technique: _decodeStoredTechnique(
            item['technique'] as String? ?? 'standard',
            instrumentId: DrumKit.canonicalId(item['instrument'] as String),
            legacyArticulation: item['articulation'] as String?,
          ),
        )
      else
        (throw const FormatException('Invalid stored grace hit.')),
  ];
  return GraceGroup(
    kind: kind,
    gainScale: (raw['gainScale'] as num?)?.toDouble(),
    useHitVelocity: raw['useHitVelocity'] == true,
    principalDelayTicks: raw['principalDelayTicks'] as int? ?? 0,
    hits: hits,
    pair: GracePairCodec.decode(raw['pair']),
  );
}

NoteArticulation _decodeStoredArticulation(String raw, String instrumentId) {
  if (raw == 'open' && DrumKit.byId(instrumentId)?.isHiHat == true) {
    return NoteArticulation.normal;
  }
  try {
    return NoteArticulation.values.byName(raw);
  } on ArgumentError {
    throw const FormatException('Invalid stored articulation.');
  }
}

DrumTechnique _decodeStoredTechnique(
  String raw, {
  String? instrumentId,
  String? legacyArticulation,
}) {
  if (raw == DrumTechnique.standard.name &&
      legacyArticulation == NoteArticulation.open.name &&
      instrumentId != 'pedal-hi-hat' &&
      DrumKit.byId(instrumentId ?? '')?.isHiHat == true) {
    return DrumTechnique.open;
  }
  if (raw == 'deadStroke') return DrumTechnique.standard;
  try {
    return DrumTechnique.values.byName(raw);
  } on ArgumentError {
    // Older project-library entries may contain techniques that were removed
    // from the current model. Keep the project loadable and retain the hit as
    // a standard technique instead of failing the entire library decode.
    return DrumTechnique.standard;
  }
}
