import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart';

import '../domain/drum_samples.dart';
import '../domain/pattern_audio.dart';

abstract final class DrumSampleBank {
  static final _pendingByPath = <String, Future<Float32List>>{};
  static final _files = {
    for (final MapEntry(:key, :value) in DrumSamples.files.entries)
      key: 'assets/audio/drums/$value',
    'metronome-up': 'assets/audio/metronome/metronome_up.wav',
    'metronome': 'assets/audio/metronome/metronome.wav',
  };

  static Future<Map<String, Float32List>> load({
    required Set<String> keys,
  }) async {
    final entries = await Future.wait([
      for (final key in keys)
        if (_files[key] case final String path)
          _entry(key, path)
        else if (_trainingClicks.containsKey(key))
          Future.value(MapEntry(key, _trainingClicks[key]!)),
    ]);
    return Map.unmodifiable(Map.fromEntries(entries));
  }

  static final _trainingClicks = {
    'woodblock': _click(1220, 1940, .011),
    'low-click': _click(580, 830, .019),
  };

  static Float32List _click(double fundamental, double overtone, double decay) {
    final rate = PatternAudio.sampleRate;
    final result = Float32List((rate * .085).round());
    for (var i = 0; i < result.length; i++) {
      final t = i / rate;
      final attack = math.min(1.0, t / .0008);
      final carrier =
          math.sin(2 * math.pi * fundamental * t) +
          .32 * math.sin(2 * math.pi * overtone * t);
      result[i] = .55 * attack * math.exp(-t / decay) * carrier;
    }
    return result;
  }

  static Future<MapEntry<String, Float32List>> _entry(
    String key,
    String path,
  ) async =>
      MapEntry(key, await _pendingByPath.putIfAbsent(path, () => _load(path)));

  static Future<Float32List> _load(String path) async {
    try {
      final data = await rootBundle.load(path);
      return DrumSamples.decode(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        PatternAudio.sampleRate,
      );
    } catch (_) {
      _pendingByPath.remove(path);
      rethrow;
    }
  }
}
