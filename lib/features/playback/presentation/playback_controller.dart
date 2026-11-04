import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../editor/domain/entities/pattern.dart';
import '../../editor/presentation/controllers/editor_controller.dart';
import '../domain/pattern_audio.dart';
import '../data/drum_sample_bank.dart';

final playbackProvider = NotifierProvider<PlaybackController, PlaybackState>(
  PlaybackController.new,
);

/// Состояние транспорта для UI. Плеер и подписки принадлежат controller.
class PlaybackState {
  const PlaybackState({
    this.playing = false,
    this.busy = false,
    this.click = false,
    this.loop = true,
    this.tick = 0,
    this.error,
  });
  final bool playing, busy, click, loop;
  final double tick;
  final String? error;
}

/// Top-level callback для compute: request содержит снимок музыки и click.
Uint8List renderAudio((DrumPattern, bool, Map<String, Float32List>) request) =>
    PatternAudio.render(request.$1, click: request.$2, bank: request.$3);

/// Жизненный цикл аудио и защита от результатов отменённых async-запусков.
class PlaybackController extends Notifier<PlaybackState> {
  AudioPlayer? _player;
  StreamSubscription<Duration>? _position;
  StreamSubscription<void>? _complete;
  Timer? _prepareTimer;
  var _generation = 0;
  var _prepareGeneration = 0;
  DrumPattern? _preparedPattern;
  String? _preparedStartMeasureId;
  bool _preparedClick = false;
  int _playbackStartTick = 0;
  int _playbackRegionTicks = 0;

  @override
  PlaybackState build() {
    ref.listen(editorControllerProvider, (previous, next) {
      final patternChanged = !identical(previous?.pattern, next.pattern);
      final startMeasureChanged =
          previous?.selectedMeasureId != next.selectedMeasureId;
      if (patternChanged) unawaited(stop());
      if (patternChanged || (startMeasureChanged && !state.playing)) {
        _schedulePrepare(
          next.pattern,
          startMeasureId: next.selectedMeasureId,
          click: state.click,
        );
      }
    });
    final editor = ref.read(editorControllerProvider);
    _schedulePrepare(
      editor.pattern,
      startMeasureId: editor.selectedMeasureId,
      click: const PlaybackState().click,
    );
    ref.onDispose(() {
      _generation++;
      _prepareGeneration++;
      _prepareTimer?.cancel();
      _position?.cancel();
      _complete?.cancel();
      _player?.dispose();
    });
    return const PlaybackState();
  }

  /// Запускает снимок партии или отменяет текущий запуск/проигрывание. generation отбрасывает устаревшие результаты.
  Future<void> toggle() async {
    if (state.playing || state.busy) {
      await stop();
      return;
    }
    final token = ++_generation;
    final editor = ref.read(editorControllerProvider);
    final p = editor.pattern;
    final startMeasureId = editor.selectedMeasureId;
    final startIndex = p
        .indexOfMeasure(startMeasureId)
        .clamp(0, p.measureCount - 1);
    _playbackStartTick = p.measures
        .take(startIndex)
        .fold<int>(0, (total, measure) => total + measure.lengthTicks);
    _playbackRegionTicks = p.totalTicks - _playbackStartTick;
    state = PlaybackState(busy: true, click: state.click, loop: state.loop);
    try {
      if (!identical(_preparedPattern, p) ||
          _preparedStartMeasureId != startMeasureId ||
          _preparedClick != state.click) {
        _prepareTimer?.cancel();
        final prepareToken = ++_prepareGeneration;
        await _prepare(
          p,
          startMeasureId: startMeasureId,
          click: state.click,
          token: prepareToken,
        );
      }
      if (!ref.mounted || token != _generation) return;
      if (!identical(_preparedPattern, p) ||
          _preparedStartMeasureId != startMeasureId ||
          _preparedClick != state.click) {
        throw StateError(state.error ?? 'Audio could not be prepared.');
      }
      final player = _ensurePlayer();
      await player.setReleaseMode(
        state.loop ? ReleaseMode.loop : ReleaseMode.stop,
      );
      if (!ref.mounted || token != _generation) return;
      await player.resume();
      if (!ref.mounted || token != _generation) {
        await player.stop();
        return;
      }
      state = PlaybackState(
        playing: true,
        click: state.click,
        loop: state.loop,
        tick: _playbackStartTick.toDouble(),
      );
    } catch (e) {
      if (ref.mounted && token == _generation) {
        state = PlaybackState(
          click: state.click,
          loop: state.loop,
          error: 'Audio could not start: $e',
        );
      }
    }
  }

  /// Инвалидирует pending render и останавливает аудио; сохраняет настройки click/loop.
  Future<void> stop() async {
    _generation++;
    if (!state.playing && !state.busy) return;
    state = PlaybackState(click: state.click, loop: state.loop);
    try {
      await _player?.stop();
    } catch (e) {
      if (ref.mounted) {
        state = PlaybackState(
          click: state.click,
          loop: state.loop,
          error: 'Audio could not stop: $e',
        );
      }
    }
  }

  /// Останавливает текущую запись перед сменой метронома: click является частью PCM-буфера.
  Future<void> toggleClick() async {
    await stop();
    if (ref.mounted) {
      state = PlaybackState(click: !state.click, loop: state.loop);
      _schedulePrepare(
        ref.read(editorControllerProvider).pattern,
        startMeasureId: ref.read(editorControllerProvider).selectedMeasureId,
        click: state.click,
      );
    }
  }

  /// Останавливает транспорт перед сменой повторения. Режим применяется при следующем Play.
  Future<void> toggleLoop() async {
    await stop();
    if (ref.mounted) {
      state = PlaybackState(click: state.click, loop: !state.loop);
    }
  }

  AudioPlayer _ensurePlayer() {
    final existing = _player;
    if (existing != null) return existing;

    final player = AudioPlayer();
    _player = player;
    _position = player.onPositionChanged.listen((position) {
      if (!ref.mounted || !state.playing) return;
      final pattern = ref.read(editorControllerProvider).pattern;
      state = PlaybackState(
        playing: true,
        click: state.click,
        loop: state.loop,
        tick:
            _playbackStartTick +
            (position.inMicroseconds * pattern.tempo * 960 / 60000000) %
                _playbackRegionTicks,
      );
    });
    _complete = player.onPlayerComplete.listen((_) {
      if (ref.mounted && !state.loop) {
        state = PlaybackState(click: state.click, loop: state.loop);
      }
    });
    return player;
  }

  void _schedulePrepare(
    DrumPattern pattern, {
    required String startMeasureId,
    required bool click,
  }) {
    _prepareTimer?.cancel();
    final int token = ++_prepareGeneration;
    _preparedPattern = null;
    _prepareTimer = Timer(const Duration(milliseconds: 700), () {
      unawaited(
        _prepare(
          pattern,
          startMeasureId: startMeasureId,
          click: click,
          token: token,
        ),
      );
    });
  }

  Future<void> _prepare(
    DrumPattern pattern, {
    required String startMeasureId,
    required bool click,
    required int token,
  }) async {
    try {
      final bank = await DrumSampleBank.load();
      if (!ref.mounted || token != _prepareGeneration) return;
      final startIndex = pattern
          .indexOfMeasure(startMeasureId)
          .clamp(0, pattern.measureCount - 1);
      final playbackPattern = pattern.copyWith(
        measures: pattern.measures.skip(startIndex).toList(growable: false),
      );
      final bytes = await compute(renderAudio, (playbackPattern, click, bank));
      if (!ref.mounted || token != _prepareGeneration) return;

      final player = _ensurePlayer();
      await player.setSource(BytesSource(bytes, mimeType: 'audio/wav'));
      if (!ref.mounted || token != _prepareGeneration) return;
      _preparedPattern = pattern;
      _preparedStartMeasureId = startMeasureId;
      _preparedClick = click;
    } catch (error) {
      if (ref.mounted && token == _prepareGeneration) {
        state = PlaybackState(
          click: state.click,
          loop: state.loop,
          error: 'Audio could not be prepared: $error',
        );
      }
    }
  }
}
