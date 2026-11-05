import 'dart:typed_data';

import 'package:flutter/services.dart';

import '../domain/drum_samples.dart';
import '../domain/pattern_audio.dart';

abstract final class DrumSampleBank {
  static Future<Map<String, Float32List>>? _pending;

  static Future<Map<String, Float32List>> load() => _pending ??= _load();

  static Future<Map<String, Float32List>> _load() async {
    try {
      final entries = await Future.wait(<Future<MapEntry<String, Float32List>>>[
        ...DrumSamples.files.entries.map((entry) async {
          final data = await rootBundle.load(
            'assets/audio/drums/${entry.value}',
          );
          return MapEntry(
            entry.key,
            DrumSamples.decode(
              data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
              PatternAudio.sampleRate,
            ),
          );
        }),
        _loadSample('metronome-up', 'metronome_up.wav'),
        _loadSample('metronome', 'metronome.wav'),
      ]);
      return Map.unmodifiable(Map.fromEntries(entries));
    } catch (_) {
      _pending = null;
      rethrow;
    }
  }

  static Future<MapEntry<String, Float32List>> _loadSample(
    String key,
    String filename,
  ) async {
    final data = await rootBundle.load('assets/audio/metronome/$filename');
    return MapEntry(
      key,
      DrumSamples.decode(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        PatternAudio.sampleRate,
      ),
    );
  }
}
