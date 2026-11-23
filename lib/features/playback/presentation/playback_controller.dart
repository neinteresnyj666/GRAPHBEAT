import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../editor/domain/entities/instrument.dart';
import '../../editor/domain/entities/note.dart';
import '../../editor/domain/entities/instrument_mix.dart';
import '../../editor/domain/entities/instrument_sample.dart';
import '../../editor/domain/entities/pattern.dart';
import '../../editor/presentation/controllers/editor_controller.dart';
import '../../editor/presentation/controllers/editor_state.dart';
import '../data/drum_sample_bank.dart';
import '../data/web_audio_engine.dart';
import '../data/playback_preparation.dart';
import '../domain/drum_samples.dart';
import '../domain/pattern_audio.dart';

final playbackProvider = NotifierProvider<PlaybackController, PlaybackState>(
  PlaybackController.new,
);

/// Count-in preferences are studio-wide, shared by all open projects.
final playbackCountInProvider =
    NotifierProvider<PlaybackCountInController, PlaybackCountInSettings>(
      PlaybackCountInController.new,
    );

class PlaybackCountInSettings {
  const PlaybackCountInSettings({
    this.enabled = false,
    this.bars = 1,
    this.accentFirstBeat = true,
  });

  final bool enabled;
  final int bars;
  final bool accentFirstBeat;
}

class PlaybackCountInController extends Notifier<PlaybackCountInSettings> {
  @override
  PlaybackCountInSettings build() => const PlaybackCountInSettings();

  void toggleEnabled() => state = PlaybackCountInSettings(
    enabled: !state.enabled,
    bars: state.bars,
    accentFirstBeat: state.accentFirstBeat,
  );

  void setBars(int bars) => state = PlaybackCountInSettings(
    enabled: state.enabled,
    bars: bars.clamp(1, 4),
    accentFirstBeat: state.accentFirstBeat,
  );

  void toggleAccentFirstBeat() => state = PlaybackCountInSettings(
    enabled: state.enabled,
    bars: state.bars,
    accentFirstBeat: !state.accentFirstBeat,
  );
}

final playbackPreferencesProvider = Provider<PlaybackPreferences>(
  (ref) => PlaybackPreferences(),
);

/// Transport switches are studio-wide; the audio clock and playhead remain
/// local to the active project tab.
class PlaybackPreferences extends ChangeNotifier {
  bool click = false;
  bool loop = true;
  bool sectionLoop = false;
  bool clickOnly = false;
  MetronomeRate metronomeRate = MetronomeRate.quarter;

  void update({
    bool? click,
    bool? loop,
    bool? sectionLoop,
    bool? clickOnly,
    MetronomeRate? metronomeRate,
  }) {
    final bool changed =
        (click != null && this.click != click) ||
        (loop != null && this.loop != loop) ||
        (sectionLoop != null && this.sectionLoop != sectionLoop) ||
        (clickOnly != null && this.clickOnly != clickOnly) ||
        (metronomeRate != null && this.metronomeRate != metronomeRate);
    if (!changed) return;
    if (click != null) this.click = click;
    if (loop != null) this.loop = loop;
    if (sectionLoop != null) this.sectionLoop = sectionLoop;
    if (clickOnly != null) this.clickOnly = clickOnly;
    if (metronomeRate != null) this.metronomeRate = metronomeRate;
    notifyListeners();
  }
}

enum MetronomeRate {
  quarter(tickStep: 960, label: 'Quarter notes (1/4)'),
  eighth(tickStep: 480, label: 'Eighth notes (1/8)'),
  sixteenth(tickStep: 240, label: 'Sixteenth notes (1/16)');

  const MetronomeRate({required this.tickStep, required this.label});

  final int tickStep;
  final String label;
}

/// Transport state and playhead shared with the browser audio engine.
class PlaybackState {
  const PlaybackState({
    this.playing = false,
    this.busy = false,
    this.click = false,
    this.loop = true,
    this.sectionLoop = false,
    this.clickOnly = false,
    this.metronomeRate = MetronomeRate.quarter,
    this.tick = 0,
    this.error,
  });

  final bool playing, busy, click, loop, sectionLoop, clickOnly;
  final MetronomeRate metronomeRate;
  final double tick;
  final String? error;
}

/// Browser playback schedules each original drum sample directly in Web Audio.
class PlaybackController extends Notifier<PlaybackState> {
  WebAudioEngine? _engine;
  Timer? _prepareTimer;
  var _generation = 0;
  late PlaybackPreparation _preparation;
  (int, int)? _activeMeasureScope;
  Duration? _visualFrame;
  double? _visualTick;

  /// Called by visible playheads from their frame tickers. Multiple Sheet
  /// systems share one audio-clock read and tempo calculation per frame.
  double visualTickForFrame() {
    final frame = SchedulerBinding.instance.currentFrameTimeStamp;
    if (_visualFrame != frame) {
      _visualFrame = frame;
      _visualTick = _engine?.currentVisualTick ?? state.tick;
    }
    return _visualTick ?? state.tick;
  }

  void _syncSharedPreferences() {
    if (!ref.mounted) return;
    final PlaybackPreferences preferences = ref.read(
      playbackPreferencesProvider,
    );
    final PlaybackState current = state;
    if (current.click != preferences.click) {
      _engine?.setMetronome(preferences.click);
    }
    if (current.clickOnly != preferences.clickOnly) {
      _engine?.setClickOnly(preferences.clickOnly);
    }
    if (current.metronomeRate != preferences.metronomeRate) {
      _engine?.setMetronomeRate(preferences.metronomeRate.tickStep);
    }
    if (current.loop != preferences.loop ||
        current.sectionLoop != preferences.sectionLoop) {
      final editor = ref.read(editorControllerProvider);
      final bounds = _loopBounds(editor, useSelection: preferences.loop);
      _engine?.setLoop(
        preferences.loop,
        loopStartTick: bounds.$1,
        loopEndTick: bounds.$2,
        loopNotes: preferences.loop ? _loopNotes(editor) : null,
        restart: preferences.loop && editor.loopRange != null,
      );
    }
    state = PlaybackState(
      playing: current.playing,
      busy: current.busy,
      click: preferences.click,
      loop: preferences.loop,
      sectionLoop: preferences.sectionLoop,
      clickOnly: preferences.clickOnly,
      metronomeRate: preferences.metronomeRate,
      tick: current.tick,
      error: current.error,
    );
  }

  @override
  PlaybackState build() {
    final PlaybackPreferences preferences = ref.read(
      playbackPreferencesProvider,
    );
    _engine ??= WebAudioEngine(
      onTick: (tick) {
        if (!ref.mounted || !state.playing) return;
        state = PlaybackState(
          playing: true,
          click: state.click,
          loop: state.loop,
          sectionLoop: state.sectionLoop,
          clickOnly: state.clickOnly,
          metronomeRate: state.metronomeRate,
          tick: tick,
          error: state.error,
        );
      },
      onComplete: () {
        if (!ref.mounted) return;
        _activeMeasureScope = null;
        state = PlaybackState(
          click: state.click,
          loop: state.loop,
          sectionLoop: state.sectionLoop,
          clickOnly: state.clickOnly,
          metronomeRate: state.metronomeRate,
        );
      },
    );

    _preparation = PlaybackPreparation(_engine!);
    preferences.addListener(_syncSharedPreferences);

    ref.listen(editorControllerProvider, (previous, next) {
      final patternChanged = !identical(previous?.pattern, next.pattern);
      // The saved input grid is an editor preference, not new audio content.
      final gridOnlyChange =
          previous != null &&
          patternChanged &&
          previous.pattern.grid != next.pattern.grid &&
          previous.pattern.name == next.pattern.name &&
          _sameMeasures(previous.pattern, next.pattern) &&
          _sameTempoSettings(previous.pattern, next.pattern) &&
          _sameStrings(
            previous.pattern.effectiveKitInstrumentIds,
            next.pattern.effectiveKitInstrumentIds,
          ) &&
          _sameMix(
            previous.pattern.instrumentMix,
            next.pattern.instrumentMix,
          ) &&
          _sameSamples(
            previous.pattern.instrumentSamples,
            next.pattern.instrumentSamples,
          ) &&
          listEquals(previous.pattern.variations, next.pattern.variations) &&
          previous.pattern.activeVariationId == next.pattern.activeVariationId;
      if (gridOnlyChange) {
        _preparation.retainForInputChange(next.playbackPattern);
        return;
      }
      final tempoOnlyChange =
          previous != null &&
          patternChanged &&
          previous.pattern.grid == next.pattern.grid &&
          !_sameTempoSettings(previous.pattern, next.pattern) &&
          _sameMeasures(previous.pattern, next.pattern);
      final audioSettingsOnlyChange =
          previous != null &&
          patternChanged &&
          previous.pattern.name == next.pattern.name &&
          previous.pattern.grid == next.pattern.grid &&
          _sameTempoSettings(previous.pattern, next.pattern) &&
          _sameMeasures(previous.pattern, next.pattern) &&
          _sameStrings(
            previous.pattern.effectiveKitInstrumentIds,
            next.pattern.effectiveKitInstrumentIds,
          ) &&
          (_sameMix(
                    previous.pattern.instrumentMix,
                    next.pattern.instrumentMix,
                  ) ==
                  false ||
              !_sameSamples(
                previous.pattern.instrumentSamples,
                next.pattern.instrumentSamples,
              ));
      if (previous != null && previous.playbackFilter != next.playbackFilter) {
        unawaited(stop());
        _schedulePrepare(next.playbackPattern);
        return;
      }
      final loopRangeChanged = !_sameRange(previous?.loopRange, next.loopRange);
      final loopNotesChanged = !setEquals(
        previous?.selectedNotes,
        next.selectedNotes,
      );

      final selectionCommitted =
          next.loopRange != null &&
          (!identical(previous?.selectionRange, next.selectionRange) ||
              loopNotesChanged ||
              previous?.loopRange == null);
      if (!patternChanged &&
          (selectionCommitted || (state.loop && loopRangeChanged))) {
        final bounds = _loopBounds(next);
        if (!state.loop) {
          // Selection-created loops are global transport state too, so keep
          // every project tab in sync when selection enables looping.
          ref.read(playbackPreferencesProvider).update(loop: true);
        } else if (state.playing) {
          _engine?.setLoop(
            true,
            loopStartTick: bounds.$1,
            loopEndTick: bounds.$2,
            loopNotes: _loopNotes(next),
            restart: next.loopRange != null,
          );
        }
      }

      if (patternChanged && audioSettingsOnlyChange && state.playing) {
        _engine?.setProjectAudioSettings(
          mix: next.pattern.instrumentMix,
          samples: next.pattern.instrumentSamples,
        );
      } else if (patternChanged && tempoOnlyChange && state.playing) {
        _engine?.setTempoMap(next.playbackPattern);
      } else if (patternChanged) {
        unawaited(stop());
      }

      if (!state.playing && patternChanged) {
        _schedulePrepare(next.playbackPattern);
      }
    });

    final editor = ref.read(editorControllerProvider);
    _schedulePrepare(editor.playbackPattern);
    ref.onDispose(() {
      preferences.removeListener(_syncSharedPreferences);
      _generation++;
      _preparation.cancel();
      _prepareTimer?.cancel();
      _engine?.dispose();
    });
    return PlaybackState(
      click: preferences.click,
      loop: preferences.loop,
      sectionLoop: preferences.sectionLoop,
      clickOnly: preferences.clickOnly,
      metronomeRate: preferences.metronomeRate,
    );
  }

  Future<void> toggle({String? measureScopeId}) async {
    if (state.playing || state.busy) {
      await stop();
      return;
    }

    final token = ++_generation;
    final editor = ref.read(editorControllerProvider);
    final pattern = editor.playbackPattern;
    final startMeasureId = measureScopeId ?? editor.selectedMeasureId;
    final startIndex = pattern
        .indexOfMeasure(startMeasureId)
        .clamp(0, pattern.measureCount - 1);
    final measureStartTick = pattern.measures
        .take(startIndex)
        .fold<int>(0, (total, measure) => total + measure.lengthTicks);
    final int scopedMeasureEnd =
        measureStartTick + pattern.measures[startIndex].lengthTicks;
    _activeMeasureScope = state.sectionLoop
        ? _sectionBounds(pattern, startMeasureId)
        : measureScopeId == null
        ? null
        : (measureStartTick, scopedMeasureEnd);
    state = PlaybackState(
      busy: true,
      click: state.click,
      loop: state.loop,
      sectionLoop: state.sectionLoop,
      clickOnly: state.clickOnly,
      metronomeRate: state.metronomeRate,
    );
    try {
      await _engine!.activateFromUserGesture();
      if (!ref.mounted || token != _generation) return;
      _prepareTimer?.cancel();
      await _preparation.prepare(pattern);
      if (!ref.mounted || token != _generation) return;

      var startTick = measureStartTick;
      final latest = ref.read(editorControllerProvider);
      var loopStartTick = 0;
      var loopEndTick = pattern.totalTicks;
      final activeLoopRange = state.loop ? latest.loopRange : null;
      if (activeLoopRange != null || _activeMeasureScope != null) {
        final bounds = _loopBounds(latest, useSelection: state.loop);
        loopStartTick = bounds.$1;
        loopEndTick = bounds.$2;
        startTick = loopStartTick;
        if (activeLoopRange == null && _activeMeasureScope != null) {
          final int? cursor = latest.insertionCursorTick;
          if (cursor != null &&
              cursor >= loopStartTick &&
              cursor < loopEndTick) {
            startTick = cursor;
          }
        }
      } else if (latest.insertionCursorTick != null) {
        // An explicit ruler or score caret starts playback at its chosen tick.
        startTick = latest.insertionCursorTick!
            .clamp(0, math.max(0, pattern.totalTicks - 1))
            .toInt();
      } else if (state.loop) {
        // With no explicit range or caret, loop the whole pattern from its start.
        startTick = loopStartTick;
      } else if (latest.selectionOrigin != SelectionOrigin.objects &&
          latest.selectionOrigin != SelectionOrigin.scoreObjects &&
          latest.selection != null) {
        final selected = latest.selection!;
        final measure = pattern.measureById(selected.measureId);
        final note = measure?.noteById(selected.noteId);
        if (measure != null && note != null) {
          final measureIndex = pattern
              .indexOfMeasure(measure.id)
              .clamp(0, pattern.measureCount - 1);
          startTick =
              pattern.measures
                  .take(measureIndex)
                  .fold<int>(0, (total, item) => total + item.lengthTicks) +
              note.tick;
        }
      }

      final PlaybackCountInSettings countIn = ref.read(playbackCountInProvider);
      var countInMeasure = pattern.measures[startIndex];
      var measureOffset = 0;
      for (final measure in pattern.measures) {
        final int measureEnd = measureOffset + measure.lengthTicks;
        if (startTick < measureEnd) {
          countInMeasure = measure;
          break;
        }
        measureOffset = measureEnd;
      }
      final int countInPulses = countInMeasure.timeSignature.pulseCount;

      await _engine!.play(
        startTick: startTick,
        endTick: pattern.totalTicks,
        playbackEndTick: _activeMeasureScope?.$2,
        loopStartTick: loopStartTick,
        loopEndTick: loopEndTick,
        loopNotes: state.loop ? _loopNotes(latest) : null,
        loop: state.loop,
        metronome: state.click,
        clickOnly: state.clickOnly,
        countInBeatCount: countIn.enabled ? countIn.bars * countInPulses : 0,
        countInBeatTicks: countInMeasure.timeSignature.pulseTicks,
        countInBeatsPerBar: countInPulses,
        countInTempo: pattern.tempoAtTick(startTick),
        accentCountInBars: countIn.accentFirstBeat,
      );
      if (!ref.mounted || token != _generation) {
        _engine?.stop();
        return;
      }
      state = PlaybackState(
        playing: true,
        click: state.click,
        loop: state.loop,
        sectionLoop: state.sectionLoop,
        clickOnly: state.clickOnly,
        metronomeRate: state.metronomeRate,
        tick: startTick.toDouble(),
      );
    } catch (error) {
      if (ref.mounted && token == _generation) {
        state = PlaybackState(
          click: state.click,
          loop: state.loop,
          sectionLoop: state.sectionLoop,
          clickOnly: state.clickOnly,
          metronomeRate: state.metronomeRate,
          error: 'Audio could not start: $error',
        );
      }
    }
  }

  Future<void> stop() async {
    _generation++;
    if (!state.playing && !state.busy) return;
    final click = state.click;
    final loop = state.loop;
    final sectionLoop = state.sectionLoop;
    final clickOnly = state.clickOnly;
    final metronomeRate = state.metronomeRate;
    state = PlaybackState(
      click: click,
      loop: loop,
      sectionLoop: sectionLoop,
      clickOnly: clickOnly,
      metronomeRate: metronomeRate,
    );
    _engine?.stop();
    _activeMeasureScope = null;
  }

  /// Plays the instrument's sample once for audition while writing or
  /// dragging notes. Failures stay silent: writing a hit must never depend on
  /// audio availability.
  Future<void> previewInstrument(
    DrumInstrument instrument, {
    NoteArticulation articulation = NoteArticulation.normal,
    int velocity = 96,
  }) async {
    final engine = _engine;
    if (engine == null) return;
    final DrumNote note = DrumNote(
      id: 'preview',
      instrumentId: instrument.id,
      tick: 0,
      durationTicks: 120,
      articulation: articulation,
      velocity: velocity.clamp(1, 127),
    );
    final DrumPattern currentPattern = ref
        .read(editorControllerProvider)
        .pattern;
    final bool hasProjectSample = currentPattern.instrumentSamples.containsKey(
      instrument.id,
    );
    final String key = hasProjectSample
        ? '${WebAudioEngine.projectSampleKeyPrefix}${instrument.id}'
        : DrumSamples.keyFor(note);
    final double gain = (velocity / 127 * .5).clamp(.15, .6).toDouble();
    try {
      if (engine.hasSample(key)) {
        await engine.audition(key, gain: gain);
        return;
      }
      await engine.activateFromUserGesture();
      final samples = <String, Float32List>{};
      if (!ref.mounted) return;
      final projectSample = currentPattern.instrumentSamples[instrument.id];
      if (projectSample != null) {
        samples[key] = DrumSamples.decode(
          projectSample.wavBytes,
          PatternAudio.sampleRate,
        );
      } else {
        samples.addAll(await DrumSampleBank.load(keys: {key}));
      }
      if (!ref.mounted) return;
      await engine.audition(key, samples: samples, gain: gain);
    } catch (_) {
      // A missing or blocked sample is not an editing error.
    }
  }

  Future<void> toggleClick() async {
    ref.read(playbackPreferencesProvider).update(click: !state.click);
  }

  void setClickOnly(bool enabled) {
    ref
        .read(playbackPreferencesProvider)
        .update(click: enabled || state.click, clickOnly: enabled);
  }

  void setMetronomeRate(MetronomeRate rate) {
    ref.read(playbackPreferencesProvider).update(metronomeRate: rate);
  }

  Future<void> toggleLoop({String? measureScopeId}) async {
    final PlaybackPreferences preferences = ref.read(
      playbackPreferencesProvider,
    );
    if (preferences.sectionLoop) {
      _setActiveScope(measureScopeId, section: false);
      preferences.update(loop: true, sectionLoop: false);
      return;
    }
    preferences.update(loop: !preferences.loop);
  }

  void toggleSectionLoop({String? measureScopeId}) {
    final PlaybackPreferences preferences = ref.read(
      playbackPreferencesProvider,
    );
    final bool enable = !preferences.sectionLoop;
    _setActiveScope(measureScopeId, section: enable);
    preferences.update(loop: enable, sectionLoop: enable);
  }

  void _setActiveScope(String? measureId, {required bool section}) {
    final EditorState editor = ref.read(editorControllerProvider);
    final String id = measureId ?? editor.selectedMeasureId;
    _activeMeasureScope = section
        ? _sectionBounds(editor.pattern, id)
        : measureId == null
        ? null
        : _measureBounds(editor.pattern, id);
  }

  (int, int) _measureBounds(DrumPattern pattern, String measureId) {
    final int index = pattern.indexOfMeasure(measureId);
    if (index < 0) return (0, pattern.totalTicks);
    final int start = pattern.measures
        .take(index)
        .fold<int>(0, (int total, measure) => total + measure.lengthTicks);
    return (start, start + pattern.measures[index].lengthTicks);
  }

  (int, int) _sectionBounds(DrumPattern pattern, String measureId) {
    final int measureIndex = pattern.indexOfMeasure(measureId);
    if (measureIndex < 0) return (0, pattern.totalTicks);
    final MeasureSection section = pattern.sections.firstWhere(
      (MeasureSection value) =>
          measureIndex >= value.startIndex && measureIndex < value.endIndex,
      orElse: () => pattern.sections.first,
    );
    final int start = pattern.measures
        .take(section.startIndex)
        .fold<int>(0, (int total, measure) => total + measure.lengthTicks);
    final int end = pattern.measures
        .take(section.endIndex)
        .fold<int>(0, (int total, measure) => total + measure.lengthTicks);
    return (start, end);
  }

  void _schedulePrepare(DrumPattern pattern) {
    _prepareTimer?.cancel();
    _preparation.cancel();
    _prepareTimer = Timer(const Duration(milliseconds: 120), () {
      unawaited(_preparation.warmUp(pattern));
    });
  }

  bool _sameMeasures(DrumPattern a, DrumPattern b) {
    if (a.measures.length != b.measures.length) return false;
    for (var i = 0; i < a.measures.length; i++) {
      if (!identical(a.measures[i], b.measures[i])) return false;
    }
    return true;
  }

  bool _sameTempoSettings(DrumPattern a, DrumPattern b) {
    if (a.tempo != b.tempo || a.tempoRegions.length != b.tempoRegions.length) {
      return false;
    }
    for (var index = 0; index < a.tempoRegions.length; index++) {
      if (a.tempoRegions[index] != b.tempoRegions[index]) return false;
    }
    return true;
  }

  bool _sameStrings(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var index = 0; index < a.length; index++) {
      if (a[index] != b[index]) return false;
    }
    return true;
  }

  bool _sameMix(
    Map<String, InstrumentMixSettings> a,
    Map<String, InstrumentMixSettings> b,
  ) {
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      if (b[entry.key] != entry.value) return false;
    }
    return true;
  }

  bool _sameSamples(
    Map<String, InstrumentSample> a,
    Map<String, InstrumentSample> b,
  ) {
    if (a.length != b.length) return false;
    for (final MapEntry<String, InstrumentSample> entry in a.entries) {
      if (b[entry.key] != entry.value) return false;
    }
    return true;
  }

  (int, int) _loopBounds(EditorState editor, {bool useSelection = true}) {
    final totalTicks = editor.pattern.totalTicks;
    final range = useSelection ? editor.loopRange : null;
    if (range == null || totalTicks <= 0) {
      return _activeMeasureScope ?? (0, totalTicks);
    }

    final start = math.min(range.startTick, range.endTick).floor();
    final end = math.max(range.startTick, range.endTick).ceil();
    final loopStart = start.clamp(0, totalTicks - 1);
    return (loopStart, end.clamp(loopStart + 1, totalTicks));
  }

  Set<({String measureId, String noteId})>? _loopNotes(EditorState editor) {
    if (editor.loopRange == null ||
        (editor.selectedNotes.isEmpty &&
            editor.selectionOrigin != SelectionOrigin.scoreTime)) {
      return null;
    }
    return {
      for (final note in editor.selectedNotes)
        (measureId: note.measureId, noteId: note.noteId),
    };
  }

  bool _sameRange(TimelineRangeSelection? a, TimelineRangeSelection? b) =>
      identical(a, b) ||
      (a != null &&
          b != null &&
          a.startTick == b.startTick &&
          a.endTick == b.endTick);
}
