import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../editor/domain/entities/pattern.dart';
import '../../editor/presentation/controllers/editor_controller.dart';
import '../../editor/presentation/controllers/editor_state.dart';
import '../data/drum_sample_bank.dart';
import '../data/web_audio_engine.dart';

final playbackProvider = NotifierProvider<PlaybackController, PlaybackState>(
  PlaybackController.new,
);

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
    this.clickOnly = false,
    this.metronomeRate = MetronomeRate.quarter,
    this.tick = 0,
    this.error,
  });

  final bool playing, busy, click, loop, clickOnly;
  final MetronomeRate metronomeRate;
  final double tick;
  final String? error;
}

/// Browser playback schedules each original drum sample directly in Web Audio.
class PlaybackController extends Notifier<PlaybackState> {
  WebAudioEngine? _engine;
  Timer? _prepareTimer;
  var _generation = 0;
  var _prepareGeneration = 0;
  DrumPattern? _preparedPattern;
  String? _preparedStartMeasureId;

  @override
  PlaybackState build() {
    _engine ??= WebAudioEngine(
      onTick: (tick) {
        if (!ref.mounted || !state.playing) return;
        state = PlaybackState(
          playing: true,
          click: state.click,
          loop: state.loop,
          clickOnly: state.clickOnly,
          metronomeRate: state.metronomeRate,
          tick: tick,
          error: state.error,
        );
      },
      onComplete: () {
        if (!ref.mounted) return;
        state = PlaybackState(
          click: state.click,
          loop: state.loop,
          clickOnly: state.clickOnly,
          metronomeRate: state.metronomeRate,
        );
      },
    );

    ref.listen(editorControllerProvider, (previous, next) {
      final patternChanged = !identical(previous?.pattern, next.pattern);
      final startMeasureChanged =
          previous?.selectedMeasureId != next.selectedMeasureId;
      final tempoOnlyChange =
          previous != null &&
          patternChanged &&
          previous.pattern.tempo != next.pattern.tempo &&
          previous.pattern.grid == next.pattern.grid &&
          _sameMeasures(previous.pattern, next.pattern);
      final loopRangeChanged = !_sameRange(previous?.loopRange, next.loopRange);

      if (state.playing && state.loop && !patternChanged && loopRangeChanged) {
        final bounds = _loopBounds(next);
        _engine?.setLoop(
          true,
          loopStartTick: bounds.$1,
          loopEndTick: bounds.$2,
        );
      }

      if (patternChanged && tempoOnlyChange && state.playing) {
        _engine?.setTempo(next.pattern.tempo);
      } else if (patternChanged) {
        unawaited(stop());
      }

      if (!state.playing && (patternChanged || startMeasureChanged)) {
        _schedulePrepare(next.pattern, next.selectedMeasureId);
      }
    });

    final editor = ref.read(editorControllerProvider);
    _schedulePrepare(editor.pattern, editor.selectedMeasureId);
    ref.onDispose(() {
      _generation++;
      _prepareGeneration++;
      _prepareTimer?.cancel();
      _engine?.dispose();
    });
    return const PlaybackState();
  }

  Future<void> toggle() async {
    if (state.playing || state.busy) {
      await stop();
      return;
    }

    final token = ++_generation;
    final editor = ref.read(editorControllerProvider);
    final pattern = editor.pattern;
    final startMeasureId = editor.selectedMeasureId;
    final startIndex = pattern
        .indexOfMeasure(startMeasureId)
        .clamp(0, pattern.measureCount - 1);
    final measureStartTick = pattern.measures
        .take(startIndex)
        .fold<int>(0, (total, measure) => total + measure.lengthTicks);
    var startTick = measureStartTick;
    var loopStartTick = 0;
    var loopEndTick = pattern.totalTicks;
    final activeLoopRange = state.loop ? editor.loopRange : null;
    if (activeLoopRange != null) {
      final bounds = _loopBounds(editor);
      loopStartTick = bounds.$1;
      loopEndTick = bounds.$2;
      startTick = loopStartTick;
    }
    if (editor.insertionCursorTick != null) {
      // The ruler insertion caret is the explicit transport start position,
      // even when a loop range is active. The loop bounds still govern repeats.
      startTick = editor.insertionCursorTick!
          .clamp(0, math.max(0, pattern.totalTicks - 1))
          .toInt();
    } else if (activeLoopRange == null &&
        editor.selectionOrigin != SelectionOrigin.objects &&
        editor.selection != null) {
      final selected = editor.selection!;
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

    state = PlaybackState(
      busy: true,
      click: state.click,
      loop: state.loop,
      clickOnly: state.clickOnly,
      metronomeRate: state.metronomeRate,
    );
    try {
      if (!identical(_preparedPattern, pattern) ||
          _preparedStartMeasureId != startMeasureId) {
        _prepareTimer?.cancel();
        final prepareToken = ++_prepareGeneration;
        await _prepare(pattern, startMeasureId, prepareToken);
      }
      if (!ref.mounted || token != _generation) return;
      if (!identical(_preparedPattern, pattern) ||
          _preparedStartMeasureId != startMeasureId) {
        throw StateError(state.error ?? 'Audio could not be prepared.');
      }

      await _engine!.play(
        startTick: startTick,
        endTick: pattern.totalTicks,
        loopStartTick: loopStartTick,
        loopEndTick: loopEndTick,
        tempo: pattern.tempo,
        loop: state.loop,
        metronome: state.click,
        clickOnly: state.clickOnly,
      );
      if (!ref.mounted || token != _generation) {
        _engine?.stop();
        return;
      }
      state = PlaybackState(
        playing: true,
        click: state.click,
        loop: state.loop,
        clickOnly: state.clickOnly,
        metronomeRate: state.metronomeRate,
        tick: startTick.toDouble(),
      );
    } catch (error) {
      if (ref.mounted && token == _generation) {
        state = PlaybackState(
          click: state.click,
          loop: state.loop,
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
    final clickOnly = state.clickOnly;
    final metronomeRate = state.metronomeRate;
    state = PlaybackState(
      click: click,
      loop: loop,
      clickOnly: clickOnly,
      metronomeRate: metronomeRate,
    );
    _engine?.stop();
  }

  Future<void> toggleClick() async {
    final current = state;
    final enabled = !current.click;
    _engine?.setMetronome(enabled);
    state = PlaybackState(
      playing: current.playing,
      busy: current.busy,
      click: enabled,
      loop: current.loop,
      clickOnly: current.clickOnly,
      metronomeRate: current.metronomeRate,
      tick: current.tick,
      error: current.error,
    );
  }

  void setClickOnly(bool enabled) {
    final current = state;
    final bool clickEnabled = enabled || current.click;
    _engine?.setClickOnly(enabled);
    if (clickEnabled != current.click) _engine?.setMetronome(clickEnabled);
    state = PlaybackState(
      playing: current.playing,
      busy: current.busy,
      click: clickEnabled,
      loop: current.loop,
      clickOnly: enabled,
      metronomeRate: current.metronomeRate,
      tick: current.tick,
      error: current.error,
    );
  }

  void setMetronomeRate(MetronomeRate rate) {
    if (rate == state.metronomeRate) return;
    _engine?.setMetronomeRate(rate.tickStep);
    state = PlaybackState(
      playing: state.playing,
      busy: state.busy,
      click: state.click,
      loop: state.loop,
      clickOnly: state.clickOnly,
      metronomeRate: rate,
      tick: state.tick,
      error: state.error,
    );
  }

  Future<void> toggleLoop() async {
    final current = state;
    final enabled = !current.loop;
    final editor = ref.read(editorControllerProvider);
    final bounds = _loopBounds(editor);
    _engine?.setLoop(enabled, loopStartTick: bounds.$1, loopEndTick: bounds.$2);
    state = PlaybackState(
      playing: current.playing,
      busy: current.busy,
      click: current.click,
      loop: enabled,
      clickOnly: current.clickOnly,
      metronomeRate: current.metronomeRate,
      tick: current.tick,
      error: current.error,
    );
  }

  void _schedulePrepare(DrumPattern pattern, String startMeasureId) {
    _prepareTimer?.cancel();
    final token = ++_prepareGeneration;
    _preparedPattern = null;
    _prepareTimer = Timer(const Duration(milliseconds: 700), () {
      unawaited(_prepare(pattern, startMeasureId, token));
    });
  }

  Future<void> _prepare(
    DrumPattern pattern,
    String startMeasureId,
    int token,
  ) async {
    try {
      final samples = await DrumSampleBank.load();
      if (!ref.mounted || token != _prepareGeneration) return;
      await _engine!.prepare(pattern, samples);
      if (!ref.mounted || token != _prepareGeneration) return;
      _preparedPattern = pattern;
      _preparedStartMeasureId = startMeasureId;
    } catch (error) {
      if (ref.mounted && token == _prepareGeneration) {
        state = PlaybackState(
          click: state.click,
          loop: state.loop,
          clickOnly: state.clickOnly,
          metronomeRate: state.metronomeRate,
          error: 'Audio could not be prepared: $error',
        );
      }
    }
  }

  bool _sameMeasures(DrumPattern a, DrumPattern b) {
    if (a.measures.length != b.measures.length) return false;
    for (var i = 0; i < a.measures.length; i++) {
      if (!identical(a.measures[i], b.measures[i])) return false;
    }
    return true;
  }

  (int, int) _loopBounds(EditorState editor) {
    final totalTicks = editor.pattern.totalTicks;
    final range = editor.loopRange;
    if (range == null || totalTicks <= 0) return (0, totalTicks);

    final start = math.min(range.startTick, range.endTick).round();
    final end = math.max(range.startTick, range.endTick).round();
    final loopStart = start.clamp(0, totalTicks - 1).toInt();
    // Score lasso bounds are the selected note onsets themselves. Include the
    // final onset with a one-tick exclusive boundary; ruler ranges select grid
    // cells and therefore extend by one full cell.
    final int endPadding = editor.selectionOrigin == SelectionOrigin.score
        ? 1
        : editor.grid.tickStep;
    final loopEnd = (end + endPadding).clamp(loopStart + 1, totalTicks).toInt();
    return (loopStart, loopEnd);
  }

  bool _sameRange(TimelineRangeSelection? a, TimelineRangeSelection? b) =>
      identical(a, b) ||
      (a != null &&
          b != null &&
          a.startTick == b.startTick &&
          a.endTick == b.endTick);
}
