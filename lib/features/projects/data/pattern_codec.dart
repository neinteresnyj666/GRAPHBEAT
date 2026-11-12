import 'dart:convert';

import '../../../core/utilities/id_factory.dart';
import '../../editor/domain/entities/pattern.dart';
import '../../editor/domain/entities/measure.dart';
import '../../editor/domain/entities/note.dart';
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
  static const int maxInstrumentSampleBytes = 2 * 1024 * 1024;
  static const int maxProjectSampleBytes = 8 * 1024 * 1024;

  /// Serializes project data as portable JSON v8 without local record IDs.
  static String encode(DrumPattern p) =>
      const JsonEncoder.withIndent('  ').convert({
        'version': 8,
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
                    'velocity': n.velocity,
                    'articulation': n.articulation.name,
                    'beamDirective': n.beamDirective.name,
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
                          'instrument': note.instrumentId,
                          'tick': note.tick,
                          'duration': note.durationTicks,
                          'velocity': note.velocity,
                          'articulation': note.articulation.name,
                          'beamDirective': note.beamDirective.name,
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
              version != 8) ||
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
      if (version == 4 ||
          version == 5 ||
          version == 6 ||
          version == 7 ||
          version == 8) {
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
      if (version == 5 || version == 6 || version == 7 || version == 8) {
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
          if (tick < 0 ||
              duration < 1 ||
              tick % 40 != 0 ||
              duration % 40 != 0 ||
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
              velocity: velocity,
              articulation: NoteArticulation.values.byName(
                n['articulation'] as String,
              ),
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
              !instrument.supportedArticulations.contains(note.articulation)) {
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
          instrumentNotes.sort((a, b) => a.tick.compareTo(b.tick));
          var previousTick = -1;
          var furthestEnd = -1;
          for (final DrumNote note in instrumentNotes) {
            if (note.tick > previousTick && note.tick < furthestEnd) {
              throw const FormatException(
                'Overlapping durations on one instrument.',
              );
            }
            previousTick = note.tick;
            if (note.endTick > furthestEnd) furthestEnd = note.endTick;
          }
        }
        measures.add(
          Measure(
            id: IdFactory.next('measure'),
            timeSignature: TimeSignature(numerator, denominator),
            sectionName: fileVersion >= 3 ? b['sectionName'] as String? : null,
            teacherNote: fileVersion >= 7 ? b['teacherNote'] as String? : null,
            notes: notes,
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
      if (version == 6 || version == 7 || version == 8) {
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
      final DrumInstrument? instrument = DrumKit.byId(instrumentId);
      if (instrument == null ||
          !kit.contains(instrumentId) ||
          tick < 0 ||
          duration < 1 ||
          tick % 40 != 0 ||
          duration % 40 != 0 ||
          velocity < 1 ||
          velocity > 127) {
        throw const FormatException('Invalid variation note.');
      }
      final NoteArticulation articulation = NoteArticulation.values.byName(
        item['articulation'] as String,
      );
      if (!instrument.supportedArticulations.contains(articulation)) {
        throw const FormatException('Unsupported variation articulation.');
      }
      notes.add(
        DrumNote(
          id: IdFactory.next('note'),
          instrumentId: instrumentId,
          tick: tick,
          durationTicks: duration,
          velocity: velocity,
          articulation: articulation,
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

  static bool _sameMusicalNotes(List<DrumNote> a, List<DrumNote> b) {
    if (a.length != b.length) return false;
    String key(DrumNote note) =>
        '${note.instrumentId}:${note.tick}:${note.durationTicks}:'
        '${note.velocity}:${note.articulation.name}:${note.beamDirective.name}';
    final List<String> left = a.map(key).toList()..sort();
    final List<String> right = b.map(key).toList()..sort();
    for (var index = 0; index < left.length; index++) {
      if (left[index] != right[index]) return false;
    }
    return true;
  }
}
