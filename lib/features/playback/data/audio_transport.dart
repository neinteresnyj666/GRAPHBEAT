import '../../editor/domain/services/rhythmic_performance.dart';
import 'audio_output_clock.dart';

import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'audio_platform_macos.dart'
    if (dart.library.js_interop) 'audio_platform_web.dart'
    as audio;

import '../../editor/domain/entities/instrument.dart';
import '../../editor/domain/entities/note.dart';
import '../../editor/domain/entities/pattern.dart';
import '../domain/metronome_program.dart';
import '../../editor/domain/entities/instrument_mix.dart';
import '../../editor/domain/entities/instrument_sample.dart';
import '../domain/drum_samples.dart';
import '../domain/pattern_audio.dart';

/// Shared transport for scheduling original drum samples against an audio clock.
/// Tempo changes affect only future event times; each sample keeps its pitch.
final class WebAudioEngine {
  WebAudioEngine({required this.onTick, required this.onComplete});

  final ValueChangedDouble onTick;
  final VoidCallback onComplete;

  static const int _lookAheadMilliseconds = 120;
  static const int _schedulerMilliseconds = 25;
  static const int _ticksPerQuarter = 960;
  static const String projectSampleKeyPrefix = 'project-sample:';

  // A user gesture unlocks audio for the entire studio. Each transport owns
  // its own gain graph and scheduled sources on this shared clock.
  static audio.AudioContext? _sharedContext;
  audio.AudioContext? _context;
  audio.GainNode? _masterGain;

  static audio.AudioContext get _studioContext =>
      _sharedContext ??= audio.createContext();

  static Future<void> unlockFromUserGesture() async {
    final context = _studioContext;
    if (!audio.isRunning(context)) await audio.resume(context);
  }

  audio.GainNode? _drumGain;
  audio.GainNode? _metronomeGain;
  final Map<String, audio.AudioBuffer> _buffers = <String, audio.AudioBuffer>{};
  final _projectSamples = <String, InstrumentSample>{};
  final List<_ScheduledSound> _scheduled = <_ScheduledSound>[];
  final Set<String> _scheduledKeys = <String>{};
  List<_PlaybackEvent> _events = <_PlaybackEvent>[];
  Timer? _scheduler;
  bool _playing = false;
  bool _finishedNaturally = false;
  bool _loop = true;
  bool _metronomeEnabled = false;
  bool _clickOnly = false;
  double? _standaloneQuarterBpm;
  MetronomeTempoClock? _standaloneClock;
  double _standaloneStartTime = 0;
  double? _standaloneDeadline;
  int? _standaloneFinishBarTicks;
  double _standaloneStructuralEnd = double.infinity;
  ({double tick, double time, double bpm})? _standaloneTempoChange;
  void Function()? _onStandaloneTempoChange;
  List<MetronomeClick>? _standaloneClicks;
  int _metronomeTickStep = _ticksPerQuarter;
  int _metronomeBeatTicks = _ticksPerQuarter;
  int? _metronomeEventEndTick;
  List<int> _metronomeAccentBeats = const <int>[0];
  String _metronomeSampleKey = 'metronome';
  String _metronomeAccentSampleKey = 'metronome-up';
  double _metronomeVolume = .5;
  double _metronomeNormalGain = 1;
  double _metronomeAccentGain = 1;
  bool _metronomeSoundAccent = true;
  audio.GainNode? _countInGain;
  Set<String> _mutedInstrumentIds = <String>{};
  Map<String, InstrumentMixSettings> _instrumentMix =
      const <String, InstrumentMixSettings>{};
  DrumPattern? _pattern;
  int _startTick = 0;
  int _endTick = 0;
  int _loopStartTick = 0;
  int _loopEndTick = 0;
  Set<({String measureId, String noteId})>? _loopNotes;
  int _regionTicks = 0;
  double _loopActivationTick = 0;
  int? _pendingLoopStartTick;
  int? _pendingLoopEndTick;
  double? _pendingLoopActivationTick;
  double _stopAtTransportTick = double.infinity;
  double _anchorTransportTick = 0;
  double _anchorAudioTime = 0;

  Future<void> prepare(
    DrumPattern pattern,
    Map<String, Float32List> samples,
  ) async {
    _ensureAudioGraph();
    _pattern = pattern;
    _instrumentMix = pattern.instrumentMix;
    _loadSamples(samples);
    _updateProjectBuffers(pattern.instrumentSamples);

    final events = <_PlaybackEvent>[];
    final closeHatTicks = <double>[];
    var offset = 0;
    for (final measure in pattern.measures) {
      for (final note in measure.notes) {
        if (RhythmicPerformance(pattern).isContinuation(measure.id, note.id)) {
          continue;
        }
        if (_closesHiHat(note)) {
          closeHatTicks.add(
            offset +
                note.musicalPosition.approximateTicks +
                measure.playbackDelayFor(note),
          );
        }
      }
      offset += measure.lengthTicks;
    }
    closeHatTicks.sort();

    offset = 0;
    for (final measure in pattern.measures) {
      for (final note in measure.notes) {
        if (RhythmicPerformance(pattern).isContinuation(measure.id, note.id)) {
          continue;
        }
        final double tick = offset + note.musicalPosition.approximateTicks;
        final principalDelay = measure.playbackDelayFor(note);
        final defaultSampleKey = DrumSamples.keyFor(note);
        final String sampleKey =
            pattern.instrumentSamples.containsKey(note.instrumentId)
            ? '$projectSampleKeyPrefix${note.instrumentId}'
            : defaultSampleKey;
        final instrument = DrumKit.requireById(note.instrumentId);
        final chokeTick = note.technique == DrumTechnique.choked
            ? tick + 120
            : _isOpenHiHat(note)
            ? closeHatTicks.where((closeTick) => closeTick > tick).firstOrNull
            : null;
        final GraceGroup? graceGroup = note.graceGroup;
        if (graceGroup != null) {
          for (final GraceHit grace in graceGroup.hits) {
            final DrumInstrument graceInstrument = DrumKit.requireById(
              grace.instrumentId,
            );
            final String graceDefaultKey = DrumSamples.keyForGrace(grace);
            final String graceProjectKey =
                pattern.instrumentSamples.containsKey(grace.instrumentId)
                ? '$projectSampleKeyPrefix${grace.instrumentId}'
                : graceDefaultKey;
            final String graceSampleKey = _buffers.containsKey(graceProjectKey)
                ? graceProjectKey
                : _buffers.containsKey(graceDefaultKey)
                ? graceDefaultKey
                : _defaultSampleFor(graceInstrument);
            if (_buffers.containsKey(graceSampleKey)) {
              events.add(
                _PlaybackEvent(
                  tick: tick + graceGroup.offsetForHit(grace),
                  anchorTick: tick,
                  note: (measureId: measure.id, noteId: note.id),
                  sampleKey: graceSampleKey,
                  defaultSampleKey: graceDefaultKey,
                  instrumentId: grace.instrumentId,
                  gain: graceGroup.playbackGainFor(note.velocity, hit: grace),
                  accented: grace.articulation == NoteArticulation.accent,
                  chokeTick: grace.technique == DrumTechnique.choked
                      ? tick + graceGroup.offsetForHit(grace) + 120
                      : null,
                ),
              );
            }
          }
        }
        if (_buffers.containsKey(sampleKey)) {
          final List<double> strokeOffsets =
              note.roll?.strokeOffsets(note.musicalDuration) ??
              const <double>[0];
          for (final (strokeIndex, strokeOffset) in strokeOffsets.indexed) {
            final double strokeTick = tick + principalDelay + strokeOffset;
            events.add(
              _PlaybackEvent(
                tick: strokeTick,
                anchorTick: graceGroup == null && principalDelay == 0
                    ? null
                    : tick,
                note: (measureId: measure.id, noteId: note.id),
                sampleKey: sampleKey,
                defaultSampleKey: defaultSampleKey,
                instrumentId: note.instrumentId,
                gain:
                    (note.roll?.velocityForStroke(strokeIndex, note.velocity) ??
                        note.velocity) /
                    127 *
                    .38,
                accented: note.articulation == NoteArticulation.accent,
                chokeTick: chokeTick == null
                    ? null
                    : chokeTick + (strokeTick - tick),
              ),
            );
          }
        } else {
          // A missing recording is uncommon, but retain the intended hit by
          // selecting the instrument's standard sample when available.
          final fallback = _defaultSampleFor(instrument);
          if (_buffers.containsKey(fallback)) {
            final List<double> strokeOffsets =
                note.roll?.strokeOffsets(note.musicalDuration) ??
                const <double>[0];
            for (final (strokeIndex, strokeOffset) in strokeOffsets.indexed) {
              final double strokeTick = tick + principalDelay + strokeOffset;
              events.add(
                _PlaybackEvent(
                  tick: strokeTick,
                  anchorTick: graceGroup == null && principalDelay == 0
                      ? null
                      : tick,
                  note: (measureId: measure.id, noteId: note.id),
                  sampleKey: fallback,
                  defaultSampleKey: fallback,
                  instrumentId: note.instrumentId,
                  gain:
                      (note.roll?.velocityForStroke(
                            strokeIndex,
                            note.velocity,
                          ) ??
                          note.velocity) /
                      127 *
                      .38,
                  accented: note.articulation == NoteArticulation.accent,
                  chokeTick: chokeTick == null
                      ? null
                      : chokeTick + (strokeTick - tick),
                ),
              );
            }
          }
        }
      }
      offset += measure.lengthTicks;
    }
    _appendMetronomeEvents(events, pattern);
    events.sort((a, b) => a.tick.compareTo(b.tick));
    _events = events;
  }

  bool hasSample(String sampleKey) => _buffers.containsKey(sampleKey);

  /// Initializes/resumes Web Audio synchronously from a user gesture before
  /// any asynchronous sample loading can lose the browser activation window.
  Future<void> activateFromUserGesture() async {
    _ensureAudioGraph();
    await unlockFromUserGesture();
  }

  /// Current position read from Web Audio's monotonic clock, independent of
  /// the 25 ms UI scheduler used to paint the playhead.
  double? get currentTransportTick {
    final context = _context;
    if (!_playing || context == null) return null;
    return _transportTickAt(context.currentTime);
  }

  /// Pattern position for painting, including a loop waiting to take effect.
  double? get currentVisualTick {
    final context = _context;
    if (!_playing || context == null) return null;
    final tick = _transportTickAt(audio.visualTime(context));
    final pendingAt = _pendingLoopActivationTick;
    if (pendingAt != null && tick >= pendingAt) {
      final start = _pendingLoopStartTick!;
      final end = _pendingLoopEndTick!;
      return start + (tick - pendingAt) % (end - start);
    }
    return _loop ? _visibleTickAt(tick) : tick;
  }

  /// Position at the audio output, sampled once per presentation frame.
  ({double tick, double seconds})? get currentAudibleMetronomeFrame {
    final context = _context;
    if ((!_playing && !_finishedNaturally) || context == null) return null;
    final now = audio.performanceNow();
    final audioTime = _readOutputClock(context, nowMs: now).audioTimeAt(now);
    if (audioTime < _standaloneStartTime) return null;
    final tick = _transportTickAt(audioTime);
    final endTime = _stopAtTransportTick.isFinite
        ? _timeAtTick(_stopAtTransportTick)
        : double.infinity;
    return (
      tick: math.min(tick, _stopAtTransportTick),
      seconds: math.max(0, math.min(audioTime, endTime) - _standaloneStartTime),
    );
  }

  /// Map the original event and its compensated time against one observation
  /// of the output clock. The last transport anchor remains available briefly
  /// to callers draining events after a natural finish.
  ({double raw, double corrected})? audibleTicksForInput(
    double performanceTimeMs, {
    int compensationMs = 0,
  }) {
    final context = _context;
    if (context == null ||
        (!_playing && !_finishedNaturally) ||
        !performanceTimeMs.isFinite ||
        performanceTimeMs <= 0) {
      return null;
    }
    final clock = _readOutputClock(context);
    final raw = _transportTickAt(clock.audioTimeAt(performanceTimeMs));
    return (
      raw: raw,
      corrected: compensationMs == 0
          ? raw
          : _transportTickAt(
              clock.audioTimeAt(performanceTimeMs - compensationMs),
            ),
    );
  }

  /// The render clock can finish before the last portion reaches the output.
  Duration get remainingAudibleOutput {
    final context = _context;
    if (!_finishedNaturally || context == null) return Duration.zero;
    final now = audio.performanceNow();
    final clock = _readOutputClock(context, nowMs: now);
    final remaining =
        _timeAtTick(_stopAtTransportTick) - clock.audioTimeAt(now);
    return Duration(milliseconds: (remaining * 1000).ceil().clamp(0, 500));
  }

  AudioOutputClock _readOutputClock(
    audio.AudioContext context, {
    double? nowMs,
  }) {
    double? outputPerformanceMs;
    double? outputAudioTime;
    try {
      final output = context.getOutputTimestamp();
      outputPerformanceMs = output.performanceTime;
      outputAudioTime = output.contextTime;
    } catch (_) {
      // Use the browser latency estimate when timestamp sampling is unavailable.
    }
    return AudioOutputClock(
      nowMs: nowMs ?? audio.performanceNow(),
      renderTime: context.currentTime,
      reportedLatency: _reportedOutputLatency(context),
      outputPerformanceMs: outputPerformanceMs,
      outputAudioTime: outputAudioTime,
    );
  }

  double _reportedOutputLatency(audio.AudioContext context) {
    var latency = 0.0;
    // Older browsers can omit either property.
    try {
      latency += context.baseLatency;
    } catch (_) {}
    try {
      latency += context.outputLatency;
    } catch (_) {}
    return latency;
  }

  /// Plays one sample immediately, so writing and dragging hits is audible
  /// without starting the transport. Buffers are shared with playback.
  Future<void> audition(
    String sampleKey, {
    Map<String, Float32List>? samples,
    double gain = .5,
  }) async {
    _ensureAudioGraph();
    if (!_buffers.containsKey(sampleKey) && samples != null) {
      _loadSamples(samples);
    }
    final audio.AudioBuffer? buffer = _buffers[sampleKey];
    final audio.GainNode? drumGain = _drumGain;
    if (buffer == null || drumGain == null) return;
    final context = _context!;
    if (!audio.isRunning(context)) await audio.resume(context);
    final source = context.createBufferSource();
    source.buffer = buffer;
    final node = context.createGain();
    node.gain.value = gain;
    source.connect(node);
    node.connect(drumGain);
    source.start(context.currentTime);
  }

  void _loadSamples(Map<String, Float32List> samples, {bool replace = false}) {
    for (final entry in samples.entries) {
      if (!replace && _buffers.containsKey(entry.key)) continue;
      final pcm = entry.value;
      final buffer = _context!.createBuffer(
        1,
        pcm.length,
        PatternAudio.sampleRate,
      );
      audio.writeBuffer(buffer, pcm);
      final previous = _buffers[entry.key];
      if (previous != null) audio.releaseBuffer(previous);
      _buffers[entry.key] = buffer;
    }
  }

  /// Copies samples into Web Audio without resuming playback.
  void prepareSamples(Map<String, Float32List> samples) {
    if (samples.keys.every(_buffers.containsKey)) return;
    _ensureAudioGraph();
    _loadSamples(samples);
  }

  void _updateProjectBuffers(Map<String, InstrumentSample> samples) {
    for (final id in _projectSamples.keys.toList()) {
      if (samples.containsKey(id)) continue;
      _projectSamples.remove(id);
      final buffer = _buffers.remove('$projectSampleKeyPrefix$id');
      if (buffer != null) audio.releaseBuffer(buffer);
    }
    for (final MapEntry(:key, :value) in samples.entries) {
      if (_projectSamples[key] == value) continue;
      _loadSamples({
        '$projectSampleKeyPrefix$key': DrumSamples.decode(
          value.wavBytes,
          PatternAudio.sampleRate,
        ),
      }, replace: true);
      _projectSamples[key] = value;
    }
  }

  Future<void> play({
    required int startTick,
    required int endTick,
    num? playbackEndTick,
    int loopStartTick = 0,
    int? loopEndTick,
    Set<({String measureId, String noteId})>? loopNotes,
    required bool loop,
    required bool metronome,
    required bool clickOnly,
    int countInBeatCount = 0,
    List<int>? standaloneCountInBeats,
    double? standaloneCountInSecondsPerTick,
    double? standaloneSessionSeconds,
    int? standaloneFinishBarTicks,
    int countInBeatTicks = _ticksPerQuarter,
    int countInBeatsPerBar = 4,
    int countInTempo = 120,
    bool accentCountInBars = true,
  }) async {
    audio.ensurePlaybackSupported();
    _ensureAudioGraph();
    final context = _context!;
    if (!audio.isRunning(context)) await audio.resume(context);
    stop();
    _startTick = startTick;
    _endTick = endTick;
    _loopStartTick = loopStartTick.clamp(0, endTick).toInt();
    _loopEndTick = (loopEndTick ?? endTick)
        .clamp(_loopStartTick + 1, endTick)
        .toInt();
    _loopNotes = loopNotes;
    _regionTicks = math.max(1, _loopEndTick - _loopStartTick);
    _loopActivationTick = _loopEndTick.toDouble();
    _pendingLoopStartTick = null;
    _pendingLoopEndTick = null;
    _pendingLoopActivationTick = null;
    _loop = loop;
    _clickOnly = clickOnly;
    _stopAtTransportTick = loop && _standaloneClicks == null
        ? double.infinity
        : playbackEndTick?.toDouble() ??
              (loop ? double.infinity : endTick.toDouble());
    _metronomeEnabled = metronome;
    final now = _context!.currentTime;
    _anchorTransportTick = startTick.toDouble();
    final int safeCountInBeats = math.max(0, countInBeatCount);
    final double countInBeatSeconds =
        math.max(1, countInBeatTicks) *
        60 /
        (math.max(1, countInTempo) * _ticksPerQuarter);
    final countInLengths = standaloneCountInBeats;
    final secondsPerTick = standaloneCountInSecondsPerTick;
    final double countInSeconds =
        countInLengths != null && secondsPerTick != null
        ? (safeCountInBeats ~/ countInBeatsPerBar) *
              countInLengths.fold(0, (a, b) => a + b) *
              secondsPerTick
        : safeCountInBeats * countInBeatSeconds;
    _anchorAudioTime = _loopStartAudioTime(
      now + countInSeconds + (countInLengths != null ? .028 : 0),
      startTick,
      loopNotes,
      lead: audio.playbackLeadSeconds,
    );
    if (_standaloneClicks != null) {
      _standaloneStartTime = _anchorAudioTime;
      _standaloneStructuralEnd = _stopAtTransportTick;
      _standaloneDeadline = standaloneSessionSeconds == null
          ? null
          : _anchorAudioTime + standaloneSessionSeconds;
      _standaloneFinishBarTicks = standaloneFinishBarTicks;
    }
    _setDrumGain(clickOnly ? 0 : 1, now);
    _setMetronomeGain(metronome ? _metronomeVolume : 0, now);
    if (safeCountInBeats > 0 &&
        countInLengths != null &&
        secondsPerTick != null) {
      _scheduleStandaloneCountIn(
        now + .04,
        safeCountInBeats ~/ countInBeatsPerBar,
        countInLengths,
        secondsPerTick,
      );
    } else if (safeCountInBeats > 0) {
      _scheduleCountIn(
        startTime: now + .04,
        beatSeconds: countInBeatSeconds,
        beatCount: safeCountInBeats,
        beatsPerBar: math.max(1, countInBeatsPerBar),
        accentFirstBeat: accentCountInBars,
      );
    }
    _playing = true;
    _scheduler = Timer.periodic(
      const Duration(milliseconds: _schedulerMilliseconds),
      (_) => _pump(),
    );
    _pump();
  }

  void stop() {
    _standaloneDeadline = null;
    _standaloneFinishBarTicks = null;
    _standaloneTempoChange = null;
    _onStandaloneTempoChange = null;
    _finishedNaturally = false;
    _playing = false;
    _scheduler?.cancel();
    _scheduler = null;
    for (final sound in _scheduled) {
      try {
        sound.source.stop();
      } catch (_) {
        // Sources that have already ended cannot be stopped a second time.
      }
    }
    _scheduled.clear();
    _scheduledKeys.clear();
    final audio.GainNode? countInGain = _countInGain;
    _countInGain = null;
    if (countInGain != null) {
      try {
        countInGain.gain.setValueAtTime(0, _context?.currentTime ?? 0);
        countInGain.disconnect();
      } catch (_) {
        // The shared audio context may already be closed during disposal.
      }
    }
  }

  void _scheduleStandaloneCountIn(
    double start,
    int bars,
    List<int> lengths,
    double secondsPerTick,
  ) {
    final context = _context!;
    final gain = context.createGain();
    gain.gain.value = _metronomeVolume;
    gain.connect(_masterGain!);
    _countInGain = gain;
    var at = start;
    for (var bar = 0; bar < bars; bar++) {
      for (var i = 0; i < lengths.length; i++) {
        final sample = i == 0 ? _metronomeAccentSampleKey : _metronomeSampleKey;
        final buffer = _buffers[sample];
        if (buffer != null) {
          final source = context.createBufferSource();
          source.buffer = buffer;
          source.connect(gain);
          source.start(at);
          _scheduled.add(
            _ScheduledSound(
              key: 'standalone-count-in-$bar-$i',
              source: source,
              when: at,
              endTime: at + buffer.duration,
              metronome: true,
              countIn: true,
            ),
          );
        }
        at += lengths[i] * secondsPerTick;
      }
    }
  }

  void _scheduleCountIn({
    required double startTime,
    required double beatSeconds,
    required int beatCount,
    required int beatsPerBar,
    required bool accentFirstBeat,
  }) {
    final audio.AudioContext? context = _context;
    final audio.GainNode? master = _masterGain;
    if (context == null || master == null || beatCount <= 0) return;
    final audio.GainNode gain = context.createGain();
    gain.gain.setValueAtTime(_metronomeVolume, startTime);
    gain.gain.setValueAtTime(0, startTime + beatSeconds * beatCount);
    gain.connect(master);
    _countInGain = gain;

    for (var beat = 0; beat < beatCount; beat++) {
      final bool accented = accentFirstBeat && beat % beatsPerBar == 0;
      final audio.AudioBuffer? buffer =
          _buffers[accented
              ? _metronomeAccentSampleKey
              : _metronomeSampleKey] ??
          _buffers[_metronomeSampleKey];
      if (buffer == null) continue;
      final String key = 'count-in:$beat';
      if (!_scheduledKeys.add(key)) continue;
      final audio.AudioBufferSourceNode source = context.createBufferSource();
      source.buffer = buffer;
      source.connect(gain);
      final double when = startTime + beatSeconds * beat;
      source.start(when);
      _scheduled.add(
        _ScheduledSound(
          key: key,
          source: source,
          when: when,
          endTime: when + buffer.duration,
          metronome: true,
          countIn: true,
        ),
      );
    }
  }

  /// Moves the active transport cursor and reschedules only future sounds.
  /// Used by the standalone metronome's previous/next beat controls.
  void seekToTick(int tick) {
    final audio.AudioContext? context = _context;
    if (!_playing || context == null || _endTick <= 0) return;
    final double now = context.currentTime;
    final int minimum = _loop ? _loopStartTick : 0;
    final int maximum = _loop ? _loopEndTick - 1 : _endTick - 1;
    final double target = tick.clamp(minimum, maximum).toDouble();
    _cancelFutureSounds(now);
    _anchorTransportTick = target;
    _anchorAudioTime = now;
    _pump();
  }

  void dispose() {
    stop();
    _drumGain?.disconnect();
    _metronomeGain?.disconnect();
    _masterGain?.disconnect();
    _drumGain = null;
    _metronomeGain = null;
    _masterGain = null;
    _context = null;
    for (final buffer in _buffers.values) {
      audio.releaseBuffer(buffer);
    }
    _buffers.clear();
    _projectSamples.clear();
  }

  void setTempoMap(DrumPattern pattern) {
    if (!_playing || _context == null) {
      _pattern = pattern;
      return;
    }
    final now = _context!.currentTime;
    final currentTick = _transportTickAt(now);
    _pattern = pattern;
    _cancelFutureSounds(now);
    _anchorTransportTick = currentTick;
    _anchorAudioTime = now;
    _pump();
  }

  void setLoop(
    bool enabled, {
    int? loopStartTick,
    int? loopEndTick,
    Set<({String measureId, String noteId})>? loopNotes,
    bool restart = false,
  }) {
    final now = _context?.currentTime ?? 0;
    var currentTick = _playing ? _transportTickAt(now) : 0.0;
    final nextStart = loopStartTick == null || _endTick <= 0
        ? _loopStartTick
        : loopStartTick.clamp(0, _endTick - 1).toInt();
    final nextEnd = loopEndTick == null || _endTick <= 0
        ? _loopEndTick
        : loopEndTick.clamp(nextStart + 1, _endTick).toInt();
    final boundsChanged =
        nextStart != _loopStartTick || nextEnd != _loopEndTick;
    if (enabled && restart && _playing) {
      _restartSelectedLoop(nextStart, nextEnd, loopNotes, now);
      return;
    }
    final clearFilter = _loopNotes != null && loopNotes == null;
    if (_loop == enabled && !boundsChanged && !clearFilter) return;
    if (clearFilter) _loopNotes = null;

    if (!_playing) {
      _loopStartTick = nextStart;
      _loopEndTick = nextEnd;
      _loopNotes = loopNotes;
      _regionTicks = math.max(1, _loopEndTick - _loopStartTick);
      _loop = enabled;
      _stopAtTransportTick = enabled ? double.infinity : _endTick.toDouble();
      _pendingLoopStartTick = null;
      _pendingLoopEndTick = null;
      _pendingLoopActivationTick = null;
      return;
    }

    if (enabled && boundsChanged) {
      _loopNotes = null;
      // Keep following the current pass. Activate the new range when playback
      // reaches its end, in this pass if it is still ahead or next pass if it
      // has already gone by.
      var visibleTick = _loop ? _visibleTickAt(currentTick) : currentTick;
      if (_loop && (_loopStartTick != 0 || _loopEndTick != _endTick)) {
        // Replacing an already active range should not trap playback in the
        // old range. Continue from its current visible position through the
        // composition, then hand off to the newly selected range.
        _anchorTransportTick = visibleTick;
        _anchorAudioTime = now;
        currentTick = visibleTick;
        _startTick = visibleTick.floor();
        _loopStartTick = 0;
        _loopEndTick = _endTick;
        _regionTicks = math.max(1, _endTick);
        _loopActivationTick = _endTick.toDouble();
        visibleTick = currentTick;
      }
      final untilActivation = nextEnd > visibleTick
          ? nextEnd - visibleTick
          : _endTick - visibleTick + nextEnd;
      _pendingLoopStartTick = nextStart;
      _pendingLoopEndTick = nextEnd;
      _pendingLoopActivationTick = currentTick + untilActivation;
      _loop = true;
      _stopAtTransportTick = double.infinity;
    } else {
      _loop = enabled;
      if (!enabled) {
        _pendingLoopStartTick = null;
        _pendingLoopEndTick = null;
        _pendingLoopActivationTick = null;
      }
      _stopAtTransportTick = enabled
          ? double.infinity
          : _nextLoopBoundary(currentTick);
    }

    if (_context == null) return;
    _cancelFutureSounds(now);
    _pump();
  }

  double _loopStartAudioTime(
    double now,
    int startTick,
    Set<({String measureId, String noteId})>? notes, {
    double lead = .04,
  }) {
    final pickup = _events
        .where(
          (event) =>
              (notes == null || notes.contains(event.note)) &&
              event.anchorTick != null &&
              event.anchorTick! >= startTick &&
              event.anchorTick! < startTick + 1 &&
              event.tick < startTick,
        )
        .fold<double>(
          0,
          (lead, event) => math.max(lead, startTick - event.tick),
        );
    return now +
        lead +
        _secondsBetweenTicks(startTick - pickup, startTick.toDouble());
  }

  void _restartSelectedLoop(
    int start,
    int end,
    Set<({String measureId, String noteId})>? notes,
    double now,
  ) {
    _cancelFutureSounds(now);
    _loop = true;
    _loopStartTick = start;
    _loopEndTick = end;
    _loopNotes = notes;
    _regionTicks = end - start;
    _loopActivationTick = end.toDouble();
    _pendingLoopStartTick = null;
    _pendingLoopEndTick = null;
    _pendingLoopActivationTick = null;
    _stopAtTransportTick = double.infinity;
    _startTick = start;
    _anchorTransportTick = start.toDouble();
    _anchorAudioTime = _loopStartAudioTime(now, start, notes);
    _pump();
  }

  void setMetronome(bool enabled) {
    _metronomeEnabled = enabled;
    final now = _context?.currentTime ?? 0;
    _setMetronomeGain(enabled ? _metronomeVolume : 0, now);
    if (!enabled) {
      _cancelFutureSounds(now, metronomeOnly: true);
    } else if (_playing) {
      _pump();
    }
  }

  void setClickOnly(bool enabled) {
    _clickOnly = enabled;
    _setDrumGain(enabled ? 0 : 1, _context?.currentTime ?? 0);
  }

  /// Mutes selected kit rows without restarting transport. Only future hits
  /// are affected; already-scheduled samples keep their timing.
  void setMutedInstruments(Set<String> instrumentIds) {
    _mutedInstrumentIds = Set<String>.unmodifiable(instrumentIds);
    if (!_playing || _context == null) return;
    final now = _context!.currentTime;
    _cancelFutureSounds(now);
    _pump();
  }

  /// Applies saved track mix to future scheduled hits without restarting the
  /// transport. Accent gain remains separate from the track fader.
  void setInstrumentMix(Map<String, InstrumentMixSettings> settings) {
    _instrumentMix = Map<String, InstrumentMixSettings>.unmodifiable(settings);
    if (!_playing || _context == null) return;
    final now = _context!.currentTime;
    _cancelFutureSounds(now);
    _pump();
  }

  /// Applies project sample overrides and mix to upcoming events without
  /// restarting transport. Hits already sent to Web Audio keep their sound.
  void setProjectAudioSettings({
    required Map<String, InstrumentMixSettings> mix,
    required Map<String, InstrumentSample> samples,
  }) {
    _instrumentMix = Map<String, InstrumentMixSettings>.unmodifiable(mix);
    _updateProjectBuffers(samples);
    _events = <_PlaybackEvent>[
      for (final _PlaybackEvent event in _events)
        if (event.metronome)
          event
        else
          event.copyWith(
            sampleKey: samples.containsKey(event.instrumentId)
                ? '$projectSampleKeyPrefix${event.instrumentId}'
                : event.defaultSampleKey ?? event.sampleKey,
          ),
    ];
    if (!_playing || _context == null) return;
    final double now = _context!.currentTime;
    _cancelFutureSounds(now);
    _pump();
  }

  void setMetronomeRate(int tickStep) {
    if (_metronomeTickStep == tickStep) return;
    _metronomeTickStep = tickStep;
    final pattern = _pattern;
    if (pattern == null) return;
    _events.removeWhere((event) => event.metronome);
    _appendMetronomeEvents(_events, pattern);
    _events.sort((a, b) => a.tick.compareTo(b.tick));
    if (_playing && _context != null) {
      final now = _context!.currentTime;
      _cancelFutureSounds(now);
      _pump();
    }
  }

  /// Reconfigures the metronome track without replacing the shared Web Audio
  /// scheduler. Standalone metronome settings can change live while playback
  /// continues; a meter-length change preserves the current position within
  /// the bar and applies the new pattern immediately.
  bool changeStandaloneTempoNextBar(
    double bpm,
    int barTicks,
    void Function() onApplied,
  ) {
    final context = _context;
    if (!_playing ||
        !_loop ||
        context == null ||
        _standaloneQuarterBpm == null ||
        _onStandaloneTempoChange != null) {
      return false;
    }
    final now = context.currentTime;
    if (_standaloneTempoChange case final previous?) {
      if (_readOutputClock(context).audioTimeAt(audio.performanceNow()) <
          previous.time) {
        return false;
      }
      _anchorTransportTick = previous.tick;
      _anchorAudioTime = previous.time;
      _standaloneQuarterBpm = previous.bpm;
      _standaloneTempoChange = null;
    }
    final tick =
        ((_transportTickAt(now + .02) / barTicks).floor() + 1) *
        barTicks.toDouble();
    final time = _timeAtTick(tick);
    _standaloneTempoChange = (tick: tick, time: time, bpm: bpm);
    _onStandaloneTempoChange = onApplied;
    _cancelFutureSounds(time - .000001, metronomeOnly: true);
    _pump();
    return true;
  }

  void configureMetronome({
    required DrumPattern pattern,
    required int tickStep,
    required int beatTicks,
    required List<int> accentedBeats,
    int? eventEndTick,
    double? standaloneQuarterBpm,
    MetronomeTempoClock? standaloneClock,
    bool standaloneRetiming = false,
    bool cancelStandaloneTempoChange = false,
    List<MetronomeClick>? standaloneClicks,
    required String sampleKey,
    required String accentSampleKey,
    required double volume,
    double normalGain = 1,
    double accentGain = 1,
    bool soundAccent = true,
  }) {
    final double now = _context?.currentTime ?? 0;
    final DrumPattern? previousPattern = _pattern;
    final double oldTick = _playing ? _transportTickAt(now) : 0;
    final int oldLength = previousPattern?.totalTicks ?? pattern.totalTicks;
    final bool lengthChanged = oldLength != pattern.totalTicks;
    final bool tempoChanged =
        standaloneRetiming ||
        (_standaloneQuarterBpm == null &&
            previousPattern?.tempo != pattern.tempo) ||
        (_onStandaloneTempoChange == null
                ? _standaloneTempoChange?.bpm ?? _standaloneQuarterBpm
                : _standaloneQuarterBpm) !=
            standaloneQuarterBpm;
    final cancelTransition =
        cancelStandaloneTempoChange && _standaloneTempoChange != null;
    if (lengthChanged || tempoChanged || cancelTransition) {
      _standaloneTempoChange = null;
      _onStandaloneTempoChange = null;
    }
    if (_standaloneTempoChange == null) {
      _standaloneQuarterBpm = standaloneQuarterBpm;
    }
    _standaloneClicks = standaloneClicks;
    _standaloneClock = standaloneClock;

    _pattern = pattern;
    _metronomeTickStep = math.max(1, tickStep);
    _metronomeBeatTicks = math.max(1, beatTicks);
    _metronomeEventEndTick = eventEndTick;
    _metronomeAccentBeats = List<int>.unmodifiable(accentedBeats);
    _metronomeSampleKey = sampleKey;
    _metronomeAccentSampleKey = accentSampleKey;
    _metronomeVolume = volume.clamp(0, 1).toDouble();
    _metronomeNormalGain = normalGain.clamp(0, 1.5).toDouble();
    _metronomeAccentGain = accentGain.clamp(0, 1.5).toDouble();
    _metronomeSoundAccent = soundAccent;

    if (lengthChanged && _playing) {
      final double progress = oldLength <= 0
          ? 0
          : (_visibleTickAt(oldTick) / oldLength).clamp(0.0, 1.0);
      final int newLength = math.max(1, pattern.totalTicks);
      final double remappedTick = progress * newLength;
      _startTick = 0;
      _endTick = newLength;
      _loopStartTick = 0;
      _loopEndTick = newLength;
      _regionTicks = newLength;
      _loopActivationTick = newLength.toDouble();
      _stopAtTransportTick = _loop ? double.infinity : newLength.toDouble();
      _anchorTransportTick = remappedTick;
      _anchorAudioTime = now;
    } else if ((tempoChanged || cancelTransition) && _playing) {
      _anchorTransportTick = oldTick;
      _anchorAudioTime = now;
    }

    _events.removeWhere((event) => event.metronome);
    _appendMetronomeEvents(_events, pattern);
    _events.sort((a, b) => a.tick.compareTo(b.tick));

    if (_context != null) {
      _setMetronomeGain(_metronomeEnabled ? _metronomeVolume : 0, now);
    }
    if (_playing && _context != null) {
      _cancelFutureSounds(now, metronomeOnly: true);
      _pump();
    }
  }

  void setMetronomeVolume(double volume) {
    _metronomeVolume = volume.clamp(0, 1).toDouble();
    _setMetronomeGain(
      _metronomeEnabled ? _metronomeVolume : 0,
      _context?.currentTime ?? 0,
    );
  }

  void _appendMetronomeEvents(
    List<_PlaybackEvent> events,
    DrumPattern pattern,
  ) {
    if (_standaloneClicks case final clicks?) {
      for (final click in clicks) {
        events.add(
          _PlaybackEvent(
            tick: click.tick,
            sampleKey:
                click.sample ??
                (click.accent
                    ? _metronomeAccentSampleKey
                    : _metronomeSampleKey),
            gain:
                click.gain *
                (click.accent ? _metronomeAccentGain : _metronomeNormalGain),
            metronome: true,
            pan: click.pan,
          ),
        );
      }
      return;
    }
    var offset = 0;
    for (final measure in pattern.measures) {
      for (
        var tick = 0;
        tick < measure.lengthTicks;
        tick += _metronomeTickStep
      ) {
        final int absoluteTick = offset + tick;
        if (_metronomeEventEndTick case final int endTick
            when absoluteTick >= endTick) {
          continue;
        }
        final bool isBeat = tick % _metronomeBeatTicks == 0;
        final int beatIndex = tick ~/ _metronomeBeatTicks;
        final bool accented =
            isBeat && _metronomeAccentBeats.contains(beatIndex);
        events.add(
          _PlaybackEvent(
            tick: absoluteTick.toDouble(),
            sampleKey: accented && _metronomeSoundAccent
                ? _metronomeAccentSampleKey
                : _metronomeSampleKey,
            gain: accented ? _metronomeAccentGain : _metronomeNormalGain,
            metronome: true,
          ),
        );
      }
      offset += measure.lengthTicks;
    }
  }

  void _ensureAudioGraph() {
    if (_context != null) return;
    final context = _studioContext;
    final master = context.createGain();
    _masterGain = master;
    final drums = context.createGain();
    final metronome = context.createGain();
    master.gain.value = 1;
    drums.gain.value = _clickOnly ? 0 : 1;
    drums.connect(master);
    metronome.gain.value = 0;
    metronome.connect(master);
    master.connect(context.destination);
    _context = context;
    _drumGain = drums;
    _metronomeGain = metronome;
  }

  void _setDrumGain(double value, double when) {
    final gain = _drumGain?.gain;
    if (gain == null) return;
    gain.setValueAtTime(value, when);
  }

  void _setMetronomeGain(double value, double when) {
    final gain = _metronomeGain?.gain;
    if (gain == null) return;
    gain.setValueAtTime(value, when);
  }

  void _pump() {
    if (!_playing || _context == null) return;
    final now = _context!.currentTime;
    if (_standaloneDeadline case final deadline?) {
      final durationEnd = _transportTickAt(deadline);
      final bar = _standaloneFinishBarTicks;
      final cutoff = bar == null
          ? durationEnd
          : (durationEnd / bar - 1e-10).ceil() * bar.toDouble();
      _stopAtTransportTick = math.min(_standaloneStructuralEnd, cutoff);
    }
    final transportTick = _transportTickAt(now);
    final pendingAt = _pendingLoopActivationTick;
    if (pendingAt != null && transportTick >= pendingAt) {
      _loopStartTick = _pendingLoopStartTick!;
      _loopEndTick = _pendingLoopEndTick!;
      _regionTicks = math.max(1, _loopEndTick - _loopStartTick);
      _loopActivationTick = pendingAt;
      _pendingLoopStartTick = null;
      _pendingLoopEndTick = null;
      _pendingLoopActivationTick = null;
    }
    final visibleTick = _loop ? _visibleTickAt(transportTick) : transportTick;
    onTick(visibleTick);
    final transition = _standaloneTempoChange;
    if (transition != null && now >= transition.time) {
      final applied = _onStandaloneTempoChange;
      _onStandaloneTempoChange = null;
      applied?.call();
    }

    if (transportTick >= _stopAtTransportTick) {
      _finish();
      return;
    }

    _scheduled.removeWhere((sound) {
      if (sound.endTime > now) return false;
      _scheduledKeys.remove(sound.key);
      return true;
    });

    final horizon = now + _lookAheadMilliseconds / 1000;
    if (_standaloneClicks != null &&
        _loopStartTick == 0 &&
        _loopEndTick == _endTick &&
        _pendingLoopActivationTick == null) {
      _scheduleStandaloneWindow(transportTick, now, horizon);
      return;
    }
    final horizonTick = _transportTickAt(horizon);
    // Include a narrow boundary margin, then validate against Web Audio time.
    const boundaryMargin = 1e-5;
    var first = 0;
    if (!_loop && now >= _anchorAudioTime) {
      var high = _events.length;
      while (first < high) {
        final middle = (first + high) ~/ 2;
        if (_events[middle].tick < transportTick - boundaryMargin) {
          first = middle + 1;
        } else {
          high = middle;
        }
      }
    }
    for (var index = first; index < _events.length; index++) {
      final event = _events[index];
      if (!_loop && event.tick > horizonTick + boundaryMargin) break;
      if (event.metronome && !_metronomeEnabled) {
        continue;
      }
      if (!event.metronome &&
          _mutedInstrumentIds.contains(event.instrumentId)) {
        continue;
      }
      if (_loop) {
        final pendingAt = _pendingLoopActivationTick;
        _scheduleLoopRegion(
          index,
          event,
          transportTick: transportTick,
          horizonTick: horizonTick,
          now: now,
          horizon: horizon,
          startTick: _loopStartTick,
          endTick: _loopEndTick,
          period: _regionTicks,
          activationTick: _loopActivationTick,
          firstPassStartTick: _startTick,
          cutoffTick: pendingAt,
          loopNotes: _loopNotes,
          pendingRegion: false,
        );
        if (pendingAt != null) {
          _scheduleLoopRegion(
            index,
            event,
            transportTick: transportTick,
            horizonTick: horizonTick,
            now: now,
            horizon: horizon,
            startTick: _pendingLoopStartTick!,
            endTick: _pendingLoopEndTick!,
            period: _pendingLoopEndTick! - _pendingLoopStartTick!,
            activationTick: pendingAt,
            firstPassStartTick: _pendingLoopStartTick!,
            pendingRegion: true,
          );
        }
      } else {
        if ((event.anchorTick ?? event.tick) < _startTick) continue;
        final occurrenceTick = event.tick;
        final when = _timeAtTick(occurrenceTick);
        if (when < now ||
            occurrenceTick >= _stopAtTransportTick ||
            when > horizon) {
          continue;
        }
        _schedule(index, event, occurrenceTick, now);
      }
    }
  }

  void _scheduleStandaloneWindow(
    double transportTick,
    double now,
    double horizon,
  ) {
    if (!_metronomeEnabled || _events.isEmpty || _endTick <= 0) return;
    final windowEnd = math.min(_transportTickAt(horizon), _stopAtTransportTick);
    final firstCycle = _loop ? transportTick ~/ _endTick : 0;
    final lastCycle = _loop ? windowEnd ~/ _endTick : 0;
    for (var cycle = firstCycle; cycle <= lastCycle; cycle++) {
      final offset = cycle * _endTick;
      final firstTick = transportTick - offset - .000001;
      var low = 0;
      var high = _events.length;
      while (low < high) {
        final middle = (low + high) ~/ 2;
        if (_events[middle].tick < firstTick) {
          low = middle + 1;
        } else {
          high = middle;
        }
      }
      for (var index = low; index < _events.length; index++) {
        final event = _events[index];
        final tick = event.tick + offset;
        if (tick > windowEnd || tick >= _stopAtTransportTick) break;
        final time = _timeAtTick(tick);
        if (time >= now && time <= horizon) _schedule(index, event, tick, now);
      }
    }
  }

  void _scheduleLoopRegion(
    int index,
    _PlaybackEvent event, {
    required double transportTick,
    required double horizonTick,
    required double now,
    required double horizon,
    required int startTick,
    required int endTick,
    required int period,
    required double activationTick,
    required int firstPassStartTick,
    Set<({String measureId, String noteId})>? loopNotes,
    double? cutoffTick,
    bool pendingRegion = false,
  }) {
    final double anchorTick = event.anchorTick ?? event.tick;
    if (anchorTick < startTick || anchorTick >= endTick || period <= 0) return;
    if (!event.metronome &&
        loopNotes != null &&
        !loopNotes.contains(event.note)) {
      return;
    }

    if (!pendingRegion &&
        anchorTick >= firstPassStartTick &&
        (now < _anchorAudioTime || event.tick >= transportTick - 1e-5) &&
        event.tick <= horizonTick + 1e-5) {
      final initialTick = event.tick;
      final initialAnchorTick = anchorTick;
      if ((cutoffTick == null || initialAnchorTick < cutoffTick) &&
          _timeAtTick(initialTick) >= now &&
          _timeAtTick(initialTick) <= horizon) {
        _schedule(index, event, initialTick, now);
      }
    }

    final firstLoopAnchorTick = activationTick + (anchorTick - startTick);
    final firstLoopTick = firstLoopAnchorTick + (event.tick - anchorTick);
    var iteration = math.max(
      0,
      ((transportTick - firstLoopAnchorTick) / period).floor(),
    );
    var occurrenceTick = firstLoopTick + iteration * period;
    if (occurrenceTick > horizonTick + 1e-5) return;
    while (_timeAtTick(occurrenceTick) < now) {
      iteration++;
      occurrenceTick += period;
    }
    while (_timeAtTick(occurrenceTick) <= horizon &&
        (cutoffTick == null ||
            occurrenceTick - (event.tick - anchorTick) < cutoffTick)) {
      _schedule(index, event, occurrenceTick, now);
      iteration++;
      occurrenceTick += period;
    }
  }

  double _visibleTickAt(double transportTick) {
    final activation = _loopActivationTick;
    if (transportTick < activation) return transportTick;
    return _loopStartTick + (transportTick - activation) % _regionTicks;
  }

  double _nextLoopBoundary(double currentTick) {
    if (currentTick < _loopActivationTick) return _loopActivationTick;
    final elapsed = currentTick - _loopActivationTick;
    return _loopActivationTick +
        (elapsed / _regionTicks).floor() * _regionTicks +
        _regionTicks;
  }

  void _schedule(
    int index,
    _PlaybackEvent event,
    double occurrenceTick,
    double now,
  ) {
    // Exact-time onsets can share the same nearest integer tick. Keep their
    // scheduler identities distinct until Web Audio's sample boundary.
    if (occurrenceTick >= _stopAtTransportTick) return;
    final key = '$index:${occurrenceTick.toStringAsPrecision(15)}';
    if (!_scheduledKeys.add(key)) return;
    if (!event.metronome) {
      final InstrumentMixSettings mix =
          _instrumentMix[event.instrumentId] ??
          _instrumentMix[DrumKit.familyId(event.instrumentId)] ??
          InstrumentMixSettings.defaults;
      final bool anySolo = _instrumentMix.values.any(
        (InstrumentMixSettings value) => value.solo,
      );
      if (mix.muted ||
          (anySolo && !mix.solo) ||
          _mutedInstrumentIds.contains(event.instrumentId)) {
        _scheduledKeys.remove(key);
        return;
      }
    }
    final buffer = _buffers[event.sampleKey];
    final master = event.metronome ? _metronomeGain : _drumGain;
    if (buffer == null || master == null) {
      _scheduledKeys.remove(key);
      return;
    }
    final source = _context!.createBufferSource();
    source.buffer = buffer;
    if (event.metronome) {
      if (_standaloneClicks != null && event.gain != 1) {
        final gain = _context!.createGain();
        gain.gain.value = event.gain;
        source.connect(gain);
        if (event.pan == 0) {
          gain.connect(master);
        } else {
          final panner = _context!.createStereoPanner();
          panner.pan.value = event.pan;
          gain.connect(panner);
          panner.connect(master);
        }
      } else {
        source.connect(master);
      }
    } else {
      final gain = _context!.createGain();
      final InstrumentMixSettings mix =
          _instrumentMix[event.instrumentId] ??
          _instrumentMix[DrumKit.familyId(event.instrumentId)] ??
          InstrumentMixSettings.defaults;
      gain.gain.value =
          event.gain * mix.gain * (event.accented ? mix.accentGain : 1);
      source.connect(gain);
      gain.connect(master);
    }
    final when = math.max(now + .003, _timeAtTick(occurrenceTick));
    final chokeTick = event.chokeTick;
    final chokeTime = chokeTick == null
        ? null
        : _timeAtTick(occurrenceTick + chokeTick - event.tick);
    audio.startSource(
      source,
      when,
      stopAt: chokeTime != null && chokeTime > when ? chokeTime : null,
    );
    _scheduled.add(
      _ScheduledSound(
        key: key,
        source: source,
        when: when,
        endTime: when + buffer.duration,
        metronome: event.metronome,
      ),
    );
  }

  void _cancelFutureSounds(double now, {bool metronomeOnly = false}) {
    final canceled = <_ScheduledSound>[];
    for (final sound in _scheduled) {
      if (sound.countIn ||
          sound.when <= now + .003 ||
          (metronomeOnly && !sound.metronome)) {
        continue;
      }
      try {
        sound.source.stop();
      } catch (_) {
        // A source may have started between reading currentTime and stop().
      }
      canceled.add(sound);
    }
    for (final sound in canceled) {
      _scheduled.remove(sound);
      _scheduledKeys.remove(sound.key);
    }
  }

  double _transportTickAt(double audioTime) {
    if (audioTime <= _anchorAudioTime) return _anchorTransportTick;
    if (_standaloneTempoChange case final change?
        when audioTime >= change.time) {
      return change.tick +
          (audioTime - change.time) * change.bpm * _ticksPerQuarter / 60;
    }
    final double elapsed = audioTime - _anchorAudioTime;
    if (_standaloneClock case final clock?) {
      return clock.tickAt(clock.secondsAt(_anchorTransportTick) + elapsed);
    }
    final pattern = _pattern;
    if (pattern != null && !_loop && _standaloneQuarterBpm == null) {
      final timing = RhythmicPerformance(pattern);
      return timing.tickAtSeconds(
        timing.secondsAt(pattern, _anchorTransportTick) + elapsed,
      );
    }
    if (pattern != null &&
        pattern.tempoRegions.isEmpty &&
        !RhythmicPerformance(pattern).hasFeel) {
      return _anchorTransportTick +
          elapsed *
              (_standaloneQuarterBpm ?? pattern.tempo) *
              _ticksPerQuarter /
              60;
    }
    var low = _anchorTransportTick;
    var high = low + math.max(1, elapsed * 300 * _ticksPerQuarter / 60);
    while (_timeAtTick(high) < audioTime) {
      high = low + (high - low) * 2;
    }
    for (var iteration = 0; iteration < 36; iteration++) {
      final double middle = (low + high) / 2;
      if (_timeAtTick(middle) < audioTime) {
        low = middle;
      } else {
        high = middle;
      }
    }
    return (low + high) / 2;
  }

  double _timeAtTick(double tick) {
    if (tick >= _anchorTransportTick) {
      return _anchorAudioTime +
          _secondsBetweenTicks(_anchorTransportTick, tick);
    }
    return _anchorAudioTime - _secondsBetweenTicks(tick, _anchorTransportTick);
  }

  double _secondsBetweenTicks(double start, double end) {
    final DrumPattern? pattern = _pattern;
    if (pattern == null || end <= start) return 0;
    if (_standaloneClock case final clock?) {
      return clock.secondsAt(end) - clock.secondsAt(start);
    }
    if (_standaloneQuarterBpm case final bpm?) {
      final change = _standaloneTempoChange;
      if (change == null || end <= change.tick) {
        return (end - start) * 60 / (bpm * _ticksPerQuarter);
      }
      final before = math.max(0.0, change.tick - start);
      return 60 /
          _ticksPerQuarter *
          (before / bpm + (end - start - before) / change.bpm);
    }
    final timing = RhythmicPerformance(pattern);
    if (!_loop && _pendingLoopActivationTick == null) {
      return timing.secondsAt(pattern, end) - timing.secondsAt(pattern, start);
    }
    var cursor = start;
    var seconds = 0.0;
    if (cursor < 0) {
      final double preRollEnd = math.min(end, 0);
      seconds += PatternAudio.secondsForPreRollTicks(
        pattern,
        preRollEnd - cursor,
      );
      cursor = preRollEnd;
      if (cursor >= end) return seconds;
    }
    while (cursor < end - 1e-7) {
      final _TempoLoopRegion? loop = _tempoLoopRegionAt(cursor);
      if (loop == null) {
        var next = end;
        if (_loop && _loopActivationTick > cursor) {
          next = math.min(next, _loopActivationTick);
        }
        final double? pendingAt = _pendingLoopActivationTick;
        if (pendingAt != null && pendingAt > cursor) {
          next = math.min(next, pendingAt);
        }
        seconds +=
            timing.secondsAt(pattern, next) - timing.secondsAt(pattern, cursor);
        cursor = next;
      } else {
        final double period = (loop.endTick - loop.startTick).toDouble();
        if (period <= 0) return seconds;
        final double phase = (cursor - loop.activationTick) % period;
        final double visible = loop.startTick + phase;
        final double untilWrap = period - phase;
        final double untilRegionEnd = loop.endTick - visible;
        double span = math.min(
          end - cursor,
          math.min(untilWrap, untilRegionEnd),
        );
        if (span <= 1e-7) span = math.min(end - cursor, 1e-5);
        seconds +=
            timing.secondsAt(pattern, visible + span) -
            timing.secondsAt(pattern, visible);
        cursor += span;
      }
    }
    return seconds;
  }

  _TempoLoopRegion? _tempoLoopRegionAt(double transportTick) {
    final double? pendingAt = _pendingLoopActivationTick;
    if (pendingAt != null && transportTick >= pendingAt) {
      final int? start = _pendingLoopStartTick;
      final int? end = _pendingLoopEndTick;
      if (start != null && end != null && end > start) {
        return _TempoLoopRegion(start, end, pendingAt);
      }
    }
    if (_loop &&
        transportTick >= _loopActivationTick &&
        _loopEndTick > _loopStartTick) {
      return _TempoLoopRegion(
        _loopStartTick,
        _loopEndTick,
        _loopActivationTick,
      );
    }
    return null;
  }

  void _finish() {
    _finishedNaturally = true;
    _playing = false;
    _scheduler?.cancel();
    _scheduler = null;
    _cancelFutureSounds(_context!.currentTime);
    onTick(_endTick.toDouble());
    onComplete();
  }

  static bool _isOpenHiHat(DrumNote note) =>
      note.instrumentId == 'open-hi-hat' ||
      ((note.instrumentId == 'hi-hat' ||
              note.instrumentId == 'closed-hi-hat' ||
              note.instrumentId == 'pedal-hi-hat') &&
          (note.articulation == NoteArticulation.open ||
              note.articulation == NoteArticulation.footSplash ||
              note.technique == DrumTechnique.halfOpen ||
              note.technique == DrumTechnique.open));

  static bool _closesHiHat(DrumNote note) =>
      const <String>{
        'hi-hat',
        'closed-hi-hat',
        'pedal-hi-hat',
      }.contains(note.instrumentId) &&
      note.articulation != NoteArticulation.open &&
      note.articulation != NoteArticulation.footSplash &&
      note.technique != DrumTechnique.halfOpen &&
      note.technique != DrumTechnique.open;

  static String _defaultSampleFor(DrumInstrument instrument) =>
      switch (instrument.family) {
        InstrumentFamily.bassDrum => 'kick',
        InstrumentFamily.snare => 'snare',
        InstrumentFamily.hiHat => 'closed-hi-hat',
        InstrumentFamily.tom => 'mid-tom',
        InstrumentFamily.cymbal => 'crash',
        InstrumentFamily.percussion => 'cowbell',
      };
}

typedef ValueChangedDouble = void Function(double value);
typedef VoidCallback = void Function();

final class _PlaybackEvent {
  const _PlaybackEvent({
    required this.tick,
    required this.sampleKey,
    this.defaultSampleKey,
    this.instrumentId = '',
    this.anchorTick,
    this.note,
    required this.gain,
    this.accented = false,
    this.chokeTick,
    this.metronome = false,
    this.pan = 0,
  });

  final double tick;
  final String sampleKey;
  final String? defaultSampleKey;
  final String instrumentId;
  final double? anchorTick;
  final ({String measureId, String noteId})? note;
  final double gain;
  final bool accented;
  final double? chokeTick;
  final bool metronome;
  final double pan;

  _PlaybackEvent copyWith({String? sampleKey}) => _PlaybackEvent(
    tick: tick,
    sampleKey: sampleKey ?? this.sampleKey,
    defaultSampleKey: defaultSampleKey,
    instrumentId: instrumentId,
    anchorTick: anchorTick,
    note: note,
    gain: gain,
    accented: accented,
    chokeTick: chokeTick,
    metronome: metronome,
    pan: pan,
  );
}

final class _TempoLoopRegion {
  const _TempoLoopRegion(this.startTick, this.endTick, this.activationTick);

  final int startTick;
  final int endTick;
  final double activationTick;
}

final class _ScheduledSound {
  const _ScheduledSound({
    required this.key,
    required this.source,
    required this.when,
    required this.endTime,
    required this.metronome,
    this.countIn = false,
  });

  final String key;
  final audio.AudioBufferSourceNode source;
  final double when;
  final double endTime;
  final bool metronome;
  final bool countIn;
}

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull {
    final iterator = this.iterator;
    return iterator.moveNext() ? iterator.current : null;
  }
}
