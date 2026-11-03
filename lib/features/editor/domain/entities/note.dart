/// The expressive variants a drummer can apply to a hit.
///
/// Velocity is stored on the note as well, so changing articulation updates
/// the default velocity without hiding the fact that velocity is independent
/// musical information.
enum NoteArticulation {
  normal(label: 'Note', shortLabel: 'Note', defaultVelocity: 96),
  accent(label: 'Accent', shortLabel: 'Accent', defaultVelocity: 120),
  ghost(label: 'Ghost', shortLabel: 'Ghost', defaultVelocity: 42),
  open(label: 'Open', shortLabel: 'Open', defaultVelocity: 100);

  const NoteArticulation({
    required this.label,
    required this.shortLabel,
    required this.defaultVelocity,
  });

  final String label;
  final String shortLabel;
  final int defaultVelocity;
}

/// A single musical event, positioned in ticks relative to the start of its
/// measure. Pixel coordinates are deliberately absent from this model.
final class DrumNote {
  const DrumNote({
    required this.id,
    required this.instrumentId,
    required this.tick,
    required this.durationTicks,
    this.articulation = NoteArticulation.normal,
    this.velocity = 96,
  }) : assert(tick >= 0, 'Note ticks cannot be negative.'),
       assert(durationTicks > 0, 'A note must have a positive duration.'),
       assert(
         velocity >= 1 && velocity <= 127,
         'Velocity must fit MIDI range.',
       );

  final String id;
  final String instrumentId;
  final int tick;
  final int durationTicks;
  final NoteArticulation articulation;
  final int velocity;

  int get endTick => tick + durationTicks;

  /// Копирует музыкальные параметры с сохранением ID; не выполняет snapping и не знает границ такта.
  DrumNote copyWith({
    String? instrumentId,
    int? tick,
    int? durationTicks,
    NoteArticulation? articulation,
    int? velocity,
  }) {
    return DrumNote(
      id: id,
      instrumentId: instrumentId ?? this.instrumentId,
      tick: tick ?? this.tick,
      durationTicks: durationTicks ?? this.durationTicks,
      articulation: articulation ?? this.articulation,
      velocity: velocity ?? this.velocity,
    );
  }

  @override
  String toString() =>
      'DrumNote($id, $instrumentId @ $tick, ${articulation.name})';
}
