import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../editor/domain/entities/grid_subdivision.dart';
import '../../editor/domain/entities/measure.dart';
import '../../editor/domain/entities/musical_time.dart';
import '../../editor/domain/entities/pattern.dart';
import '../../editor/domain/entities/time_signature.dart';
import '../data/drum_sample_bank.dart';
import '../data/web_audio_engine.dart';
import '../domain/metronome_program.dart';

final standaloneMetronomeProvider =
    NotifierProvider<StandaloneMetronomeController, StandaloneMetronomeState>(
      StandaloneMetronomeController.new,
    );

enum MetronomeClickMode {
  normal('Pulse', 1),
  double('Duples', 2),
  triplets('Triplets', 3),
  sixteenths('Quadruples', 4);

  const MetronomeClickMode(this.label, this.parts);
  final String label;
  final int parts;
}

enum MetronomeTempoUnit {
  quarter('Quarter note', 960),
  eighth('Eighth note', 480),
  dottedQuarter('Dotted quarter', 1440);

  const MetronomeTempoUnit(this.label, this.ticks);
  final String label;
  final int ticks;
}

enum MetronomePulse { accent, normal, quiet, silent }

enum MetronomeSound {
  classic(
    label: 'Classic',
    sampleKey: 'metronome',
    accentSampleKey: 'metronome-up',
  ),
  kick(label: 'Kick', sampleKey: 'kick', accentSampleKey: 'kick'),
  snare(label: 'Snare', sampleKey: 'snare', accentSampleKey: 'snare'),
  hiHat(
    label: 'Hi-Hat',
    sampleKey: 'closed-hi-hat',
    accentSampleKey: 'closed-hi-hat-accent',
  );

  const MetronomeSound({
    required this.label,
    required this.sampleKey,
    required this.accentSampleKey,
  });

  final String label;
  final String sampleKey;
  final String accentSampleKey;
}

final class StandaloneMetronomeState {
  const StandaloneMetronomeState({
    this.tempo = 90,
    this.training = const MetronomeTraining(),
    this.completed = false,
    this.tempoUnit = MetronomeTempoUnit.quarter,
    this.swing = .5,
    this.tapEstimate,
    this.queuedTempo,
    this.timeSignature = TimeSignature.fourFour,
    this.beatsPerMeasure = 4,
    this.pulses = const [
      MetronomePulse.accent,
      MetronomePulse.normal,
      MetronomePulse.normal,
      MetronomePulse.normal,
    ],
    this.mode = MetronomeClickMode.normal,
    this.sound = MetronomeSound.classic,
    this.volume = .8,
    this.visualBeat = true,
    this.soundAccent = true,
    this.loop = true,
    this.playing = false,
    this.busy = false,
    this.tick = 0,
    this.error,
  });

  final double tempo;
  final MetronomeTraining training;
  final bool completed;
  final MetronomeTempoUnit tempoUnit;
  final double swing;
  final double? tapEstimate;
  final double? queuedTempo;
  final TimeSignature timeSignature;
  final int beatsPerMeasure;
  final List<MetronomePulse> pulses;

  List<int> get pulseLengths {
    final groups = timeSignature.beamGroupLengths;
    if (groups.length == beatsPerMeasure) return groups;
    return List.generate(
      beatsPerMeasure,
      (i) =>
          (i + 1) * timeSignature.measureTicks ~/ beatsPerMeasure -
          i * timeSignature.measureTicks ~/ beatsPerMeasure,
    );
  }

  List<MetronomeClick> get clicks {
    final result = <MetronomeClick>[];
    var start = 0;
    final lengths = pulseLengths;
    for (var i = 0; i < lengths.length; i++) {
      final pulse = pulses[i];
      final length = lengths[i];
      if (pulse != MetronomePulse.silent) {
        for (var part = 0; part < mode.parts; part++) {
          final straight = part / mode.parts;
          final phase = mode.parts.isEven && part.isOdd
              ? straight + (swing - .5) * 2 / mode.parts
              : straight;
          result.add((
            tick: start + length * phase,
            sample: null,
            pan: 0,
            accent: part == 0 && soundAccent && pulse == MetronomePulse.accent,
            gain: part > 0
                ? .42
                : pulse == MetronomePulse.quiet
                ? .34
                : 1,
          ));
        }
      }
      start += length;
    }
    return result;
  }

  final MetronomeClickMode mode;
  final MetronomeSound sound;
  final double volume;
  final bool visualBeat;
  final bool soundAccent;
  final bool loop;
  final bool playing;
  final bool busy;
  final double tick;
  final String? error;

  StandaloneMetronomeState copyWith({
    double? tempo,
    MetronomeTraining? training,
    bool? completed,
    MetronomeTempoUnit? tempoUnit,
    double? swing,
    double? tapEstimate,
    bool clearTap = false,
    double? queuedTempo,
    bool clearQueued = false,
    TimeSignature? timeSignature,
    int? beatsPerMeasure,
    List<MetronomePulse>? pulses,
    MetronomeClickMode? mode,
    MetronomeSound? sound,
    double? volume,
    bool? visualBeat,
    bool? soundAccent,
    bool? loop,
    bool? playing,
    bool? busy,
    double? tick,
    String? error,
    bool clearError = false,
  }) => StandaloneMetronomeState(
    tempo: tempo ?? this.tempo,
    training: training ?? this.training,
    completed: completed ?? this.completed,
    tempoUnit: tempoUnit ?? this.tempoUnit,
    swing: swing ?? this.swing,
    tapEstimate: clearTap ? null : tapEstimate ?? this.tapEstimate,
    queuedTempo: clearQueued ? null : queuedTempo ?? this.queuedTempo,
    timeSignature: timeSignature ?? this.timeSignature,
    beatsPerMeasure: beatsPerMeasure ?? this.beatsPerMeasure,
    pulses: pulses ?? this.pulses,
    mode: mode ?? this.mode,
    sound: sound ?? this.sound,
    volume: volume ?? this.volume,
    visualBeat: visualBeat ?? this.visualBeat,
    soundAccent: soundAccent ?? this.soundAccent,
    loop: loop ?? this.loop,
    playing: playing ?? this.playing,
    busy: busy ?? this.busy,
    tick: tick ?? this.tick,
    error: clearError ? null : error ?? this.error,
  );
}

/// Standalone clock state. It delegates sample playback and scheduling to the
/// same Web Audio engine and sample bank as the groove editor.
class StandaloneMetronomeController extends Notifier<StandaloneMetronomeState> {
  StandaloneMetronomeController({
    this.initialTempo = 90,
    this.showWorkout = true,
  });

  final double initialTempo;
  final bool showWorkout;
  MetronomeTempoClock? _clock;
  double _sessionStart = 0;
  double _pausedElapsed = 0;
  MetronomeTraining? _gapSettings;
  List<bool> _gapPattern = const [];
  WebAudioEngine? _engine;

  ({double tick, double seconds})? readAudibleFrame() =>
      _engine?.currentAudibleMetronomeFrame;

  double get pausedElapsed => _pausedElapsed;
  int barsSinceStart(double tick) => math.max(
    0,
    ((tick - _sessionStart) / state.timeSignature.measureTicks + 1e-8).floor(),
  );

  double tempoAt(double tick) => _clock?.tempoAt(tick) ?? state.tempo;
  int stageAt(double tick) => _clock?.stageAt(tick) ?? 0;
  double _timeAt(double tick) =>
      _clock?.secondsAt(tick) ??
      tick * 60 / (state.tempo * state.tempoUnit.ticks);

  double elapsedAt(double tick) =>
      math.max(0, _timeAt(tick) - _timeAt(_sessionStart));

  double? get endTick {
    final training = state.training;
    final bar = state.timeSignature.measureTicks;
    final mapEnd = training.map && !training.repeat
        ? _pattern!.totalTicks.toDouble()
        : double.infinity;
    final limit = switch (training.unit) {
      MetronomeSessionUnit.free => double.infinity,
      MetronomeSessionUnit.bars => _sessionStart + training.length * bar,
      MetronomeSessionUnit.minutes =>
        _clock?.tickAt(_timeAt(_sessionStart) + training.length * 60.0) ??
            _sessionStart +
                training.length *
                    state.tempo *
                    state.tempoUnit.ticks.toDouble(),
    };
    final sessionEnd =
        limit.isFinite && training.finish == MetronomeFinish.endOfBar
        ? (limit / bar - 1e-10).ceil() * bar.toDouble()
        : limit;
    final end = math.min(mapEnd, sessionEnd);
    return end.isFinite ? end : null;
  }

  bool isQuietBar(int bar) {
    final settings = state.training;
    final local = settings.map ? bar % settings.totalBars : bar;
    if (settings.map) {
      var start = 0;
      for (final stage in settings.stages) {
        if (local < start + stage.bars) {
          if (stage.on > 0 && stage.off > 0) {
            return (local - start) % (stage.on + stage.off) >= stage.on;
          }
          break;
        }
        start += stage.bars;
      }
    }
    if (!settings.gap) return false;
    final pattern = _gapFor(settings);
    return pattern[local % pattern.length];
  }

  List<bool> _gapFor(MetronomeTraining t) {
    if (identical(t, _gapSettings)) return _gapPattern;
    _gapSettings = t;
    _gapPattern = switch (t.gapStyle) {
      MetronomeGapStyle.growing => [
        for (var silent = 1; silent <= t.off; silent++) ...[
          for (var i = 0; i < t.on; i++) false,
          for (var i = 0; i < silent; i++) true,
        ],
      ],
      MetronomeGapStyle.random => _seededGaps(t),
      _ => [for (var i = 0; i < t.on + t.off; i++) i >= t.on],
    };
    return _gapPattern;
  }

  List<bool> _seededGaps(MetronomeTraining t) {
    final rng = math.Random(t.seed);
    final probability = t.off / (t.on + t.off);
    var silent = 0;
    return List.generate(64, (index) {
      if (index == 0 || silent >= t.off || rng.nextDouble() >= probability) {
        silent = 0;
        return false;
      }
      silent++;
      return true;
    });
  }

  DrumPattern? _pattern;
  MetronomeSound _soundInUse = MetronomeSound.classic;
  final _tapClock = Stopwatch()..start();
  final _tapTimes = <int>[];
  var _generation = 0;

  @override
  StandaloneMetronomeState build() {
    _engine ??= WebAudioEngine(
      onTick: (_) {},
      onComplete: () async {
        final generation = _generation;
        await Future<void>.delayed(_engine!.remainingAudibleOutput);
        if (!ref.mounted || _generation != generation) return;
        final last = readAudibleFrame();
        _pausedElapsed += last?.seconds ?? 0;
        state = state.copyWith(
          playing: false,
          busy: false,
          tick: last?.tick ?? endTick ?? 0,
          completed: true,
          clearQueued: true,
        );
      },
    );
    final initial = StandaloneMetronomeState(
      tempo: initialTempo,
      training: showWorkout
          ? MetronomeTraining.workout
          : const MetronomeTraining(),
    );
    _pattern = _createPattern(initial);
    if (initial.training.map) {
      _clock = MetronomeTempoClock(
        initial.training.stages,
        initial.timeSignature.measureTicks,
        1,
        initial.tempoUnit.ticks,
      );
    }
    ref.onDispose(() {
      _generation++;
      _engine?.dispose();
    });
    return initial;
  }

  DrumPattern _createPattern(StandaloneMetronomeState settings) {
    final DateTime now = DateTime.now();
    return DrumPattern(
      id: 'standalone-metronome',
      name: 'Metronome',
      tempo: settings.tempo.round().clamp(
        MusicalTime.minTempo,
        MusicalTime.maxTempo,
      ),
      grid: GridSubdivision.quarter,
      measures: <Measure>[
        for (var index = 0; index < _programBars(settings); index++)
          Measure(
            id: 'metronome-$index',
            timeSignature: settings.timeSignature,
          ),
      ],
      createdAt: now,
      modifiedAt: now,
    );
  }

  int _programBars(StandaloneMetronomeState settings) {
    final training = settings.training;
    if (training.map) return training.totalBars;
    final gapBars = training.gap ? _gapFor(training).length : 1;
    if (!training.poly) return gapBars;
    final cycle = training.b * settings.tempoUnit.ticks;
    final gapLength = gapBars * settings.timeSignature.measureTicks;
    return gapBars * cycle ~/ cycle.gcd(gapLength);
  }

  List<MetronomeClick> _programClicks(int bars) {
    final training = state.training;
    final barTicks = state.timeSignature.measureTicks;
    final events = <MetronomeClick>[];
    if (training.poly) {
      final cycle = training.b * state.tempoUnit.ticks;
      final anySolo = training.aSolo || training.bSolo;
      void addVoice(
        int count,
        String sample,
        double gain,
        double pan,
        bool accent,
        MetronomeGapTarget voice,
      ) {
        final total = bars * barTicks;
        for (var start = 0; start < total; start += cycle) {
          for (var i = 0; i < count; i++) {
            final tick = start + i * cycle / count;
            if (tick >= total) continue;
            final gap = isQuietBar(tick ~/ barTicks);
            final target = training.gapTarget;
            if (gap &&
                (target == MetronomeGapTarget.both || target == voice) &&
                !(training.gapStyle == MetronomeGapStyle.sparse && i == 0)) {
              continue;
            }
            events.add((
              tick: tick,
              accent: false,
              gain: gain * (i == 0 && accent ? .7 : .53),
              sample: sample,
              pan: pan,
            ));
          }
        }
      }

      if (!training.aMute && (!anySolo || training.aSolo)) {
        addVoice(
          training.a,
          training.aSample,
          training.aGain,
          training.aPan,
          training.aAccent,
          MetronomeGapTarget.a,
        );
      }
      if (!training.bMute && (!anySolo || training.bSolo)) {
        addVoice(
          training.b,
          training.bSample,
          training.bGain,
          training.bPan,
          training.bAccent,
          MetronomeGapTarget.b,
        );
      }
      return events;
    }
    for (var bar = 0; bar < bars; bar++) {
      final gap = isQuietBar(bar);
      final sparse = gap && training.gapStyle == MetronomeGapStyle.sparse;
      final reduced = gap && training.gapStyle == MetronomeGapStyle.reduce;
      if (gap && !sparse && !reduced) continue;
      final parts = training.map
          ? training.stages[stageAt((bar * barTicks).toDouble())].parts
          : null;
      final rhythm = reduced
          ? state.copyWith(mode: MetronomeClickMode.normal)
          : parts == null
          ? state
          : state.copyWith(
              mode: MetronomeClickMode.values.firstWhere(
                (mode) => mode.parts == parts,
              ),
            );
      for (final hit in rhythm.clicks) {
        if (sparse && hit.tick != 0) continue;
        events.add((
          tick: hit.tick + bar * barTicks,
          accent: hit.accent,
          gain: hit.gain,
          sample: hit.sample,
          pan: hit.pan,
        ));
      }
    }
    return events;
  }

  void setTraining(MetronomeTraining training, {bool visualOnly = false}) {
    if (training.stages.isEmpty) return;
    if (!visualOnly) stop();
    state = state.copyWith(training: training);
    if (!visualOnly) {
      _configureEngine();
      unawaited(warmUp());
    }
  }

  Map<String, Object?> savePreset() => {
    'training': state.training.toJson(),
    'tempo': state.tempo,
    'tempoUnit': state.tempoUnit.index,
    'meter': [state.timeSignature.numerator, state.timeSignature.denominator],
    'pulses': state.pulses.map((pulse) => pulse.index).toList(),
    'mode': state.mode.index,
    'swing': state.swing,
    'sound': state.sound.index,
    'volume': state.volume,
    'visual': state.visualBeat,
  };

  void loadPreset(Map<String, dynamic> data) {
    final training = MetronomeTraining.fromJson(
      data['training'] as Map<String, dynamic>,
    );
    final meter = (data['meter'] as List).cast<int>();
    final signature = TimeSignature(meter[0], meter[1]);
    final pulses = (data['pulses'] as List)
        .cast<int>()
        .map((index) => MetronomePulse.values[index])
        .toList();
    if (pulses.length != signature.beamGroupLengths.length ||
        training.stages.isEmpty) {
      return;
    }
    final next = state.copyWith(
      training: training,
      tempo: (data['tempo'] as num).clamp(10, 400).toDouble(),
      tempoUnit: MetronomeTempoUnit.values[data['tempoUnit'] as int],
      timeSignature: signature,
      beatsPerMeasure: pulses.length,
      pulses: pulses,
      mode: MetronomeClickMode.values[data['mode'] as int],
      swing: (data['swing'] as num).clamp(.5, .75).toDouble(),
      sound: MetronomeSound.values[data['sound'] as int],
      volume: (data['volume'] as num).clamp(0, 1).toDouble(),
      visualBeat: data['visual'] as bool,
      playing: false,
      busy: false,
      tick: 0,
      completed: false,
      clearTap: true,
      clearQueued: true,
      clearError: true,
    );
    stop();
    state = next;
    _configureEngine();
    unawaited(warmUp());
  }

  void setVoiceGain(bool a, double gain) {
    final t = state.training;
    state = state.copyWith(
      training: a ? t.copyWith(aGain: gain) : t.copyWith(bGain: gain),
    );
    _configureEngine();
  }

  void setVoiceOptions(bool a, double pan, bool accent) {
    final t = state.training;
    state = state.copyWith(
      training: a
          ? t.copyWith(aPan: pan, aAccent: accent)
          : t.copyWith(bPan: pan, bAccent: accent),
    );
    _configureEngine();
  }

  void setVoiceEnabled(bool a, {required bool solo}) {
    final t = state.training;
    final next = solo
        ? (a ? t.copyWith(aSolo: !t.aSolo) : t.copyWith(bSolo: !t.bSolo))
        : (a ? t.copyWith(aMute: !t.aMute) : t.copyWith(bMute: !t.bMute));
    state = state.copyWith(training: next);
    _configureEngine();
  }

  void setSpeed(int speed) {
    final training = state.training;
    if (speed == training.speed) return;
    if (!state.playing || readAudibleFrame() == null) {
      setTraining(training.copyWith(speed: speed));
      return;
    }
    state = state.copyWith(training: training.copyWith(speed: speed));
    _configureEngine(retiming: true);
  }

  void chooseStage(int index) {
    final training = state.training;
    if (!training.map || index >= training.stages.length) return;
    final wasPlaying = state.playing;
    stop();
    final bar = training.stages
        .take(index)
        .fold(0, (total, stage) => total + stage.bars);
    _sessionStart = (bar * state.timeSignature.measureTicks).toDouble();
    state = state.copyWith(tick: _sessionStart);
    if (wasPlaying) unawaited(togglePlayback());
  }

  Set<String> get _trainingSamples => {
    'woodblock',
    'low-click',
    for (final sound in MetronomeSound.values) sound.sampleKey,
    for (final sound in MetronomeSound.values) sound.accentSampleKey,
  };

  bool _soundIsReady(MetronomeSound sound) =>
      _engine!.hasSample(sound.sampleKey) &&
      _engine!.hasSample(sound.accentSampleKey);

  Future<void> _prepareSound(MetronomeSound sound) async {
    final keys = {
      sound.sampleKey,
      sound.accentSampleKey,
      if (state.training.poly) ..._trainingSamples,
    };
    if (keys.every(_engine!.hasSample)) return;
    final samples = await DrumSampleBank.load(keys: keys);
    if (ref.mounted) _engine!.prepareSamples(samples);
  }

  Future<void> warmUp() async {
    final sound = state.sound;
    try {
      await _prepareSound(sound);
      if (ref.mounted && state.sound == sound) _configureEngine();
    } catch (_) {
      // Play can retry a failed fetch and report the error.
    }
  }

  void _configureEngine({
    bool cancelQueuedTempo = false,
    bool retiming = false,
  }) {
    if (_soundIsReady(state.sound)) _soundInUse = state.sound;
    final DrumPattern nextPattern = _createPattern(state);
    _pattern = nextPattern;
    _clock = state.training.map
        ? MetronomeTempoClock(
            state.training.stages,
            state.timeSignature.measureTicks,
            state.training.speed / 100,
            state.tempoUnit.ticks,
          )
        : null;
    _engine?.configureMetronome(
      pattern: nextPattern,
      tickStep: state.timeSignature.denominatorUnitTicks,
      beatTicks: state.timeSignature.pulseTicks,
      accentedBeats: const [],
      standaloneQuarterBpm:
          state.tempo * state.tempoUnit.ticks / MusicalTime.ticksPerQuarterNote,
      standaloneClicks: _programClicks(nextPattern.measures.length),
      standaloneClock: _clock,
      standaloneRetiming: retiming,
      cancelStandaloneTempoChange: cancelQueuedTempo,
      sampleKey: _soundInUse.sampleKey,
      accentSampleKey: _soundInUse.accentSampleKey,
      volume: state.volume,
      normalGain: _soundInUse == MetronomeSound.classic ? 1 : .62,
      accentGain: 1,
      soundAccent: state.soundAccent,
    );
  }

  void setTempo(num value) {
    if (!value.isFinite) return;
    final tempo = (value.clamp(10, 400) * 10).round() / 10;
    if (state.training.map) {
      if (state.playing || state.busy) stop();
      state = state.copyWith(training: state.training.copyWith(map: false));
    }
    state = state.copyWith(tempo: tempo, clearTap: true, clearQueued: true);
    _configureEngine(cancelQueuedTempo: true);
  }

  void setTempoUnit(MetronomeTempoUnit unit) {
    state = state.copyWith(tempoUnit: unit, clearTap: true, clearQueued: true);
    _configureEngine(cancelQueuedTempo: true);
  }

  void setSwing(double swing) {
    state = state.copyWith(swing: swing.clamp(.5, .75));
    _configureEngine();
  }

  void tapTempo() {
    final now = _tapClock.elapsedMicroseconds;
    if (_tapTimes.isNotEmpty && now - _tapTimes.last > 6500000) {
      _tapTimes.clear();
    }
    _tapTimes.add(now);
    if (_tapTimes.length > 6) _tapTimes.removeAt(0);
    if (_tapTimes.length < 2) return;
    final intervals = [
      for (var i = 1; i < _tapTimes.length; i++)
        if (_tapTimes[i] - _tapTimes[i - 1] >= 150000)
          _tapTimes[i] - _tapTimes[i - 1],
    ]..sort();
    if (intervals.isEmpty) return;
    final median = intervals[intervals.length ~/ 2];
    final inliers = intervals.where(
      (dt) => (dt - median).abs() <= median * .25,
    );
    final estimate =
        (60000000 * inliers.length / inliers.reduce((a, b) => a + b))
            .clamp(10, 400)
            .toDouble();
    if (state.playing || state.training.map) {
      state = state.copyWith(tapEstimate: estimate);
    } else {
      setTempo(estimate);
      state = state.copyWith(tapEstimate: estimate);
    }
  }

  void applyTap() {
    final estimate = state.tapEstimate;
    if (estimate == null || state.queuedTempo != null || state.training.map) {
      return;
    }
    if (!state.playing) {
      setTempo(estimate);
      return;
    }
    final tempo = (estimate * 10).round() / 10;
    if (_engine!.changeStandaloneTempoNextBar(
      tempo * state.tempoUnit.ticks / MusicalTime.ticksPerQuarterNote,
      state.timeSignature.measureTicks,
      () {
        if (ref.mounted) {
          state = state.copyWith(tempo: tempo, clearQueued: true);
        }
      },
    )) {
      state = state.copyWith(queuedTempo: tempo, clearTap: true);
    }
  }

  void setTimeSignature(TimeSignature signature) {
    if (signature == state.timeSignature) return;
    if (state.training.map || state.training.poly || state.training.gap) stop();
    final beats = signature.beamGroupLengths.length;
    state = state.copyWith(
      timeSignature: signature,
      clearQueued: true,
      beatsPerMeasure: beats,
      pulses: List.unmodifiable([
        MetronomePulse.accent,
        for (var i = 1; i < beats; i++) MetronomePulse.normal,
      ]),
    );
    _configureEngine(cancelQueuedTempo: true);
  }

  void toggleAccent(int beat) {
    if (beat < 0 || beat >= state.pulses.length) return;
    final next = List<MetronomePulse>.of(state.pulses);
    next[beat] = MetronomePulse
        .values[(next[beat].index + 1) % MetronomePulse.values.length];
    state = state.copyWith(pulses: List.unmodifiable(next));
    _configureEngine();
  }

  void setMode(MetronomeClickMode mode) {
    if (mode == state.mode) return;
    state = state.copyWith(mode: mode);
    _configureEngine();
  }

  void setSound(MetronomeSound sound) {
    if (sound == state.sound) return;
    state = state.copyWith(sound: sound);
    if (_soundIsReady(sound)) {
      _configureEngine();
    } else {
      // Keep the previous sound playing until its replacement is ready.
      unawaited(warmUp());
    }
  }

  void setVolume(double volume) {
    final double next = volume.clamp(0, 1).toDouble();
    state = state.copyWith(volume: next);
    _engine?.setMetronomeVolume(next);
  }

  void setVisualBeat(bool enabled) {
    state = state.copyWith(visualBeat: enabled);
  }

  void setSoundAccent(bool enabled) {
    if (enabled == state.soundAccent) return;
    state = state.copyWith(soundAccent: enabled);
    _configureEngine();
  }

  void setLoop(bool enabled) {
    if (enabled == state.loop) return;
    state = state.copyWith(loop: enabled);
    final int endTick =
        _pattern?.totalTicks ?? state.timeSignature.measureTicks;
    _engine?.setLoop(enabled, loopStartTick: 0, loopEndTick: endTick);
  }

  void stepBeat(int direction) {
    final lengths = state.pulseLengths;
    var start = 0;
    final starts = [for (final length in lengths) (start += length) - length];
    final position =
        (_engine?.currentVisualTick ?? state.tick) %
        state.timeSignature.measureTicks;
    final currentBeat = starts.lastIndexWhere((tick) => tick <= position);
    final nextTick = starts[(currentBeat + direction) % starts.length];
    _engine?.seekToTick(nextTick);
    state = state.copyWith(tick: nextTick.toDouble());
  }

  Future<void> togglePlayback() async {
    if (state.playing || state.busy) {
      pause();
      return;
    }
    final int token = ++_generation;
    if (state.completed) {
      _sessionStart = 0;
      _pausedElapsed = 0;
    }
    state = state.copyWith(
      busy: true,
      clearError: true,
      tick: state.completed ? 0 : state.tick,
      completed: false,
    );
    try {
      await _engine!.activateFromUserGesture();
      if (!ref.mounted || token != _generation) return;
      await _prepareSound(state.sound);
      if (!ref.mounted || token != _generation) return;
      _configureEngine();
      final DrumPattern pattern = _pattern!;
      final start = state.tick.floor();
      final training = state.training;
      final sessionSeconds = training.unit == MetronomeSessionUnit.minutes
          ? math.max(0.0, training.length * 60 - _pausedElapsed)
          : null;
      final finishAt = training.unit != MetronomeSessionUnit.minutes
          ? endTick
          : training.map && !training.repeat
          ? pattern.totalTicks.toDouble()
          : null;
      await _engine!.play(
        startTick: start,
        playbackEndTick: finishAt,
        standaloneSessionSeconds: sessionSeconds,
        standaloneFinishBarTicks: training.finish == MetronomeFinish.endOfBar
            ? state.timeSignature.measureTicks
            : null,
        countInBeatCount: training.countIn * state.beatsPerMeasure,
        countInBeatsPerBar: state.beatsPerMeasure,
        countInBeatTicks: state.timeSignature.pulseTicks,
        standaloneCountInBeats: training.countIn > 0
            ? state.pulseLengths
            : null,
        standaloneCountInSecondsPerTick:
            60 / (tempoAt(start.toDouble()) * state.tempoUnit.ticks),
        countInTempo:
            (tempoAt(start.toDouble()) *
                    state.tempoUnit.ticks /
                    MusicalTime.ticksPerQuarterNote)
                .round(),
        endTick: pattern.totalTicks,
        loopStartTick: 0,
        loopEndTick: pattern.totalTicks,
        loop: state.loop && (!training.map || training.repeat),
        metronome: true,
        clickOnly: true,
      );
      if (!ref.mounted || token != _generation) return;
      state = state.copyWith(playing: true, busy: false);
    } catch (error) {
      if (ref.mounted && token == _generation) {
        state = state.copyWith(
          playing: false,
          busy: false,
          error: 'Metronome could not start: $error',
        );
      }
    }
  }

  void pause() {
    final frame = readAudibleFrame();
    final position = frame?.tick ?? state.tick;
    _pausedElapsed += frame?.seconds ?? 0;
    final bar = state.timeSignature.measureTicks;
    final startOfBar = (position ~/ bar) * bar.toDouble();
    _generation++;
    _engine?.stop();
    state = state.copyWith(
      playing: false,
      busy: false,
      tick: startOfBar,
      clearQueued: true,
    );
  }

  void stop() {
    _generation++;
    _sessionStart = 0;
    _pausedElapsed = 0;
    _engine?.stop();
    state = state.copyWith(
      playing: false,
      busy: false,
      tick: 0,
      completed: false,
      clearQueued: true,
    );
  }
}
