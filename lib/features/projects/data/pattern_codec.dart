import 'grace_pair_codec.dart';
import '../../editor/domain/entities/notation_settings.dart';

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
import '../../playback/domain/drum_samples.dart';
import '../../playback/domain/pattern_audio.dart';

/// Версионированный переносимый формат. Содержит музыкальные данные и сетку
/// ввода, но не координаты, выделение или идентификаторы базы. Контракт:
/// docs/FILE_FORMAT.md.
abstract final class PatternCodec {
  static const int maxProjectCharacters = 12000000;
  static const int maxProjectFileBytes = maxProjectCharacters * 3;
  static const int maxInstrumentSampleBytes = 2 * 1024 * 1024;
  static const int maxProjectSampleBytes = 8 * 1024 * 1024;

  /// Serializes project data as portable JSON v23 without local note IDs.
  static String encode(
    DrumPattern p, {
    bool pretty = true,
  }) => (pretty ? const JsonEncoder.withIndent('  ') : const JsonEncoder())
      .convert({
        'version': 28,
        'ppq': 960,
        'name': p.name,
        'tempo': p.tempo,
        'grid': p.grid.name,
        'kit': p.effectiveKitInstrumentIds
            .map(DrumKit.canonicalId)
            .toSet()
            .toList(),
        'mix': <String, Object>{
          for (final entry in p.instrumentMix.entries)
            if (entry.value != InstrumentMixSettings.defaults)
              DrumKit.canonicalId(entry.key): entry.value.toJson(),
        },
        'samples': <String, Object>{
          for (final entry in p.instrumentSamples.entries)
            DrumKit.canonicalId(entry.key): entry.value.toJson(),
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
              'notation': _encodeNotation(m),
              if (m.sectionName != null) 'sectionName': m.sectionName,
              if (m.teacherNote != null) 'teacherNote': m.teacherNote,
              if (m.rests.isNotEmpty)
                'rests': [
                  for (final StaffRest rest in m.rests)
                    {
                      'instrument': DrumKit.canonicalId(rest.instrumentId),
                      'tick': rest.tick,
                      'duration': rest.durationTicks,
                    },
                ],
              'notes': [
                for (final n in m.notes)
                  {
                    'instrument': DrumKit.canonicalId(n.instrumentId),
                    'tick': n.tick,
                    'duration': n.durationTicks,
                    if (n.durationIsExplicit) 'durationIsExplicit': true,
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
                    if (n.stemDirection != StemDirection.automatic)
                      'stemDirection': n.stemDirection.name,
                    if (n.tieToNext) 'tieToNext': true,
                    if (n.importedVoice != null)
                      'importedVoice': n.importedVoice,
                    if (n.importedStaffPosition != null)
                      'importedStaffPosition': n.importedStaffPosition,
                    if (n.linearStemDirection != null)
                      'linearStemDirection': n.linearStemDirection!.name,
                    if (n.dynamicMark != DynamicMark.none)
                      'dynamicMark': n.dynamicMark.name,
                    if (n.dynamicGroupId != null)
                      'dynamicGroupId': n.dynamicGroupId,
                    if (n.dynamicBaseVelocity != null)
                      'dynamicBaseVelocity': n.dynamicBaseVelocity,
                    if (n.articulationBaseVelocity != null)
                      'articulationBaseVelocity': n.articulationBaseVelocity,
                    if (n.articulationBaseArticulation != null)
                      'articulationBaseArticulation':
                          n.articulationBaseArticulation!.name,
                    if (n.teacherComment != null)
                      'teacherComment': n.teacherComment,
                  },
              ],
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
                          'instrument': DrumKit.canonicalId(note.instrumentId),
                          'tick': note.tick,
                          'duration': note.durationTicks,
                          if (note.durationIsExplicit)
                            'durationIsExplicit': true,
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
                          if (note.stemDirection != StemDirection.automatic)
                            'stemDirection': note.stemDirection.name,
                          if (note.tieToNext) 'tieToNext': true,
                          if (note.importedVoice != null)
                            'importedVoice': note.importedVoice,
                          if (note.importedStaffPosition != null)
                            'importedStaffPosition': note.importedStaffPosition,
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
              ],
            },
        ],
      });

  /// Imports are new projects, so IDs cannot overwrite an existing library item.
  static DrumPattern decode(String source) => _decode(source);

  /// Restores the local project identity from the session draft envelope.
  static DrumPattern decodeDraft(
    String source, {
    required String id,
    required DateTime createdAt,
    required DateTime modifiedAt,
  }) => _decode(
    source,
    identity: (id: id, createdAt: createdAt, modifiedAt: modifiedAt),
  );

  static DrumPattern _decode(
    String source, {
    ({String id, DateTime createdAt, DateTime modifiedAt})? identity,
  }) {
    if (identity == null && source.length > maxProjectCharacters) {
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
              version != 15 &&
              version != 16 &&
              version != 17 &&
              version != 18 &&
              version != 19 &&
              version != 20 &&
              version != 21 &&
              version != 22 &&
              version != 23 &&
              version != 24 &&
              version != 25 &&
              version != 26 &&
              version != 27 &&
              version != 28) ||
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
        kitInstrumentIds = rawKit
            .cast<String>()
            .map(DrumKit.canonicalId)
            .toSet()
            .toList();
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
            final String? rawId = entry.key is String
                ? entry.key as String
                : null;
            final String? id = rawId == null
                ? null
                : DrumKit.canonicalId(rawId);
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
            final String? rawId = entry.key is String
                ? entry.key as String
                : null;
            final String? id = rawId == null
                ? null
                : DrumKit.canonicalId(rawId);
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
          (identity == null && bars.length > 256)) {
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
          final String instrumentId = DrumKit.canonicalId(
            n['instrument'] as String,
          );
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
              (fileVersion < 24 && exactPosition == null && tick % 40 != 0) ||
              (fileVersion < 24 &&
                  exactDuration == null &&
                  duration % 10 != 0) ||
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
              instrumentId: instrumentId,
              tick: tick,
              durationTicks: duration,
              exactPosition: exactPosition,
              exactDuration: exactDuration,
              durationIsExplicit:
                  fileVersion >= 17 && n['durationIsExplicit'] == true,
              velocity: velocity,
              articulation: _decodeArticulation(
                n['articulation'],
                instrumentId,
              ),
              technique: _decodeTechnique(
                n['technique'],
                instrumentId: instrumentId,
                legacyArticulation: n['articulation'],
              ),
              sticking: fileVersion >= 13 && n['sticking'] is String
                  ? StickingHand.values.byName(n['sticking'] as String)
                  : null,
              graceGroup: fileVersion >= 10
                  ? _decodeGraceGroup(n['graceGroup'])
                  : null,
              roll: fileVersion >= 11 ? _decodeRollSpec(n['roll']) : null,
              beamDirective: BeamDirective.values.byName(
                n['beamDirective'] as String? ?? 'automatic',
              ),
              stemDirection: fileVersion >= 16 && n['stemDirection'] is String
                  ? StemDirection.values.byName(n['stemDirection'] as String)
                  : StemDirection.automatic,
              tieToNext: fileVersion >= 22 && n['tieToNext'] == true,
              importedStaffPosition: _importedStaffPosition(
                n['importedStaffPosition'],
              ),
              importedVoice: _importedVoice(n['importedVoice']),
              linearStemDirection:
                  fileVersion >= 21 && n['linearStemDirection'] is String
                  ? StemDirection.values.byName(
                      n['linearStemDirection'] as String,
                    )
                  : null,
              dynamicMark: fileVersion >= 15 && n['dynamicMark'] is String
                  ? DynamicMark.values.byName(n['dynamicMark'] as String)
                  : DynamicMark.none,
              dynamicGroupId: fileVersion >= 19
                  ? n['dynamicGroupId'] as String?
                  : null,
              dynamicBaseVelocity: fileVersion >= 19
                  ? _decodeOptionalVelocity(n['dynamicBaseVelocity'])
                  : null,
              articulationBaseVelocity: fileVersion >= 19
                  ? _decodeOptionalVelocity(n['articulationBaseVelocity'])
                  : null,
              articulationBaseArticulation: fileVersion >= 20
                  ? _decodeOptionalArticulation(
                      n['articulationBaseArticulation'],
                    )
                  : null,
              teacherComment: fileVersion >= 8
                  ? n['teacherComment'] as String?
                  : null,
            ),
          );
        }
        final decodedNotation = fileVersion >= 18
            ? _decodeNotation(b['notation'], notes, fileVersion)
            : const NotationSettings();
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
        // Inspect only overlapping gates. v25 may contain independent saved
        // tuplet memberships on one instrument; ordinary overlaps stay invalid.
        for (final List<DrumNote> instrumentNotes in notesByInstrument.values) {
          instrumentNotes.sort(
            (DrumNote a, DrumNote b) =>
                a.musicalPosition.compareTo(b.musicalPosition),
          );
          final active = <DrumNote>[];
          for (final note in instrumentNotes) {
            active.removeWhere(
              (old) => old.musicalEnd.compareTo(note.musicalPosition) <= 0,
            );
            for (final old in active) {
              if (old.musicalPosition == note.musicalPosition) continue;
              final separateGroup =
                  fileVersion >= 25 &&
                  decodedNotation.tuplets.any((g) {
                    if (!g.independent || g.memberIds.isEmpty) return false;
                    final ownsOld =
                        g.includes(old) && g.contains(old.musicalPosition);
                    final ownsNew =
                        g.includes(note) && g.contains(note.musicalPosition);
                    // Inferred percussion gates may overlap when a finer local
                    // input step is added; only onsets define these attacks.
                    return ownsOld != ownsNew ||
                        (ownsOld &&
                            ownsNew &&
                            !old.durationIsExplicit &&
                            !note.durationIsExplicit);
                  });
              if (!separateGroup) {
                throw const FormatException(
                  'Overlapping durations on one instrument.',
                );
              }
            }
            active.add(note);
          }
        }
        measures.add(
          Measure(
            id: IdFactory.next('measure'),
            timeSignature: TimeSignature(numerator, denominator),
            notation: decodedNotation,
            sectionName: fileVersion >= 3 ? b['sectionName'] as String? : null,
            teacherNote: fileVersion >= 7 ? b['teacherNote'] as String? : null,
            notes: notes,
            rests: <StaffRest>[
              for (final dynamic rawRest
                  in (b['rests'] as List? ?? const <dynamic>[]))
                if (rawRest is Map &&
                    rawRest['instrument'] is String &&
                    rawRest['tick'] is int &&
                    rawRest['duration'] is int)
                  StaffRest(
                    id: IdFactory.next('rest'),
                    instrumentId: DrumKit.canonicalId(
                      rawRest['instrument'] as String,
                    ),
                    tick: rawRest['tick'] as int,
                    durationTicks: rawRest['duration'] as int,
                  ),
            ],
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
          }
          final String id = IdFactory.next('variation');
          variations.add(
            PatternVariation(
              id: id,
              name: variationName,
              notesByMeasureId: notesByMeasure,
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
        id: identity?.id ?? IdFactory.next('project'),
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
        createdAt: identity?.createdAt ?? now,
        modifiedAt: identity?.modifiedAt ?? now,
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
      final String instrumentId = DrumKit.canonicalId(
        item['instrument'] as String,
      );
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
          (fileVersion < 24 && exactPosition == null && tick % 40 != 0) ||
          (exactDuration == null && duration % 40 != 0) ||
          (exactPosition != null &&
              exactPosition.approximateTicks.round() != tick) ||
          (exactDuration != null &&
              exactDuration.approximateTicks.round() != duration) ||
          velocity < 1 ||
          velocity > 127) {
        throw const FormatException('Invalid variation note.');
      }
      final NoteArticulation articulation = _decodeArticulation(
        item['articulation'],
        instrumentId,
      );
      final DrumTechnique technique = _decodeTechnique(
        item['technique'],
        instrumentId: instrumentId,
        legacyArticulation: item['articulation'],
      );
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
          durationIsExplicit:
              fileVersion >= 17 && item['durationIsExplicit'] == true,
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
          roll: fileVersion >= 11 ? _decodeRollSpec(item['roll']) : null,
          beamDirective: BeamDirective.values.byName(
            item['beamDirective'] as String? ?? 'automatic',
          ),
          stemDirection: fileVersion >= 16 && item['stemDirection'] is String
              ? StemDirection.values.byName(item['stemDirection'] as String)
              : StemDirection.automatic,
          tieToNext: fileVersion >= 22 && item['tieToNext'] == true,
          importedStaffPosition: _importedStaffPosition(
            item['importedStaffPosition'],
          ),
          importedVoice: _importedVoice(item['importedVoice']),
          linearStemDirection:
              fileVersion >= 21 && item['linearStemDirection'] is String
              ? StemDirection.values.byName(
                  item['linearStemDirection'] as String,
                )
              : null,
          dynamicMark: fileVersion >= 15 && item['dynamicMark'] is String
              ? DynamicMark.values.byName(item['dynamicMark'] as String)
              : DynamicMark.none,
          dynamicGroupId: fileVersion >= 19
              ? item['dynamicGroupId'] as String?
              : null,
          dynamicBaseVelocity: fileVersion >= 19
              ? _decodeOptionalVelocity(item['dynamicBaseVelocity'])
              : null,
          articulationBaseVelocity: fileVersion >= 19
              ? _decodeOptionalVelocity(item['articulationBaseVelocity'])
              : null,
          articulationBaseArticulation: fileVersion >= 20
              ? _decodeOptionalArticulation(
                  item['articulationBaseArticulation'],
                )
              : null,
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

  static int? _importedVoice(Object? value) {
    if (value == null) return null;
    if (value is int && value >= 0 && value <= 3) return value;
    throw const FormatException('Invalid imported notation voice.');
  }

  static int? _importedStaffPosition(Object? value) {
    if (value == null) return null;
    if (value is int && value >= -12 && value <= 20) return value;
    throw const FormatException('Invalid imported staff position.');
  }

  static bool _sameMusicalNotes(List<DrumNote> a, List<DrumNote> b) {
    if (a.length != b.length) return false;
    String key(DrumNote note) =>
        '${note.instrumentId}:${note.tick}:${note.durationTicks}:'
        '${note.musicalPosition.numerator}/${note.musicalPosition.denominator}:'
        '${note.musicalDuration.numerator}/${note.musicalDuration.denominator}:'
        '${note.velocity}:${note.articulation.name}:${note.technique.name}:'
        '${note.sticking?.name}:${note.tieToNext}:'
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
      if (group.gainScale != null) 'gainScale': group.gainScale!,
      if (group.useHitVelocity) 'useHitVelocity': true,
      if (group.principalDelayTicks != 0)
        'principalDelayTicks': group.principalDelayTicks,
      if (group.pair != null)
        'pair': GracePairCodec.encode(group.pair!, includeIds: false),
      'hits': <Object>[
        for (final GraceHit hit in group.hits)
          <String, Object>{
            'instrument': DrumKit.canonicalId(hit.instrumentId),
            'delay': hit.delayTicksBefore,
            'velocity': hit.velocity,
            if (hit.sticking != null) 'sticking': hit.sticking!.name,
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
          'slashes': roll.slashes,
          'expanded': roll.expanded,
          if (roll.writtenDurationTicks != null)
            'writtenDuration': roll.writtenDurationTicks!,
          'lead': roll.lead.name,
          if (roll.sourcePair != null)
            'sourcePair': GracePairCodec.encode(roll.sourcePair!),
        };

  static RollSpec? _decodeRollSpec(Object? encoded) {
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

  static Map<String, Object> _encodeNotation(Measure bar) {
    final settings = bar.notation.copyWith(
      tuplets: [
        for (final g in bar.notation.tuplets)
          if (g.localGrid ||
              g.memberIds.isEmpty ||
              g.memberIds.any((id) => bar.notes.any((n) => n.id == id)))
            g.copyWith(
              memberIds: [
                for (final id in g.memberIds)
                  if (bar.notes.any((n) => n.id == id))
                    '${bar.notes.indexWhere((n) => n.id == id)}',
              ],
            ),
      ],
    );
    return settings.toJson();
  }

  static NotationSettings _decodeNotation(
    Object? raw,
    List<DrumNote> notes,
    int version,
  ) {
    final settings = NotationSettings.fromJson(raw);
    if (version < 24) return settings;
    return settings.copyWith(
      tuplets: [
        for (final g in settings.tuplets)
          g.copyWith(
            memberIds: [
              for (final ref in g.memberIds)
                if (int.tryParse(ref) case final index?
                    when index >= 0 && index < notes.length)
                  notes[index].id
                else
                  throw const FormatException(
                    'Invalid tuplet member reference.',
                  ),
            ],
          ),
      ],
    );
  }

  static GraceGroup? _decodeGraceGroup(Object? raw) {
    if (raw == null) return null;
    if (raw is! Map || raw['kind'] is! String || raw['hits'] is! List) {
      throw const FormatException('Invalid grace group.');
    }
    final kinds = GraceGroupKind.values.where(
      (kind) => kind.name == raw['kind'],
    );
    if (kinds.isEmpty) return null;
    final kind = kinds.single;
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
      final String instrumentId = DrumKit.canonicalId(
        rawHit['instrument'] as String,
      );
      final DrumInstrument? instrument = DrumKit.byId(instrumentId);
      final int delay = rawHit['delay'] as int;
      final int velocity = rawHit['velocity'] as int;
      final NoteArticulation articulation = _decodeArticulation(
        rawHit['articulation'] as String? ?? 'normal',
        instrumentId,
      );
      final DrumTechnique technique = _decodeTechnique(
        rawHit['technique'],
        instrumentId: instrumentId,
        legacyArticulation: rawHit['articulation'],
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
          sticking: rawHit['sticking'] == null
              ? null
              : StickingHand.values.byName(rawHit['sticking'] as String),
          articulation: articulation,
          technique: technique,
        ),
      );
    }
    try {
      return GraceGroup(
        kind: kind,
        gainScale: (raw['gainScale'] as num?)?.toDouble(),
        useHitVelocity: raw['useHitVelocity'] == true,
        principalDelayTicks: raw['principalDelayTicks'] as int? ?? 0,
        hits: hits,
        pair: GracePairCodec.decode(raw['pair'], preserveIds: false),
      );
    } on ArgumentError {
      throw const FormatException('Invalid grace group order.');
    }
  }

  static NoteArticulation _decodeArticulation(
    Object? raw,
    String instrumentId,
  ) {
    if (raw is! String) throw const FormatException('Invalid articulation.');
    // Older projects stored open hi-hat as an articulation. It is now a
    // technique, so normalize it while decoding to preserve saved projects.
    if (raw == 'open' && DrumKit.byId(instrumentId)?.isHiHat == true) {
      return NoteArticulation.normal;
    }
    try {
      return NoteArticulation.values.byName(raw);
    } on ArgumentError {
      throw const FormatException('Invalid articulation.');
    }
  }

  static DrumTechnique _decodeTechnique(
    Object? raw, {
    required String instrumentId,
    Object? legacyArticulation,
  }) {
    if ((raw == null || raw == DrumTechnique.standard.name) &&
        legacyArticulation == NoteArticulation.open.name &&
        instrumentId != 'pedal-hi-hat' &&
        DrumKit.byId(instrumentId)?.isHiHat == true) {
      return DrumTechnique.open;
    }
    if (raw == null) return DrumTechnique.standard;
    if (raw is! String) throw const FormatException('Invalid technique.');
    if (raw == 'deadStroke') return DrumTechnique.standard;
    try {
      return DrumTechnique.values.byName(raw);
    } on ArgumentError {
      throw const FormatException('Invalid technique.');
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

  static int? _decodeOptionalVelocity(Object? raw) {
    if (raw == null) return null;
    if (raw is! int || raw < 1 || raw > 127) {
      throw const FormatException('Invalid stored velocity.');
    }
    return raw;
  }

  static NoteArticulation? _decodeOptionalArticulation(Object? raw) {
    if (raw == null) return null;
    if (raw is! String) {
      throw const FormatException('Invalid stored articulation.');
    }
    try {
      return NoteArticulation.values.byName(raw);
    } on ArgumentError {
      throw const FormatException('Invalid stored articulation.');
    }
  }
}
