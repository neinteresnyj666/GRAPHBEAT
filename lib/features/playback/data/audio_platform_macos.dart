import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

final _clock = Stopwatch()..start();
final _enabled =
    Platform.isMacOS && !Platform.environment.containsKey('FLUTTER_TEST');
const _channel = MethodChannel('ostinato/audio');
const playbackLeadSeconds = .060;

AudioContext createContext() => AudioContext();
double performanceNow() => _clock.elapsedMicroseconds / 1000;
double visualTime(AudioContext context) =>
    math.max(0, context.currentTime - context.outputLatency);

void ensurePlaybackSupported() {
  if (!_enabled) throw UnsupportedError('Audio output is unavailable.');
}

Future<void> resume(AudioContext context) => context.resume();
bool isRunning(AudioContext context) => context._running;

void writeBuffer(AudioBuffer buffer, Float32List pcm) {
  buffer.context.enqueue({
    'op': 'load',
    'id': buffer.id,
    'pcm': pcm,
    'rate': buffer.sampleRate,
  });
}

void releaseBuffer(AudioBuffer buffer) =>
    buffer.context.enqueue({'op': 'discard', 'id': buffer.id});

void startSource(AudioBufferSourceNode source, double when, {double? stopAt}) {
  source.start(when, stopAt: stopAt);
}

final class AudioContext {
  final destination = _Node();
  final _commands = <Map<String, Object?>>[];
  final _sources = <int, AudioBufferSourceNode>{};
  Future<void>? _starting;
  bool _flushPending = false;
  bool _running = false;
  int _nextId = 0;
  double _hostOffset = 0;
  double _outputLatency = 0;

  double get currentTime => performanceNow() / 1000;
  double get baseLatency => 0;
  double get outputLatency => _outputLatency;

  ({double performanceTime, double contextTime}) getOutputTimestamp() => (
    performanceTime: performanceNow(),
    contextTime: math.max(0, currentTime - outputLatency),
  );

  Future<void> resume() async {
    if (!_enabled || _running) return;
    await (_starting ??= _start());
  }

  Future<void> _start() async {
    try {
      await _channel.invokeMethod<void>('start');
      final before = currentTime;
      final clock = await _channel.invokeMapMethod<String, double>('clock');
      if (clock == null) throw StateError('macOS audio clock is unavailable.');
      _hostOffset = clock['hostTime']! - (before + currentTime) / 2;
      _outputLatency = clock['latency']!;
      _running = true;
    } finally {
      _starting = null;
    }
  }

  AudioBuffer createBuffer(int channels, int length, int sampleRate) =>
      AudioBuffer(this, ++_nextId, length, sampleRate);
  GainNode createGain() => GainNode(this);
  StereoPannerNode createStereoPanner() => StereoPannerNode(this);
  AudioBufferSourceNode createBufferSource() =>
      AudioBufferSourceNode(this, ++_nextId);

  void enqueue(Map<String, Object?> command) {
    if (!_enabled) return;
    _commands.add(command);
    if (_flushPending) return;
    _flushPending = true;
    scheduleMicrotask(_flush);
  }

  Future<void> _flush() async {
    _flushPending = false;
    final commands = List.of(_commands);
    _commands.clear();
    try {
      await _channel.invokeMethod<void>('commands', commands);
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'Ostinato macOS audio',
        ),
      );
    }
  }

  void _pruneSources() {
    final now = currentTime;
    _sources.removeWhere((_, source) => source._end <= now);
  }

  void _gainChanged(_Node node) {
    if (!_enabled) return;
    _pruneSources();
    final now = currentTime;
    for (final source in _sources.values) {
      if (!source._routesThrough(node)) continue;
      enqueue({
        'op': 'gain',
        'id': source.id,
        'gain': source._gainAt(math.max(now, source._when)),
      });
    }
  }
}

final class AudioBuffer {
  const AudioBuffer(this.context, this.id, this.length, this.sampleRate);

  final AudioContext context;
  final int id;
  final int length;
  final int sampleRate;
  double get duration => length / sampleRate;
}

class _Node {
  _Node? _output;

  void connect(_Node destination) => _output = destination;
  void disconnect() => _output = null;
}

final class GainNode extends _Node {
  GainNode(AudioContext context) : gain = AudioParameter(context, 1) {
    gain._node = this;
  }

  final AudioParameter gain;

  @override
  void disconnect() {
    gain.value = 0;
    super.disconnect();
  }
}

final class StereoPannerNode extends _Node {
  StereoPannerNode(AudioContext context) : pan = AudioParameter(context, 0) {
    pan._node = this;
  }

  final AudioParameter pan;
}

final class AudioParameter {
  AudioParameter(this._context, this._value);

  final AudioContext _context;
  late final _Node _node;
  double _value;
  final _future = <({double time, double value})>[];

  set value(double value) => setValueAtTime(value, _context.currentTime);

  void setValueAtTime(double value, double when) {
    final now = _context.currentTime;
    _value = _at(now);
    _future.removeWhere((entry) => entry.time <= now || entry.time == when);
    if (when <= now) {
      _value = value;
    } else {
      _future.add((time: when, value: value));
      _future.sort((a, b) => a.time.compareTo(b.time));
    }
    _context._gainChanged(_node);
  }

  double _at(double time) {
    var value = _value;
    for (final entry in _future) {
      if (entry.time > time) break;
      value = entry.value;
    }
    return value;
  }
}

final class AudioBufferSourceNode extends _Node {
  AudioBufferSourceNode(this._context, this.id);

  final AudioContext _context;
  final int id;
  AudioBuffer? buffer;
  double _when = 0;
  double _end = 0;

  Iterable<_Node> get _route sync* {
    for (var node = _output; node != null; node = node._output) {
      yield node;
    }
  }

  bool _routesThrough(_Node target) => _route.any((node) => node == target);

  double _gainAt(double time) => _route.whereType<GainNode>().fold(
    1.0,
    (gain, node) => gain * node.gain._at(time),
  );

  void start(double when, {double? stopAt}) {
    final sample = buffer;
    if (!_enabled || sample == null) return;
    _context._pruneSources();
    _when = when;
    _end = math.min(when + sample.duration, stopAt ?? double.infinity);
    for (final node in _route.whereType<GainNode>()) {
      for (final change in node.gain._future) {
        if (change.time > when && change.value == 0) {
          _end = math.min(_end, change.time);
          break;
        }
      }
    }
    _context._sources[id] = this;
    final panner = _route.whereType<StereoPannerNode>().firstOrNull;
    _context.enqueue({
      'op': 'schedule',
      'id': id,
      'sample': sample.id,
      'when': when + _context._hostOffset,
      'duration': _end - when,
      'gain': _gainAt(when),
      'pan': panner?.pan._at(when) ?? 0,
    });
  }

  void stop() {
    if (_context._sources.remove(id) != null) {
      _context.enqueue({'op': 'stop', 'id': id});
    }
  }
}
