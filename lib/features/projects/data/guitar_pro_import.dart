import 'dart:convert';
import 'dart:typed_data';

import '../../../core/utilities/id_factory.dart';
import '../../editor/domain/entities/instrument.dart';
import '../../editor/domain/entities/measure.dart';
import '../../editor/domain/entities/musical_position.dart';
import '../../editor/domain/entities/musical_time.dart';
import '../../editor/domain/entities/notation_settings.dart';
import '../../editor/domain/entities/note.dart';
import '../../editor/domain/entities/pattern.dart';
import '../../editor/domain/entities/tempo_region.dart';
import '../../editor/domain/entities/time_signature.dart';
import '../../editor/domain/entities/triplet_feel.dart';
import 'guitar_pro_reader_stub.dart'
    if (dart.library.js_interop) 'guitar_pro_reader_web.dart'
    if (dart.library.io) 'guitar_pro_reader_macos.dart';

const guitarProExtensions = ['gp', 'gpx', 'gp5', 'gp4', 'gp3'];
const maxGuitarProBytes = 20 * 1024 * 1024;

Future<GuitarProScore> loadGuitarPro(Uint8List bytes, String fileName) async {
  if (bytes.length > maxGuitarProBytes) {
    throw const FormatException('Guitar Pro file exceeds 20 MB.');
  }
  return GuitarProScore.decode(await readGuitarPro(bytes), fileName);
}

class GuitarProScore {
  GuitarProScore._(this.title, this.tempo, this._tracks);
  final String title;
  final int tempo;
  final List<Map<String, dynamic>> _tracks;

  factory GuitarProScore.decode(String json, String fileName) {
    final data = jsonDecode(json) as Map<String, dynamic>;
    final title = (data['title'] as String?)?.trim();
    return GuitarProScore._(
      title == null || title.isEmpty
          ? fileName.replaceFirst(RegExp(r'\.[^.]+$'), '')
          : title,
      (data['tempo'] as num?)?.round() ?? 120,
      (data['tracks'] as List).cast<Map<String, dynamic>>(),
    );
  }

  List<String> get trackNames => [
    for (final (index, track) in _tracks.indexed)
      (track['name'] as String?)?.trim().isNotEmpty == true
          ? track['name'] as String
          : 'Drums ${index + 1}',
  ];

  ({DrumPattern pattern, List<String> warnings}) convertTrack(int index) {
    final track = _tracks[index];
    final warnings = <String, (int, int)>{};
    void warn(String reason, int bar) {
      final previous = warnings[reason];
      warnings[reason] = ((previous?.$1 ?? 0) + 1, previous?.$2 ?? bar);
    }

    final notes = <Measure>[];
    final tempoMarks = <int, int>{};
    final int initialTempo = MusicalTime.clampTempo(tempo);
    if (initialTempo != tempo) warn('Tempo outside GraphBeat range', 1);
    var offset = 0;
    String? section;
    var previousFeel = TripletFeel.none;
    for (final (i, source)
        in (track['bars'] as List).cast<Map<String, dynamic>>().indexed) {
      final bar = i + 1;
      final numerator = source['top'] as int;
      final denominator = source['bottom'] as int;
      if (numerator < 1 ||
          numerator > 64 ||
          ![1, 2, 4, 8, 16, 32].contains(denominator)) {
        throw FormatException('Unsupported time signature in bar $bar.');
      }
      final meter = TimeSignature(numerator, denominator);
      String? marker;
      if (source['section'] case final String label
          when label.trim().isNotEmpty) {
        final text = StringBuffer();
        for (final rune in label.trim().runes) {
          final character = String.fromCharCode(rune);
          if (text.length + character.length > 32) break;
          text.write(character);
        }
        marker = text.toString();
        if (marker != label.trim()) warn('Section name shortened to fit', bar);
      }
      if (source['repeat'] == true) {
        warn('Repeats and alternate endings are shown in written order', bar);
      }
      if (source['pickup'] == true) {
        warn('Pickup uses a full-length GraphBeat measure', bar);
      }
      for (final event in (source['tempo'] as List).cast<List>()) {
        final ratio = event[0] as num;
        final bpm = (event[1] as num).round();
        final mapped = MusicalTime.clampTempo(bpm);
        if (mapped != bpm) warn('Tempo outside GraphBeat range', bar);
        if (event[2] == true) {
          warn('Gradual tempo change imported as a step', bar);
        }
        final tick = (ratio * meter.measureTicks).round();
        if (tick >= 0 && tick <= meter.measureTicks) {
          tempoMarks[offset + tick] = mapped;
        }
      }
      final feel = switch (source['feel']) {
        1 => TripletFeel.triplet16th,
        2 => TripletFeel.triplet8th,
        3 => TripletFeel.dotted16th,
        4 => TripletFeel.dotted8th,
        5 => TripletFeel.scottish16th,
        6 => TripletFeel.scottish8th,
        _ => TripletFeel.none,
      };
      final measure = _convertBar(
        source,
        meter,
        marker,
        feel == previousFeel ? null : feel,
        (message) => warn(message, bar),
      );
      section = measure.sectionName ?? section;
      notes.add(measure.copyWith(sectionName: section));
      previousFeel = feel;
      offset += meter.measureTicks;
    }
    if (notes.isEmpty) {
      throw const FormatException('The percussion track contains no measures.');
    }
    if (notes.every((m) => m.notes.isEmpty)) {
      throw const FormatException(
        'No supported drum hits were found on this track.',
      );
    }
    final startTempo = tempoMarks.remove(0) ?? initialTempo;
    final marks = tempoMarks.keys.where((tick) => tick < offset).toList()
      ..sort();
    final now = DateTime.now();
    final name = _tracks.length > 1 ? '$title — ${trackNames[index]}' : title;
    return (
      pattern: DrumPattern(
        id: IdFactory.next('gp'),
        name: String.fromCharCodes(
          name.isEmpty ? 'Guitar Pro drums'.runes : name.runes.take(60),
        ),
        tempo: startTempo,
        measures: notes,
        tempoRegions: [
          for (var i = 0; i < marks.length; i++)
            TempoRegion(
              startTick: marks[i],
              endTick: i + 1 < marks.length ? marks[i + 1] : offset,
              bpm: tempoMarks[marks[i]]!,
            ),
        ],
        createdAt: now,
        modifiedAt: now,
      ),
      warnings: [
        for (final MapEntry(key: message, value: (count, bar))
            in warnings.entries)
          '$message (bar $bar${count > 1 ? ', $count occurrences' : ''}).',
      ],
    );
  }
}

Measure _convertBar(
  Map<String, dynamic> source,
  TimeSignature meter,
  String? section,
  TripletFeel? feel,
  void Function(String) warn,
) {
  final hits = <DrumNote>[];
  final rests = <StaffRest>[];
  final tuplets = <TupletHint>[];
  final occupied = <(String, MusicalPosition)>{};
  final end = MusicalPosition.fromTicks(meter.measureTicks);
  final voices = (source['voices'] as List).cast<List>();
  final restVoices = <String, int>{};
  final beatText = <String, String>{};
  for (final (voiceIndex, voice) in voices.indexed) {
    final annotations =
        <({MusicalPosition at, String text, int start, int end})>[];
    final beats = voice.cast<Map<String, dynamic>>();
    final anchor =
        beats
            .expand(_hits)
            .map(_instrumentId)
            .whereType<String>()
            .firstOrNull ??
        'snare';
    var at = MusicalPosition.fromTicks(0);
    var pendingGrace =
        <({Map<String, dynamic> hit, int ticks, num? playback, bool onBeat})>[];
    MusicalPosition? groupStart;
    var groupActual = 0, groupNormal = 0, groupBase = 0, groupCount = 0;
    var members = <String>[];
    for (final beat in beats) {
      final value = beat['value'] as int;
      final dots = (beat['dots'] as int).clamp(0, 4);
      final base = value > 0
          ? MusicalTime.ticksPerWholeNote ~/ value
          : value < 0
          ? MusicalTime.ticksPerWholeNote * -value
          : 0;
      if (base <= 0) {
        throw const FormatException('Invalid Guitar Pro note value.');
      }
      final actual = beat['actual'] as int;
      final normal = beat['normal'] as int;
      final isTuplet = actual > 1 && normal > 0 && actual != normal;
      final dotFactor = 1 << dots;
      var duration = MusicalPosition(base * (2 * dotFactor - 1), dotFactor);
      if (isTuplet) duration = (duration * normal).dividedBy(actual);
      if ((beat['grace'] as int) != 0) {
        for (final hit in _hits(beat)) {
          pendingGrace.add((
            hit: hit,
            playback: beat['playbackStart'] as num?,
            onBeat: beat['grace'] == 1,
            ticks: duration.approximateTicks.round().clamp(1, 3840),
          ));
        }
        continue;
      }
      if (at.compareTo(end) >= 0) {
        if (_hits(beat).isNotEmpty) {
          warn('Hit past the written measure skipped');
        }
        break;
      }
      if ((at + duration).compareTo(end) > 0) {
        if (beat['rest'] != true) warn('Duration clipped at the bar line');
        duration = end - at;
      }
      if (dots > 1 || base < 60 || base > 3840) {
        warn('Written value respelled by GraphBeat');
      }
      final beatHits = _hits(beat);
      final imported = <DrumNote>[];
      for (final hit in beatHits) {
        final instrumentId = _instrumentId(hit);
        if (instrumentId == null) {
          warn(
            'Unsupported drum element ${hit['element'] ?? hit['midi'] ?? hit['code'] ?? 'without an instrument code'} skipped',
          );
          continue;
        }
        if (!occupied.add((instrumentId, at))) {
          warn(
            'Coincident $instrumentId hits share one GraphBeat cell; extra hit skipped',
          );
          continue;
        }
        final instrument = DrumKit.requireById(instrumentId);
        final articulation = _articulation(hit, instrument);
        if (hit['ghost'] == true && articulation != NoteArticulation.ghost) {
          warn('Ghost articulation unavailable for this drum element');
        }
        final tremolo = beat['tremolo'] as int?;
        final roll = _measuredRoll(base, dots, tremolo);
        if (tremolo != null && roll == null) {
          warn('Unsupported tremolo spacing imported as its principal note');
        }
        imported.add(
          DrumNote(
            id: IdFactory.next('gp-hit'),
            instrumentId: instrumentId,
            tick: at.approximateTicks.round(),
            durationTicks: duration.approximateTicks.round().clamp(
              1,
              meter.measureTicks,
            ),
            exactPosition: at,
            exactDuration: duration,
            durationIsExplicit: true,
            importedVoice: voiceIndex.clamp(0, 3),
            technique: DrumKit.defaultTechnique(instrumentId),
            articulation: articulation,
            velocity: _velocity(hit, articulation),
            roll: roll,
            stemDirection: switch (beat['stem']) {
              0 => StemDirection.up,
              1 => StemDirection.down,
              _ => StemDirection.automatic,
            },
            beamDirective: switch (beat['beam']) {
              1 => BeamDirective.breakBeam,
              2 => BeamDirective.connect,
              3 => BeamDirective.breakSecondary,
              _ => BeamDirective.automatic,
            },
            tieToNext: hit['tie'] == true,
          ),
        );
      }
      if (pendingGrace.isNotEmpty) {
        if (imported.isEmpty) {
          warn('Grace notes without a supported principal skipped');
        } else {
          final groups = <int, List<GraceHit>>{};
          var before = 0;
          final mainPlayback = beat['playbackStart'] as num?;
          final mainDisplay = beat['displayStart'] as num?;
          final onBeat = pendingGrace.any((item) => item.onBeat);
          final principalDelay =
              onBeat && mainPlayback != null && mainDisplay != null
              ? (mainPlayback - mainDisplay).round().clamp(0, 3840)
              : 0;
          if (onBeat && principalDelay == 0) {
            warn('On-beat grace lacked a playable principal offset');
          }
          for (final item in pendingGrace.reversed) {
            before += item.ticks;
            final id = _instrumentId(item.hit);
            if (id == null) {
              warn('Unsupported grace stroke skipped');
              continue;
            }
            final match = imported.indexWhere(
              (note) => note.instrumentId == id,
            );
            final principal = match < 0 ? 0 : match;
            final strokes = groups.putIfAbsent(principal, () => []);
            final delay = mainPlayback != null && item.playback != null
                ? (mainPlayback - item.playback!).round()
                : before;
            if (delay <= 0 ||
                strokes.length >= 8 ||
                strokes.any((hit) => hit.delayTicksBefore == delay)) {
              warn('Grace stroke timing could not be represented');
              continue;
            }
            final instrument = DrumKit.requireById(id);
            final articulation = _articulation(item.hit, instrument);
            strokes.add(
              GraceHit(
                id: IdFactory.next('gp-grace'),
                instrumentId: id,
                delayTicksBefore: delay,
                velocity: _velocity(item.hit, articulation),
                technique: DrumKit.defaultTechnique(id),
              ),
            );
          }
          for (final entry in groups.entries) {
            final strokes = entry.value;
            if (strokes.isEmpty) continue;
            strokes.sort(
              (a, b) => a.delayTicksBefore.compareTo(b.delayTicksBefore),
            );
            imported[entry.key] = imported[entry.key].copyWith(
              graceGroup: GraceGroup(
                kind: strokes.length == 2
                    ? GraceGroupKind.drag
                    : GraceGroupKind.flam,
                hits: strokes,
                useHitVelocity: true,
                principalDelayTicks: principalDelay,
              ),
            );
          }
        }
        pendingGrace = [];
      }
      annotations.add((
        at: at,
        text: (beat['text'] as String? ?? '').trim().replaceAll(
          RegExp(r'\s+'),
          ' ',
        ),
        start: hits.length,
        end: hits.length + imported.length,
      ));
      hits.addAll(imported);
      if (beat['rest'] == true) {
        if (at.isWholeTick && duration.isWholeTick) {
          restVoices[NotationSettings.enteredRestKey(
            anchor,
            at.wholeTicks,
            duration.wholeTicks,
          )] = voiceIndex.clamp(
            0,
            3,
          );
          rests.add(
            StaffRest(
              id: IdFactory.next('gp-rest'),
              instrumentId: anchor,
              tick: at.wholeTicks,
              durationTicks: duration.wholeTicks,
            ),
          );
        } else {
          warn('Fractional rest is engraved from the surrounding rhythm');
        }
      }
      if (isTuplet &&
          dots == 0 &&
          actual <= 32 &&
          normal <= 32 &&
          [3840, 1920, 960, 480, 240, 120, 60].contains(base)) {
        if (groupStart == null ||
            actual != groupActual ||
            normal != groupNormal ||
            base != groupBase) {
          if (groupStart != null) {
            warn('Mixed-value tuplet transferred as exact events');
          }
          groupStart = at;
          groupCount = 0;
          groupActual = actual;
          groupNormal = normal;
          groupBase = base;
          members = [];
        }
        members.addAll(imported.map((note) => note.id));
        groupCount++;
        if (groupCount == actual) {
          final hint = TupletHint(
            start: groupStart,
            baseDuration: base,
            actualCount: actual,
            normalCount: normal,
            independent: true,
            memberIds: List.unmodifiable(members),
          );
          if (members.isNotEmpty && hint.end.compareTo(end) <= 0) {
            tuplets.add(hint);
          }
          groupStart = null;
        }
      } else if (groupStart != null || isTuplet) {
        warn('Mixed-value tuplet transferred as exact events');
        groupStart = null;
      }
      at += duration;
    }
    for (final (index, annotation) in annotations.indexed) {
      final label = annotation.text;
      if (label.isEmpty) continue;
      final sticking = _stickingMarks(label);
      if (sticking.isNotEmpty &&
          index + sticking.length <= annotations.length) {
        final targets = <(int, StickingHand)>[];
        for (final (offset, mark) in sticking.indexed) {
          final beat = annotations[index + offset];
          if (offset > 0 && beat.text.isNotEmpty) break;
          final candidates = [
            for (var i = beat.start; i < beat.end; i++)
              if (hits[i].sticking == null && _acceptsSticking(hits[i], mark))
                i,
          ];
          if (candidates.length != 1) break;
          targets.add((candidates.single, mark));
        }
        if (targets.length == sticking.length) {
          for (final (i, mark) in targets) {
            hits[i] = hits[i].copyWith(sticking: mark);
          }
          continue;
        }
      }
      if (sticking.isEmpty &&
          annotation.at == MusicalPosition.fromTicks(0) &&
          annotation.start != annotation.end) {
        if (section == null) {
          final name = StringBuffer();
          for (final rune in label.runes) {
            final character = String.fromCharCode(rune);
            if (name.length + character.length > 32) break;
            name.write(character);
          }
          section = name.toString();
          if (section != label) warn('Section name shortened to fit');
          continue;
        }
        if (section == label) continue;
      }
      final key = annotation.at.approximateTicks.round().toString();
      final old = beatText[key];
      if (old != label) {
        beatText[key] = String.fromCharCodes(
          (old == null ? label : '$old · $label').runes.take(120),
        );
      }
    }
    if (groupStart != null) {
      warn('Incomplete tuplet transferred as exact events');
    }
    if (pendingGrace.isNotEmpty) {
      warn('Trailing grace notes without a principal skipped');
    }
  }

  final safeRests = <StaffRest>[];
  for (final rest in rests) {
    final voice =
        restVoices[NotationSettings.enteredRestKey(
          rest.instrumentId,
          rest.tick,
          rest.durationTicks,
        )];
    final start = MusicalPosition.fromTicks(rest.tick);
    final stop = MusicalPosition.fromTicks(rest.tick + rest.durationTicks);
    if (hits.any(
      (n) =>
          n.instrumentId == rest.instrumentId &&
          n.importedVoice == voice &&
          n.musicalPosition.compareTo(stop) < 0 &&
          n.musicalEnd.compareTo(start) > 0,
    )) {
      warn('Overlapping rest inferred from the remaining voice');
    } else {
      safeRests.add(rest);
    }
  }
  return Measure(
    id: IdFactory.next('gp-bar'),
    timeSignature: meter,
    notation: NotationSettings(
      tuplets: tuplets,
      tripletFeel: feel,
      importedRestVoices: restVoices,
      importedBeatText: beatText,
    ),
    sectionName: section,
    notes: hits,
    rests: safeRests,
  );
}

List<StickingHand> _stickingMarks(String text) {
  final compact = text.toUpperCase().replaceAll(RegExp(r'[\s,/-]'), '');
  if (!RegExp(r'^[RLKHF]{1,32}$').hasMatch(compact)) return const [];
  return [
    for (final letter in compact.split(''))
      switch (letter) {
        'R' => StickingHand.right,
        'L' => StickingHand.left,
        'K' => StickingHand.kick,
        _ => StickingHand.foot,
      },
  ];
}

bool _acceptsSticking(DrumNote note, StickingHand mark) => switch (mark) {
  StickingHand.kick => DrumKit.familyId(note.instrumentId) == 'kick',
  StickingHand.foot => note.instrumentId == 'pedal-hi-hat',
  StickingHand.right || StickingHand.left =>
    DrumKit.requireById(note.instrumentId).voice == DrumVoice.hand,
};

List<Map<String, dynamic>> _hits(Map<String, dynamic> beat) =>
    (beat['hits'] as List).cast<Map<String, dynamic>>();

String? _instrumentId(Map<String, dynamic> hit) {
  final element = (hit['element'] as String?)?.toLowerCase() ?? '';
  final midi = hit['midi'] ?? hit['code'];
  if (element.contains('hi-hat') && element.contains('half')) {
    return 'half-open-hi-hat';
  }
  if (element.contains('snare') && element.contains('rim')) {
    return 'snare-rimshot';
  }
  return switch (midi) {
    29 || 94 => 'ride-choked',
    35 => 'kick',
    36 => 'kick-f',
    31 || 33 || 37 => 'snare-side-stick',
    34 || 38 || 40 => 'snare',
    41 || 45 => 'low-tom',
    43 => 'very-low-tom',
    47 => 'mid-tom',
    48 || 50 => 'high-tom',
    42 => 'hi-hat',
    44 => 'pedal-hi-hat',
    46 => 'open-hi-hat',
    49 => 'crash',
    57 => 'crash-2',
    51 || 126 => 'ride',
    93 => 'ride-edge',
    // Both GM ride pitches map to the single supported Ride staff row.
    59 => 'ride',
    52 => 'china',
    53 || 127 => 'ride-bell',
    55 => 'splash',
    56 || 99 || 100 || 101 || 102 || 103 => 'cowbell',
    91 => 'snare-rimshot',
    92 => 'half-open-hi-hat',
    95 => 'splash-choked',
    96 => 'china-choked',
    97 || 98 => 'crash-choked',
    _ => null,
  };
}

NoteArticulation _articulation(
  Map<String, dynamic> hit,
  DrumInstrument instrument,
) {
  if (hit['ghost'] == true) {
    return NoteArticulation.ghost;
  }
  if ([1, 2].contains(hit['accent']) &&
      instrument.supportsArticulation(NoteArticulation.accent)) {
    return NoteArticulation.accent;
  }
  return NoteArticulation.normal;
}

int _velocity(Map<String, dynamic> hit, NoteArticulation articulation) {
  if (hit['ghost'] == true) return NoteArticulation.ghost.defaultVelocity;
  if (articulation == NoteArticulation.ghost ||
      articulation == NoteArticulation.accent) {
    return articulation.defaultVelocity;
  }
  const levels = [16, 33, 49, 64, 80, 96, 112, 127];
  return levels[((hit['dynamic'] as int?) ?? 4).clamp(0, 7)];
}

RollSpec? _measuredRoll(int base, int dots, int? subdivision) {
  if (subdivision == null ||
      subdivision <= 0 ||
      ![3840, 1920, 960, 480, 240, 120].contains(base) ||
      dots > 1) {
    return null;
  }
  final written = dots == 0 ? base : base * 3 ~/ 2;
  final step = MusicalTime.ticksPerWholeNote ~/ subdivision;
  for (var slash = 1; slash <= RollSpec.maxSlashesFor(written); slash++) {
    final candidate = RollSpec(slashes: slash, writtenDurationTicks: written);
    if (candidate.stepFor(MusicalPosition.fromTicks(written)) ==
        MusicalPosition.fromTicks(step)) {
      return candidate;
    }
  }
  return null;
}
