import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import '../../editor/domain/entities/instrument.dart';
import '../../editor/domain/entities/note.dart';
import '../../editor/domain/entities/pattern.dart';
import '../domain/drum_samples.dart';
import '../domain/pattern_audio.dart';

/// Browser playback that schedules original drum samples directly on Web Audio.
/// Tempo changes affect only future event times; each sample keeps its pitch.
final class WebAudioEngine {
  WebAudioEngine({required this.onTick, required this.onComplete});

  final ValueChangedDouble onTick;
  final VoidCallback onComplete;

  static const int _lookAheadMilliseconds = 120;
  static const int _schedulerMilliseconds = 25;
  static const int _ticksPerQuarter = 960;

  web.AudioContext? _context;
  web.GainNode? _masterGain;
  web.GainNode? _metronomeGain;
  final Map<String, web.AudioBuffer> _buffers = <String, web.AudioBuffer>{};
  final List<_ScheduledSound> _scheduled = <_ScheduledSound>[];
  final Set<String> _scheduledKeys = <String>{};
  List<_PlaybackEvent> _events = <_PlaybackEvent>[];
  Timer? _scheduler;
  bool _playing = false;
  bool _loop = true;
  bool _metronomeEnabled = false;
  int _tempo = 120;
  int _startTick = 0;
  int _endTick = 0;
  int _regionTicks = 0;
  double _stopAtTransportTick = double.infinity;
  double _anchorTransportTick = 0;
  double _anchorAudioTime = 0;

  Future<void> prepare(
    DrumPattern pattern,
    Map<String, Float32List> samples,
  ) async {
    _ensureAudioGraph();
    for (final entry in samples.entries) {
      if (_buffers.containsKey(entry.key)) continue;
      final pcm = entry.value;
      final buffer = _context!.createBuffer(
        1,
        pcm.length,
        PatternAudio.sampleRate,
      );
      buffer.copyToChannel(pcm.toJS, 0);
      _buffers[entry.key] = buffer;
    }

    final events = <_PlaybackEvent>[];
    final closeHatTicks = <int>[];
    var offset = 0;
    for (final measure in pattern.measures) {
      for (final note in measure.notes) {
        if (_closesHiHat(note)) closeHatTicks.add(offset + note.tick);
      }
      offset += measure.lengthTicks;
    }
    closeHatTicks.sort();

    offset = 0;
    for (final measure in pattern.measures) {
      for (final note in measure.notes) {
        final tick = offset + note.tick;
        final sampleKey = DrumSamples.keyFor(note);
        final instrument = DrumKit.requireById(note.instrumentId);
        final chokeTick = _isOpenHiHat(note)
            ? closeHatTicks.where((closeTick) => closeTick > tick).firstOrNull
            : null;
        if (_buffers.containsKey(sampleKey)) {
          events.add(
            _PlaybackEvent(
              tick: tick,
              sampleKey: sampleKey,
              gain: note.velocity / 127 * .38,
              chokeTick: chokeTick,
            ),
          );
        } else {
          // A missing recording is uncommon, but retain the intended hit by
          // selecting the instrument's standard sample when available.
          final fallback = _defaultSampleFor(instrument);
          if (_buffers.containsKey(fallback)) {
            events.add(
              _PlaybackEvent(
                tick: tick,
                sampleKey: fallback,
                gain: note.velocity / 127 * .38,
                chokeTick: chokeTick,
              ),
            );
          }
        }
      }
      var pulse = 0;
      for (
        var tick = 0;
        tick < measure.lengthTicks;
        tick += measure.timeSignature.pulseTicks
      ) {
        events.add(
          _PlaybackEvent(
            tick: offset + tick,
            sampleKey: pulse == 0 ? 'metronome-up' : 'metronome',
            gain: 1,
            metronome: true,
          ),
        );
        pulse++;
      }
      offset += measure.lengthTicks;
    }
    events.sort((a, b) => a.tick.compareTo(b.tick));
    _events = events;
  }

  Future<void> play({
    required int startTick,
    required int endTick,
    required int tempo,
    required bool loop,
    required bool metronome,
  }) async {
    _ensureAudioGraph();
    await _context!.resume().toDart;
    stop();
    _startTick = startTick;
    _endTick = endTick;
    // Looping always spans the complete pattern. The selected measure only
    // changes the first pass's start position.
    _regionTicks = math.max(1, endTick);
    _tempo = tempo;
    _loop = loop;
    _stopAtTransportTick = loop ? double.infinity : endTick.toDouble();
    _metronomeEnabled = metronome;
    final now = _context!.currentTime;
    _anchorTransportTick = startTick.toDouble();
    _anchorAudioTime = now + .04;
    _setMetronomeGain(metronome ? .5 : 0, now);
    _playing = true;
    _scheduler = Timer.periodic(
      const Duration(milliseconds: _schedulerMilliseconds),
      (_) => _pump(),
    );
    _pump();
  }

  void stop() {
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
  }

  void dispose() {
    stop();
    final context = _context;
    if (context != null) unawaited(context.close().toDart);
  }

  void setTempo(int tempo) {
    _tempo = tempo;
    if (!_playing || _context == null) return;
    final now = _context!.currentTime;
    final currentTick = _transportTickAt(now);
    _cancelFutureSounds(now);
    _anchorTransportTick = currentTick;
    _anchorAudioTime = now;
    _pump();
  }

  void setLoop(bool enabled) {
    if (_loop == enabled) return;
    if (!_playing || _regionTicks <= 0) {
      _loop = enabled;
      _stopAtTransportTick = enabled ? double.infinity : _endTick.toDouble();
      return;
    }
    final now = _context?.currentTime ?? 0;
    final currentTick = _transportTickAt(now);
    _loop = enabled;
    _stopAtTransportTick = enabled
        ? double.infinity
        : ((currentTick / _regionTicks).floor() + 1) *
                  _regionTicks.toDouble();
    if (_context == null) return;
    _cancelFutureSounds(now);
    _pump();
  }

  void setMetronome(bool enabled) {
    _metronomeEnabled = enabled;
    final now = _context?.currentTime ?? 0;
    _setMetronomeGain(enabled ? .5 : 0, now);
    if (!enabled) {
      _cancelFutureSounds(now, metronomeOnly: true);
    } else if (_playing) {
      _pump();
    }
  }

  void _ensureAudioGraph() {
    if (_context != null) return;
    final context = web.AudioContext();
    final master = context.createGain();
    final metronome = context.createGain();
    master.gain.value = 1;
    metronome.gain.value = 0;
    metronome.connect(master);
    master.connect(context.destination);
    _context = context;
    _masterGain = master;
    _metronomeGain = metronome;
  }

  void _setMetronomeGain(double value, double when) {
    final gain = _metronomeGain?.gain;
    if (gain == null) return;
    gain.setValueAtTime(value, when);
  }

  void _pump() {
    if (!_playing || _context == null) return;
    final now = _context!.currentTime;
    final transportTick = _transportTickAt(now);
    final visibleTick = _loop ? transportTick % _regionTicks : transportTick;
    onTick(visibleTick);

    if (!_loop && transportTick >= _stopAtTransportTick) {
      _finish();
      return;
    }

    _scheduled.removeWhere((sound) {
      if (sound.endTime > now) return false;
      _scheduledKeys.remove(sound.key);
      return true;
    });

    final horizon = now + _lookAheadMilliseconds / 1000;
    for (var index = 0; index < _events.length; index++) {
      final event = _events[index];
      if ((!_loop && event.tick < _startTick) ||
          (event.metronome && !_metronomeEnabled)) {
        continue;
      }
      final int firstIteration = _loop && event.tick < _startTick ? 1 : 0;
      var iteration = math.max(
        firstIteration,
        ((transportTick - event.tick) / _regionTicks).floor(),
      );
      var occurrenceTick = event.tick.toDouble();
      occurrenceTick += iteration * _regionTicks;
      while (_timeAtTick(occurrenceTick) < now) {
        iteration++;
        occurrenceTick += _regionTicks;
      }
      while (_timeAtTick(occurrenceTick) <= horizon &&
          (_loop || occurrenceTick <= _stopAtTransportTick)) {
        _schedule(index, event, occurrenceTick, now);
        iteration++;
        occurrenceTick += _regionTicks;
      }
    }
  }

  void _schedule(
    int index,
    _PlaybackEvent event,
    double occurrenceTick,
    double now,
  ) {
    final key = '$index:${occurrenceTick.round()}';
    if (!_scheduledKeys.add(key)) return;
    final buffer = _buffers[event.sampleKey];
    final master = event.metronome ? _metronomeGain : _masterGain;
    if (buffer == null || master == null) {
      _scheduledKeys.remove(key);
      return;
    }
    final source = _context!.createBufferSource();
    source.buffer = buffer;
    if (event.metronome) {
      source.connect(master);
    } else {
      final gain = _context!.createGain();
      gain.gain.value = event.gain;
      source.connect(gain);
      gain.connect(master);
    }
    final when = math.max(now + .003, _timeAtTick(occurrenceTick));
    source.start(when);
    if (event.chokeTick != null) {
      final chokeOccurrence = occurrenceTick + event.chokeTick! - event.tick;
      final chokeTime = _timeAtTick(chokeOccurrence);
      if (chokeTime > when) source.stop(chokeTime);
    }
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
      if (sound.when <= now + .003 || (metronomeOnly && !sound.metronome)) {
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
    final elapsed = math.max(0, audioTime - _anchorAudioTime);
    return _anchorTransportTick + elapsed * _tempo * _ticksPerQuarter / 60;
  }

  double _timeAtTick(double tick) =>
      _anchorAudioTime +
      (tick - _anchorTransportTick) * 60 / (_tempo * _ticksPerQuarter);

  void _finish() {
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
          note.articulation == NoteArticulation.open);

  static bool _closesHiHat(DrumNote note) =>
      const <String>{
        'hi-hat',
        'closed-hi-hat',
        'pedal-hi-hat',
      }.contains(note.instrumentId) &&
      note.articulation != NoteArticulation.open;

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
    required this.gain,
    this.chokeTick,
    this.metronome = false,
  });

  final int tick;
  final String sampleKey;
  final double gain;
  final int? chokeTick;
  final bool metronome;
}

final class _ScheduledSound {
  const _ScheduledSound({
    required this.key,
    required this.source,
    required this.when,
    required this.endTime,
    required this.metronome,
  });

  final String key;
  final web.AudioBufferSourceNode source;
  final double when;
  final double endTime;
  final bool metronome;
}

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull {
    final iterator = this.iterator;
    return iterator.moveNext() ? iterator.current : null;
  }
}
