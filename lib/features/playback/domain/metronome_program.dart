import 'dart:math' as math;

enum MetronomeVisualGuide { full, barOnly, hidden }

enum MetronomeFinish { exact, endOfBar }

enum MetronomeSessionUnit { minutes, bars, free }

enum MetronomeGapStyle {
  fixed('Fixed cycle'),
  growing('Growing silence'),
  random('Seeded random'),
  sparse('First pulse only'),
  reduce('Reduce subdivisions');

  const MetronomeGapStyle(this.label);
  final String label;
}

enum MetronomeGapTarget {
  both('Both voices'),
  a('Voice A'),
  b('Voice B');

  const MetronomeGapTarget(this.label);
  final String label;
}

enum MetronomeRampShape {
  steps('Steps'),
  smooth('Smooth ramp'),
  upDown('Up and down'),
  repeat('Ramp and return');

  const MetronomeRampShape(this.label);
  final String label;
}

typedef MetronomeClick = ({
  double tick,
  bool accent,
  double gain,
  String? sample,
  double pan,
});

class MetronomeStage {
  const MetronomeStage(
    this.name,
    this.bars,
    this.from,
    this.to, {
    this.parts,
    this.on = 0,
    this.off = 0,
  });

  final String name;
  final int bars;
  final double from, to;
  final int? parts;
  final int on, off;

  static const workout = [
    MetronomeStage('Warm-up', 8, 70, 70, parts: 1),
    MetronomeStage('Working tempo', 16, 90, 90, parts: 2),
    MetronomeStage('Build-up', 16, 90, 110),
    MetronomeStage('Internal time', 16, 110, 110, on: 2, off: 2),
    MetronomeStage('Recovery', 8, 80, 80, parts: 1),
  ];

  Map<String, Object?> toJson() => {
    'name': name,
    'bars': bars,
    'from': from,
    'to': to,
    'parts': parts,
    'on': on,
    'off': off,
  };

  factory MetronomeStage.fromJson(Map<String, dynamic> json) => MetronomeStage(
    json['name'] as String,
    (json['bars'] as int).clamp(1, 128),
    (json['from'] as num).clamp(10, 400).toDouble(),
    (json['to'] as num).clamp(10, 400).toDouble(),
    parts: (json['parts'] as int?)?.clamp(1, 4),
    on: (json['on'] as int? ?? 0).clamp(0, 32),
    off: (json['off'] as int? ?? 0).clamp(0, 32),
  );
}

/// Integrates BPM linear in musical position. Both audio scheduling and
/// display invert the same curve, including ramps and repeated programs.
class MetronomeTempoClock {
  MetronomeTempoClock(
    List<MetronomeStage> stages,
    int barTicks,
    double speed,
    int unitTicks,
  ) {
    var tick = 0.0, seconds = 0.0;
    for (final stage in stages) {
      final segment = _TempoSegment(
        tick,
        seconds,
        stage.bars * barTicks.toDouble(),
        stage.from * speed,
        stage.to * speed,
        unitTicks,
      );
      _segments.add(segment);
      tick += segment.ticks;
      seconds += segment.secondsAt(segment.ticks);
    }
    length = tick;
    duration = seconds;
  }

  final _segments = <_TempoSegment>[];
  late final double length, duration;

  int stageAt(double tick) {
    final local = tick % length;
    return _segments.lastIndexWhere((segment) => segment.start <= local);
  }

  double tempoAt(double tick) {
    final segment = _segments[stageAt(tick)];
    return segment.from +
        segment.delta * _tickOffset(tick, segment) / segment.ticks;
  }

  double _tickOffset(double tick, _TempoSegment segment) =>
      tick % length - segment.start;

  double secondsAt(double tick) {
    final cycles = (tick / length).floor();
    final segment = _segments[stageAt(tick)];
    return cycles * duration +
        segment.seconds +
        segment.secondsAt(_tickOffset(tick, segment));
  }

  double tickAt(double seconds) {
    final cycles = (seconds / duration).floor();
    final local = seconds - cycles * duration;
    final segment = _segments.lastWhere((segment) => segment.seconds <= local);
    return cycles * length +
        segment.start +
        segment.tickAt(local - segment.seconds);
  }
}

class _TempoSegment {
  const _TempoSegment(
    this.start,
    this.seconds,
    this.ticks,
    this.from,
    this.to,
    this.unit,
  );
  final double start, seconds, ticks, from, to;
  final int unit;
  double get delta => to - from;

  double secondsAt(double tick) => delta == 0
      ? 60 * tick / (unit * from)
      : 60 * ticks / (unit * delta) * math.log(1 + delta / from * tick / ticks);

  double tickAt(double time) => delta == 0
      ? time * from * unit / 60
      : ticks *
            from /
            delta *
            (math.exp(time * unit * delta / (60 * ticks)) - 1);
}

class MetronomeTraining {
  const MetronomeTraining({
    this.map = false,
    this.autoTempo = false,
    this.poly = false,
    this.a = 3,
    this.b = 2,
    this.aSample = 'woodblock',
    this.bSample = 'low-click',
    this.aGain = .72,
    this.bGain = .72,
    this.aPan = 0,
    this.bPan = 0,
    this.aAccent = true,
    this.bAccent = true,
    this.aMute = false,
    this.bMute = false,
    this.aSolo = false,
    this.bSolo = false,
    this.grid = false,
    this.unit = MetronomeSessionUnit.free,
    this.length = 10,
    this.countIn = 0,
    this.finish = MetronomeFinish.endOfBar,
    this.gap = false,
    this.gapStyle = MetronomeGapStyle.fixed,
    this.gapTarget = MetronomeGapTarget.both,
    this.seed = 29,
    this.on = 4,
    this.off = 2,
    this.guide = MetronomeVisualGuide.full,
    this.speed = 100,
    this.repeat = false,
    this.stages = MetronomeStage.workout,
  });

  static const workout = MetronomeTraining(
    map: true,
    poly: true,
    unit: MetronomeSessionUnit.minutes,
    countIn: 1,
  );

  final bool map,
      autoTempo,
      poly,
      aMute,
      bMute,
      aSolo,
      bSolo,
      grid,
      gap,
      repeat;
  final int a, b, length, countIn, on, off, speed;
  final String aSample, bSample;
  final double aGain, bGain;
  final double aPan, bPan;
  final bool aAccent, bAccent;
  final MetronomeSessionUnit unit;
  final MetronomeFinish finish;
  final MetronomeVisualGuide guide;
  final MetronomeGapStyle gapStyle;
  final MetronomeGapTarget gapTarget;
  final int seed;
  final List<MetronomeStage> stages;

  int get totalBars => stages.fold(0, (total, stage) => total + stage.bars);

  MetronomeTraining copyWith({
    bool? map,
    bool? autoTempo,
    bool? poly,
    int? a,
    int? b,
    String? aSample,
    String? bSample,
    double? aGain,
    double? bGain,
    double? aPan,
    double? bPan,
    bool? aAccent,
    bool? bAccent,
    bool? aMute,
    bool? bMute,
    bool? aSolo,
    bool? bSolo,
    bool? grid,
    MetronomeSessionUnit? unit,
    int? length,
    int? countIn,
    MetronomeFinish? finish,
    bool? gap,
    MetronomeGapStyle? gapStyle,
    MetronomeGapTarget? gapTarget,
    int? seed,
    int? on,
    int? off,
    MetronomeVisualGuide? guide,
    int? speed,
    bool? repeat,
    List<MetronomeStage>? stages,
  }) => MetronomeTraining(
    map: map ?? this.map,
    autoTempo: autoTempo ?? this.autoTempo,
    poly: poly ?? this.poly,
    a: a ?? this.a,
    b: b ?? this.b,
    aSample: aSample ?? this.aSample,
    bSample: bSample ?? this.bSample,
    aGain: aGain ?? this.aGain,
    bGain: bGain ?? this.bGain,
    aPan: aPan ?? this.aPan,
    bPan: bPan ?? this.bPan,
    aAccent: aAccent ?? this.aAccent,
    bAccent: bAccent ?? this.bAccent,
    aMute: aMute ?? this.aMute,
    bMute: bMute ?? this.bMute,
    aSolo: aSolo ?? this.aSolo,
    bSolo: bSolo ?? this.bSolo,
    grid: grid ?? this.grid,
    unit: unit ?? this.unit,
    length: length ?? this.length,
    countIn: countIn ?? this.countIn,
    finish: finish ?? this.finish,
    gap: gap ?? this.gap,
    gapStyle: gapStyle ?? this.gapStyle,
    gapTarget: gapTarget ?? this.gapTarget,
    seed: seed ?? this.seed,
    on: on ?? this.on,
    off: off ?? this.off,
    guide: guide ?? this.guide,
    speed: speed ?? this.speed,
    repeat: repeat ?? this.repeat,
    stages: stages ?? this.stages,
  );

  Map<String, Object?> toJson() => {
    'map': map,
    'autoTempo': autoTempo,
    'poly': poly,
    'a': a,
    'b': b,
    'aSample': aSample,
    'bSample': bSample,
    'aGain': aGain,
    'bGain': bGain,
    'aPan': aPan,
    'bPan': bPan,
    'aAccent': aAccent,
    'bAccent': bAccent,
    'aMute': aMute,
    'bMute': bMute,
    'aSolo': aSolo,
    'bSolo': bSolo,
    'grid': grid,
    'unit': unit.index,
    'length': length,
    'countIn': countIn,
    'finish': finish.index,
    'gap': gap,
    'gapStyle': gapStyle.index,
    'gapTarget': gapTarget.index,
    'seed': seed,
    'on': on,
    'off': off,
    'guide': guide.index,
    'speed': speed,
    'repeat': repeat,
    'stages': stages.map((s) => s.toJson()).toList(),
  };

  factory MetronomeTraining.fromJson(Map<String, dynamic> data) =>
      MetronomeTraining(
        map: data['map'] as bool,
        autoTempo: data['autoTempo'] as bool? ?? false,
        poly: data['poly'] as bool,
        a: (data['a'] as int).clamp(2, 12),
        b: (data['b'] as int).clamp(2, 12),
        aSample: data['aSample'] as String,
        bSample: data['bSample'] as String,
        aGain: (data['aGain'] as num).clamp(0, 1).toDouble(),
        bGain: (data['bGain'] as num).clamp(0, 1).toDouble(),
        aPan: (data['aPan'] as num? ?? 0).clamp(-1, 1).toDouble(),
        bPan: (data['bPan'] as num? ?? 0).clamp(-1, 1).toDouble(),
        aAccent: data['aAccent'] as bool? ?? true,
        bAccent: data['bAccent'] as bool? ?? true,
        aMute: data['aMute'] as bool,
        bMute: data['bMute'] as bool,
        aSolo: data['aSolo'] as bool,
        bSolo: data['bSolo'] as bool,
        grid: data['grid'] as bool,
        unit: MetronomeSessionUnit.values[data['unit'] as int],
        length: (data['length'] as int).clamp(1, 120),
        countIn: (data['countIn'] as int).clamp(0, 4),
        finish: MetronomeFinish.values[data['finish'] as int],
        gap: data['gap'] as bool,
        gapStyle: MetronomeGapStyle.values[data['gapStyle'] as int? ?? 0],
        gapTarget: MetronomeGapTarget.values[data['gapTarget'] as int? ?? 0],
        seed: data['seed'] as int? ?? 29,
        on: (data['on'] as int).clamp(1, 16),
        off: (data['off'] as int).clamp(1, 16),
        guide: MetronomeVisualGuide.values[data['guide'] as int],
        speed: (data['speed'] as int).clamp(25, 200),
        repeat: data['repeat'] as bool,
        stages: (data['stages'] as List)
            .cast<Map<String, dynamic>>()
            .take(24)
            .map(MetronomeStage.fromJson)
            .toList(growable: false),
      );
}

/// Snap time-based changes to the first complete bar at or after the interval.
/// Compiled stages reuse the program's audio clock and finish behavior.
List<MetronomeStage> compileMetronomeRamp({
  required double from,
  required double to,
  required double step,
  required int interval,
  required bool bySeconds,
  required int barTicks,
  required int unitTicks,
  required MetronomeRampShape shape,
}) {
  int barsFor(double bpm) => bySeconds
      ? (interval * unitTicks * bpm / (60 * barTicks)).ceil().clamp(1, 128)
      : interval.clamp(1, 128);
  final distance = (to - from).abs();
  final stepSize = math.max(step.abs(), distance / 22);
  final changes = (distance / stepSize).ceil().clamp(1, 22);
  if (shape != MetronomeRampShape.steps) {
    final bars = (changes * barsFor((from + to) / 2)).clamp(1, 128);
    return [
      MetronomeStage('Ramp', bars, from, to),
      if (shape == MetronomeRampShape.upDown)
        MetronomeStage('Return', bars, to, from),
      if (shape != MetronomeRampShape.repeat)
        MetronomeStage(
          'Target',
          barsFor(to),
          shape == MetronomeRampShape.upDown ? from : to,
          shape == MetronomeRampShape.upDown ? from : to,
        ),
    ];
  }
  return List.generate(changes + 1, (index) {
    final bpm = from + (to - from).sign * math.min(distance, index * stepSize);
    return MetronomeStage(
      index == changes ? 'Target' : 'Step ${index + 1}',
      barsFor(bpm),
      bpm,
      bpm,
    );
  });
}
