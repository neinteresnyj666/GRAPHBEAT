import 'dart:math' as math;

/// One observation of the relationship between browser input and audio output.
final class AudioOutputClock {
  AudioOutputClock({
    required double nowMs,
    required double renderTime,
    required double reportedLatency,
    double? outputPerformanceMs,
    double? outputAudioTime,
  }) : _performanceMs = nowMs,
       _audioTime = math.max(
         0,
         renderTime -
             (reportedLatency.isFinite ? reportedLatency.clamp(0, .5) : 0),
       ) {
    if (outputPerformanceMs == null || outputAudioTime == null) return;
    final age = nowMs - outputPerformanceMs;
    // Browsers may return (0,0) before output starts, or leave the last
    // observation unchanged after a device stops reporting timestamps.
    if (!outputPerformanceMs.isFinite ||
        outputPerformanceMs <= 0 ||
        age < -5 ||
        age > 500 ||
        !outputAudioTime.isFinite ||
        outputAudioTime < 0 ||
        outputAudioTime > renderTime + .02) {
      return;
    }
    _performanceMs = outputPerformanceMs;
    _audioTime = outputAudioTime;
  }

  double _performanceMs;
  double _audioTime;

  double audioTimeAt(double eventTimeMs) =>
      math.max(0, _audioTime + (eventTimeMs - _performanceMs) / 1000);
}
