import '../../playback/presentation/standalone_metronome_controller.dart';
import '../../playback/presentation/standalone_metronome_screen.dart';
import '../../rhythm_dictation/presentation/rhythm_dictation_controller.dart';
import '../../rhythm_dictation/presentation/rhythm_dictation_screen.dart';
import '../../rhythm_dictation/domain/rhythm_exercise.dart';
import '../../practice/presentation/practice_screen.dart';

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/utilities/id_factory.dart';
import '../../editor/data/initial_pattern.dart';
import '../../editor/domain/entities/pattern.dart';
import '../../editor/domain/entities/note.dart';
import '../../editor/presentation/controllers/editor_controller.dart';
import '../../editor/presentation/screens/editor_screen.dart';
import '../../playback/presentation/playback_controller.dart';
import '../../projects/presentation/project_actions.dart';
import '../../projects/data/pattern_codec.dart';
import '../domain/learning_catalog.dart';
import '../domain/lesson_evidence.dart';
import '../data/learning_progress.dart';
import 'learning_targets.dart';

/// A separate route/container, not a tab or a second implementation of music.
/// Only explicit Save writes a demo copy into the shared project library.
class LearningLab extends ConsumerStatefulWidget {
  const LearningLab({super.key, required this.lesson});
  final GuideLesson lesson;
  @override
  ConsumerState<LearningLab> createState() => _LearningLabState();
}

class _LearningLabState extends ConsumerState<LearningLab>
    with WidgetsBindingObserver {
  ProviderContainer? _demo;
  final _anchors = LearningTargetRegistry();
  final _layer = GlobalKey();
  final _subscriptions = <ProviderSubscription>[];
  late DrumPattern _baseline;
  int _step = 0;
  bool _ready = false;
  bool _satisfied = false,
      _sheet = false,
      _pages = false,
      _finished = false,
      _minimized = false;
  final Set<String> _skipped = {};
  final Set<String> _events = {};
  final Set<String> _observedPlayback = {};
  Rect? _target;
  bool _refreshPending = false;
  String? _revealedTarget;
  Timer? _saveTimer;
  late LearningProgress _progress;
  String get _lang => _progress.language;
  bool get _en => _lang == 'en';
  LessonStep get _current => widget.lesson.steps[_step];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_demo != null) return;
    _progress = ref.read(learningProgressProvider.notifier);
    final old = _progress.lesson(widget.lesson.id);
    final resume =
        old['version'] == widget.lesson.version &&
        old['completedVersion'] != widget.lesson.version;
    _step = resume
        ? (old['step'] is int ? old['step'] as int : 0).clamp(
            0,
            widget.lesson.steps.length - 1,
          )
        : 0;
    if (resume) {
      _observedPlayback.addAll(
        (old['observedPlayback'] is List ? old['observedPlayback'] as List : [])
            .whereType<String>(),
      );
      _skipped.addAll(
        (old['skipped'] is List ? old['skipped'] as List : [])
            .whereType<String>(),
      );
    }
    final now = DateTime.now();
    DrumPattern source;
    try {
      if (!resume || old['music'] is! String) {
        throw const FormatException('new lesson');
      }
      source = PatternCodec.decodeDraft(
        old['music'],
        id: old['projectId'],
        createdAt: DateTime.parse(old['created']),
        modifiedAt: now,
      );
    } catch (_) {
      source = createEmptyPattern('Learning · ${widget.lesson.title('en')}')
          .copyWith(kitInstrumentIds: const ['hi-hat', 'snare', 'kick']);
      if (widget.lesson.seed) {
        source = source.copyWith(
          measures: [
            source.measures.first.copyWith(
              notes: [
                for (final entry in [
                  ('kick', 0),
                  ('snare', 960),
                  ('hi-hat', 0),
                  ('hi-hat', 960),
                  ('hi-hat', 1920),
                  ('hi-hat', 2880),
                ])
                  DrumNote(
                    id: IdFactory.next('lesson-hit'),
                    instrumentId: entry.$1,
                    tick: entry.$2,
                    durationTicks: 240,
                  ),
              ],
            ),
          ],
        );
      }
    }
    _baseline = source;
    _demo = ProviderContainer(
      parent: ProviderScope.containerOf(context, listen: false),
      overrides: [
        standaloneMetronomeProvider.overrideWith(
          () => StandaloneMetronomeController(
            initialTempo: 120,
            showWorkout: false,
          ),
        ),
        rhythmDictationProvider.overrideWith(RhythmDictationController.new),
        editorControllerProvider.overrideWith(EditorController.new),
        playbackProvider.overrideWith(PlaybackController.new),
        playbackPreferencesProvider.overrideWith((ref) {
          final preferences = PlaybackPreferences()..loop = false;
          ref.onDispose(preferences.dispose);
          return preferences;
        }),
        playbackCountInProvider.overrideWith(PlaybackCountInController.new),
        savedPatternProvider.overrideWith(SavedPattern.new),
        savingProjectProvider.overrideWith(ProjectSave.new),
      ],
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _demo!.read(editorControllerProvider.notifier).openPattern(source);
      if (resume &&
          old['savedMusic'] is String &&
          old['savedRevision'] is int) {
        try {
          final saved = PatternCodec.decodeDraft(
            old['savedMusic'],
            id: source.id,
            createdAt: source.createdAt,
            modifiedAt: source.modifiedAt,
          );
          _demo!
              .read(savedPatternProvider.notifier)
              .mark(saved, old['savedRevision']);
        } catch (_) {}
      }
      _subscriptions.add(
        _demo!.listen(editorControllerProvider, (_, _) => _onStateChanged()),
      );
      _subscriptions.add(
        _demo!.listen(
          playbackProvider.select((v) => (v.playing, v.loop, v.sectionLoop)),
          (_, _) => _onStateChanged(),
        ),
      );
      _subscriptions.add(
        _demo!.listen(savedPatternProvider, (_, _) => _onStateChanged()),
      );
      if (widget.lesson.workspace == 'metronome') {
        final metro = _demo!.read(standaloneMetronomeProvider.notifier);
        if (resume && old['metronomeTempo'] is num) {
          metro.setTempo(old['metronomeTempo']);
        }
        _subscriptions.add(
          _demo!.listen(
            standaloneMetronomeProvider.select(
              (v) => (v.playing, v.tempo, v.timeSignature),
            ),
            (_, _) => _onStateChanged(),
          ),
        );
      }
      if (widget.lesson.workspace == 'trainer') {
        _subscriptions.add(
          _demo!.listen(
            rhythmDictationProvider.select((v) => (v.phase, v.taps.length)),
            (_, _) => _onStateChanged(),
          ),
        );
      }
      _anchors.onChanged = _refresh;
      WidgetsBinding.instance.addObserver(this);
      _refresh();
      setState(() => _ready = true);
    });
  }

  void _onStateChanged() {
    _refresh();
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 500), _checkpoint);
  }

  void _refresh() {
    if (_refreshPending || !mounted) return;
    _refreshPending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _refreshPending = false;
      if (!mounted || _demo == null) return;
      if (_revealedTarget != _current.target &&
          _anchors.reveal(_current.target)) {
        _revealedTarget = _current.target;
      }
      final box = _layer.currentContext?.findRenderObject();
      final global = _anchors.resolve(_current.target);
      final rect = box is RenderBox && global != null
          ? Rect.fromPoints(
              box.globalToLocal(global.topLeft),
              box.globalToLocal(global.bottomRight),
            )
          : null;
      final saved = _demo!.read(savedPatternProvider);
      var success = widget.lesson.workspace == 'editor'
          ? LessonEvidence.matches(
              _current,
              editor: _demo!.read(editorControllerProvider),
              playback: _demo!.read(playbackProvider),
              baseline: _baseline,
              saved: saved != null,
              sheet: _sheet,
              pages: _pages,
            )
          : _toolEvidence();
      if (const {
        'playing',
        'loop-playing',
        'metro-play',
      }.contains(_current.condition)) {
        if (success) _observedPlayback.add(_current.id);
        success = _observedPlayback.contains(_current.id);
      }
      if (success != _satisfied || rect != _target) {
        setState(() {
          _satisfied = success;
          _target = rect;
        });
      }
    });
  }

  bool _toolEvidence() {
    switch (widget.lesson.workspace) {
      case 'metronome':
        final state = _demo!.read(standaloneMetronomeProvider);
        return switch (_current.condition) {
          'metro-tempo' => state.tempo != 120,
          'metro-meter' =>
            state.timeSignature.numerator != 4 ||
                state.timeSignature.denominator != 4,
          'metro-play' => state.playing,
          _ => false,
        };
      case 'trainer':
        final state = _demo!.read(rhythmDictationProvider);
        return switch (_current.condition) {
          'trainer-start' => state.exercise != null,
          'trainer-tap' => state.taps.isNotEmpty,
          'trainer-result' => state.phase == RhythmExercisePhase.result,
          _ => false,
        };
      default:
        return _events.contains(_current.condition);
    }
  }

  void _checkpoint({bool defer = false}) {
    if (_demo == null || !_ready) return;
    final pattern = _demo!.read(editorControllerProvider).pattern;
    final saved = _demo!.read(savedPatternProvider);
    final update = {
      'lesson:${widget.lesson.id}': {
        'version': widget.lesson.version,
        if (widget.lesson.workspace == 'metronome')
          'metronomeTempo': _demo!.read(standaloneMetronomeProvider).tempo,
        'step': _step,
        'skipped': _skipped.toList(),
        'observedPlayback': _observedPlayback.toList(),
        'projectId': pattern.id,
        'created': pattern.createdAt.toIso8601String(),
        'music': PatternCodec.encode(pattern, pretty: false),
        if (saved != null)
          'savedMusic': PatternCodec.encode(saved, pretty: false),
        if (saved != null)
          'savedRevision': _demo!.read(savedPatternProvider.notifier).revision,
        if (_finished) 'completedVersion': widget.lesson.version,
      },
    };
    if (defer) {
      _progress.deferUpdate(update);
    } else {
      _progress.update(update);
    }
  }

  void _advance({bool skip = false}) {
    if (skip) {
      _skipped.add(_current.id);
    } else {
      _skipped.remove(_current.id);
    }
    if (_step == widget.lesson.steps.length - 1) {
      setState(() => _finished = true);
      unawaited(_demo!.read(playbackProvider.notifier).stop());
      if (widget.lesson.workspace == 'metronome') {
        _demo!.read(standaloneMetronomeProvider.notifier).stop();
      }
      if (widget.lesson.workspace == 'trainer') {
        _demo!.read(rhythmDictationProvider.notifier).stop();
      }
    } else {
      setState(() {
        _step++;
        _satisfied = false;
        _baseline = _demo!.read(editorControllerProvider).pattern;
      });
    }
    _checkpoint();
    _refresh();
  }

  @override
  void didChangeMetrics() {
    _revealedTarget = null;
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _saveTimer?.cancel();
    _checkpoint(defer: true);
    for (final sub in _subscriptions) {
      sub.close();
    }
    _anchors.onChanged = null;
    _demo?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_demo == null || !_ready) return const SizedBox.shrink();
    final p = Theme.of(context).extension<StudioPalette>()!;
    return UncontrolledProviderScope(
      container: _demo!,
      child: LearningTargets(
        registry: _anchors,
        child: Scaffold(
          backgroundColor: p.background,
          body: SafeArea(
            child: LayoutBuilder(
              builder: (context, box) {
                _refresh();
                final compact = box.maxWidth < 760 || box.maxHeight < 560;
                final width = compact
                    ? box.maxWidth
                    : math.min(340.0, box.maxWidth * .36);
                final target = _target;
                final leftSide =
                    target == null || target.center.dx > box.maxWidth * .5;
                final coach = Material(
                  color: p.surfaceElevated,
                  elevation: 5,
                  shadowColor: Colors.black26,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(compact ? 0 : 12),
                    side: BorderSide(color: p.borderStrong),
                  ),
                  child: Padding(
                    padding: EdgeInsets.all(compact ? 12 : 18),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.school_outlined, size: 16),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _finished
                                    ? (_en
                                          ? 'LESSON COMPLETE'
                                          : 'УРОК ЗАВЕРШЁН')
                                    : '${_en ? 'DEMO LESSON' : 'УЧЕБНЫЙ ПРОЕКТ'}  ${_step + 1}/${widget.lesson.steps.length}',
                                style: const TextStyle(
                                  fontSize: 10,
                                  letterSpacing: .6,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: _minimized
                                  ? (_en ? 'Expand' : 'Развернуть')
                                  : (_en ? 'Minimize' : 'Свернуть'),
                              visualDensity: VisualDensity.compact,
                              onPressed: () =>
                                  setState(() => _minimized = !_minimized),
                              icon: Icon(
                                _minimized
                                    ? Icons.expand_less
                                    : Icons.expand_more,
                                size: 18,
                              ),
                            ),
                            IconButton(
                              tooltip: _en ? 'Exit lesson' : 'Выйти из урока',
                              visualDensity: VisualDensity.compact,
                              onPressed: () => Navigator.pop(context),
                              icon: const Icon(Icons.close, size: 18),
                            ),
                          ],
                        ),
                        if (!_minimized) ...[
                          Text(
                            _finished
                                ? widget.lesson.title(_lang)
                                : _current.title(_lang),
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _finished
                                ? (_en
                                      ? 'Your original workspace is unchanged. You can reopen this lesson from Learn.'
                                      : 'Исходный проект не изменён. Урок можно повторить через Learn.')
                                : _current.body(_lang),
                            style: TextStyle(
                              fontSize: 12,
                              height: 1.55,
                              color: p.textSecondary,
                            ),
                          ),
                          if (_finished && _skipped.isNotEmpty)
                            Text(
                              _en
                                  ? 'Skipped steps: ${_skipped.length}. You can repeat the lesson.'
                                  : 'Пропущено шагов: ${_skipped.length}. Урок можно повторить.',
                              style: TextStyle(
                                fontSize: 11,
                                color: p.textSecondary,
                              ),
                            ),
                          const SizedBox(height: 12),
                          if (!_finished)
                            Text(
                              _satisfied
                                  ? (_en
                                        ? '✓ Action completed'
                                        : '✓ Действие выполнено')
                                  : (_en
                                        ? 'Try the action in the workspace, or skip this step.'
                                        : 'Выполните действие в рабочей области или пропустите шаг.'),
                              style: TextStyle(
                                color: _satisfied
                                    ? p.textPrimary
                                    : p.textSecondary,
                                fontSize: 11,
                              ),
                            ),
                          if (!_finished && _target == null)
                            Text(
                              _en
                                  ? 'The control is outside the current view. Open Sequencer or restore the view; you can also skip.'
                                  : 'Элемент вне текущего вида. Вернитесь в Sequencer или восстановите вид; шаг также можно пропустить.',
                              style: TextStyle(
                                color: p.textSecondary,
                                fontSize: 11,
                              ),
                            ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              if (_finished)
                                FilledButton(
                                  onPressed: () => Navigator.pop(context),
                                  child: Text(
                                    _en
                                        ? 'Back to workspace'
                                        : 'Вернуться к работе',
                                  ),
                                )
                              else ...[
                                if (_step > 0)
                                  TextButton(
                                    onPressed: () {
                                      setState(() {
                                        _step--;
                                        _baseline = _demo!
                                            .read(editorControllerProvider)
                                            .pattern;
                                      });
                                      _checkpoint();
                                      _refresh();
                                    },
                                    child: Text(_en ? 'Back' : 'Назад'),
                                  ),
                                TextButton(
                                  onPressed: () => _advance(skip: true),
                                  child: Text(_en ? 'Skip' : 'Пропустить'),
                                ),
                                FilledButton(
                                  key: const ValueKey('lesson-next'),
                                  onPressed: _satisfied
                                      ? () => _advance()
                                      : null,
                                  child: Text(
                                    _step == widget.lesson.steps.length - 1
                                        ? (_en ? 'Finish' : 'Завершить')
                                        : (_en ? 'Next' : 'Далее'),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                );
                return Stack(
                  key: _layer,
                  children: [
                    Positioned.fill(
                      bottom: compact ? (_minimized ? 56 : 228) : 0,
                      child: NotificationListener<ScrollNotification>(
                        onNotification: (_) {
                          _refresh();
                          return false;
                        },
                        child: switch (widget.lesson.workspace) {
                          'metronome' => LearningTarget(
                            id: 'tool',
                            child: StandaloneMetronomeScreen(
                              onBack: () => Navigator.pop(context),
                            ),
                          ),
                          'trainer' => LearningTarget(
                            id: 'tool',
                            child: RhythmDictationScreen(
                              learningMode: true,
                              onBack: () => Navigator.pop(context),
                            ),
                          ),
                          'practice' => LearningTarget(
                            id: 'tool',
                            child: PracticeScreen(
                              source: _baseline,
                              learningMode: true,
                              onBack: () => Navigator.pop(context),
                              onLearningEvent: (event) {
                                _events.add(event);
                                _refresh();
                              },
                            ),
                          ),
                          _ => EditorScreen(
                            lessonMode: true,
                            onViewChanged: (sheet, pages) {
                              _sheet = sheet;
                              _pages = pages;
                              _refresh();
                            },
                            tabsBar: Container(
                              height: 30,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                              ),
                              alignment: Alignment.centerLeft,
                              color: p.surfaceInteractive,
                              child: Text(
                                '${_en ? 'Demo project' : 'Учебный проект'} · ${widget.lesson.title(_lang)}',
                                style: const TextStyle(fontSize: 11),
                              ),
                            ),
                          ),
                        },
                      ),
                    ),
                    if (target != null && !_finished && !_minimized)
                      Positioned.fill(
                        child: IgnorePointer(
                          child: CustomPaint(
                            painter: _TargetOutline(target, p),
                          ),
                        ),
                      ),
                    if (compact)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        height: _minimized ? 56 : 228,
                        child: SingleChildScrollView(child: coach),
                      )
                    else
                      Positioned(
                        width: width,
                        left: leftSide ? 18 : null,
                        right: leftSide ? null : 18,
                        bottom: 62,
                        child: coach,
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _TargetOutline extends CustomPainter {
  _TargetOutline(this.rect, this.palette);
  final Rect rect;
  final StudioPalette palette;
  @override
  void paint(Canvas canvas, Size size) {
    final clipped = rect.intersect(Offset.zero & size);
    if (clipped.isEmpty) return;
    canvas.drawRRect(
      RRect.fromRectAndRadius(clipped.deflate(2), const Radius.circular(6)),
      Paint()
        ..color = palette.textPrimary.withValues(alpha: .7)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(_TargetOutline old) =>
      old.rect != rect || old.palette != palette;
}
