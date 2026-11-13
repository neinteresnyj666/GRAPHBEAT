import 'dart:convert';

import '../../../core/utilities/id_factory.dart';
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
import '../../editor/domain/entities/tuplet_group.dart';
import '../../playback/domain/drum_samples.dart';
import '../../playback/domain/pattern_audio.dart';

/// Версионированный переносимый формат. Содержит музыкальные данные и сетку
/// ввода, но не координаты, выделение или идентификаторы базы. Контракт:
/// docs/FILE_FORMAT.md.
abstract final class PatternCodec {
  static const int maxProjectCharacters = 12000000;
  static const int maxInstrumentSampleBytes = 2 * 1024 * 1024;
  static const int maxProjectSampleBytes = 8 * 1024 * 1024;

  /// Serializes project data as portable JSON v15 without local note IDs.
  static String encode(DrumPattern p) =>
      const JsonEncoder.withIndent('  ').convert({
        'version': 15,
        'ppq': 960,
        'name': p.name,
        'tempo': p.tempo,
        'grid': p.grid.name,
        'kit': p.effectiveKitInstrumentIds,
        'mix': <String, Object>{
          for (final entry in p.instrumentMix.entries)
            if (entry.value != InstrumentMixSettings.defaults)
              entry.key: entry.value.toJson(),
        },
        'samples': <String, Object>{
          for (final entry in p.instrumentSamples.entries)
            entry.key: entry.value.toJson(),
        },
        'tempoRegions': [
          for (final TempoRegion region in p.tempoRegions)
            {
              'startTick': region.startTick,
              'endTick': region.endTick,
              'bpm': region.bpm,
            },
        ],
        'measures': [
          for (final m in p.measures)
            {
              'numerator': m.timeSignature.numerator,
              'denominator': m.timeSignature.denominator,
              if (m.sectionName != null) 'sectionName': m.sectionName,
              if (m.teacherNote != null) 'teacherNote': m.teacherNote,
              'notes': [
                for (final n in m.notes)
                  {
                    'instrument': n.instrumentId,
                    'tick': n.tick,
                    'duration': n.durationTicks,
                    if (!n.musicalPosition.isWholeTick)
                      'exactPosition': n.musicalPosition.toJson(),
                    if (!n.musicalDuration.isWholeTick)
                      'exactDuration': n.musicalDuration.toJson(),
                    'velocity': n.velocity,
                    'articulation': n.articulation.name,
                    'technique': n.technique.name,
                    if (n.sticking != null) 'sticking': n.sticking!.name,
                    if (n.graceGroup != null)
                      'graceGroup': _encodeGraceGroup(n.graceGroup!),
                    if (n.roll != null) 'roll': _encodeRollSpec(n.roll!),
                    'beamDirective': n.beamDirective.name,
                    if (n.teacherComment != null)
                      'teacherComment': n.teacherComment,
                  },
              ],
              if (m.tuplets.isNotEmpty)
                'tuplets': _encodeTupletGroups(m.tuplets, m.notes),
            },
        ],
        'activeVariationIndex': p.activeVariationId == null
            ? null
            : p.variations.indexWhere(
                (PatternVariation variation) =>
                    variation.id == p.activeVariationId,
              ),
        'variations': [
          for (final PatternVariation variation in p.variations)
            {
              'name': variation.name,
              'measures': [
                for (final Measure measure in p.measures)
                  {
                    'notes': [
                      for (final DrumNote note in variation.notesFor(measure))
                        {
                          'instrument': note.instrumentId,
                          'tick': note.tick,
                          'duration': note.durationTicks,
                          if (!note.musicalPosition.isWholeTick)
                            'exactPosition': note.musicalPosition.toJson(),
                          if (!note.musicalDuration.isWholeTick)
                            'exactDuration': note.musicalDuration.toJson(),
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
                    if (variation.tupletsFor(measure).isNotEmpty)
                      'tuplets': _encodeTupletGroups(
                        variation.tupletsFor(measure),
                        variation.notesFor(measure),
                      ),
                  },
              ],
            },
        ],
      });

  /// Imports are new projects, so IDs cannot overwrite an existing library item.
  static DrumPattern decode(String source) {
    if (source.length > maxProjectCharacters) {
      throw const FormatException('Project file is too large.');
    }
    try {
      final p = jsonDecode(source) as Map<String, dynamic>;
      final Object? version = p['version'];
      if ((version != 1 &&
              version != 2 &&
              version != 3 &&
              version != 4 &&
              version != 5 &&
              version != 6 &&
              version != 7 &&
              version != 8 &&
              version != 9 &&
              version != 10 &&
              version != 11 &&
              version != 12 &&
              version != 13 &&
              version != 14 &&
              version != 15) ||
          p['ppq'] != 960) {
        throw const FormatException('Unsupported project version or PPQ.');
      }
      final int fileVersion = version as int;
      final name = (p['name'] as String).trim();
      final tempo = p['tempo'] as int;
      final gridName = p['grid'] as String? ?? 'sixteenth';
      final GridSubdivision grid;
      try {
        grid = GridSubdivision.values.byName(gridName);
      } on ArgumentError {
        throw const FormatException('Invalid grid.');
      }
      final List<TempoRegion> tempoRegions = <TempoRegion>[
        for (final dynamic raw in (p['tempoRegions'] as List? ?? const []))
          TempoRegion(
            startTick: (raw as Map<String, dynamic>)['startTick'] as int,
            endTick: raw['endTick'] as int,
            bpm: raw['bpm'] as int,
          ),
      ];
      final List<String>? kitInstrumentIds;
      if (fileVersion >= 2) {
        final dynamic rawKit = p['kit'];
        if (rawKit is! List ||
            rawKit.isEmpty ||
            rawKit.any((dynamic id) => id is! String)) {
          throw const FormatException('Invalid project kit.');
        }
        kitInstrumentIds = rawKit.cast<String>();
        if (kitInstrumentIds.toSet().length != kitInstrumentIds.length ||
            kitInstrumentIds.any((String id) => DrumKit.byId(id) == null)) {
          throw const FormatException('Invalid project kit.');
        }
      } else {
        // v1 files did not store the configured kit; infer it from defaults
        // plus any additional instruments referenced by notes.
        kitInstrumentIds = null;
      }
      final Map<String, InstrumentMixSettings> instrumentMix =
          <String, InstrumentMixSettings>{};
      if (fileVersion >= 4) {
        final Object? rawMix = p['mix'];
        if (rawMix != null && rawMix is! Map) {
          throw const FormatException('Invalid project mix.');
        }
        if (rawMix is Map) {
          for (final entry in rawMix.entries) {
            final String? id = entry.key is String ? entry.key as String : null;
            if (id == null ||
                DrumKit.byId(id) == null ||
                !(kitInstrumentIds?.contains(id) ?? false)) {
              throw const FormatException('Invalid project mix instrument.');
            }
            instrumentMix[id] = InstrumentMixSettings.fromJson(entry.value);
          }
        }
      }
      final Map<String, InstrumentSample> instrumentSamples =
          <String, InstrumentSample>{};
      if (fileVersion >= 5) {
        final Object? rawSamples = p['samples'];
        if (rawSamples != null && rawSamples is! Map) {
          throw const FormatException('Invalid project samples.');
        }
        var totalSampleBytes = 0;
        if (rawSamples is Map) {
          for (final entry in rawSamples.entries) {
            final String? id = entry.key is String ? entry.key as String : null;
            if (id == null ||
                DrumKit.byId(id) == null ||
                !(kitInstrumentIds?.contains(id) ?? false)) {
              throw const FormatException('Invalid project sample instrument.');
            }
            final InstrumentSample sample = InstrumentSample.fromJson(
              entry.value,
            );
            final bytes = sample.wavBytes;
            if (bytes.length > maxInstrumentSampleBytes) {
              throw const FormatException('Instrument sample exceeds 2 MB.');
            }
            totalSampleBytes += bytes.length;
            if (totalSampleBytes > maxProjectSampleBytes) {
              throw const FormatException('Project samples exceed 8 MB.');
            }
            // Decode at the import boundary so unsupported/corrupt files never
            // become part of a project that later fails during playback.
            DrumSamples.decode(bytes, PatternAudio.sampleRate);
            instrumentSamples[id] = sample;
          }
        }
      }
      final bars = p['measures'] as List;
      if (name.isEmpty ||
          name.length > 120 ||
          tempo < 30 ||
          tempo > 300 ||
          bars.isEmpty ||
          bars.length > 256) {
        throw const FormatException(
          'Invalid name, tempo or measure count (1–256).',
        );
      }
      final measures = <Measure>[];
      for (final b in bars) {
        final numerator = b['numerator'] as int;
        final denominator = b['denominator'] as int;
        if (numerator < 1 ||
            numerator > 32 ||
            ![1, 2, 4, 8, 16, 32].contains(denominator)) {
          throw const FormatException('Invalid meter.');
        }
        final notes = <DrumNote>[];
        if ((b['notes'] as List).length > 4096) {
          throw const FormatException('Too many notes.');
        }
        for (final n in b['notes']) {
          final tick = n['tick'] as int;
          final duration = n['duration'] as int;
          final velocity = n['velocity'] as int;
          final MusicalPosition? exactPosition = fileVersion >= 14
              ? _decodeExactPosition(n['exactPosition'], allowZero: true)
              : null;
          final MusicalPosition? exactDuration = fileVersion >= 14
              ? _decodeExactPosition(n['exactDuration'])
              : null;
          if (tick < 0 ||
              duration < 1 ||
              (exactPosition == null && tick % 40 != 0) ||
              (exactDuration == null && duration % 40 != 0) ||
              (exactPosition != null &&
                  exactPosition.approximateTicks.round() != tick) ||
              (exactDuration != null &&
                  exactDuration.approximateTicks.round() != duration) ||
              velocity < 1 ||
              velocity > 127) {
            throw const FormatException('Invalid note.');
          }
          notes.add(
            DrumNote(
              id: IdFactory.next('note'),
              instrumentId: n['instrument'] as String,
              tick: tick,
              durationTicks: duration,
              exactPosition: exactPosition,
              exactDuration: exactDuration,
              velocity: velocity,
              articulation: NoteArticulation.values.byName(
                n['articulation'] as String,
              ),
              technique: n['technique'] is String
                  ? DrumTechnique.values.byName(n['technique'] as String)
                  : DrumTechnique.standard,
              sticking: fileVersion >= 13 && n['sticking'] is String
                  ? StickingHand.values.byName(n['sticking'] as String)
                  : null,
              graceGroup: fileVersion >= 10
                  ? _decodeGraceGroup(n['graceGroup'])
                  : null,
              roll: fileVersion >= 11
                  ? _decodeRollSpec(
                      n['roll'],
                      allowTripleStroke: fileVersion >= 12,
                    )
                  : null,
              beamDirective: BeamDirective.values.byName(
                n['beamDirective'] as String? ?? 'automatic',
              ),
              teacherComment: fileVersion >= 8
                  ? n['teacherComment'] as String?
                  : null,
            ),
          );
        }
        final notesByInstrument = <String, List<DrumNote>>{};
        for (final note in notes) {
          final instrument = DrumKit.byId(note.instrumentId);
          if (instrument == null ||
              !instrument.supportedArticulations.contains(note.articulation) ||
              !instrument.supportsTechnique(note.technique)) {
            throw const FormatException(
              'Unsupported instrument or articulation.',
            );
          }
          notesByInstrument
              .putIfAbsent(note.instrumentId, () => <DrumNote>[])
              .add(note);
        }
        // Sort once per instrument instead of comparing every note to every
        // other note. Equal onsets retain the previous import behaviour; a
        // later onset inside any earlier duration is rejected.
        for (final List<DrumNote> instrumentNotes in notesByInstrument.values) {
          instrumentNotes.sort(
            (DrumNote a, DrumNote b) =>
                a.musicalPosition.compareTo(b.musicalPosition),
          );
          MusicalPosition? previousPosition;
          MusicalPosition? furthestEnd;
          for (final DrumNote note in instrumentNotes) {
            if (previousPosition != null &&
                note.musicalPosition.compareTo(previousPosition) > 0 &&
                furthestEnd != null &&
                note.musicalPosition.compareTo(furthestEnd) < 0) {
              throw const FormatException(
                'Overlapping durations on one instrument.',
              );
            }
            previousPosition = note.musicalPosition;
            if (furthestEnd == null ||
                note.musicalEnd.compareTo(furthestEnd) > 0) {
              furthestEnd = note.musicalEnd;
            }
          }
        }
        final List<TupletGroup> tuplets = fileVersion >= 15
            ? _decodeTupletGroups(b['tuplets'], notes)
            : const <TupletGroup>[];
        measures.add(
          Measure(
            id: IdFactory.next('measure'),
            timeSignature: TimeSignature(numerator, denominator),
            sectionName: fileVersion >= 3 ? b['sectionName'] as String? : null,
            teacherNote: fileVersion >= 7 ? b['teacherNote'] as String? : null,
            notes: notes,
            tuplets: tuplets,
          ),
        );
      }
      if (fileVersion >= 2) {
        final Set<String> kit = kitInstrumentIds!.toSet();
        if (measures
            .expand((Measure measure) => measure.notes)
            .any((DrumNote note) => !kit.contains(note.instrumentId))) {
          throw const FormatException(
            'The project kit must include every instrument used by its notes.',
          );
        }
      }
      final List<PatternVariation> variations = <PatternVariation>[];
      String? activeVariationId;
      if (fileVersion >= 6) {
        final Object? rawVariations = p['variations'];
        if (rawVariations is! List || rawVariations.length > 16) {
          throw const FormatException('Invalid variations.');
        }
        final Object? rawActiveIndex = p['activeVariationIndex'];
        int? activeIndex;
        if (rawActiveIndex != null) {
          if (rawActiveIndex is! int ||
              rawActiveIndex < 0 ||
              rawActiveIndex >= rawVariations.length) {
            throw const FormatException('Invalid active variation.');
          }
          activeIndex = rawActiveIndex;
        }
        if (rawVariations.isEmpty && activeIndex != null ||
            rawVariations.isNotEmpty && activeIndex == null) {
          throw const FormatException('Invalid active variation.');
        }
        final Set<String> names = <String>{};
        for (
          var variationIndex = 0;
          variationIndex < rawVariations.length;
          variationIndex++
        ) {
          final dynamic rawVariation = rawVariations[variationIndex];
          if (rawVariation is! Map ||
              rawVariation['name'] is! String ||
              rawVariation['measures'] is! List ||
              (rawVariation['measures'] as List).length != measures.length) {
            throw const FormatException('Invalid variation.');
          }
          final String variationName = (rawVariation['name'] as String).trim();
          if (variationName.isEmpty ||
              variationName.length > 32 ||
              !names.add(variationName.toLowerCase())) {
            throw const FormatException('Invalid variation name.');
          }
          final Map<String, List<DrumNote>> notesByMeasure =
              <String, List<DrumNote>>{};
          final Map<String, List<TupletGroup>> tupletsByMeasure =
              <String, List<TupletGroup>>{};
          final List<dynamic> variationMeasures =
              rawVariation['measures'] as List<dynamic>;
          for (
            var measureIndex = 0;
            measureIndex < measures.length;
            measureIndex++
          ) {
            final dynamic variationMeasure = variationMeasures[measureIndex];
            if (variationMeasure is! Map) {
              throw const FormatException('Invalid variation measure.');
            }
            final List<DrumNote> notes = _decodeVariationNotes(
              variationMeasure['notes'],
              measures[measureIndex],
              kitInstrumentIds!.toSet(),
              fileVersion,
            );
            final List<TupletGroup> tuplets = fileVersion >= 15
                ? _decodeTupletGroups(variationMeasure['tuplets'], notes)
                : const <TupletGroup>[];
            if (activeIndex == variationIndex &&
                !_sameMusicalNotes(notes, measures[measureIndex].notes)) {
              throw const FormatException(
                'Active variation does not match the project measures.',
              );
            }
            notesByMeasure[measures[measureIndex].id] =
                activeIndex == variationIndex
                ? measures[measureIndex].notes
                : notes;
            if (activeIndex == variationIndex) {
              if (!_sameTupletGroups(
                tuplets,
                notes,
                measures[measureIndex].tuplets,
                measures[measureIndex].notes,
              )) {
                throw const FormatException(
                  'Active variation does not match the project tuplets.',
                );
              }
              tupletsByMeasure[measures[measureIndex].id] =
                  measures[measureIndex].tuplets;
            } else {
              tupletsByMeasure[measures[measureIndex].id] = tuplets;
            }
          }
          final String id = IdFactory.next('variation');
          variations.add(
            PatternVariation(
              id: id,
              name: variationName,
              notesByMeasureId: notesByMeasure,
              tupletsByMeasureId: tupletsByMeasure,
            ),
          );
          if (activeIndex == variationIndex) activeVariationId = id;
        }
      }
      final now = DateTime.now();
      final int totalTicks = measures.fold<int>(
        0,
        (int sum, Measure measure) => sum + measure.lengthTicks,
      );
      var previousTempoEnd = 0;
      for (final TempoRegion region in tempoRegions) {
        if (region.startTick < previousTempoEnd ||
            region.endTick > totalTicks ||
            region.bpm < 30 ||
            region.bpm > 300) {
          throw const FormatException('Invalid tempo region.');
        }
        previousTempoEnd = region.endTick;
      }
      return DrumPattern(
        id: IdFactory.next('project'),
        name: name,
        tempo: tempo,
        grid: grid,
        kitInstrumentIds: kitInstrumentIds,
        instrumentMix: instrumentMix,
        instrumentSamples: instrumentSamples,
        variations: variations,
        activeVariationId: activeVariationId,
        tempoRegions: tempoRegions,
        measures: measures,
        createdAt: now,
        modifiedAt: now,
      );
    } on FormatException {
      rethrow;
    } catch (_) {
      throw const FormatException(
        'Invalid Ostinato project. Check the instruments, notes and measures.',
      );
    }
  }

  static List<DrumNote> _decodeVariationNotes(
    Object? raw,
    Measure measure,
    Set<String> kit,
    int fileVersion,
  ) {
    if (raw is! List || raw.length > 4096) {
      throw const FormatException('Invalid variation notes.');
    }
    final List<DrumNote> notes = <DrumNote>[];
    for (final dynamic item in raw) {
      if (item is! Map ||
          item['instrument'] is! String ||
          item['tick'] is! int ||
          item['duration'] is! int ||
          item['velocity'] is! int) {
        throw const FormatException('Invalid variation note.');
      }
      final String instrumentId = item['instrument'] as String;
      final int tick = item['tick'] as int;
      final int duration = item['duration'] as int;
      final int velocity = item['velocity'] as int;
      final MusicalPosition? exactPosition = fileVersion >= 14
          ? _decodeExactPosition(item['exactPosition'], allowZero: true)
          : null;
      final MusicalPosition? exactDuration = fileVersion >= 14
          ? _decodeExactPosition(item['exactDuration'])
          : null;
      final DrumInstrument? instrument = DrumKit.byId(instrumentId);
      if (instrument == null ||
          !kit.contains(instrumentId) ||
          tick < 0 ||
          duration < 1 ||
          (exactPosition == null && tick % 40 != 0) ||
          (exactDuration == null && duration % 40 != 0) ||
          (exactPosition != null &&
              exactPosition.approximateTicks.round() != tick) ||
          (exactDuration != null &&
              exactDuration.approximateTicks.round() != duration) ||
          velocity < 1 ||
          velocity > 127) {
        throw const FormatException('Invalid variation note.');
      }
      final NoteArticulation articulation = NoteArticulation.values.byName(
        item['articulation'] as String,
      );
      final DrumTechnique technique = item['technique'] is String
          ? DrumTechnique.values.byName(item['technique'] as String)
          : DrumTechnique.standard;
      if (!instrument.supportedArticulations.contains(articulation) ||
          !instrument.supportsTechnique(technique)) {
        throw const FormatException('Unsupported variation articulation.');
      }
      notes.add(
        DrumNote(
          id: IdFactory.next('note'),
          instrumentId: instrumentId,
          tick: tick,
          durationTicks: duration,
          exactPosition: exactPosition,
          exactDuration: exactDuration,
          velocity: velocity,
          articulation: articulation,
          technique: technique,
          sticking: fileVersion >= 13 && item['sticking'] is String
              ? StickingHand.values.byName(item['sticking'] as String)
              : null,
          graceGroup: item['graceGroup'] == null
              ? null
              : _decodeGraceGroup(item['graceGroup']),
          roll: fileVersion >= 11
              ? _decodeRollSpec(
                  item['roll'],
                  allowTripleStroke: fileVersion >= 12,
                )
              : null,
          beamDirective: BeamDirective.values.byName(
            item['beamDirective'] as String? ?? 'automatic',
          ),
          teacherComment: item['teacherComment'] as String?,
        ),
      );
    }
    final Measure validated = measure.copyWith(notes: notes);
    final Map<String, List<DrumNote>> byInstrument = <String, List<DrumNote>>{};
    for (final DrumNote note in validated.notes) {
      byInstrument.putIfAbsent(note.instrumentId, () => <DrumNote>[]).add(note);
    }
    for (final List<DrumNote> hits in byInstrument.values) {
      hits.sort((DrumNote a, DrumNote b) => a.tick.compareTo(b.tick));
      var end = -1;
      for (final DrumNote note in hits) {
        if (note.tick < end) {
          throw const FormatException('Overlapping variation durations.');
        }
        end = note.endTick;
      }
    }
    return validated.notes;
  }

  static List<Object> _encodeTupletGroups(
    List<TupletGroup> groups,
    List<DrumNote> notes,
  ) {
    final Map<String, int> noteIndexes = <String, int>{
      for (var i = 0; i < notes.length; i++) notes[i].id: i,
    };
    return <Object>[
      for (final TupletGroup group in groups)
        <String, Object>{
          'id': group.id,
          'start': group.start.toJson(),
          'actual': group.actualCount,
          'normal': group.normalCount,
          'unitTicks': group.normalUnitTicks,
          'members': <int>[
            for (final String id in group.memberNoteIds)
              if (noteIndexes[id] case final int index) index,
          ],
          'beam': group.beamPolicy.name,
          'durationPolicy': group.durationPolicy.name,
        },
    ];
  }

  static List<TupletGroup> _decodeTupletGroups(
    Object? raw,
    List<DrumNote> notes,
  ) {
    if (raw == null) return const <TupletGroup>[];
    if (raw is! List || raw.length > 1024) {
      throw const FormatException('Invalid tuplet groups.');
    }
    return <TupletGroup>[
      for (final dynamic value in raw)
        if (value is Map &&
            value['members'] is List &&
            (value['members'] as List).every((Object? i) => i is int))
          TupletGroup(
            id: value['id'] as String,
            start: MusicalPosition.fromJson(value['start']),
            actualCount: value['actual'] as int,
            normalCount: value['normal'] as int,
            normalUnitTicks: value['unitTicks'] as int,
            memberNoteIds: <String>[
              for (final int index in (value['members'] as List).cast<int>())
                if (index >= 0 && index < notes.length)
                  notes[index].id
                else
                  (throw const FormatException('Invalid tuplet member.')),
            ],
            beamPolicy: TupletBeamPolicy.values.byName(
              value['beam'] as String? ?? TupletBeamPolicy.automatic.name,
            ),
            durationPolicy: TupletDurationPolicy.values.byName(
              value['durationPolicy'] as String? ??
                  TupletDurationPolicy.slotValues.name,
            ),
          )
        else
          (throw const FormatException('Invalid tuplet group.')),
    ];
  }

  static bool _sameTupletGroups(
    List<TupletGroup> a,
    List<DrumNote> aNotes,
    List<TupletGroup> b,
    List<DrumNote> bNotes,
  ) {
    String signature(TupletGroup group, List<DrumNote> notes) {
      final Map<String, int> indexes = <String, int>{
        for (var i = 0; i < notes.length; i++) notes[i].id: i,
      };
      final List<int> members =
          group.memberNoteIds.map((String id) => indexes[id] ?? -1).toList()
            ..sort();
      return '${group.start.numerator}/${group.start.denominator}:'
          '${group.actualCount}:${group.normalCount}:'
          '${group.normalUnitTicks}:${group.beamPolicy.name}:'
          '${group.durationPolicy.name}:$members';
    }

    final List<String> left = a.map((g) => signature(g, aNotes)).toList()
      ..sort();
    final List<String> right = b.map((g) => signature(g, bNotes)).toList()
      ..sort();
    if (left.length != right.length) return false;
    for (var i = 0; i < left.length; i++) {
      if (left[i] != right[i]) return false;
    }
    return true;
  }

  static bool _sameMusicalNotes(List<DrumNote> a, List<DrumNote> b) {
    if (a.length != b.length) return false;
    String key(DrumNote note) =>
        '${note.instrumentId}:${note.tick}:${note.durationTicks}:'
        '${note.musicalPosition.numerator}/${note.musicalPosition.denominator}:'
        '${note.musicalDuration.numerator}/${note.musicalDuration.denominator}:'
        '${note.velocity}:${note.articulation.name}:${note.technique.name}:'
        '${note.sticking?.name}:'
        '${note.beamDirective.name}:${_encodeGraceGroup(note.graceGroup)}:'
        '${_encodeRollSpec(note.roll)}';
    final List<String> left = a.map(key).toList()..sort();
    final List<String> right = b.map(key).toList()..sort();
    for (var index = 0; index < left.length; index++) {
      if (left[index] != right[index]) return false;
    }
    return true;
  }

  static Object? _encodeGraceGroup(GraceGroup? group) {
    if (group == null) return null;
    return <String, Object>{
      'kind': group.kind.name,
      'hits': <Object>[
        for (final GraceHit hit in group.hits)
          <String, Object>{
            'instrument': hit.instrumentId,
            'delay': hit.delayTicksBefore,
            'velocity': hit.velocity,
            'articulation': hit.articulation.name,
            'technique': hit.technique.name,
          },
      ],
    };
  }

  static Object? _encodeRollSpec(RollSpec? roll) => roll == null
      ? null
      : <String, Object>{
          'kind': roll.kind.name,
          'strokeCount': roll.strokeCount,
          'lead': roll.lead.name,
          'measured': roll.measured,
          'strokesPerQuarter': roll.strokesPerQuarter,
        };

  static RollSpec? _decodeRollSpec(
    Object? raw, {
    bool allowTripleStroke = true,
  }) {
    if (raw == null) return null;
    if (raw is! Map ||
        raw['kind'] is! String ||
        raw['strokeCount'] is! int ||
        raw['lead'] is! String ||
        (raw['measured'] != null && raw['measured'] is! bool) ||
        (raw['strokesPerQuarter'] != null &&
            raw['strokesPerQuarter'] is! int)) {
      throw const FormatException('Invalid roll specification.');
    }
    try {
      final int count = raw['strokeCount'] as int;
      final int density = raw['strokesPerQuarter'] as int? ?? 8;
      if (count < 2 || count > 128) {
        throw const FormatException('Invalid roll stroke count.');
      }
      if (density < 2 || density > 64) {
        throw const FormatException('Invalid roll density.');
      }
      final RollKind kind = RollKind.values.byName(raw['kind'] as String);
      if (!allowTripleStroke && kind == RollKind.tripleStroke) {
        throw const FormatException('Triple-stroke roll requires JSON v12.');
      }
      return RollSpec(
        kind: kind,
        strokeCount: count,
        lead: StickingLead.values.byName(raw['lead'] as String),
        measured: raw['measured'] as bool? ?? true,
        strokesPerQuarter: density,
      );
    } on ArgumentError {
      throw const FormatException('Invalid roll specification.');
    }
  }

  static GraceGroup? _decodeGraceGroup(Object? raw) {
    if (raw == null) return null;
    if (raw is! Map || raw['kind'] is! String || raw['hits'] is! List) {
      throw const FormatException('Invalid grace group.');
    }
    final GraceGroupKind kind;
    try {
      kind = GraceGroupKind.values.byName(raw['kind'] as String);
    } on ArgumentError {
      throw const FormatException('Invalid grace group kind.');
    }
    final List<dynamic> rawHits = raw['hits'] as List<dynamic>;
    if (rawHits.isEmpty || rawHits.length > 8) {
      throw const FormatException('Invalid grace group size.');
    }
    final List<GraceHit> hits = <GraceHit>[];
    for (final dynamic rawHit in rawHits) {
      if (rawHit is! Map ||
          rawHit['instrument'] is! String ||
          rawHit['delay'] is! int ||
          rawHit['velocity'] is! int) {
        throw const FormatException('Invalid grace hit.');
      }
      final String instrumentId = rawHit['instrument'] as String;
      final DrumInstrument? instrument = DrumKit.byId(instrumentId);
      final int delay = rawHit['delay'] as int;
      final int velocity = rawHit['velocity'] as int;
      final NoteArticulation articulation = NoteArticulation.values.byName(
        rawHit['articulation'] as String? ?? 'normal',
      );
      final DrumTechnique technique = DrumTechnique.values.byName(
        rawHit['technique'] as String? ?? 'standard',
      );
      if (instrument == null ||
          delay <= 0 ||
          delay > 3840 ||
          velocity < 1 ||
          velocity > 127 ||
          !instrument.supportsArticulation(articulation) ||
          !instrument.supportsTechnique(technique)) {
        throw const FormatException('Unsupported grace hit.');
      }
      hits.add(
        GraceHit(
          id: IdFactory.next('grace'),
          instrumentId: instrumentId,
          delayTicksBefore: delay,
          velocity: velocity,
          articulation: articulation,
          technique: technique,
        ),
      );
    }
    try {
      return GraceGroup(kind: kind, hits: hits);
    } on ArgumentError {
      throw const FormatException('Invalid grace group order.');
    }
  }

  static MusicalPosition? _decodeExactPosition(
    Object? raw, {
    bool allowZero = false,
  }) {
    if (raw == null) return null;
    final MusicalPosition position = MusicalPosition.fromJson(raw);
    if (position.denominator <= 0 ||
        (allowZero ? position.numerator < 0 : position.numerator <= 0)) {
      throw const FormatException('Invalid exact note time.');
    }
    return position;
  }
}
