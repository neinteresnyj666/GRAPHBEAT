import '../../../core/utilities/id_factory.dart';
import '../../editor/domain/entities/instrument.dart';
import '../../editor/domain/entities/musical_position.dart';
import '../../editor/domain/entities/note.dart';

/// Shared by portable files and the existing SQLite grace-group JSON column.
abstract final class GracePairCodec {
  static Map<String, Object?> encode(
    GracePair pair, {
    bool includeIds = true,
  }) => {
    'reversed': pair.reversed,
    'first': _encodeNote(pair.first, includeIds),
    'second': _encodeNote(pair.second, includeIds),
  };

  static GracePair? decode(Object? raw, {bool preserveIds = true}) {
    if (raw == null) return null;
    if (raw is! Map || raw['reversed'] is! bool) {
      throw const FormatException('Invalid flam pair.');
    }
    try {
      return GracePair(
        first: _decodeNote(raw['first'], preserveIds),
        second: _decodeNote(raw['second'], preserveIds),
        reversed: raw['reversed'] as bool,
      );
    } on ArgumentError {
      throw const FormatException('Invalid flam pair notes.');
    } on TypeError {
      throw const FormatException('Invalid flam source property type.');
    }
  }

  static Map<String, Object?> _encodeNote(DrumNote n, bool ids) => {
    if (ids) 'id': n.id,
    'instrument': DrumKit.canonicalId(n.instrumentId),
    'tick': n.tick,
    'duration': n.durationTicks,
    if (n.exactPosition != null) 'exactPosition': n.exactPosition!.toJson(),
    if (n.exactDuration != null) 'exactDuration': n.exactDuration!.toJson(),
    'explicit': n.durationIsExplicit,
    'velocity': n.velocity,
    'articulation': n.articulation.name,
    'technique': n.technique.name,
    'sticking': n.sticking?.name,
    'beam': n.beamDirective.name,
    'stem': n.stemDirection.name,
    'linearStem': n.linearStemDirection?.name,
    'dynamic': n.dynamicMark.name,
    'dynamicGroup': n.dynamicGroupId,
    'dynamicBase': n.dynamicBaseVelocity,
    'articulationBase': n.articulationBaseArticulation?.name,
    'articulationVelocity': n.articulationBaseVelocity,
    'comment': n.teacherComment,
  };

  static DrumNote _decodeNote(Object? value, bool ids) {
    if (value is! Map ||
        value['instrument'] is! String ||
        value['tick'] is! int ||
        value['duration'] is! int ||
        value['velocity'] is! int) {
      throw const FormatException('Invalid flam source note.');
    }
    final instrument = DrumKit.byId(value['instrument'] as String);
    final tick = value['tick'] as int, duration = value['duration'] as int;
    final velocity = value['velocity'] as int;
    final position = value['exactPosition'] == null
        ? null
        : MusicalPosition.fromJson(value['exactPosition']);
    final length = value['exactDuration'] == null
        ? null
        : MusicalPosition.fromJson(value['exactDuration']);
    if (instrument == null ||
        tick < 0 ||
        duration <= 0 ||
        velocity < 1 ||
        velocity > 127 ||
        (position != null &&
            (position.numerator < 0 ||
                position.approximateTicks.round() != tick)) ||
        (length != null &&
            (length.numerator <= 0 ||
                length.approximateTicks.round() != duration))) {
      throw const FormatException('Invalid flam source timing.');
    }
    T parse<T extends Enum>(List<T> options, Object? raw) {
      if (raw is! String) {
        throw const FormatException('Invalid flam source property.');
      }
      return options.byName(raw);
    }

    final articulation = parse(NoteArticulation.values, value['articulation']);
    final technique = parse(DrumTechnique.values, value['technique']);
    if (!instrument.supportsArticulation(articulation) ||
        !instrument.supportsTechnique(technique)) {
      throw const FormatException('Unsupported flam source technique.');
    }
    return DrumNote(
      id: ids && value['id'] is String
          ? value['id'] as String
          : IdFactory.next('note'),
      instrumentId: instrument.id,
      tick: tick,
      durationTicks: duration,
      exactPosition: position,
      exactDuration: length,
      durationIsExplicit: value['explicit'] == true,
      velocity: velocity,
      articulation: articulation,
      technique: technique,
      sticking: value['sticking'] == null
          ? null
          : parse(StickingHand.values, value['sticking']),
      beamDirective: parse(BeamDirective.values, value['beam']),
      stemDirection: parse(StemDirection.values, value['stem']),
      linearStemDirection: value['linearStem'] == null
          ? null
          : parse(StemDirection.values, value['linearStem']),
      dynamicMark: parse(DynamicMark.values, value['dynamic']),
      dynamicGroupId: value['dynamicGroup'] as String?,
      dynamicBaseVelocity: value['dynamicBase'] as int?,
      articulationBaseArticulation: value['articulationBase'] == null
          ? null
          : parse(NoteArticulation.values, value['articulationBase']),
      articulationBaseVelocity: value['articulationVelocity'] as int?,
      teacherComment: value['comment'] as String?,
    );
  }
}
