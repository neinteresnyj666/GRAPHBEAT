import 'musical_position.dart';

/// Beam behavior for events that belong to an explicit tuplet group.
enum TupletBeamPolicy { automatic, join, separate }

/// Whether tuplet members are engraved as equal slots or keep their own
/// written values while sharing the tuplet's exact onset grid.
enum TupletDurationPolicy { slotValues, preserveMemberValues }

/// A flat, measure-local rhythmic group.
///
/// The group spans [normalCount] units of [normalUnitTicks], divided into
/// [actualCount] actual slots. Member IDs are stable note-event IDs; rests are
/// represented by empty slots and are not fabricated as note events.
final class TupletGroup {
  TupletGroup({
    required this.id,
    required this.start,
    required this.actualCount,
    required this.normalCount,
    required this.normalUnitTicks,
    required List<String> memberNoteIds,
    this.beamPolicy = TupletBeamPolicy.automatic,
    this.durationPolicy = TupletDurationPolicy.slotValues,
  }) : memberNoteIds = List<String>.unmodifiable(memberNoteIds) {
    if (id.trim().isEmpty ||
        start.numerator < 0 ||
        actualCount < 2 ||
        actualCount > 64 ||
        normalCount < 1 ||
        normalCount > 64 ||
        normalUnitTicks < 1 ||
        normalUnitTicks > 15360 ||
        this.memberNoteIds.isEmpty ||
        this.memberNoteIds.length > 4096 ||
        this.memberNoteIds.any((String id) => id.trim().isEmpty) ||
        this.memberNoteIds.toSet().length != this.memberNoteIds.length) {
      throw ArgumentError('Invalid tuplet group.');
    }
  }

  final String id;
  final MusicalPosition start;
  final int actualCount;
  final int normalCount;
  final int normalUnitTicks;
  final List<String> memberNoteIds;
  final TupletBeamPolicy beamPolicy;
  final TupletDurationPolicy durationPolicy;

  MusicalPosition get duration =>
      MusicalPosition.fromTicks(normalUnitTicks * normalCount);
  MusicalPosition get end => start + duration;
  MusicalPosition get slotDuration => duration.dividedBy(actualCount);

  TupletGroup copyWith({MusicalPosition? start}) => TupletGroup(
    id: id,
    start: start ?? this.start,
    actualCount: actualCount,
    normalCount: normalCount,
    normalUnitTicks: normalUnitTicks,
    memberNoteIds: memberNoteIds,
    beamPolicy: beamPolicy,
    durationPolicy: durationPolicy,
  );

  Map<String, Object> toJson() => <String, Object>{
    'id': id,
    'start': start.toJson(),
    'actual': actualCount,
    'normal': normalCount,
    'unitTicks': normalUnitTicks,
    'members': memberNoteIds,
    'beam': beamPolicy.name,
    'durationPolicy': durationPolicy.name,
  };

  factory TupletGroup.fromJson(Object? value) {
    if (value is! Map ||
        value['id'] is! String ||
        value['actual'] is! int ||
        value['normal'] is! int ||
        value['unitTicks'] is! int ||
        value['members'] is! List ||
        (value['members'] as List).any((Object? id) => id is! String)) {
      throw const FormatException('Invalid tuplet group.');
    }
    try {
      return TupletGroup(
        id: value['id'] as String,
        start: MusicalPosition.fromJson(value['start']),
        actualCount: value['actual'] as int,
        normalCount: value['normal'] as int,
        normalUnitTicks: value['unitTicks'] as int,
        memberNoteIds: (value['members'] as List).cast<String>(),
        beamPolicy: TupletBeamPolicy.values.byName(
          value['beam'] as String? ?? TupletBeamPolicy.automatic.name,
        ),
        durationPolicy: TupletDurationPolicy.values.byName(
          value['durationPolicy'] as String? ??
              TupletDurationPolicy.slotValues.name,
        ),
      );
    } on FormatException {
      rethrow;
    } on ArgumentError {
      throw const FormatException('Invalid tuplet group.');
    } on StateError {
      throw const FormatException('Invalid tuplet group.');
    }
  }
}
