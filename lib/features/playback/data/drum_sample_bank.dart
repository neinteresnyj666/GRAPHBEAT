import 'dart:typed_data';

import 'package:flutter/services.dart';

import '../domain/drum_samples.dart';
import '../domain/pattern_audio.dart';

abstract final class DrumSampleBank {
  static final _pendingByPath = <String, Future<Float32List>>{};
  static Future<Map<String, Float32List>>? _fullBank;
  static final _files = {
    for (final MapEntry(:key, :value) in DrumSamples.files.entries)
      key: 'assets/audio/drums/$value',
    'metronome-up': 'assets/audio/metronome/metronome_up.wav',
    'metronome': 'assets/audio/metronome/metronome.wav',
  };

  static Future<Map<String, Float32List>> load({Set<String>? keys}) {
    if (keys != null) return _loadKeys(keys);
    return _fullBank ??= _loadKeys(_files.keys).catchError((Object error) {
      _fullBank = null;
      throw error;
    });
  }

  static Future<Map<String, Float32List>> _loadKeys(
    Iterable<String> keys,
  ) async {
    final entries = await Future.wait([
      for (final key in keys)
        if (_files[key] case final String path) _entry(key, path),
    ]);
    return Map.unmodifiable(Map.fromEntries(entries));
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
