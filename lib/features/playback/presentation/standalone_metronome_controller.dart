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

final standaloneMetronomeProvider =
    NotifierProvider<StandaloneMetronomeController, StandaloneMetronomeState>(
      StandaloneMetronomeController.new,
    );

enum MetronomeClickMode { normal, double, half }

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
    this.tempo = 120,
    this.timeSignature = TimeSignature.fourFour,
    this.beatsPerMeasure = 4,
    this.accentedBeats = const <bool>[true, false, false, false],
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

  final int tempo;
  final TimeSignature timeSignature;
  final int beatsPerMeasure;
  final List<bool> accentedBeats;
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
    int? tempo,
    TimeSignature? timeSignature,
    int? beatsPerMeasure,
    List<bool>? accentedBeats,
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
    timeSignature: timeSignature ?? this.timeSignature,
    beatsPerMeasure: beatsPerMeasure ?? this.beatsPerMeasure,
    accentedBeats: accentedBeats ?? this.accentedBeats,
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
  WebAudioEngine? _engine;
  DrumPattern? _pattern;
  MetronomeSound _soundInUse = MetronomeSound.classic;
  List<DateTime> _tapTimes = <DateTime>[];
  var _generation = 0;

  @override
  StandaloneMetronomeState build() {
    _engine ??= WebAudioEngine(
      onTick: (double tick) {
        if (!ref.mounted || !state.playing) return;
        state = state.copyWith(tick: tick);
      },
      onComplete: () {
        if (!ref.mounted) return;
        state = state.copyWith(playing: false, busy: false, tick: 0);
      },
    );
    _pattern = _createPattern(const StandaloneMetronomeState());
    ref.onDispose(() {
      _generation++;
      _engine?.dispose();
    });
    return const StandaloneMetronomeState();
  }

  DrumPattern _createPattern(StandaloneMetronomeState settings) {
    final DateTime now = DateTime.now();
    return DrumPattern(
      id: 'standalone-metronome',
      name: 'Metronome',
      tempo: settings.tempo,
      grid: GridSubdivision.quarter,
      measures: <Measure>[
        Measure(id: 'metronome-measure', timeSignature: settings.timeSignature),
      ],
      createdAt: now,
      modifiedAt: now,
    );
  }

  int get _beatTicks =>
      math.max(1, state.timeSignature.measureTicks ~/ state.beatsPerMeasure);

  int get _tickStep => switch (state.mode) {
    MetronomeClickMode.normal => _beatTicks,
    MetronomeClickMode.double => math.max(1, _beatTicks ~/ 2),
    MetronomeClickMode.half => _beatTicks * 2,
  };

  List<int> get _accentIndices => <int>[
    for (var index = 0; index < state.accentedBeats.length; index++)
      if (state.accentedBeats[index]) index,
  ];

  bool _soundIsReady(MetronomeSound sound) =>
      _engine!.hasSample(sound.sampleKey) &&
      _engine!.hasSample(sound.accentSampleKey);

  Future<void> _prepareSound(MetronomeSound sound) async {
    if (_soundIsReady(sound)) return;
    final samples = await DrumSampleBank.load(
      keys: {sound.sampleKey, sound.accentSampleKey},
    );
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

  void _configureEngine() {
    if (_soundIsReady(state.sound)) _soundInUse = state.sound;
    final DrumPattern nextPattern = _createPattern(state);
    _pattern = nextPattern;
    _engine?.configureMetronome(
      pattern: nextPattern,
      tickStep: _tickStep,
      beatTicks: _beatTicks,
      accentedBeats: _accentIndices,
      sampleKey: _soundInUse.sampleKey,
      accentSampleKey: _soundInUse.accentSampleKey,
      volume: state.volume,
      normalGain: _soundInUse == MetronomeSound.classic ? 1 : .62,
      accentGain: 1,
      soundAccent: state.soundAccent,
    );
  }

  void setTempo(int value) {
    final int tempo = value.clamp(MusicalTime.minTempo, MusicalTime.maxTempo);
    if (tempo == state.tempo) return;
    state = state.copyWith(tempo: tempo);
    _configureEngine();
  }

  void tapTempo() {
    final DateTime now = DateTime.now();
    _tapTimes = <DateTime>[
      ..._tapTimes.where((tap) => now.difference(tap).inMilliseconds < 2400),
      now,
    ];
    if (_tapTimes.length > 5) _tapTimes.removeAt(0);
    if (_tapTimes.length < 2) return;
    final List<int> intervals = <int>[
      for (var index = 1; index < _tapTimes.length; index++)
        _tapTimes[index].difference(_tapTimes[index - 1]).inMilliseconds,
    ].where((interval) => interval >= 200 && interval <= 2000).toList();
    if (intervals.isEmpty) return;
    final double average = intervals.reduce((a, b) => a + b) / intervals.length;
    setTempo((60000 / average).round());
  }

  void setTimeSignature(TimeSignature signature) {
    if (signature == state.timeSignature) return;
    final int beats = signature.pulseCount.clamp(1, 6);
    state = state.copyWith(
      timeSignature: signature,
      beatsPerMeasure: beats,
      accentedBeats: <bool>[true, ...List<bool>.filled(beats - 1, false)],
    );
    _configureEngine();
  }

  void setBeatsPerMeasure(int beats) {
    final int count = beats.clamp(1, 6);
    if (count == state.beatsPerMeasure) return;
    final List<bool> nextAccents = <bool>[
      for (var index = 0; index < count; index++)
        index < state.accentedBeats.length ? state.accentedBeats[index] : false,
    ];
    state = state.copyWith(beatsPerMeasure: count, accentedBeats: nextAccents);
    _configureEngine();
  }

  void toggleAccent(int beat) {
    if (beat < 0 || beat >= state.accentedBeats.length) return;
    final List<bool> next = List<bool>.of(state.accentedBeats);
    next[beat] = !next[beat];
    state = state.copyWith(accentedBeats: next);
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
    final int currentBeat = (state.tick / _beatTicks).round();
    final int nextBeat = (currentBeat + direction) % state.beatsPerMeasure;
    final int wrappedBeat = nextBeat < 0
        ? nextBeat + state.beatsPerMeasure
        : nextBeat;
    final int nextTick = wrappedBeat * _beatTicks;
    _engine?.seekToTick(nextTick);
    state = state.copyWith(tick: nextTick.toDouble());
  }

  Future<void> togglePlayback() async {
    if (state.playing || state.busy) {
      stop();
      return;
    }
    final int token = ++_generation;
    state = state.copyWith(busy: true, clearError: true);
    try {
      await _engine!.activateFromUserGesture();
      if (!ref.mounted || token != _generation) return;
      var sound = state.sound;
      while (!_soundIsReady(sound)) {
        await _prepareSound(sound);
        if (!ref.mounted || token != _generation) return;
        if (state.sound == sound) break;
        sound = state.sound;
      }
      _configureEngine();
      final DrumPattern pattern = _pattern!;
      await _engine!.play(
        startTick: state.tick.floor().clamp(0, pattern.totalTicks - 1),
        endTick: pattern.totalTicks,
        loopStartTick: 0,
        loopEndTick: pattern.totalTicks,
        loop: state.loop,
        metronome: true,
        clickOnly: true,
      );
      if (!ref.mounted || token != _generation) {
        _engine?.stop();
        return;
      }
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

  void stop() {
    _generation++;
    _engine?.stop();
    state = state.copyWith(playing: false, busy: false, tick: 0);
  }
}
