import '../../editor/domain/entities/pattern.dart';
import '../domain/drum_samples.dart';
import 'drum_sample_bank.dart';
import 'web_audio_engine.dart';

/// Joins background preparation and Play for the same immutable pattern.
final class PlaybackPreparation {
  PlaybackPreparation(this.engine);

  final WebAudioEngine engine;
  DrumPattern? _pattern;
  Future<void>? _pending;
  int _generation = 0;

  /// The caller has verified that only saved input preferences changed.
  void retainForInputChange(DrumPattern pattern) {
    if (_pattern != null && _pending != null) _pattern = pattern;
  }

  Future<void> prepare(DrumPattern pattern) {
    if (identical(_pattern, pattern) && _pending != null) return _pending!;
    _pattern = pattern;
    return _pending = _prepare(pattern, ++_generation);
  }

  Future<void> warmUp(DrumPattern pattern) async {
    try {
      await prepare(pattern);
    } catch (_) {
      // Play retries and can show an error if the assets are still unavailable.
    }
  }

  void cancel() {
    _generation++;
    _pattern = null;
    _pending = null;
  }

  Future<void> _prepare(DrumPattern pattern, int generation) async {
    try {
      final samples = await DrumSampleBank.load(
        keys: DrumSamples.keysForPattern(pattern),
      );
      if (generation != _generation) return;
      await engine.prepare(pattern, samples);
    } catch (_) {
      if (generation == _generation) cancel();
      rethrow;
    }
  }
}
