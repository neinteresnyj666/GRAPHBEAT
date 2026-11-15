import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../editor/domain/entities/musical_time.dart';
import '../../editor/domain/entities/time_signature.dart';
import '../../playback/data/drum_sample_bank.dart';
import '../../playback/domain/drum_samples.dart';
import '../../playback/data/web_audio_engine.dart';
import '../domain/rhythm_evaluator.dart';
import '../domain/rhythm_exercise.dart';
import '../domain/rhythm_exercise_generator.dart';
import 'web_midi_input_stub.dart'
    if (dart.library.js_interop) 'web_midi_input.dart';
import 'midi_calibration_store_stub.dart'
    if (dart.library.js_interop) 'midi_calibration_store_web.dart';

final rhythmDictationProvider =
    NotifierProvider<RhythmDictationController, RhythmDictationState>(
      RhythmDictationController.new,
    );

final class RhythmDictationState {
  const RhythmDictationState({
    this.settings = const RhythmDictationSettings(),
    this.phase = RhythmExercisePhase.ready,
    this.exercise,
    this.taps = const <RhythmTap>[],
    this.evaluation,
    this.currentTick = 0,
    this.exerciseNumber = 1,
    this.error,
    this.midiConnected = false,
    this.midiDeviceName,
    this.midiDeviceId,
    this.midiDevices = const <MidiInputDevice>[],
    this.midiNoteOnActivity = 0,
    this.midiInputCompensationMs = 0,
    this.midiCalibrationAppliedToLastTake = false,
  });

  final RhythmDictationSettings settings;
  final RhythmExercisePhase phase;
  final RhythmExercise? exercise;
  final List<RhythmTap> taps;
  final RhythmEvaluation? evaluation;
  final double currentTick;
  final int exerciseNumber;
  final String? error;
  final bool midiConnected;
  final String? midiDeviceName;
  final String? midiDeviceId;
  final List<MidiInputDevice> midiDevices;
  final int midiNoteOnActivity;
  final int midiInputCompensationMs;
  final bool midiCalibrationAppliedToLastTake;

  bool get isPlaying =>
      phase == RhythmExercisePhase.countIn ||
      phase == RhythmExercisePhase.listening ||
      phase == RhythmExercisePhase.responseCountIn ||
      phase == RhythmExercisePhase.answering;

  RhythmDictationState copyWith({
    RhythmDictationSettings? settings,
    RhythmExercisePhase? phase,
    RhythmExercise? exercise,
    List<RhythmTap>? taps,
    RhythmEvaluation? evaluation,
    double? currentTick,
    int? exerciseNumber,
    String? error,
    bool? midiConnected,
    String? midiDeviceName,
    String? midiDeviceId,
    List<MidiInputDevice>? midiDevices,
    int? midiNoteOnActivity,
    int? midiInputCompensationMs,
    bool? midiCalibrationAppliedToLastTake,
    bool clearExercise = false,
    bool clearEvaluation = false,
    bool clearError = false,
    bool clearMidiDevice = false,
  }) => RhythmDictationState(
    settings: settings ?? this.settings,
    phase: phase ?? this.phase,
    exercise: clearExercise ? null : exercise ?? this.exercise,
    taps: taps ?? this.taps,
    evaluation: clearEvaluation ? null : evaluation ?? this.evaluation,
    currentTick: currentTick ?? this.currentTick,
    exerciseNumber: exerciseNumber ?? this.exerciseNumber,
    error: clearError ? null : error ?? this.error,
    midiConnected: midiConnected ?? this.midiConnected,
    midiDeviceName: clearMidiDevice
        ? null
        : midiDeviceName ?? this.midiDeviceName,
    midiDeviceId: clearMidiDevice ? null : midiDeviceId ?? this.midiDeviceId,
    midiDevices: midiDevices ?? this.midiDevices,
    midiNoteOnActivity: midiNoteOnActivity ?? this.midiNoteOnActivity,
    midiInputCompensationMs:
        midiInputCompensationMs ?? this.midiInputCompensationMs,
    midiCalibrationAppliedToLastTake:
        midiCalibrationAppliedToLastTake ??
        this.midiCalibrationAppliedToLastTake,
  );
}

/// Captures input against Web Audio time immediately on key-down; painting and
/// Riverpod rebuilds never participate in the timing calculation.
final class RhythmDictationController extends Notifier<RhythmDictationState> {
  WebAudioEngine? _engine;
  final WebMidiInput _midiInput = WebMidiInput();
  final MidiCalibrationStore _midiCalibrationStore = MidiCalibrationStore();
  final Stopwatch _receiptClock = Stopwatch();
  var _generation = 0;

  @override
  RhythmDictationState build() {
    _receiptClock.start();
    _engine ??= WebAudioEngine(onTick: _onTick, onComplete: _onComplete);
    unawaited(_warmExerciseSounds());
    ref.onDispose(() {
      _generation++;
      _engine?.dispose();
      _midiInput.disconnect();
      _receiptClock.stop();
    });
    return RhythmDictationState(
      midiInputCompensationMs: _midiCalibrationStore.loadOffsetMilliseconds(),
    );
  }

  Future<void> _warmExerciseSounds() async {
    try {
      // The generator uses normal and accented snare hits.
      final samples = await DrumSampleBank.load(
        keys: {...DrumSamples.metronomeKeys, 'snare', 'snare-accent'},
      );
      if (ref.mounted) _engine!.prepareSamples(samples);
    } catch (_) {
      // Start exercise retries the required assets.
    }
  }

  void updateSettings(RhythmDictationSettings settings) {
    if (state.phase == RhythmExercisePhase.loading || state.isPlaying) return;
    state = state.copyWith(settings: settings, clearError: true);
  }

  void setTimeSignature(TimeSignature signature) =>
      updateSettings(state.settings.copyWith(timeSignature: signature));

  void setTempoRange(double min, double max) => updateSettings(
    state.settings.copyWith(minTempo: min.round(), maxTempo: max.round()),
  );

  void toggleDuration(RhythmDuration duration) {
    final Set<RhythmDuration> next = Set<RhythmDuration>.of(
      state.settings.durations,
    );
    if (next.contains(duration)) {
      if (next.length == 1) return;
      next.remove(duration);
    } else {
      next.add(duration);
    }
    updateSettings(state.settings.copyWith(durations: next));
  }

  void setRests(bool enabled) =>
      updateSettings(state.settings.copyWith(includeRests: enabled));

  void setDensity(double density) => updateSettings(
    state.settings.copyWith(density: density.clamp(0, 1).toDouble()),
  );

  void setAccentsAndSyncopation(bool enabled) =>
      updateSettings(state.settings.copyWith(accentsAndSyncopation: enabled));

  void setAdaptiveDifficulty(bool enabled) =>
      updateSettings(state.settings.copyWith(adaptiveDifficulty: enabled));

  void setBars(int count) =>
      updateSettings(state.settings.copyWith(bars: count.clamp(1, 4).toInt()));

  void setRepeats(int count) => updateSettings(
    state.settings.copyWith(repeats: count.clamp(1, 3).toInt()),
  );

  void setCountInBars(int count) => updateSettings(
    state.settings.copyWith(countInBars: count.clamp(0, 2).toInt()),
  );

  Future<void> startExercise({bool replay = false}) async {
    if (state.phase == RhythmExercisePhase.loading || state.isPlaying) return;
    final int generation = ++_generation;
    final RhythmExercise exercise = replay && state.exercise != null
        ? state.exercise!
        : RhythmExerciseGenerator.generate(state.settings);
    state = state.copyWith(
      phase: RhythmExercisePhase.loading,
      exercise: exercise,
      taps: const <RhythmTap>[],
      clearEvaluation: true,
      midiCalibrationAppliedToLastTake: false,
      clearError: true,
      currentTick: 0,
    );

    try {
      await _engine!.activateFromUserGesture();
      if (!ref.mounted || generation != _generation) return;
      final keys = DrumSamples.keysForPattern(exercise.pattern);
      final samples = await DrumSampleBank.load(
        keys: keys.where((key) => !_engine!.hasSample(key)).toSet(),
      );
      if (!ref.mounted || generation != _generation) return;
      _engine!.configureMetronome(
        pattern: exercise.pattern,
        tickStep: exercise.pattern.measures.first.timeSignature.pulseTicks,
        beatTicks: exercise.pattern.measures.first.timeSignature.pulseTicks,
        accentedBeats: const <int>[0],
        sampleKey: 'metronome',
        accentSampleKey: 'metronome-up',
        volume: .42,
      );
      await _engine!.prepare(exercise.pattern, samples);
      if (!ref.mounted || generation != _generation) return;
      _receiptClock.reset();
      _receiptClock.start();
      await _engine!.play(
        startTick: 0,
        endTick: exercise.endTick,
        loopStartTick: 0,
        loopEndTick: exercise.endTick,
        loop: false,
        metronome: true,
        clickOnly: false,
      );
      if (!ref.mounted || generation != _generation) {
        _engine?.stop();
        return;
      }
      state = state.copyWith(
        phase: exercise.phraseStartTick > 0
            ? RhythmExercisePhase.countIn
            : RhythmExercisePhase.listening,
      );
    } catch (error) {
      if (ref.mounted && generation == _generation) {
        state = state.copyWith(
          phase: RhythmExercisePhase.ready,
          error: 'Could not prepare the exercise: $error',
        );
      }
    }
  }

  /// Records a tap from the browser's original input-event timestamp.
  /// Returns false outside the answer window and never snaps the captured tick.
  bool recordSpaceTap({double? performanceTimeMs}) {
    return _recordTap(performanceTimeMs: performanceTimeMs);
  }

  void recordSpaceEvent(double performanceTimeMs) {
    recordSpaceTap(performanceTimeMs: performanceTimeMs);
  }

  bool recordMidiTap({double? performanceTimeMs}) {
    final double? eventTimeMs = performanceTimeMs;
    if (eventTimeMs == null) return _recordTap();
    final int compensationMs = state.midiInputCompensationMs;
    return _recordTap(
      performanceTimeMs: eventTimeMs - compensationMs,
      admissionPerformanceTimeMs: eventTimeMs,
    );
  }

  void _onMidiMessage({
    required bool noteOn,
    required double performanceTimeMs,
  }) {
    if (!noteOn) return;
    // Keep the uncorrected event time for answer-window admission. A positive
    // calibration can move a valid first-beat hit before responseStartTick;
    // its corrected time must still be scored, without admitting count-in hits.
    recordMidiTap(performanceTimeMs: performanceTimeMs);
    if (!ref.mounted) return;
    state = state.copyWith(midiNoteOnActivity: state.midiNoteOnActivity + 1);
  }

  bool _recordTap({
    double? performanceTimeMs,
    double? admissionPerformanceTimeMs,
  }) {
    final WebAudioEngine? engine = _engine;
    final double? audioTick = performanceTimeMs == null
        ? engine?.currentAudibleTransportTick
        : engine?.audibleTransportTickAtPerformanceTime(performanceTimeMs);
    final RhythmExercise? exercise = state.exercise;
    if (audioTick == null || exercise == null) return false;
    final double? admissionTick = admissionPerformanceTimeMs == null
        ? audioTick
        : engine?.audibleTransportTickAtPerformanceTime(
            admissionPerformanceTimeMs,
          );
    if (admissionTick == null || admissionTick >= exercise.endTick) {
      return false;
    }
    final double toleranceMilliseconds =
        (exercise.shortestDurationTicks *
                60000 /
                (exercise.tempo * MusicalTime.ppq) *
                .36)
            .clamp(35.0, 120.0);
    final double toleranceTicks =
        toleranceMilliseconds * exercise.tempo * MusicalTime.ppq / 60000;
    final int beatTicks =
        exercise.pattern.measures.first.timeSignature.pulseTicks;
    final double finalCountInClickTick =
        (exercise.responseStartTick - beatTicks).toDouble();

    double scoredTick = audioTick;
    final bool hitFinalCountInClick =
        (admissionTick - finalCountInClickTick).abs() <= toleranceTicks;
    if (hitFinalCountInClick) {
      // Treat the last get-ready click as the first answer beat. This gives
      // the player a valid pickup point while preserving microtiming relative
      // to that click, including MIDI input compensation.
      scoredTick += beatTicks;
    } else if (admissionTick < exercise.responseStartTick - toleranceTicks) {
      // Keep early hits within the evaluator timing window, while rejecting
      // taps from the earlier count-in beats.
      return false;
    }
    // The UI phase is updated on a 25 ms timer, so the audio clock is the
    // authority at the answer boundary. This accepts the first response press
    // without waiting for another painted frame.
    final RhythmTap tap = RhythmTap(
      tick: scoredTick,
      receivedAt: _receiptClock.elapsed,
    );
    // Timestamp is sampled above before notifying listeners or painting.
    state = state.copyWith(
      taps: List<RhythmTap>.unmodifiable(<RhythmTap>[...state.taps, tap]),
    );
    return true;
  }

  void adjustMidiInputCompensation(int deltaMilliseconds) {
    final int next = (state.midiInputCompensationMs + deltaMilliseconds)
        .clamp(-250, 250)
        .toInt();
    state = state.copyWith(midiInputCompensationMs: next);
    _midiCalibrationStore.saveOffsetMilliseconds(next);
  }

  /// Uses the median signed error from the last take to calibrate the next
  /// MIDI take. Positive late error advances future MIDI timestamps.
  int? calibrateMidiInputFromLastTake() {
    if (state.midiCalibrationAppliedToLastTake) return null;
    final List<RhythmMatch>? matches = state.evaluation?.matches;
    if (matches == null || matches.length < 4) return null;
    final List<double> errors =
        matches.map((RhythmMatch match) => match.errorMilliseconds).toList()
          ..sort();
    final int middle = errors.length ~/ 2;
    final double median = errors.length.isOdd
        ? errors[middle]
        : (errors[middle - 1] + errors[middle]) / 2;
    final int applied = median.round();
    final int next = (state.midiInputCompensationMs + applied)
        .clamp(-250, 250)
        .toInt();
    final int actualChange = next - state.midiInputCompensationMs;
    state = state.copyWith(
      midiInputCompensationMs: next,
      midiCalibrationAppliedToLastTake: true,
    );
    _midiCalibrationStore.saveOffsetMilliseconds(next);
    return actualChange;
  }

  Future<List<MidiInputDevice>> refreshMidiDevices() async {
    try {
      final List<MidiInputDevice> devices = await _midiInput.listInputs();
      if (ref.mounted) {
        state = state.copyWith(midiDevices: devices, clearError: true);
      }
      return devices;
    } catch (error) {
      if (ref.mounted) {
        state = state.copyWith(error: 'MIDI input unavailable: $error');
      }
      return const <MidiInputDevice>[];
    }
  }

  Future<void> connectMidi({String? deviceId}) async {
    if (state.midiConnected && deviceId == null) {
      await _midiInput.disconnect();
      state = state.copyWith(
        midiConnected: false,
        clearMidiDevice: true,
        clearError: true,
      );
      return;
    }
    try {
      if (state.midiConnected) {
        await _midiInput.disconnect();
        state = state.copyWith(midiConnected: false, clearMidiDevice: true);
      }
      final List<MidiInputDevice> devices = await _midiInput.listInputs();
      if (deviceId != null &&
          !devices.any((MidiInputDevice d) => d.id == deviceId)) {
        throw StateError('The selected MIDI input is no longer available.');
      }
      final String selectedId = deviceId ?? devices.firstOrNull?.id ?? '';
      final String device = await _midiInput.connect(
        _onMidiMessage,
        deviceId: selectedId.isEmpty ? null : selectedId,
      );
      if (!ref.mounted) return;
      state = state.copyWith(
        midiConnected: true,
        midiDeviceName: device,
        midiDeviceId: selectedId.isEmpty ? null : selectedId,
        midiDevices: devices,
        clearError: true,
      );
    } catch (error) {
      if (!ref.mounted) return;
      state = state.copyWith(error: 'MIDI input unavailable: $error');
    }
  }

  void stop() {
    _generation++;
    _engine?.stop();
    state = state.copyWith(
      phase: RhythmExercisePhase.ready,
      currentTick: 0,
      clearError: true,
    );
  }

  void nextExercise() {
    final int nextNumber = state.exerciseNumber >= 5
        ? 1
        : state.exerciseNumber + 1;
    state = state.copyWith(
      phase: RhythmExercisePhase.ready,
      exerciseNumber: nextNumber,
      clearExercise: true,
      clearEvaluation: true,
      midiCalibrationAppliedToLastTake: false,
      taps: const <RhythmTap>[],
      currentTick: 0,
      clearError: true,
    );
  }

  void _onTick(double tick) {
    if (!ref.mounted) return;
    final RhythmExercise? exercise = state.exercise;
    if (exercise == null) return;
    final RhythmExercisePhase nextPhase = tick < exercise.phraseStartTick
        ? RhythmExercisePhase.countIn
        : tick < exercise.responseCountInStartTick
        ? RhythmExercisePhase.listening
        : tick < exercise.responseStartTick
        ? RhythmExercisePhase.responseCountIn
        : RhythmExercisePhase.answering;
    if (state.currentTick == tick && state.phase == nextPhase) return;
    state = state.copyWith(currentTick: tick, phase: nextPhase);
  }

  void _onComplete() {
    if (!ref.mounted) return;
    final RhythmExercise? exercise = state.exercise;
    if (exercise == null) return;
    final RhythmEvaluation evaluation = RhythmEvaluator.evaluate(
      expectedTicks: exercise.responseOnsets,
      taps: state.taps,
      tempo: exercise.tempo,
      shortestDurationTicks: exercise.shortestDurationTicks,
    );
    final RhythmDictationSettings settings = adaptRhythmDifficulty(
      state.settings,
      evaluation.scorePercent,
    );
    state = state.copyWith(
      phase: RhythmExercisePhase.result,
      settings: settings,
      evaluation: evaluation,
      currentTick: exercise.endTick.toDouble(),
    );
  }
}
