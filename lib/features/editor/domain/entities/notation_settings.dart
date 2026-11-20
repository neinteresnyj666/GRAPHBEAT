import 'note.dart';
import 'musical_position.dart';
import 'instrument.dart';
import 'time_signature.dart';
import 'triplet_feel.dart';

/// Saved musical interpretation; independent of the editor's snapping grid.
final class NotationSettings {
  const NotationSettings({
    this.beatGroups = const [],
    this.detectTuplets = true,
    this.tuplets = const [],
    this.inputGrids = const [],
    this.tripletFeel,
  });
  final List<int> beatGroups;
  final bool detectTuplets;
  final List<TupletHint> tuplets;

  /// Saved entry geometry. Never consumed by engraving.
  final List<TupletHint> inputGrids;

  /// Null inherits the preceding bar; none explicitly restores straight time.
  final TripletFeel? tripletFeel;
  void validate(TimeSignature meter) {
    if (beatGroups.isNotEmpty &&
        (beatGroups.any((n) => n <= 0) ||
            beatGroups.fold<int>(0, (a, b) => a + b) != meter.numerator)) {
      throw ArgumentError(
        'Beat groups must add up to the time signature numerator.',
      );
    }
    if (inputGrids.isNotEmpty) {
      NotationSettings(tuplets: inputGrids).validate(meter);
    }
    final end = MusicalPosition.fromTicks(meter.measureTicks);
    final sorted = [...tuplets]..sort((a, b) => a.start.compareTo(b.start));
    for (var i = 0; i < sorted.length; i++) {
      final h = sorted[i];
      if (![3840, 1920, 960, 480, 240, 120, 60].contains(h.baseDuration) ||
          h.actualCount < 2 ||
          h.actualCount > 32 ||
          h.normalCount < 1 ||
          h.normalCount > 32 ||
          (h.subdivision < 1 ||
              h.subdivision > 64 ||
              (h.subdivision & (h.subdivision - 1)) != 0) ||
          h.baseDuration ~/ h.subdivision < 60 ||
          h.step.approximateTicks < 1 ||
          h.instruments.any((id) => DrumKit.byId(id) == null) ||
          h.start.numerator < 0 ||
          h.end.compareTo(end) > 0 ||
          sorted
              .take(i)
              .any(
                (other) =>
                    other.end.compareTo(h.start) > 0 &&
                    !(other.memberIds.isNotEmpty &&
                        h.memberIds.isNotEmpty &&
                        !other.memberIds.any(h.memberIds.contains) &&
                        !other.localGrid &&
                        !h.localGrid) &&
                    (other.instruments.isEmpty ||
                        h.instruments.isEmpty ||
                        other.instruments.any(h.instruments.contains)),
              )) {
        throw ArgumentError(
          'Tuplet ranges must fit the measure and must not overlap.',
        );
      }
    }
  }

  NotationSettings forMeter(TimeSignature meter) => copyWith(
    beatGroups: beatGroups.fold<int>(0, (a, b) => a + b) == meter.numerator
        ? beatGroups
        : [],
    inputGrids: inputGrids
        .where(
          (g) =>
              g.end.compareTo(MusicalPosition.fromTicks(meter.measureTicks)) <=
              0,
        )
        .toList(),
    tuplets: tuplets
        .where(
          (t) =>
              t.end.compareTo(MusicalPosition.fromTicks(meter.measureTicks)) <=
              0,
        )
        .toList(),
  );
  NotationSettings copyWith({
    List<int>? beatGroups,
    bool? detectTuplets,
    List<TupletHint>? tuplets,
    List<TupletHint>? inputGrids,
    TripletFeel? tripletFeel,
    bool clearTripletFeel = false,
  }) => NotationSettings(
    beatGroups: List.unmodifiable(beatGroups ?? this.beatGroups),
    detectTuplets: detectTuplets ?? this.detectTuplets,
    tuplets: List.unmodifiable(tuplets ?? this.tuplets),
    inputGrids: List.unmodifiable(inputGrids ?? this.inputGrids),
    tripletFeel: clearTripletFeel ? null : tripletFeel ?? this.tripletFeel,
  );
  Map<String, Object> toJson() => {
    'beatGroups': beatGroups,
    'detectTuplets': detectTuplets,
    'tuplets': [for (final t in tuplets) t.toJson()],
    if (inputGrids.isNotEmpty)
      'inputGrids': [for (final g in inputGrids) g.toJson()],
    if (tripletFeel != null) 'tripletFeel': tripletFeel!.name,
  };
  factory NotationSettings.fromJson(Object? value) {
    if (value == null) return const NotationSettings();
    if (value is! Map) {
      throw const FormatException('Invalid notation settings.');
    }
    return NotationSettings(
      tripletFeel: value['tripletFeel'] == null
          ? null
          : TripletFeel.values.byName(value['tripletFeel'] as String),
      beatGroups: List<int>.unmodifiable(
        (value['beatGroups'] as List? ?? []).cast<int>(),
      ),
      detectTuplets: value['detectTuplets'] as bool? ?? true,
      inputGrids: List.unmodifiable([
        for (final g in value['inputGrids'] as List? ?? [])
          TupletHint.fromJson(g),
      ]),
      tuplets: List.unmodifiable([
        for (final t in value['tuplets'] as List? ?? []) TupletHint.fromJson(t),
      ]),
    );
  }
}

/// An explicit N:M group. Missing fields in legacy projects mean 3:2.
/// Local entry subdivisions belong to this saved group, never to global Grid.
final class TupletHint {
  const TupletHint({
    required this.start,
    required this.baseDuration,
    this.instruments = const [],
    this.actualCount = 3,
    this.normalCount = 2,
    this.subdivision = 1,
    this.localGrid = false,
    this.independent = false,
    this.memberIds = const [],
  });
  final int actualCount, normalCount, subdivision;
  final bool localGrid, independent;
  final List<String> memberIds;
  bool includes(DrumNote note) =>
      (instruments.isEmpty || instruments.contains(note.instrumentId)) &&
      (localGrid || memberIds.isEmpty || memberIds.contains(note.id));
  final MusicalPosition start;
  final int baseDuration;

  /// Empty retains legacy measure-wide interpretation. Editing commands may
  /// scope a hint to the selected instruments without forcing another voice.
  final List<String> instruments;
  MusicalPosition get end =>
      start + MusicalPosition.fromTicks(baseDuration * normalCount);
  MusicalPosition get unit =>
      MusicalPosition.fromTicks(baseDuration * normalCount)
          .dividedBy(actualCount);
  MusicalPosition get step => unit.dividedBy(subdivision);
  bool contains(MusicalPosition position) =>
      position.compareTo(start) >= 0 && position.compareTo(end) < 0;
  TupletHint copyWith({
    int? subdivision,
    bool? localGrid,
    List<String>? memberIds,
  }) => TupletHint(
    start: start,
    baseDuration: baseDuration,
    instruments: instruments,
    actualCount: actualCount,
    normalCount: normalCount,
    subdivision: subdivision ?? this.subdivision,
    localGrid: localGrid ?? this.localGrid,
    independent: independent,
    memberIds: memberIds ?? this.memberIds,
  );
  Map<String, Object> toJson() => {
    'start': start.toJson(),
    'baseDuration': baseDuration,
    if (actualCount != 3) 'actualCount': actualCount,
    if (normalCount != 2) 'normalCount': normalCount,
    if (subdivision != 1) 'subdivision': subdivision,
    if (localGrid) 'localGrid': true,
    if (independent) 'independent': true,
    if (memberIds.isNotEmpty) 'memberIds': memberIds,
    if (instruments.isNotEmpty) 'instruments': instruments,
  };
  factory TupletHint.fromJson(dynamic v) => TupletHint(
    start: MusicalPosition.fromJson(v['start']),
    baseDuration: v['baseDuration'] as int,
    actualCount: v['actualCount'] as int? ?? 3,
    normalCount: v['normalCount'] as int? ?? 2,
    subdivision: v['subdivision'] as int? ?? 1,
    localGrid: v['localGrid'] as bool? ?? false,
    independent: v['independent'] as bool? ?? false,
    memberIds: List<String>.unmodifiable(
      (v['memberIds'] as List? ?? []).cast<String>(),
    ),
    instruments: List<String>.unmodifiable(
      (v['instruments'] as List? ?? []).cast<String>(),
    ),
  );
}
