import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../app/theme/app_typography.dart';
import '../../../app/widgets/studio_backdrop.dart';
import '../../../app/widgets/studio_brand.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/app_toolbar.dart';
import '../../editor/domain/entities/instrument.dart';
import '../../editor/domain/entities/pattern.dart';
import '../../editor/domain/entities/time_signature.dart';
import '../../editor/domain/entities/tempo_region.dart';
import '../../playback/data/playback_preparation.dart';
import '../../playback/data/web_audio_engine.dart';
import '../../projects/data/project_database.dart';
import '../../projects/presentation/project_actions.dart';
import '../../editor/presentation/painters/staff_painter.dart';
import '../domain/practice_pattern.dart';

/// A non-destructive practice workspace over a snapshot of an editor groove.
/// Range edits and mute/reveal controls never mutate the source project.
class PracticeScreen extends ConsumerStatefulWidget {
  const PracticeScreen({
    super.key,
    required this.source,
    this.active = true,
    this.learningMode = false,
    this.onLearningEvent,
    this.onBack,
  });

  final DrumPattern source;
  final bool active;
  final bool learningMode;
  final ValueChanged<String>? onLearningEvent;
  final VoidCallback? onBack;

  @override
  ConsumerState<PracticeScreen> createState() => _PracticeScreenState();
}

class _PracticeScreenState extends ConsumerState<PracticeScreen> {
  @override
  void didUpdateWidget(PracticeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active && !widget.active) {
      _prepareTimer?.cancel();
      unawaited(_stop());
    }
  }

  late final WebAudioEngine _engine;
  late final PlaybackPreparation _preparation;
  Timer? _prepareTimer;
  DrumPattern? _warmPattern;
  late int _firstMeasure;
  late int _lastMeasure;
  late int _tempo;
  late int _topTempo;
  int _increaseBy = 2;
  int _repetitionsPerStep = 4;
  int _repetitions = 0;
  int _cleanCycles = 0;
  int _totalCleanSets = 0;
  int _sessionStartTempo = 90;
  int _revealedCount = 1;
  bool _playing = false;
  bool _busy = false;
  bool _progressiveReveal = false;
  bool _awaitingReview = false;
  String? _error;
  double _tick = 0;
  double? _previousTick;
  DateTime? _sessionStarted;
  late Set<String> _mutedIds;
  int _generation = 0;
  DrumPattern? _cachedPracticePattern;
  int? _cachedFirstMeasure;
  int? _cachedLastMeasure;
  int? _cachedTempo;

  List<String> get _kit => widget.source.effectiveKitInstrumentIds;

  @override
  void initState() {
    super.initState();
    _firstMeasure = 0;
    _lastMeasure = widget.source.measureCount - 1;
    _tempo = widget.source.tempoAtTick(0);
    _sessionStartTempo = _tempo;
    _topTempo = _tempo;
    _mutedIds = <String>{};
    _engine = WebAudioEngine(
      onTick: _onTick,
      onComplete: () {
        if (mounted) setState(() => _playing = false);
      },
    );
    _preparation = PlaybackPreparation(_engine);
  }

  void _onTick(double tick) {
    final previous = _previousTick;
    _previousTick = tick;
    if (!mounted) return;
    setState(() => _tick = tick);
    if (previous != null && tick + 0.5 < previous) {
      _repetitions++;
      if (_repetitions >= _repetitionsPerStep) {
        _engine.stop();
        setState(() {
          _playing = false;
          _awaitingReview = true;
          _previousTick = null;
        });
      }
    }
  }

  DrumPattern get _practicePattern {
    if (_cachedPracticePattern != null &&
        _cachedFirstMeasure == _firstMeasure &&
        _cachedLastMeasure == _lastMeasure &&
        _cachedTempo == _tempo) {
      return _cachedPracticePattern!;
    }
    final pattern = patternForPracticeRange(
      widget.source,
      firstMeasure: _firstMeasure,
      lastMeasure: _lastMeasure,
    );
    final safeTempo = _tempo.clamp(30, 300);
    final scale = safeTempo / pattern.tempoAtTick(0);
    _cachedPracticePattern = pattern.copyWith(
      tempo: safeTempo,
      tempoRegions: pattern.tempoRegions
          .map(
            (region) => TempoRegion(
              startTick: region.startTick,
              endTick: region.endTick,
              bpm: (region.bpm * scale).round().clamp(30, 300),
            ),
          )
          .toList(),
    );
    _cachedFirstMeasure = _firstMeasure;
    _cachedLastMeasure = _lastMeasure;
    _cachedTempo = _tempo;
    return _cachedPracticePattern!;
  }

  Future<void> _start() async {
    if (_busy || _playing) return;
    final token = ++_generation;
    setState(() {
      _busy = true;
      _error = null;
      _awaitingReview = false;
      _previousTick = null;
    });
    try {
      await _engine.activateFromUserGesture();
      if (!mounted || token != _generation) return;
      final pattern = _practicePattern;
      _prepareTimer?.cancel();
      await _preparation.prepare(pattern);
      if (!mounted || token != _generation) return;
      _engine.setMutedInstruments(_mutedIds);
      await _engine.play(
        startTick: 0,
        endTick: pattern.totalTicks,
        loopStartTick: 0,
        loopEndTick: pattern.totalTicks,
        loop: true,
        metronome: true,
        clickOnly: false,
      );
      if (!mounted || token != _generation) return;
      setState(() {
        widget.onLearningEvent?.call('practice-play');
        _playing = true;
        _busy = false;
        _repetitions = 0;
        if (_sessionStarted == null) {
          _sessionStarted = DateTime.now();
          _sessionStartTempo = _tempo;
        }
      });
    } catch (error) {
      if (!mounted || token != _generation) return;
      setState(() {
        _busy = false;
        _error = 'Could not start practice audio: $error';
      });
    }
  }

  Future<void> _stop({bool save = true}) async {
    _generation++;
    _engine.stop();
    final startedAt = _sessionStarted;
    if (save && !widget.learningMode && startedAt != null) {
      _sessionStarted = null;
      final record = PracticeSessionRecord(
        id: 'practice-${DateTime.now().microsecondsSinceEpoch}',
        completedAt: DateTime.now(),
        projectName: widget.source.name,
        firstMeasure: _firstMeasure + 1,
        lastMeasure: _lastMeasure + 1,
        startingTempo: _sessionStartTempo,
        endingTempo: _tempo,
        cleanSets: _totalCleanSets,
        repeatsPerSet: _repetitionsPerStep,
        durationSeconds: DateTime.now().difference(startedAt).inSeconds,
        mutedInstruments: _mutedIds.toList()..sort(),
        progressiveReveal: _progressiveReveal,
      );
      unawaited(
        ref
            .read(projectRepositoryProvider)
            .savePracticeSession(record)
            .catchError((Object error) {
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Could not save practice session: $error'),
                  ),
                );
              }
            }),
      );
    }
    if (mounted) {
      setState(() {
        _playing = false;
        _busy = false;
        _previousTick = null;
      });
    }
  }

  void _reviewCycle(bool clean) {
    widget.onLearningEvent?.call('practice-review');
    setState(() {
      _awaitingReview = false;
      _repetitions = 0;
      if (clean) {
        _cleanCycles++;
        _totalCleanSets++;
        if (_cleanCycles >= 1) {
          _tempo = math.min(300, _tempo + _increaseBy);
          _topTempo = math.max(_topTempo, _tempo);
          _cleanCycles = 0;
        }
        if (_progressiveReveal) {
          _revealedCount = math.min(_kit.length, _revealedCount + 1);
          _syncProgressiveMutes();
        }
      } else {
        _cleanCycles = 0;
        if (_tempo > 30) _tempo = math.max(30, _tempo - 1);
      }
    });
  }

  void _syncProgressiveMutes() {
    if (_kit.isEmpty) return;
    _mutedIds = _kit.skip(_revealedCount).toSet();
    _engine.setMutedInstruments(_mutedIds);
  }

  void _toggleInstrument(String id, bool muted) {
    setState(() {
      if (muted) {
        _mutedIds.add(id);
      } else {
        _mutedIds.remove(id);
        _progressiveReveal = false;
      }
    });
    _engine.setMutedInstruments(_mutedIds);
  }

  @override
  void dispose() {
    _prepareTimer?.cancel();
    _preparation.cancel();
    _generation++;
    _engine.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.studio;
    final practice = _practicePattern;
    if (widget.active &&
        !_playing &&
        !_busy &&
        !identical(_warmPattern, practice)) {
      _warmPattern = practice;
      _prepareTimer?.cancel();
      _prepareTimer = Timer(const Duration(milliseconds: 120), () {
        if (mounted && !_playing && !_busy) {
          unawaited(_preparation.warmUp(practice));
        }
      });
    }
    final progress = practice.totalTicks == 0
        ? 0.0
        : (_tick / practice.totalTicks).clamp(0.0, 1.0);
    return Scaffold(
      backgroundColor: palette.background,
      body: SafeArea(
        child: StudioBackdrop(
          child: Column(
            children: <Widget>[
              AppToolbar(
                height: 82,
                color: Colors.transparent,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  children: <Widget>[
                    StudioBrand(title: 'PRACTICE', subtitle: 'GROOVE SESSION'),
                    const Spacer(),
                    Container(width: 1, height: 22, color: palette.border),
                    const SizedBox(width: AppSpacing.lg),
                    AppIconButton(
                      icon: Icons.history_rounded,
                      tooltip: 'Practice history',
                      onPressed: () => unawaited(_showHistory()),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Container(width: 1, height: 22, color: palette.border),
                    const SizedBox(width: AppSpacing.lg),
                    StudioReturnButton(onPressed: () => unawaited(_exit())),
                  ],
                ),
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final compact = constraints.maxWidth < 980;
                    final settings = _settingsPanel(palette);
                    final session = _sessionPanel(palette, practice, progress);
                    return Padding(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: compact
                          ? Column(
                              children: <Widget>[
                                SizedBox(height: 310, child: settings),
                                const SizedBox(height: AppSpacing.md),
                                Expanded(child: session),
                              ],
                            )
                          : Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: <Widget>[
                                SizedBox(width: 320, child: settings),
                                const SizedBox(width: AppSpacing.md),
                                Expanded(child: session),
                              ],
                            ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _exit() async {
    await _stop();
    if (!mounted) return;
    if (widget.onBack != null) {
      widget.onBack!();
    } else {
      await Navigator.of(context).maybePop();
    }
  }

  Future<void> _showHistory() async {
    final sessions = await ref
        .read(projectRepositoryProvider)
        .listPracticeSessions();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Practice history'),
        content: SizedBox(
          width: 480,
          child: sessions.isEmpty
              ? const Text('Completed sessions will appear here.')
              : ListView.separated(
                  shrinkWrap: true,
                  itemCount: sessions.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final session = sessions[index];
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(session.projectName),
                      subtitle: Text(
                        'Bars ${session.firstMeasure}–${session.lastMeasure} · '
                        '${session.startingTempo} → ${session.endingTempo} BPM · '
                        '${session.durationSeconds}s',
                      ),
                      trailing: Text('${session.cleanSets} clean'),
                    );
                  },
                ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Widget _settingsPanel(StudioPalette palette) => AppCard(
    padding: const EdgeInsets.all(AppSpacing.lg),
    child: ListView(
      children: <Widget>[
        Text('GROOVE PRACTICE', style: StudioTypography.overline(palette)),
        const SizedBox(height: AppSpacing.xs),
        Text(
          widget.source.name,
          style: Theme.of(context).textTheme.titleLarge,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Practice a passage from this project. The source groove stays unchanged.',
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: palette.textSecondary),
        ),
        const SizedBox(height: AppSpacing.lg),
        _sectionLabel('MEASURE RANGE', palette),
        Row(
          children: <Widget>[
            Expanded(
              child: _measureDropdown('From', _firstMeasure, (value) {
                setState(() {
                  _firstMeasure = value;
                  if (_lastMeasure < value) _lastMeasure = value;
                  _updateTempoForRange();
                });
              }),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: _measureDropdown('To', _lastMeasure, (value) {
                setState(() {
                  _lastMeasure = math.max(_firstMeasure, value);
                  _updateTempoForRange();
                });
              }),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),
        _sectionLabel('TEMPO', palette),
        Row(
          children: <Widget>[
            IconButton(
              onPressed: _playing
                  ? null
                  : () => setState(() => _tempo = math.max(30, _tempo - 1)),
              icon: const Icon(Icons.remove),
            ),
            Expanded(
              child: Text(
                '$_tempo BPM',
                textAlign: TextAlign.center,
                style: StudioTypography.numeric(
                  Theme.of(context).textTheme.headlineSmall!,
                ),
              ),
            ),
            IconButton(
              onPressed: _playing
                  ? null
                  : () => setState(() => _tempo = math.min(300, _tempo + 1)),
              icon: const Icon(Icons.add),
            ),
          ],
        ),
        Row(
          children: <Widget>[
            Text('Raise by', style: Theme.of(context).textTheme.bodySmall),
            const Spacer(),
            DropdownButton<int>(
              value: _increaseBy,
              items: const <int>[1, 2, 3, 5, 8]
                  .map(
                    (value) => DropdownMenuItem(
                      value: value,
                      child: Text('+$value BPM'),
                    ),
                  )
                  .toList(),
              onChanged: _playing
                  ? null
                  : (value) => setState(() => _increaseBy = value ?? 2),
            ),
          ],
        ),
        Row(
          children: <Widget>[
            Text(
              'Repeats per step',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const Spacer(),
            DropdownButton<int>(
              value: _repetitionsPerStep,
              items: const <int>[2, 3, 4, 6, 8]
                  .map(
                    (value) =>
                        DropdownMenuItem(value: value, child: Text('$value')),
                  )
                  .toList(),
              onChanged: _playing
                  ? null
                  : (value) => setState(() => _repetitionsPerStep = value ?? 4),
            ),
          ],
        ),
        const Divider(height: AppSpacing.xl),
        _sectionLabel('PLAYING ALONG', palette),
        for (final id in _kit)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: Text(DrumKit.requireById(id).name),
            subtitle: Text(_mutedIds.contains(id) ? 'Muted' : 'Playing along'),
            value: !_mutedIds.contains(id),
            onChanged: (audible) => _toggleInstrument(id, !(audible ?? true)),
          ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Reveal parts gradually'),
          subtitle: const Text('Unmute one part after each clean set'),
          value: _progressiveReveal,
          onChanged: (enabled) {
            setState(() {
              _progressiveReveal = enabled;
              _revealedCount = 1;
              if (enabled) {
                _syncProgressiveMutes();
              } else {
                _mutedIds.clear();
                _engine.setMutedInstruments(_mutedIds);
              }
            });
          },
        ),
      ],
    ),
  );

  Widget _measureDropdown(
    String label,
    int value,
    ValueChanged<int> onChanged,
  ) => DropdownButtonFormField<int>(
    initialValue: value,
    decoration: InputDecoration(labelText: label),
    items: List<DropdownMenuItem<int>>.generate(
      widget.source.measureCount,
      (index) => DropdownMenuItem(value: index, child: Text('${index + 1}')),
    ),
    onChanged: _playing
        ? null
        : (next) {
            if (next != null) onChanged(next);
          },
  );

  Widget _sessionPanel(
    StudioPalette palette,
    DrumPattern practice,
    double progress,
  ) {
    final Set<TimeSignature> signatures = practice.measures
        .map((measure) => measure.timeSignature)
        .toSet();
    final String meter = signatures.length == 1
        ? signatures.single.label
        : 'Variable';
    final StaffPainter scorePainter = StaffPainter(
      pattern: practice,
      palette: palette,
    );
    const double scoreHeight = 148;
    final double scoreScale = scoreHeight / scorePainter.renderedHeight;
    return Column(
      children: <Widget>[
        AppCard(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.md,
          ),
          child: Row(
            children: <Widget>[
              const Icon(Icons.headphones_rounded),
              const SizedBox(width: AppSpacing.md),
              const Text('Practice loop'),
              const SizedBox(width: AppSpacing.xl),
              _metric('${practice.measures.length}', 'bars', palette),
              const SizedBox(width: AppSpacing.xl),
              _metric(meter, 'meter', palette),
              const SizedBox(width: AppSpacing.xl),
              _metric('$_tempo', 'BPM', palette),
              const SizedBox(width: AppSpacing.xl),
              _metric('$_topTempo', 'best', palette),
              const SizedBox(width: AppSpacing.xl),
              _metric(
                durationLabel(practice.secondsAtTick(practice.totalTicks)),
                'loop',
                palette,
              ),
              const Spacer(),
              _metric(
                '$_repetitions / $_repetitionsPerStep',
                'repeats',
                palette,
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Expanded(
          child: AppCard(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              children: <Widget>[
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'PASSAGE NOTATION',
                    style: StudioTypography.overline(palette),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                SizedBox(
                  height: 148,
                  width: double.infinity,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: SizedBox(
                      width: scorePainter.width * scoreScale,
                      height: scoreHeight,
                      child: ClipRect(
                        child: Transform.scale(
                          alignment: Alignment.topLeft,
                          scale: scoreScale,
                          child: SizedBox(
                            width: scorePainter.width,
                            height: scorePainter.renderedHeight,
                            child: CustomPaint(painter: scorePainter),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const Divider(height: AppSpacing.xl),
                const Spacer(),
                Icon(
                  _awaitingReview
                      ? Icons.check_circle_outline_rounded
                      : Icons.graphic_eq_rounded,
                  size: 42,
                  color: _awaitingReview
                      ? palette.success
                      : palette.textSecondary,
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  _awaitingReview
                      ? 'How did that feel?'
                      : _playing
                      ? 'Stay with the groove'
                      : 'Ready when you are',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  _awaitingReview
                      ? 'Increase tempo after a clean set, or repeat at the same pace.'
                      : _playing
                      ? 'The selected passage repeats with a steady click.'
                      : 'Loop measures ${_firstMeasure + 1}–${_lastMeasure + 1} from ${widget.source.name}.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium
                      ?.copyWith(color: palette.textSecondary),
                ),
                const SizedBox(height: AppSpacing.xl),
                if (_awaitingReview)
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    alignment: WrapAlignment.center,
                    children: <Widget>[
                      AppButton(
                        label: 'Not yet',
                        icon: Icons.replay_rounded,
                        onPressed: () => _reviewCycle(false),
                      ),
                      AppButton(
                        label: 'Clean set',
                        icon: Icons.trending_up_rounded,
                        variant: AppButtonVariant.primary,
                        onPressed: () => _reviewCycle(true),
                      ),
                    ],
                  )
                else
                  AppButton(
                    label: _playing
                        ? 'Stop practice'
                        : _busy
                        ? 'Preparing audio…'
                        : 'Start practice',
                    icon: _playing
                        ? Icons.stop_rounded
                        : Icons.play_arrow_rounded,
                    variant: _playing
                        ? AppButtonVariant.secondary
                        : AppButtonVariant.primary,
                    onPressed: _busy
                        ? null
                        : _playing
                        ? _stop
                        : _start,
                  ),
                if (_error != null) ...<Widget>[
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    _error!,
                    style: TextStyle(color: palette.error),
                    textAlign: TextAlign.center,
                  ),
                ],
                const Spacer(),
                Column(
                  children: <Widget>[
                    LinearProgressIndicator(value: _playing ? progress : 0),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'Current tempo $_tempo BPM',
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: palette.textSecondary),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        AppCard(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Row(
            children: <Widget>[
              const Icon(Icons.lightbulb_outline_rounded),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Text(
                  'Mute a part to play it yourself. Mark a set clean only when you can keep the groove steady.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _sectionLabel(String text, StudioPalette palette) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.xs),
    child: Text(
      text,
      style: StudioTypography.overline(palette)
          .copyWith(color: palette.textSecondary),
    ),
  );

  void _updateTempoForRange() {
    final int startTick = widget.source.measures
        .take(_firstMeasure)
        .fold<int>(0, (sum, measure) => sum + measure.lengthTicks);
    _tempo = widget.source.tempoAtTick(startTick);
    _topTempo = math.max(_topTempo, _tempo);
  }

  Widget _metric(String value, String label, StudioPalette palette) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      Text(
        value,
        style: StudioTypography.numeric(
          Theme.of(context).textTheme.titleMedium!,
        ),
      ),
      Text(
        label,
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: palette.textSecondary),
      ),
    ],
  );
}

String durationLabel(double seconds) => '${seconds.toStringAsFixed(1)} s';
