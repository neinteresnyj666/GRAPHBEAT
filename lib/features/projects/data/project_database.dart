import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import '../../editor/domain/entities/pattern.dart';
import '../../editor/domain/entities/measure.dart';
import '../../editor/domain/entities/note.dart';
import '../../editor/domain/entities/time_signature.dart';
import '../../editor/domain/entities/grid_subdivision.dart';
import '../../editor/domain/entities/tempo_region.dart';

part 'project_database.g.dart';

/// Метаданные проекта; музыка хранится отдельно в Bars и Hits.
class Projects extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  IntColumn get tempo => integer()();
  TextColumn get grid => text().withDefault(const Constant('sixteenth'))();
  TextColumn get tempoRegions => text().withDefault(const Constant('[]'))();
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
  TextColumn get beamDirective =>
      text().withDefault(const Constant('automatic'))();
  @override
  Set<Column> get primaryKey => {id};
}

/// Нормализованная библиотека с транзакционным сохранением и schema version.
@DriftDatabase(tables: [Projects, Bars, Hits])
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
  int get schemaVersion => 4;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    onUpgrade: (m, from, to) async {
      if (from < 2) await m.addColumn(projects, projects.grid);
      if (from < 3) await m.addColumn(hits, hits.beamDirective);
      if (from < 4) await m.addColumn(projects, projects.tempoRegions);
    },
    beforeOpen: (_) => customStatement('PRAGMA foreign_keys = ON'),
  );

  /// Возвращает метаданные библиотеки по убыванию modified, без загрузки всех нот.
  Future<List<Project>> listProjects() =>
      (select(projects)..orderBy([(p) => OrderingTerm.desc(p.modified)])).get();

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
              velocity: n.velocity,
              articulation: n.articulation.name,
              beamDirective: Value(n.beamDirective.name),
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
      measures.add(
        Measure(
          id: b.id,
          timeSignature: TimeSignature(b.numerator, b.denominator),
          notes: [
            for (final n in notes)
              DrumNote(
                id: n.id,
                instrumentId: n.instrument,
                tick: n.tick,
                durationTicks: n.duration,
                velocity: n.velocity,
                articulation: NoteArticulation.values.byName(n.articulation),
                beamDirective: BeamDirective.values.byName(n.beamDirective),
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
    return DrumPattern(
      id: p.id,
      name: p.name,
      tempo: p.tempo,
      grid: GridSubdivision.values.byName(p.grid),
      tempoRegions: tempoRegions,
      measures: measures,
      createdAt: p.created,
      modifiedAt: p.modified,
    );
  });

  /// Удаляет проект и зависимые строки через foreign-key cascade. В текущем UI не вызывается.
  Future<void> remove(String id) async {
    await (delete(projects)..where((p) => p.id.equals(id))).go();
  }
}
