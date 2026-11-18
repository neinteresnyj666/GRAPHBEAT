import 'musical_position.dart';
import 'time_signature.dart';
import 'triplet_feel.dart';

/// Saved musical interpretation; independent of the editor's snapping grid.
final class NotationSettings {
  const NotationSettings({
    this.beatGroups = const [],
    this.detectTuplets = true,
    this.tuplets = const [],
    this.tripletFeel,
  });
  final List<int> beatGroups;
  final bool detectTuplets;
  final List<TupletHint> tuplets;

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
    final end = MusicalPosition.fromTicks(meter.measureTicks);
    final sorted = [...tuplets]..sort((a, b) => a.start.compareTo(b.start));
    for (var i = 0; i < sorted.length; i++) {
      final h = sorted[i];
      if (![960, 480, 240, 120, 60].contains(h.baseDuration) ||
          h.start.numerator < 0 ||
          h.end.compareTo(end) > 0 ||
          (i > 0 && sorted[i - 1].end.compareTo(h.start) > 0)) {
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
    TripletFeel? tripletFeel,
    bool clearTripletFeel = false,
  }) => NotationSettings(
    beatGroups: List.unmodifiable(beatGroups ?? this.beatGroups),
    detectTuplets: detectTuplets ?? this.detectTuplets,
    tuplets: List.unmodifiable(tuplets ?? this.tuplets),
    tripletFeel: clearTripletFeel ? null : tripletFeel ?? this.tripletFeel,
  );
  Map<String, Object> toJson() => {
    'beatGroups': beatGroups,
    'detectTuplets': detectTuplets,
    'tuplets': [for (final t in tuplets) t.toJson()],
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
      tuplets: List.unmodifiable([
        for (final t in value['tuplets'] as List? ?? []) TupletHint.fromJson(t),
      ]),
    );
  }
}

/// Three values of baseDuration in the time of two. No nested tuplets.
final class TupletHint {
  const TupletHint({
    required this.start,
    required this.baseDuration,
    this.instruments = const [],
  });
  final MusicalPosition start;
  final int baseDuration;

  /// Empty retains legacy measure-wide interpretation. Editing commands may
  /// scope a hint to the selected instruments without forcing another voice.
  final List<String> instruments;
  MusicalPosition get end =>
      start + MusicalPosition.fromTicks(baseDuration * 2);
  Map<String, Object> toJson() => {
    'start': start.toJson(),
    'baseDuration': baseDuration,
    if (instruments.isNotEmpty) 'instruments': instruments,
  };
  factory TupletHint.fromJson(dynamic v) => TupletHint(
    start: MusicalPosition.fromJson(v['start']),
    baseDuration: v['baseDuration'] as int,
    instruments: List<String>.unmodifiable(
      (v['instruments'] as List? ?? []).cast<String>(),
    ),
  );
}
