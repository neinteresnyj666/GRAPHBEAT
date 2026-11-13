import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import '../../editor/domain/entities/pattern.dart';
import '../../editor/domain/entities/measure.dart';
import '../../editor/domain/entities/note.dart';
import '../../editor/domain/entities/musical_position.dart';
import '../../editor/domain/entities/time_signature.dart';
import '../../editor/domain/entities/grid_subdivision.dart';
import '../../editor/domain/entities/tempo_region.dart';
import '../../editor/domain/entities/instrument_mix.dart';
import '../../editor/domain/entities/instrument_sample.dart';
import '../../editor/domain/entities/instrument.dart';
import '../../editor/domain/entities/pattern_variation.dart';
import '../../editor/domain/entities/tuplet_group.dart';

part 'project_database.g.dart';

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
  @override
  Set<Column> get primaryKey => {id};
}

/// Порядок тактов хранится в position, а не кодируется в ID.
class Bars extends Table {
  TextColumn get id => text()();
  TextColumn get projectId =>
      text().references(Projects, #id, onDelete: KeyAction.cascade)();
  IntColumn get position => integer()();
  IntColumn get numerator => integer()();
  IntColumn get denominator => integer()();
  TextColumn get sectionName => text().nullable()();
  TextColumn get teacherNote => text().nullable()();
  TextColumn get tuplets => text().withDefault(const Constant('[]'))();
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
  TextColumn get teacherComment => text().nullable()();
  TextColumn get exactTime => text().nullable()();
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
  tables: [Projects, Bars, Hits, DictationSessions, PracticeSessions],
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
  int get schemaVersion => 21;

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
      if (from < 21 && !await _hasColumn('bars', 'tuplets')) {
        await m.addColumn(bars, bars.tuplets);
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
  Future<void> save(DrumPattern pattern) => transaction(() async {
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
                            if (note.teacherComment != null)
                              'teacherComment': note.teacherComment,
                          },
                      ],
                  },
                  'tupletsByMeasure': <String, Object>{
                    for (final MapEntry<String, List<TupletGroup>> entry
                        in variation.tupletsByMeasureId.entries)
                      entry.key: [
                        for (final TupletGroup group in entry.value)
                          group.toJson(),
                      ],
                  },
                },
            ],
          }),
        ),
        created: pattern.createdAt,
        modified: pattern.modifiedAt,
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
          numerator: bar.timeSignature.numerator,
          denominator: bar.timeSignature.denominator,
          sectionName: Value(bar.sectionName),
          teacherNote: Value(bar.teacherNote),
          tuplets: Value(
            jsonEncode([
              for (final TupletGroup group in bar.tuplets) group.toJson(),
            ]),
          ),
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
              teacherComment: Value(n.teacherComment),
            ),
        ]),
      );
    }
  });

  /// Читает согласованный снимок в транзакции; отсутствующий ID вызывает ошибку getSingle.
  Future<DrumPattern> load(String id) => transaction(() async {
    final p = await (select(
      projects,
    )..where((p) => p.id.equals(id))).getSingle();
    final rows =
        await (select(bars)
              ..where((b) => b.projectId.equals(id))
              ..orderBy([(b) => OrderingTerm.asc(b.position)]))
            .get();
    final hitsByBar = <String, List<Hit>>{};
    if (rows.isNotEmpty) {
      final barIds = rows.map((bar) => bar.id).toList(growable: false);
      final noteRows = await (select(
        hits,
      )..where((hit) => hit.barId.isIn(barIds))).get();
      for (final note in noteRows) {
        hitsByBar.putIfAbsent(note.barId, () => <Hit>[]).add(note);
      }
    }
    final measures = <Measure>[];
    for (final b in rows) {
      final List<Hit> notes = hitsByBar[b.id] ?? const <Hit>[];
      final dynamic decodedTuplets = jsonDecode(b.tuplets);
      if (decodedTuplets is! List) {
        throw const FormatException('Invalid stored tuplet groups.');
      }
      measures.add(
        Measure(
          id: b.id,
          timeSignature: TimeSignature(b.numerator, b.denominator),
          sectionName: b.sectionName,
          teacherNote: b.teacherNote,
          notes: [
            for (final n in notes)
              DrumNote(
                id: n.id,
                instrumentId: n.instrument,
                tick: n.tick,
                durationTicks: n.duration,
                exactPosition: _decodeExactNoteTime(n.exactTime)?.$1,
                exactDuration: _decodeExactNoteTime(n.exactTime)?.$2,
                velocity: n.velocity,
                articulation: NoteArticulation.values.byName(n.articulation),
                technique: DrumTechnique.values.byName(n.technique),
                graceGroup: _decodeStoredGraceGroup(n.graceGroup),
                roll: _decodeStoredRollSpec(n.rollSpec),
                sticking: n.sticking == null
                    ? null
                    : StickingHand.values.byName(n.sticking!),
                beamDirective: BeamDirective.values.byName(n.beamDirective),
                teacherComment: n.teacherComment,
              ),
          ],
          tuplets: <TupletGroup>[
            for (final dynamic rawGroup in decodedTuplets)
              TupletGroup.fromJson(rawGroup),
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
      kitInstrumentIds = decodedKit.cast<String>();
    }
    final Map<String, InstrumentMixSettings> instrumentMix =
        <String, InstrumentMixSettings>{};
    final dynamic decodedMix = jsonDecode(p.mix);
    if (decodedMix is! Map) {
      throw const FormatException('Invalid stored project mix.');
    }
    for (final entry in decodedMix.entries) {
      if (entry.key is! String || DrumKit.byId(entry.key as String) == null) {
        throw const FormatException('Invalid stored project mix instrument.');
      }
      instrumentMix[entry.key as String] = InstrumentMixSettings.fromJson(
        entry.value,
      );
    }
    final Map<String, InstrumentSample> instrumentSamples =
        <String, InstrumentSample>{};
    final dynamic decodedSamples = jsonDecode(p.samples);
    if (decodedSamples is! Map) {
      throw const FormatException('Invalid stored project samples.');
    }
    for (final entry in decodedSamples.entries) {
      if (entry.key is! String ||
          DrumKit.byId(entry.key as String) == null ||
          !(kitInstrumentIds ?? const <String>[]).contains(entry.key)) {
        throw const FormatException(
          'Invalid stored project sample instrument.',
        );
      }
      instrumentSamples[entry.key as String] = InstrumentSample.fromJson(
        entry.value,
      );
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
      final Map<String, List<TupletGroup>> tupletsByMeasure =
          <String, List<TupletGroup>>{};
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
                instrumentId: rawNote['instrument'] as String,
                tick: rawNote['tick'] as int,
                durationTicks: rawNote['duration'] as int,
                exactPosition: _decodeExactTimeMap(rawNote['exactTime'])?.$1,
                exactDuration: _decodeExactTimeMap(rawNote['exactTime'])?.$2,
                velocity: rawNote['velocity'] as int,
                articulation: NoteArticulation.values.byName(
                  rawNote['articulation'] as String,
                ),
                technique: rawNote['technique'] is String
                    ? DrumTechnique.values.byName(
                        rawNote['technique'] as String,
                      )
                    : DrumTechnique.standard,
                graceGroup: _decodeStoredGraceGroup(rawNote['graceGroup']),
                roll: _decodeStoredRollSpec(rawNote['roll']),
                sticking: rawNote['sticking'] is String
                    ? StickingHand.values.byName(rawNote['sticking'] as String)
                    : null,
                beamDirective: BeamDirective.values.byName(
                  rawNote['beamDirective'] as String,
                ),
                teacherComment: rawNote['teacherComment'] as String?,
              )
            else
              (throw const FormatException('Invalid stored variation note.')),
        ];
      }
      final dynamic rawTupletsByMeasure = rawVariation['tupletsByMeasure'];
      if (rawTupletsByMeasure != null && rawTupletsByMeasure is! Map) {
        throw const FormatException('Invalid stored variation tuplets.');
      }
      if (rawTupletsByMeasure is Map) {
        for (final MapEntry<dynamic, dynamic> entry
            in rawTupletsByMeasure.entries) {
          if (entry.key is! String || entry.value is! List) {
            throw const FormatException('Invalid stored variation tuplets.');
          }
          tupletsByMeasure[entry.key as String] = <TupletGroup>[
            for (final dynamic rawGroup in entry.value as List)
              TupletGroup.fromJson(rawGroup),
          ];
        }
      }
      variations.add(
        PatternVariation(
          id: rawVariation['id'] as String,
          name: rawVariation['name'] as String,
          notesByMeasureId: notesByMeasure,
          tupletsByMeasureId: tupletsByMeasure,
        ),
      );
    }
    final String? activeVariationId = decodedVariationPayload is Map
        ? decodedVariationPayload['activeId'] as String?
        : null;
    return DrumPattern(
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
  'hits': <Object>[
    for (final GraceHit hit in group.hits)
      <String, Object>{
        'id': hit.id,
        'instrument': hit.instrumentId,
        'delay': hit.delayTicksBefore,
        'velocity': hit.velocity,
        'articulation': hit.articulation.name,
        'technique': hit.technique.name,
      },
  ],
};

Object _encodeRollSpec(RollSpec roll) => <String, Object>{
  'kind': roll.kind.name,
  'strokeCount': roll.strokeCount,
  'lead': roll.lead.name,
  'measured': roll.measured,
  'strokesPerQuarter': roll.strokesPerQuarter,
};

RollSpec? _decodeStoredRollSpec(Object? encoded) {
  if (encoded == null || encoded == '') return null;
  final dynamic raw = encoded is String ? jsonDecode(encoded) : encoded;
  if (raw is! Map ||
      raw['kind'] is! String ||
      raw['strokeCount'] is! int ||
      raw['lead'] is! String ||
      (raw['measured'] != null && raw['measured'] is! bool) ||
      (raw['strokesPerQuarter'] != null && raw['strokesPerQuarter'] is! int)) {
    throw const FormatException('Invalid stored roll specification.');
  }
  final int count = raw['strokeCount'] as int;
  final int density = raw['strokesPerQuarter'] as int? ?? 8;
  if (count < 2 || count > 128) {
    throw const FormatException('Invalid stored roll stroke count.');
  }
  if (density < 2 || density > 64) {
    throw const FormatException('Invalid stored roll density.');
  }
  return RollSpec(
    kind: RollKind.values.byName(raw['kind'] as String),
    strokeCount: count,
    lead: StickingLead.values.byName(raw['lead'] as String),
    measured: raw['measured'] as bool? ?? true,
    strokesPerQuarter: density,
  );
}

GraceGroup? _decodeStoredGraceGroup(Object? encoded) {
  if (encoded == null || encoded == '') return null;
  final dynamic raw = encoded is String ? jsonDecode(encoded) : encoded;
  if (raw is! Map || raw['kind'] is! String || raw['hits'] is! List) {
    throw const FormatException('Invalid stored grace group.');
  }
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
          instrumentId: item['instrument'] as String,
          delayTicksBefore: item['delay'] as int,
          velocity: item['velocity'] as int,
          articulation: NoteArticulation.values.byName(
            item['articulation'] as String? ?? 'normal',
          ),
          technique: DrumTechnique.values.byName(
            item['technique'] as String? ?? 'standard',
          ),
        )
      else
        (throw const FormatException('Invalid stored grace hit.')),
  ];
  return GraceGroup(
    kind: GraceGroupKind.values.byName(raw['kind'] as String),
    hits: hits,
  );
}
