import 'musical_position.dart';
import 'time_signature.dart';

/// Saved musical interpretation; independent of the editor's snapping grid.
final class NotationSettings {
  const NotationSettings({
    this.beatGroups = const [],
    this.detectTuplets = true,
    this.tuplets = const [],
  });
  final List<int> beatGroups;
  final bool detectTuplets;
  final List<TupletHint> tuplets;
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
  }) => NotationSettings(
    beatGroups: List.unmodifiable(beatGroups ?? this.beatGroups),
    detectTuplets: detectTuplets ?? this.detectTuplets,
    tuplets: List.unmodifiable(tuplets ?? this.tuplets),
  );
  Map<String, Object> toJson() => {
    'beatGroups': beatGroups,
    'detectTuplets': detectTuplets,
    'tuplets': [for (final t in tuplets) t.toJson()],
  };
  factory NotationSettings.fromJson(Object? value) {
    if (value == null) return const NotationSettings();
    if (value is! Map) {
      throw const FormatException('Invalid notation settings.');
    }
    return NotationSettings(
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
  const TupletHint({required this.start, required this.baseDuration});
  final MusicalPosition start;
  final int baseDuration;
  MusicalPosition get end =>
      start + MusicalPosition.fromTicks(baseDuration * 2);
  Map<String, Object> toJson() => {
    'start': start.toJson(),
    'baseDuration': baseDuration,
  };
  factory TupletHint.fromJson(dynamic v) => TupletHint(
    start: MusicalPosition.fromJson(v['start']),
    baseDuration: v['baseDuration'] as int,
  );
}
