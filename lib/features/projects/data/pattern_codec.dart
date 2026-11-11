import 'dart:convert';

import '../../../core/utilities/id_factory.dart';
import '../../editor/domain/entities/pattern.dart';
import '../../editor/domain/entities/measure.dart';
import '../../editor/domain/entities/note.dart';
import '../../editor/domain/entities/time_signature.dart';
import '../../editor/domain/entities/instrument.dart';
import '../../editor/domain/entities/grid_subdivision.dart';
import '../../editor/domain/entities/tempo_region.dart';

/// Версионированный переносимый формат. Содержит музыкальные данные и сетку
/// ввода, но не координаты, выделение или идентификаторы базы. Контракт:
/// docs/FILE_FORMAT.md.
abstract final class PatternCodec {
  /// Сериализует музыкальные значения в JSON v1 / 960 PPQ. Не экспортирует локальные ID.
  static String encode(DrumPattern p) =>
      const JsonEncoder.withIndent('  ').convert({
        'version': 1,
        'ppq': 960,
        'name': p.name,
        'tempo': p.tempo,
        'grid': p.grid.name,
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
              'notes': [
                for (final n in m.notes)
                  {
                    'instrument': n.instrumentId,
                    'tick': n.tick,
                    'duration': n.durationTicks,
                    'velocity': n.velocity,
                    'articulation': n.articulation.name,
                    'beamDirective': n.beamDirective.name,
                  },
              ],
            },
        ],
      });

  /// Imports are new projects, so IDs cannot overwrite an existing library item.
  static DrumPattern decode(String source) {
    if (source.length > 5000000) {
      throw const FormatException('File is too large (5 MB maximum).');
    }
    try {
      final p = jsonDecode(source) as Map<String, dynamic>;
      if (p['version'] != 1 || p['ppq'] != 960) {
        throw const FormatException('Unsupported project version or PPQ.');
      }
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
            notes: notes,
          ),
        );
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
}
