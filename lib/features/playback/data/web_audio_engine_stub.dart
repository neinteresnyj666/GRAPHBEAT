import 'dart:typed_data';

import '../../editor/domain/entities/instrument_mix.dart';
import '../../editor/domain/entities/instrument_sample.dart';
import '../../editor/domain/entities/pattern.dart';
import '../domain/metronome_program.dart';

/// Web Audio is unavailable in the Flutter VM used by widget tests.
final class WebAudioEngine {
  WebAudioEngine({
    required void Function(double) onTick,
    required void Function() onComplete,
  });

  static const String projectSampleKeyPrefix = 'project-sample:';
  double? get currentTransportTick => null;
  double? get currentVisualTick => null;
  ({double tick, double seconds})? get currentAudibleMetronomeFrame => null;
  ({double raw, double corrected})? audibleTicksForInput(
    double performanceTimeMs, {
    int compensationMs = 0,
  }) => null;
  Duration get remainingAudibleOutput => Duration.zero;
  bool hasSample(String sampleKey) => false;
  static Future<void> unlockFromUserGesture() async {}
  Future<void> activateFromUserGesture() async {}
  void prepareSamples(Map<String, Float32List> samples) {}
  Future<void> prepare(
    DrumPattern pattern,
    Map<String, Float32List> samples,
  ) async {}
  Future<void> audition(
    String sampleKey, {
    Map<String, Float32List>? samples,
    double gain = .5,
  }) async {}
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
    int countInBeatTicks = 960,
    int countInBeatsPerBar = 4,
    int countInTempo = 120,
    bool accentCountInBars = true,
  }) async => throw UnsupportedError('Web Audio requires a browser.');
  void stop() {}
  void dispose() {}
  void seekToTick(int tick) {}
  void setTempoMap(DrumPattern pattern) {}
  void setLoop(
    bool enabled, {
    int? loopStartTick,
    int? loopEndTick,
    Set<({String measureId, String noteId})>? loopNotes,
    bool restart = false,
  }) {}
  void setMetronome(bool enabled) {}
  void setClickOnly(bool enabled) {}
  void setMutedInstruments(Set<String> instrumentIds) {}
  void setInstrumentMix(Map<String, InstrumentMixSettings> settings) {}
  void setProjectAudioSettings({
    required Map<String, InstrumentMixSettings> mix,
    required Map<String, InstrumentSample> samples,
  }) {}
  void setMetronomeRate(int tickStep) {}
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
  }) {}
  bool changeStandaloneTempoNextBar(
    double bpm,
    int barTicks,
    void Function() onApplied,
  ) => false;
  void setMetronomeVolume(double volume) {}
}
