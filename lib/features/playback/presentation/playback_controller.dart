import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../editor/domain/entities/instrument.dart';
import '../../editor/domain/entities/musical_position.dart';
import '../../editor/domain/entities/note.dart';
import '../../editor/domain/entities/instrument_mix.dart';
import '../../editor/domain/entities/instrument_sample.dart';
import '../../editor/domain/entities/pattern.dart';
import '../../editor/domain/services/staff_rhythm.dart';
import '../../editor/presentation/controllers/editor_controller.dart';
import '../../editor/presentation/controllers/editor_state.dart';
import '../data/drum_sample_bank.dart';
import '../data/web_audio_engine.dart';
import '../domain/drum_samples.dart';
import '../domain/pattern_audio.dart';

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
  (int, int)? _activeMeasureScope;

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
        _activeMeasureScope = null;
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
      final loopRangeChanged = !_sameRange(previous?.loopRange, next.loopRange);
      final voicingChanged = previous?.voicing != next.voicing;

      if (state.playing &&
          !patternChanged &&
          (loopRangeChanged || (voicingChanged && state.loop))) {
        final bool applyLoop =
            state.loop || (loopRangeChanged && next.loopRange != null);
        if (applyLoop) {
          final bounds = _activeMeasureScope ?? _loopBounds(next);
          _engine?.setLoop(
            true,
            loopStartTick: bounds.$1,
            loopEndTick: bounds.$2,
            loopEventCutoffTick: _activeMeasureScope == null
                ? _loopEventCutoffTick(next)
                : null,
          );
          if (!state.loop) {
            final current = state;
            state = PlaybackState(
              playing: current.playing,
              busy: current.busy,
              click: current.click,
              loop: true,
              clickOnly: current.clickOnly,
              metronomeRate: current.metronomeRate,
              tick: current.tick,
              error: current.error,
            );
          }
        }
      }

      if (patternChanged && audioSettingsOnlyChange && state.playing) {
        _engine?.setProjectAudioSettings(
          mix: next.pattern.instrumentMix,
          samples: next.pattern.instrumentSamples,
        );
      } else if (patternChanged && tempoOnlyChange && state.playing) {
        _engine?.setTempoMap(next.pattern);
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

  Future<void> toggle({String? measureScopeId}) async {
    if (state.playing || state.busy) {
      await stop();
      return;
    }

    final token = ++_generation;
    final editor = ref.read(editorControllerProvider);
    final pattern = editor.pattern;
    final startMeasureId = measureScopeId ?? editor.selectedMeasureId;
    final startIndex = pattern
        .indexOfMeasure(startMeasureId)
        .clamp(0, pattern.measureCount - 1);
    final measureStartTick = pattern.measures
        .take(startIndex)
        .fold<int>(0, (total, measure) => total + measure.lengthTicks);
    final int scopedMeasureEnd =
        measureStartTick + pattern.measures[startIndex].lengthTicks;
    _activeMeasureScope = measureScopeId == null
        ? null
        : (measureStartTick, scopedMeasureEnd);
    var startTick = measureStartTick;
    var endTick = measureScopeId == null
        ? pattern.totalTicks
        : scopedMeasureEnd;
    var loopStartTick = 0;
    var loopEndTick = pattern.totalTicks;
    final activeLoopRange = state.loop ? editor.loopRange : null;
    if (_activeMeasureScope != null) {
      loopStartTick = measureStartTick;
      loopEndTick = scopedMeasureEnd;
    } else if (activeLoopRange != null) {
      final bounds = _loopBounds(editor);
      loopStartTick = bounds.$1;
      loopEndTick = bounds.$2;
    }
    if (_activeMeasureScope != null) {
      startTick = measureStartTick;
    } else if (state.loop && activeLoopRange != null) {
      // A loop range explicitly selected while paused always starts at its
      // beginning, even when an insertion cursor is elsewhere.
      startTick = loopStartTick;
    } else if (editor.insertionCursorTick != null) {
      // An explicit ruler or score caret starts playback at its chosen tick.
      startTick = editor.insertionCursorTick!
          .clamp(0, math.max(0, pattern.totalTicks - 1))
          .toInt();
    } else if (state.loop) {
      // With no explicit range or caret, loop the whole pattern from its start.
      startTick = loopStartTick;
    } else if (editor.selectionOrigin != SelectionOrigin.objects &&
        editor.selectionOrigin != SelectionOrigin.scoreObjects &&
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
      await _engine!.activateFromUserGesture();
      if (!ref.mounted || token != _generation) return;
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
        endTick: endTick,
        loopStartTick: loopStartTick,
        loopEndTick: loopEndTick,
        loopEventCutoffTick: state.loop && _activeMeasureScope == null
            ? _loopEventCutoffTick(editor)
            : null,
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
    final bounds = _activeMeasureScope ?? _loopBounds(editor);
    _engine?.setLoop(
      enabled,
      loopStartTick: bounds.$1,
      loopEndTick: bounds.$2,
      loopEventCutoffTick: enabled && _activeMeasureScope == null
          ? _loopEventCutoffTick(editor)
          : null,
    );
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
      final samples = await DrumSampleBank.load(
        keys: DrumSamples.keysForPattern(pattern),
      );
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

  (int, int) _loopBounds(EditorState editor) {
    final totalTicks = editor.pattern.totalTicks;
    final range = editor.loopRange;
    if (range == null || totalTicks <= 0) return (0, totalTicks);

    final start = math.min(range.startTick, range.endTick).floor();
    final end = math.max(range.startTick, range.endTick).ceil();
    final loopStart = start.clamp(0, totalTicks - 1).toInt();
    // A staff selection's loopRange is already exclusive at the selected
    // notes' engraved end. A ruler selection instead identifies grid-cell
    // onsets, so include the full final cell. In either case, never end before
    // a selected note's engraved duration: the ruler grid can be finer than
    // the last note (for example, a 1/8 note on a 1/16 grid).
    final int endPadding = editor.selectionOrigin == SelectionOrigin.score
        ? 0
        : editor.grid.tickStep;
    var lastSelectedNoteEnd = 0.0;
    if (editor.selectionOrigin == SelectionOrigin.grid ||
        editor.selectionOrigin == SelectionOrigin.score) {
      final Set<NoteSelection> selectedNotes = <NoteSelection>{
        ...editor.selectedNotes,
        if (editor.selection != null) editor.selection!,
      };
      final DrumPattern rhythmPattern =
          editor.selectionOrigin == SelectionOrigin.score
          ? editor.scorePattern
          : editor.pattern;
      var measureStart = 0;
      for (final measure in rhythmPattern.measures) {
        final Map<String, MusicalPosition> engravedEnds =
            StaffRhythm.engravedNoteEndPositions(
              measure,
              editor.voicing,
              editor.grid,
            );
        for (final note in measure.notes) {
          if (!selectedNotes.contains(
            NoteSelection(measureId: measure.id, noteId: note.id),
          )) {
            continue;
          }
          final MusicalPosition? noteEnd = engravedEnds[note.id];
          if (noteEnd == null) continue;
          lastSelectedNoteEnd = math.max(
            lastSelectedNoteEnd,
            measureStart + noteEnd.approximateTicks,
          );
        }
        measureStart += measure.lengthTicks;
      }
    }
    final double exclusiveEnd =
        editor.selectionOrigin == SelectionOrigin.score &&
            lastSelectedNoteEnd > 0
        ? lastSelectedNoteEnd
        : math.max(end + endPadding, lastSelectedNoteEnd).toDouble();
    var cappedEnd = exclusiveEnd;
    if (editor.selectionOrigin == SelectionOrigin.grid) {
      final Set<NoteSelection> selectedNotes = <NoteSelection>{
        ...editor.selectedNotes,
        if (editor.selection != null) editor.selection!,
      };
      var measureStart = 0;
      for (final measure in editor.pattern.measures) {
        for (final note in measure.notes) {
          final int noteTick = measureStart + note.tick;
          if (noteTick <= loopStart || noteTick >= cappedEnd) continue;
          if (!selectedNotes.contains(
            NoteSelection(measureId: measure.id, noteId: note.id),
          )) {
            cappedEnd = noteTick.toDouble();
          }
        }
        measureStart += measure.lengthTicks;
      }
    }
    // Loop boundaries are exclusive. Round outward so a fractional exact-time
    // note end cannot be cut short by the integer transport API.
    final loopEnd = cappedEnd.ceil().clamp(loopStart + 1, totalTicks).toInt();
    return (loopStart, loopEnd);
  }

  double? _loopEventCutoffTick(EditorState editor) {
    if (editor.selectionOrigin != SelectionOrigin.score ||
        editor.loopRange == null) {
      return null;
    }
    return editor.selectionRange?.endTick;
  }

  bool _sameRange(TimelineRangeSelection? a, TimelineRangeSelection? b) =>
      identical(a, b) ||
      (a != null &&
          b != null &&
          a.startTick == b.startTick &&
          a.endTick == b.endTick);
}
