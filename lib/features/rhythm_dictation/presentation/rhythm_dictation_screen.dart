import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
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
import '../../editor/domain/entities/time_signature.dart';
import '../../editor/domain/entities/grid_subdivision.dart';
import '../../editor/domain/entities/measure.dart';
import '../../editor/domain/entities/pattern.dart';
import '../../editor/domain/entities/staff_voicing.dart';
import '../../editor/presentation/painters/staff_painter.dart';
import '../../editor/presentation/widgets/measure_time_menu.dart';
import '../../projects/data/project_database.dart';
import '../../projects/presentation/project_actions.dart';
import '../domain/rhythm_exercise.dart';
import 'web_midi_input_stub.dart'
    if (dart.library.js_interop) 'web_midi_input.dart';
import 'web_rhythm_space_input_stub.dart'
    if (dart.library.js_interop) 'web_rhythm_space_input.dart';
import 'rhythm_dictation_controller.dart';
import 'rhythm_space_input.dart';

class RhythmDictationScreen extends ConsumerWidget {
  const RhythmDictationScreen({super.key});

  Future<void> _chooseMeter(
    BuildContext context,
    RhythmDictationController controller,
    TimeSignature selected,
  ) => showMeasureTimeMenu(
    context: context,
    globalPosition: Offset.zero,
    selected: selected,
    onSelected: controller.setTimeSignature,
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final RhythmDictationState state = ref.watch(rhythmDictationProvider);
    final RhythmDictationController controller = ref.read(
      rhythmDictationProvider.notifier,
    );
    final bool compact = MediaQuery.sizeOf(context).width < 1120;
    final StudioPalette palette = context.studio;

    ref.listen<RhythmDictationState>(rhythmDictationProvider, (previous, next) {
      final RhythmExercise? exercise = next.exercise;
      final RhythmEvaluation? result = next.evaluation;
      if (previous?.phase == RhythmExercisePhase.result ||
          next.phase != RhythmExercisePhase.result ||
          exercise == null ||
          result == null) {
        return;
      }
      // Record the settings that generated this completed exercise; adaptive
      // adjustments are applied for the *next* round on the result transition.
      final RhythmDictationSettings settings =
          previous?.settings ?? next.settings;
      final DictationSessionRecord record = DictationSessionRecord(
        id: 'dictation-${DateTime.now().microsecondsSinceEpoch}',
        completedAt: DateTime.now(),
        tempo: exercise.tempo,
        numerator: settings.timeSignature.numerator,
        denominator: settings.timeSignature.denominator,
        bars: settings.bars,
        repeats: settings.repeats,
        scorePercent: result.scorePercent,
        correctHits: result.correctHits,
        expectedHits: exercise.responseOnsets.length,
        earlyCount: result.earlyCount,
        lateCount: result.lateCount,
        missedCount: result.missedTicks.length,
        extraCount: result.extraTaps.length,
        toleranceMilliseconds: result.toleranceMilliseconds,
        durations: settings.durations.map((duration) => duration.name).toList(),
        includeRests: settings.includeRests,
        accentsAndSyncopation: settings.accentsAndSyncopation,
        density: settings.density,
        targetOnsets: exercise.responseOnsets,
        responseOnsets: next.taps
            .map((tap) => tap.tick - exercise.responseStartTick)
            .toList(),
      );
      unawaited(
        ref
            .read(projectRepositoryProvider)
            .saveDictationSession(record)
            .catchError((Object error) {
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Could not save session history: $error'),
                  ),
                );
              }
            }),
      );
    });

    return _RhythmSpaceCapture(
      onSpaceDown: controller.recordSpaceEvent,
      captureActive:
          state.phase == RhythmExercisePhase.responseCountIn ||
          state.phase == RhythmExercisePhase.answering,
      child: Scaffold(
        backgroundColor: palette.background,
        body: SafeArea(
          child: StudioBackdrop(
            child: Column(
              children: <Widget>[
                _DictationHeader(
                  onBack: () => Navigator.of(context).maybePop(),
                  onHistory: () => _showHistory(context, ref),
                ),
                Expanded(
                  child: compact
                      ? _buildCompact(context, state, controller)
                      : _buildWide(context, state, controller),
                ),
                if (state.error != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      0,
                      AppSpacing.lg,
                      AppSpacing.md,
                    ),
                    child: Text(
                      state.error!,
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: palette.error),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showHistory(BuildContext context, WidgetRef ref) async {
    final List<DictationSession> sessions = await ref
        .read(projectRepositoryProvider)
        .listDictationSessions();
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('Recent dictation sessions'),
        content: SizedBox(
          width: 460,
          height: 400,
          child: sessions.isEmpty
              ? const Center(
                  child: Text('Completed exercises will appear here.'),
                )
              : ListView.builder(
                  itemCount: sessions.length,
                  itemBuilder: (BuildContext context, int index) {
                    final DictationSession session = sessions[index];
                    final String date = session.completedAt
                        .toLocal()
                        .toString()
                        .substring(0, 16);
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: CircleAvatar(
                        child: Text('${session.scorePercent}%'),
                      ),
                      title: Text(
                        '${session.correctHits}/${session.expectedHits} hits · ${session.tempo} BPM',
                      ),
                      subtitle: Text(
                        '${session.numerator}/${session.denominator} · $date\n'
                        'Early ${session.earlyCount}  ·  Late ${session.lateCount}  ·  '
                        'Missed ${session.missedCount}  ·  Extra ${session.extraCount}',
                      ),
                      isThreeLine: true,
                    );
                  },
                ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Widget _buildWide(
    BuildContext context,
    RhythmDictationState state,
    RhythmDictationController controller,
  ) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Align(
          alignment: Alignment.topCenter,
          child: SizedBox(
            width: 282,
            height: math.min(
              690.0,
              math.max(360.0, MediaQuery.sizeOf(context).height - 180),
            ),
            child: _SettingsPanel(
              state: state,
              controller: controller,
              onChooseMeter: () => _chooseMeter(
                context,
                controller,
                state.settings.timeSignature,
              ),
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: _ExerciseWorkspace(state: state, controller: controller),
        ),
      ],
    ),
  );

  Widget _buildCompact(
    BuildContext context,
    RhythmDictationState state,
    RhythmDictationController controller,
  ) => LayoutBuilder(
    builder: (BuildContext context, BoxConstraints constraints) =>
        SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            children: <Widget>[
              SizedBox(
                width: double.infinity,
                height: math.max(
                  620,
                  constraints.maxHeight *
                      (state.phase == RhythmExercisePhase.result ? .94 : .86),
                ),
                child: _ExerciseWorkspace(state: state, controller: controller),
              ),
              const SizedBox(height: AppSpacing.md),
              _SettingsPanel(
                state: state,
                controller: controller,
                onChooseMeter: () => _chooseMeter(
                  context,
                  controller,
                  state.settings.timeSignature,
                ),
              ),
            ],
          ),
        ),
  );
}

class _RhythmSpaceCapture extends StatefulWidget {
  const _RhythmSpaceCapture({
    required this.onSpaceDown,
    required this.captureActive,
    required this.child,
  });

  final ValueChanged<double> onSpaceDown;
  final bool captureActive;
  final Widget child;

  @override
  State<_RhythmSpaceCapture> createState() => _RhythmSpaceCaptureState();
}

class _RhythmSpaceCaptureState extends State<_RhythmSpaceCapture> {
  final WebRhythmSpaceInput _spaceInput = WebRhythmSpaceInput();

  @override
  void initState() {
    super.initState();
    _spaceInput.listen(
      (time) => widget.onSpaceDown(time),
      () =>
          mounted &&
          widget.captureActive &&
          ModalRoute.of(context)?.isCurrent != false,
    );
  }

  @override
  void dispose() {
    _spaceInput.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Focus(
    autofocus: true,
    onKeyEvent: (FocusNode node, KeyEvent event) => widget.captureActive
        ? handleRhythmSpaceKeyEvent(event: event, onSpaceDown: () {})
        : KeyEventResult.ignored,
    child: widget.child,
  );
}

class _DictationHeader extends StatelessWidget {
  const _DictationHeader({required this.onBack, required this.onHistory});

  final VoidCallback onBack;
  final VoidCallback onHistory;

  @override
  Widget build(BuildContext context) {
    final StudioPalette palette = context.studio;
    return AppToolbar(
      height: 70,
      color: Colors.transparent,
      child: Row(
        children: <Widget>[
          const StudioBrand(),
          const SizedBox(width: AppSpacing.lg),
          Container(width: 1, height: 24, color: palette.border),
          const SizedBox(width: AppSpacing.lg),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'EAR TRAINING  /  RHYTHM DICTATION',
                  style: StudioTypography.overline(
                    palette,
                    color: palette.textPrimary,
                  ).copyWith(fontWeight: FontWeight.w700, letterSpacing: 1),
                ),
                Text(
                  'LISTEN · REPEAT · IMPROVE',
                  style: StudioTypography.overline(
                    palette,
                    color: palette.textDisabled,
                  ).copyWith(fontSize: 9),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Recent sessions',
            onPressed: onHistory,
            icon: const Icon(Icons.history_rounded, size: 19),
          ),
          TextButton.icon(
            onPressed: onBack,
            icon: const Icon(Icons.arrow_back_rounded, size: 17),
            label: const Text('Back to editor'),
            style: TextButton.styleFrom(
              foregroundColor: palette.textSecondary,
              textStyle: Theme.of(context).textTheme.labelLarge,
            ),
          ),
        ],
      ),
    );
  }
}

class _SettingsPanel extends StatelessWidget {
  const _SettingsPanel({
    required this.state,
    required this.controller,
    required this.onChooseMeter,
  });

  final RhythmDictationState state;
  final RhythmDictationController controller;
  final VoidCallback onChooseMeter;

  @override
  Widget build(BuildContext context) {
    final RhythmDictationSettings settings = state.settings;
    final bool locked =
        state.phase == RhythmExercisePhase.loading || state.isPlaying;
    final StudioPalette palette = context.studio;
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              children: <Widget>[
                Text(
                  'Rhythmic Dictation',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Listen to the rhythm and repeat it with Space.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const _PanelDivider(),
                const _SectionTitle('SETTINGS'),
                const SizedBox(height: AppSpacing.sm),
                _SettingsValue(
                  label: 'Time signature',
                  value: settings.timeSignature.label,
                  icon: Icons.expand_more_rounded,
                  onPressed: locked ? null : onChooseMeter,
                ),
                const SizedBox(height: AppSpacing.sm),
                _SettingBlock(
                  title: 'Tempo range',
                  trailing: '${settings.minTempo}–${settings.maxTempo} BPM',
                  child: RangeSlider(
                    values: RangeValues(
                      settings.minTempo.toDouble(),
                      settings.maxTempo.toDouble(),
                    ),
                    min: 40,
                    max: 240,
                    divisions: 200,
                    onChanged: locked
                        ? null
                        : (RangeValues values) => controller.setTempoRange(
                            values.start,
                            values.end,
                          ),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                _SettingBlock(
                  title: 'Durations',
                  child: Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: 0,
                    children: <Widget>[
                      for (final RhythmDuration duration
                          in RhythmDuration.values)
                        _DurationToggle(
                          duration: duration,
                          selected: settings.durations.contains(duration),
                          enabled: !locked,
                          onPressed: () => controller.toggleDuration(duration),
                        ),
                      _DurationToggle(
                        duration: null,
                        label: 'Rests',
                        selected: settings.includeRests,
                        enabled: !locked,
                        onPressed: () =>
                            controller.setRests(!settings.includeRests),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                _SettingBlock(
                  title: 'Rhythm density',
                  trailing: _densityLabel(settings.density),
                  child: Slider(
                    value: settings.density,
                    min: .15,
                    max: .9,
                    onChanged: locked ? null : controller.setDensity,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                _SwitchSetting(
                  label: 'Accents & syncopation',
                  value: settings.accentsAndSyncopation,
                  enabled: !locked,
                  onChanged: controller.setAccentsAndSyncopation,
                ),
                _SwitchSetting(
                  label: 'Adaptive difficulty',
                  value: settings.adaptiveDifficulty,
                  enabled: !locked,
                  onChanged: controller.setAdaptiveDifficulty,
                ),
                const SizedBox(height: AppSpacing.xs),
                _MidiInputSetting(state: state, controller: controller),
                if (state.midiConnected) ...<Widget>[
                  const SizedBox(height: AppSpacing.xs),
                  _MidiTimingCalibration(state: state, controller: controller),
                ],
                const SizedBox(height: AppSpacing.xs),
                _StepperSetting(
                  label: 'Phrase length',
                  value:
                      '${settings.bars} ${settings.bars == 1 ? 'bar' : 'bars'}',
                  enabled: !locked,
                  onDecrease: () => controller.setBars(settings.bars - 1),
                  onIncrease: () => controller.setBars(settings.bars + 1),
                ),
                _StepperSetting(
                  label: 'Listen repeats',
                  value: '${settings.repeats}',
                  enabled: !locked,
                  onDecrease: () => controller.setRepeats(settings.repeats - 1),
                  onIncrease: () => controller.setRepeats(settings.repeats + 1),
                ),
                _SettingsValue(
                  label: 'Count-in',
                  value:
                      '${settings.countInBars} ${settings.countInBars == 1 ? 'bar' : 'bars'}',
                  icon: Icons.expand_more_rounded,
                  onPressed: locked
                      ? null
                      : () => _showCountInMenu(context, controller, settings),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          AppButton(
            label: switch (state.phase) {
              RhythmExercisePhase.loading => 'Preparing exercise…',
              RhythmExercisePhase.countIn ||
              RhythmExercisePhase.listening ||
              RhythmExercisePhase.responseCountIn ||
              RhythmExercisePhase.answering => 'Stop exercise',
              RhythmExercisePhase.result => 'Try again',
              RhythmExercisePhase.ready => 'Start exercise',
            },
            icon: switch (state.phase) {
              RhythmExercisePhase.loading => Icons.hourglass_top_rounded,
              RhythmExercisePhase.countIn ||
              RhythmExercisePhase.listening ||
              RhythmExercisePhase.responseCountIn ||
              RhythmExercisePhase.answering => Icons.stop_rounded,
              RhythmExercisePhase.result => Icons.replay_rounded,
              RhythmExercisePhase.ready => Icons.play_arrow_rounded,
            },
            variant: AppButtonVariant.primary,
            size: AppButtonSize.large,
            expand: true,
            onPressed: state.phase == RhythmExercisePhase.loading
                ? null
                : state.isPlaying
                ? controller.stop
                : controller.startExercise,
          ),
          if (!locked) ...<Widget>[
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Space is active only during your response.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelSmall
                  ?.copyWith(color: palette.textDisabled, letterSpacing: 0),
            ),
          ],
        ],
      ),
    );
  }

  static String _densityLabel(double value) => switch (value) {
    < .36 => 'Sparse',
    > .68 => 'Busy',
    _ => 'Medium',
  };

  static Future<void> _showCountInMenu(
    BuildContext context,
    RhythmDictationController controller,
    RhythmDictationSettings settings,
  ) async {
    final int? selected = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: Theme.of(context).colorScheme.surface,
      builder: (BuildContext context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (var bars = 0; bars <= 2; bars++)
              ListTile(
                title: Text('$bars ${bars == 1 ? 'bar' : 'bars'}'),
                trailing: bars == settings.countInBars
                    ? const Icon(Icons.check_rounded)
                    : null,
                onTap: () => Navigator.of(context).pop(bars),
              ),
          ],
        ),
      ),
    );
    if (selected != null) controller.setCountInBars(selected);
  }
}

class _ExerciseWorkspace extends StatelessWidget {
  const _ExerciseWorkspace({required this.state, required this.controller});

  final RhythmDictationState state;
  final RhythmDictationController controller;

  @override
  Widget build(BuildContext context) {
    final RhythmExercise? exercise = state.exercise;
    final TimeSignature meter =
        exercise?.pattern.measures.first.timeSignature ??
        state.settings.timeSignature;
    final int tempo = exercise?.tempo ?? state.settings.minTempo;
    final String phaseLabel = switch (state.phase) {
      RhythmExercisePhase.ready => 'READY',
      RhythmExercisePhase.loading => 'PREPARING',
      RhythmExercisePhase.countIn => 'COUNT-IN',
      RhythmExercisePhase.listening => 'LISTENING',
      RhythmExercisePhase.responseCountIn => 'GET READY',
      RhythmExercisePhase.answering => 'YOUR TURN',
      RhythmExercisePhase.result => 'RESULT',
    };
    final String instruction = switch (state.phase) {
      RhythmExercisePhase.ready => 'Set up an exercise',
      RhythmExercisePhase.loading => 'Preparing your rhythm…',
      RhythmExercisePhase.countIn => 'Get ready…',
      RhythmExercisePhase.listening => 'Listen carefully…',
      RhythmExercisePhase.responseCountIn => 'Get ready to repeat…',
      RhythmExercisePhase.answering => 'Repeat the rhythm with Space',
      RhythmExercisePhase.result => _resultTitle(state.evaluation),
    };

    return Column(
      children: <Widget>[
        _ExerciseStatus(
          phase: phaseLabel,
          meter: meter.label,
          tempo: tempo,
          countIn:
              '${state.settings.countInBars} ${state.settings.countInBars == 1 ? 'bar' : 'bars'}',
          progress: state.exerciseNumber,
        ),
        const SizedBox(height: AppSpacing.sm),
        Expanded(
          child: AppCard(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.md,
              AppSpacing.lg,
              AppSpacing.md,
            ),
            child: Column(
              children: <Widget>[
                Text(
                  instruction,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: AppSpacing.xxs),
                Text(
                  _phaseMessage(state.phase),
                  style: Theme.of(context).textTheme.bodySmall,
                  textAlign: TextAlign.center,
                ),
                if (exercise != null) ...<Widget>[
                  const SizedBox(height: AppSpacing.md),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'RHYTHM TO REPEAT',
                      style: StudioTypography.overline(
                        context.studio,
                        color: context.studio.textDisabled,
                      ).copyWith(fontSize: 9),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  SizedBox(
                    height: StaffPainter.height,
                    width: double.infinity,
                    child: _RhythmScorePreview(exercise: exercise),
                  ),
                ] else
                  const SizedBox(height: AppSpacing.lg),
                Expanded(
                  child: Center(
                    child: _RhythmTimeline(
                      meter: meter,
                      bars: state.settings.bars,
                      phase: state.phase,
                      exercise: exercise,
                      taps: state.taps,
                      currentTick: state.currentTick,
                      countInBars: state.settings.countInBars,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                _SpacePrompt(
                  active: state.phase == RhythmExercisePhase.answering,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        _InputTrack(state: state),
        if (state.phase == RhythmExercisePhase.result &&
            state.evaluation != null) ...<Widget>[
          const SizedBox(height: AppSpacing.sm),
          _ResultPanel(state: state, controller: controller),
        ],
      ],
    );
  }

  static String _resultTitle(RhythmEvaluation? result) {
    if (result == null) return 'Exercise complete';
    if (result.scorePercent >= 90) return 'Excellent timing';
    if (result.scorePercent >= 70) return 'Good job!';
    if (result.scorePercent >= 45) return 'Nice start';
    return 'Keep practicing';
  }

  static String _phaseMessage(RhythmExercisePhase phase) => switch (phase) {
    RhythmExercisePhase.ready => 'Your rhythm is ready when you are.',
    RhythmExercisePhase.loading => 'Preparing the exercise and audio…',
    RhythmExercisePhase.countIn => 'The exercise starts after the count-in.',
    RhythmExercisePhase.listening => 'The rhythm will play after the count-in.',
    RhythmExercisePhase.responseCountIn =>
      'The metronome is counting you in. Start your answer on the next beat.',
    RhythmExercisePhase.answering =>
      'Press Space with the beat · one press per hit',
    RhythmExercisePhase.result =>
      'Review your timing and try again or continue.',
  };
}

class _ExerciseStatus extends StatelessWidget {
  const _ExerciseStatus({
    required this.phase,
    required this.meter,
    required this.tempo,
    required this.countIn,
    required this.progress,
  });

  final String phase;
  final String meter;
  final int tempo;
  final String countIn;
  final int progress;

  @override
  Widget build(BuildContext context) => AppCard(
    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: 8),
    child: LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        if (constraints.maxWidth < 660) {
          return Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.lg,
            runSpacing: AppSpacing.xs,
            children: <Widget>[
              _StatusMetric(
                label: phase,
                value: _phaseCaption(phase),
                icon: _phaseIcon(phase),
              ),
              _StatusMetric(label: 'METER', value: meter),
              _StatusMetric(label: 'TEMPO', value: '$tempo BPM'),
              _StatusMetric(label: 'COUNT-IN', value: countIn),
              _ExerciseProgress(current: progress, total: 5),
            ],
          );
        }
        return Row(
          children: <Widget>[
            Expanded(
              flex: 2,
              child: _StatusMetric(
                label: phase,
                value: _phaseCaption(phase),
                icon: _phaseIcon(phase),
              ),
            ),
            const _StatusDivider(),
            Expanded(
              child: _StatusMetric(label: 'METER', value: meter),
            ),
            const _StatusDivider(),
            Expanded(
              child: _StatusMetric(label: 'TEMPO', value: '$tempo BPM'),
            ),
            const _StatusDivider(),
            Expanded(
              child: _StatusMetric(label: 'COUNT-IN', value: countIn),
            ),
            const SizedBox(width: AppSpacing.md),
            _ExerciseProgress(current: progress, total: 5),
          ],
        );
      },
    ),
  );

  static String _phaseCaption(String phase) => switch (phase) {
    'READY' => 'Ready when you are',
    'PREPARING' => 'Preparing exercise',
    'COUNT-IN' => 'Get ready to listen',
    'LISTENING' => 'Listen carefully…',
    'GET READY' => 'Your turn starts after this count-in',
    'YOUR TURN' => 'Repeat with Space',
    'RESULT' => 'Exercise complete',
    _ => 'Rhythm practice',
  };

  static IconData _phaseIcon(String phase) => switch (phase) {
    'LISTENING' || 'COUNT-IN' => Icons.headphones_rounded,
    'GET READY' => Icons.graphic_eq_rounded,
    'YOUR TURN' => Icons.graphic_eq_rounded,
    'RESULT' => Icons.check_circle_outline_rounded,
    _ => Icons.music_note_rounded,
  };
}

/// Reuses the editor's own music engraving so the prompt reads like a drum
/// score rather than a second, approximate notation style.
class _RhythmScorePreview extends StatefulWidget {
  const _RhythmScorePreview({required this.exercise});

  final RhythmExercise exercise;

  @override
  State<_RhythmScorePreview> createState() => _RhythmScorePreviewState();
}

class _RhythmScorePreviewState extends State<_RhythmScorePreview> {
  late DrumPattern _scorePattern;

  @override
  void initState() {
    super.initState();
    _scorePattern = _makeScorePattern(widget.exercise);
  }

  @override
  void didUpdateWidget(covariant _RhythmScorePreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.exercise != widget.exercise) {
      _scorePattern = _makeScorePattern(widget.exercise);
    }
  }

  DrumPattern _makeScorePattern(RhythmExercise exercise) {
    final int firstPromptMeasure =
        exercise.phraseStartTick ~/ exercise.measureTicks;
    final int promptMeasureCount =
        exercise.phraseTicks ~/ exercise.measureTicks;
    final List<Measure> promptMeasures = exercise.pattern.measures.sublist(
      firstPromptMeasure,
      firstPromptMeasure + promptMeasureCount,
    );
    return DrumPattern(
      id: 'dictation-score-${exercise.pattern.id}',
      name: 'Rhythm to repeat',
      tempo: exercise.tempo,
      grid: exercise.pattern.grid,
      measures: promptMeasures,
      createdAt: exercise.pattern.createdAt,
      modifiedAt: exercise.pattern.modifiedAt,
    );
  }

  @override
  Widget build(BuildContext context) {
    final StaffPainter painter = StaffPainter(
      pattern: _scorePattern,
      palette: context.studio,
      grid: GridSubdivision.sixteenth,
      voicing: StaffVoicing.handsFeet,
      devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadii.sm),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: CustomPaint(
          size: Size(painter.width, StaffPainter.height),
          painter: painter,
        ),
      ),
    );
  }
}

class _StatusMetric extends StatelessWidget {
  const _StatusMetric({required this.label, required this.value, this.icon});

  final String label;
  final String value;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => SizedBox(
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (icon != null) ...<Widget>[
          Icon(icon, size: 18, color: context.studio.textSecondary),
          const SizedBox(width: AppSpacing.xs),
        ],
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              label,
              style: StudioTypography.overline(
                context.studio,
                color: context.studio.textDisabled,
              ).copyWith(fontSize: 9),
            ),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ],
        ),
      ],
    ),
  );
}

class _StatusDivider extends StatelessWidget {
  const _StatusDivider();

  @override
  Widget build(BuildContext context) => Container(
    width: 1,
    height: 36,
    margin: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
    color: context.studio.border,
  );
}

class _ExerciseProgress extends StatelessWidget {
  const _ExerciseProgress({required this.current, required this.total});

  final int current;
  final int total;

  @override
  Widget build(BuildContext context) {
    final StudioPalette palette = context.studio;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          '$current / $total',
          style: StudioTypography.figure(palette, size: 12),
        ),
        const SizedBox(width: AppSpacing.sm),
        SizedBox(
          width: 78,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppRadii.pill),
            child: LinearProgressIndicator(
              minHeight: 6,
              value: current / total,
              backgroundColor: palette.surfaceInteractive,
              color: palette.textPrimary,
            ),
          ),
        ),
      ],
    );
  }
}

class _RhythmTimeline extends StatelessWidget {
  const _RhythmTimeline({
    required this.meter,
    required this.bars,
    required this.phase,
    required this.exercise,
    required this.taps,
    required this.currentTick,
    required this.countInBars,
  });

  final TimeSignature meter;
  final int bars;
  final RhythmExercisePhase phase;
  final RhythmExercise? exercise;
  final List<RhythmTap> taps;
  final double currentTick;
  final int countInBars;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (BuildContext context, BoxConstraints constraints) {
      final double width = constraints.maxWidth;
      final double height = math.max(120, constraints.maxHeight).toDouble();
      final double timelineWidth = math.max(0, width - 24).toDouble();
      // The playback phrase and response share one bar-based timeline, even
      // when the playback repeats it before the answer phase.
      final int phraseTicks =
          exercise?.phraseTicks ?? meter.measureTicks * bars;
      final int phraseStartTick =
          exercise?.phraseStartTick ?? countInBars * meter.measureTicks;
      final int responseStartTick =
          exercise?.responseStartTick ?? phraseStartTick + phraseTicks;
      final int responseCountInStartTick =
          exercise?.responseCountInStartTick ?? responseStartTick;
      final int totalTicks = math.max(1, responseStartTick + phraseTicks);
      final int promptRepeats = exercise == null
          ? 1
          : math.max(
              1,
              (responseCountInStartTick - phraseStartTick) ~/
                  math.max(1, phraseTicks),
            );
      final List<double> normalizedTargets = <double>[
        if (exercise != null)
          for (var repeat = 0; repeat < promptRepeats; repeat++)
            for (final int tick in exercise!.targetOnsets)
              ((phraseStartTick + repeat * phraseTicks + tick) / totalTicks)
                      .clamp(0.0, 1.0) *
                  timelineWidth,
      ];
      final double playhead =
          exercise == null ||
              phase == RhythmExercisePhase.ready ||
              phase == RhythmExercisePhase.loading ||
              phase == RhythmExercisePhase.result
          ? -1
          : (currentTick / totalTicks).clamp(0.0, 1.0) * timelineWidth;
      final bool isCountIn =
          phase == RhythmExercisePhase.countIn ||
          phase == RhythmExercisePhase.responseCountIn;
      final double? countInMarker = isCountIn
          ? ((currentTick / meter.pulseTicks).floor() *
                        meter.pulseTicks /
                        totalTicks)
                    .clamp(0.0, 1.0) *
                timelineWidth
          : null;
      final List<double> tapPositions = <double>[
        if (exercise != null)
          for (final RhythmTap tap in taps)
            (tap.tick / totalTicks).clamp(0.0, 1.0) * timelineWidth,
      ];
      return SizedBox(
        height: height,
        width: width,
        child: CustomPaint(
          painter: _DictationTimelinePainter(
            palette: context.studio,
            meter: meter,
            bars: totalTicks ~/ meter.measureTicks,
            gridStepTicks: exercise?.shortestDurationTicks ?? 240,
            targetPositions: normalizedTargets,
            tapPositions:
                phase == RhythmExercisePhase.answering ||
                    phase == RhythmExercisePhase.result
                ? tapPositions
                : const <double>[],
            playhead: playhead,
            countInMarker: countInMarker,
            phase: phase,
          ),
        ),
      );
    },
  );
}

class _DictationTimelinePainter extends CustomPainter {
  const _DictationTimelinePainter({
    required this.palette,
    required this.meter,
    required this.bars,
    required this.gridStepTicks,
    required this.targetPositions,
    required this.tapPositions,
    required this.playhead,
    required this.countInMarker,
    required this.phase,
  });

  final StudioPalette palette;
  final TimeSignature meter;
  final int bars;
  final int gridStepTicks;
  final List<double> targetPositions;
  final List<double> tapPositions;
  final double playhead;
  final double? countInMarker;
  final RhythmExercisePhase phase;

  @override
  void paint(Canvas canvas, Size size) {
    final double left = 12;
    final double right = size.width - 12;
    final double y = size.height * .58;
    final Paint line = Paint()
      ..color = palette.gridPrimary.withValues(alpha: .75)
      ..strokeWidth = 1;
    canvas.drawLine(Offset(left, y), Offset(right, y), line);
    final double totalWidth = right - left;
    final int ticksPerMeasure = meter.measureTicks;
    final int measures = math.max(1, bars);
    final int smallestSlot = math.max(1, gridStepTicks);
    final int totalTicks = ticksPerMeasure * measures;
    for (var tick = 0; tick <= totalTicks; tick += smallestSlot) {
      final double x = left + totalWidth * tick / totalTicks;
      final bool barLine = tick % ticksPerMeasure == 0;
      final bool pulseLine = tick % meter.pulseTicks == 0;
      final double length = barLine
          ? 38
          : pulseLine
          ? 24
          : 12;
      final Paint tickPaint = Paint()
        ..color = palette.gridPrimary.withValues(
          alpha: barLine
              ? .68
              : pulseLine
              ? .53
              : .28,
        )
        ..strokeWidth = 1;
      canvas.drawLine(
        Offset(x, y - length / 2),
        Offset(x, y + length / 2),
        tickPaint,
      );
      if (pulseLine && tick < totalTicks) {
        final int beatInBar = (tick % ticksPerMeasure) ~/ meter.pulseTicks;
        final String label = '${beatInBar + 1}';
        final TextPainter painter = TextPainter(
          text: TextSpan(
            text: label,
            style: TextStyle(
              color: palette.textSecondary,
              fontSize: 13,
              fontWeight: barLine ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        painter.paint(canvas, Offset(x - painter.width / 2, y - 48));
      }
    }

    for (final double x in targetPositions) {
      final Offset center = Offset(left + x, y);
      final Path diamond = Path()
        ..moveTo(center.dx, center.dy - 6)
        ..lineTo(center.dx + 6, center.dy)
        ..lineTo(center.dx, center.dy + 6)
        ..lineTo(center.dx - 6, center.dy)
        ..close();
      canvas.drawPath(diamond, Paint()..color = palette.textSecondary);
    }
    for (final double x in tapPositions) {
      canvas.drawCircle(
        Offset(left + x, y),
        4.2,
        Paint()..color = palette.textPrimary,
      );
    }
    if (countInMarker != null) {
      _drawGlowingDiamond(canvas, Offset(left + countInMarker!, y), palette);
    } else if (playhead >= 0) {
      final double x = left + totalWidth * playhead;
      canvas.drawLine(
        Offset(x, y - 38),
        Offset(x, y + 38),
        Paint()
          ..color = palette.textPrimary.withValues(alpha: .85)
          ..strokeWidth = 1.4,
      );
      canvas.drawCircle(Offset(x, y), 4, Paint()..color = palette.textPrimary);
    }
  }

  static void _drawGlowingDiamond(
    Canvas canvas,
    Offset center,
    StudioPalette palette,
  ) {
    final Path diamond = Path()
      ..moveTo(center.dx, center.dy - 7)
      ..lineTo(center.dx + 7, center.dy)
      ..lineTo(center.dx, center.dy + 7)
      ..lineTo(center.dx - 7, center.dy)
      ..close();
    canvas.drawPath(
      diamond,
      Paint()
        ..color = palette.textPrimary.withValues(alpha: .58)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
    );
    canvas.drawPath(diamond, Paint()..color = palette.textPrimary);
  }

  @override
  bool shouldRepaint(covariant _DictationTimelinePainter oldDelegate) =>
      oldDelegate.meter != meter ||
      oldDelegate.bars != bars ||
      oldDelegate.gridStepTicks != gridStepTicks ||
      oldDelegate.playhead != playhead ||
      oldDelegate.countInMarker != countInMarker ||
      oldDelegate.phase != phase ||
      !listEquals(oldDelegate.tapPositions, tapPositions) ||
      !listEquals(oldDelegate.targetPositions, targetPositions);
}

class _SpacePrompt extends StatelessWidget {
  const _SpacePrompt({required this.active});

  final bool active;

  @override
  Widget build(BuildContext context) {
    final StudioPalette palette = context.studio;
    return AnimatedContainer(
      duration: AppDurations.normal,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: active ? palette.selectedOverlay : palette.surface,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(
          color: active ? palette.borderStrong : palette.border,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: palette.surfaceElevated,
              borderRadius: BorderRadius.circular(AppRadii.sm),
              border: Border.all(color: palette.borderStrong),
            ),
            child: Text(
              'SPACE',
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: active ? palette.textPrimary : palette.textSecondary,
                letterSpacing: 1,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                active ? 'Press Space in the rhythm' : 'Repeat the rhythm',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              Text(
                'A press registers once · no auto-repeat',
                style: Theme.of(context).textTheme.labelSmall
                    ?.copyWith(letterSpacing: 0),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _InputTrack extends StatelessWidget {
  const _InputTrack({required this.state});

  final RhythmDictationState state;

  @override
  Widget build(BuildContext context) {
    final StudioPalette palette = context.studio;
    final RhythmExercise? exercise = state.exercise;
    final _RhythmTimelineRange timeline = _rhythmTimelineRange(
      exercise,
      state.taps,
    );
    return AppCard(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      child: Row(
        children: <Widget>[
          Icon(Icons.circle, size: 8, color: palette.textPrimary),
          const SizedBox(width: AppSpacing.sm),
          Text('Your input', style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(width: AppSpacing.lg),
          Expanded(
            child: SizedBox(
              height: 28,
              child: CustomPaint(
                painter: _InputTrackPainter(
                  palette: palette,
                  taps: state.taps,
                  exercise: state.exercise,
                  result: state.evaluation,
                  timelineStartTick: timeline.startTick,
                  timelineEndTick: timeline.endTick,
                ),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Text(
            'Presses: ${state.taps.length}',
            style: Theme.of(context).textTheme.labelMedium,
          ),
        ],
      ),
    );
  }
}

class _InputTrackPainter extends CustomPainter {
  const _InputTrackPainter({
    required this.palette,
    required this.taps,
    required this.exercise,
    required this.result,
    required this.timelineStartTick,
    required this.timelineEndTick,
  });

  final StudioPalette palette;
  final List<RhythmTap> taps;
  final RhythmExercise? exercise;
  final RhythmEvaluation? result;
  final double timelineStartTick;
  final double timelineEndTick;

  @override
  void paint(Canvas canvas, Size size) {
    final double y = size.height / 2;
    canvas.drawLine(
      Offset.zero.translate(0, y),
      Offset(size.width, y),
      Paint()
        ..color = palette.gridPrimary.withValues(alpha: .65)
        ..strokeWidth = 1,
    );
    final RhythmExercise? current = exercise;
    if (current == null) return;
    final int phraseTicks = current.phraseTicks;
    if (phraseTicks <= 0) return;
    const double inset = 5;
    final double trackWidth = math.max(0, size.width - inset * 2);
    final double timelineLength = math.max(
      1,
      timelineEndTick - timelineStartTick,
    );
    double xAt(double tick) =>
        inset + (tick - timelineStartTick) / timelineLength * trackWidth;
    for (final RhythmTap tap in taps) {
      canvas.drawCircle(
        Offset(xAt(tap.tick - current.responseStartTick), y),
        4.1,
        Paint()..color = palette.textPrimary,
      );
    }
    if (result != null) {
      for (final RhythmMatch match in result!.matches) {
        canvas.drawCircle(
          Offset(
            xAt((match.expectedTick - current.responseStartTick).toDouble()),
            y,
          ),
          7,
          Paint()
            ..color = palette.textPrimary.withValues(alpha: .55)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _InputTrackPainter oldDelegate) =>
      oldDelegate.taps.length != taps.length ||
      oldDelegate.result != result ||
      oldDelegate.exercise != exercise ||
      oldDelegate.timelineStartTick != timelineStartTick ||
      oldDelegate.timelineEndTick != timelineEndTick;
}

_RhythmTimelineRange _rhythmTimelineRange(
  RhythmExercise? exercise,
  List<RhythmTap> taps,
) {
  if (exercise == null) return const _RhythmTimelineRange(0, 1);
  final List<double> offsets = <double>[
    for (final RhythmTap tap in taps) tap.tick - exercise.responseStartTick,
  ];
  final double start = offsets.fold<double>(
    0,
    (double current, double offset) => math.min(current, offset),
  );
  final double end = offsets.fold<double>(
    exercise.phraseTicks.toDouble(),
    (double current, double offset) => math.max(current, offset),
  );
  return _RhythmTimelineRange(start, end);
}

final class _RhythmTimelineRange {
  const _RhythmTimelineRange(this.startTick, this.endTick);

  final double startTick;
  final double endTick;
}

class _ResultPanel extends StatelessWidget {
  const _ResultPanel({required this.state, required this.controller});

  final RhythmDictationState state;
  final RhythmDictationController controller;

  @override
  Widget build(BuildContext context) {
    final RhythmEvaluation result = state.evaluation!;
    final RhythmExercise? exercise = state.exercise;
    final StudioPalette palette = context.studio;
    final List<double> responseOffsets = <double>[
      for (final RhythmTap tap in state.taps)
        tap.tick - (exercise?.responseStartTick ?? 0),
    ];
    final _RhythmTimelineRange timeline = _rhythmTimelineRange(
      exercise,
      state.taps,
    );
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        children: <Widget>[
          LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              final bool compact = constraints.maxWidth < 760;
              final Widget score = Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(
                    result.scorePercent >= 70
                        ? Icons.check_circle_outline_rounded
                        : Icons.adjust_rounded,
                    size: 34,
                    color: result.scorePercent >= 70
                        ? palette.success
                        : palette.textSecondary,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        _ExerciseWorkspace._resultTitle(result),
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        'You got ${result.correctHits} of ${exercise?.targetOnsets.length ?? result.correctHits} hits  ·  ${result.scorePercent}%',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ],
              );
              final Widget metrics = Wrap(
                spacing: AppSpacing.lg,
                runSpacing: AppSpacing.xs,
                children: <Widget>[
                  _ResultMetric('Matched', '${result.correctHits}'),
                  _ResultMetric('Early', '${result.earlyCount}'),
                  _ResultMetric('Late', '${result.lateCount}'),
                  _ResultMetric('Missed', '${result.missedTicks.length}'),
                  _ResultMetric('Extra', '${result.extraTaps.length}'),
                ],
              );
              return compact
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        score,
                        const SizedBox(height: AppSpacing.md),
                        metrics,
                      ],
                    )
                  : Row(
                      children: <Widget>[
                        Expanded(child: score),
                        const _VerticalRule(),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(flex: 2, child: metrics),
                      ],
                    );
            },
          ),
          if (exercise != null) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            Divider(color: palette.border.withValues(alpha: .7), height: 1),
            const SizedBox(height: AppSpacing.sm),
            _ComparisonRhythmRow(
              label: 'Original rhythm',
              markers: exercise.targetOnsets,
              timelineStartTick: timeline.startTick,
              timelineEndTick: timeline.endTick,
              hollow: false,
            ),
            const SizedBox(height: AppSpacing.xs),
            _ComparisonRhythmRow(
              label: 'Your response',
              markers: responseOffsets,
              timelineStartTick: timeline.startTick,
              timelineEndTick: timeline.endTick,
              hollow: true,
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: <Widget>[
              AppButton(
                label: 'Try again',
                icon: Icons.replay_rounded,
                onPressed: () => controller.startExercise(replay: true),
              ),
              AppButton(
                label: 'Next exercise',
                icon: Icons.arrow_forward_rounded,
                variant: AppButtonVariant.primary,
                onPressed: () {
                  controller.nextExercise();
                  unawaited(controller.startExercise());
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ComparisonRhythmRow extends StatelessWidget {
  const _ComparisonRhythmRow({
    required this.label,
    required this.markers,
    required this.timelineStartTick,
    required this.timelineEndTick,
    required this.hollow,
  });

  final String label;
  final List<num> markers;
  final double timelineStartTick;
  final double timelineEndTick;
  final bool hollow;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 26,
    child: Row(
      children: <Widget>[
        SizedBox(
          width: 122,
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelSmall,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: CustomPaint(
            painter: _ComparisonRhythmPainter(
              palette: context.studio,
              markers: markers,
              timelineStartTick: timelineStartTick,
              timelineEndTick: timelineEndTick,
              hollow: hollow,
            ),
          ),
        ),
      ],
    ),
  );
}

class _ComparisonRhythmPainter extends CustomPainter {
  const _ComparisonRhythmPainter({
    required this.palette,
    required this.markers,
    required this.timelineStartTick,
    required this.timelineEndTick,
    required this.hollow,
  });

  final StudioPalette palette;
  final List<num> markers;
  final double timelineStartTick;
  final double timelineEndTick;
  final bool hollow;

  @override
  void paint(Canvas canvas, Size size) {
    final double centerY = size.height / 2;
    final Paint line = Paint()
      ..color = palette.gridPrimary.withValues(alpha: .85)
      ..strokeWidth = 1;
    canvas.drawLine(
      Offset.zero.translate(0, centerY),
      Offset(size.width, centerY),
      line,
    );
    for (final num marker in markers) {
      final double ratio =
          (marker - timelineStartTick) /
          math.max(1, timelineEndTick - timelineStartTick);
      if (ratio < 0 || ratio > 1) continue;
      const double inset = 5;
      final Offset center = Offset(
        inset + (size.width - inset * 2) * ratio,
        centerY,
      );
      canvas.drawLine(
        Offset(center.dx, centerY - 5),
        Offset(center.dx, centerY + 5),
        line,
      );
      canvas.drawCircle(
        center,
        3.5,
        Paint()
          ..color = palette.textPrimary
          ..style = hollow ? PaintingStyle.stroke : PaintingStyle.fill
          ..strokeWidth = 1.5,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ComparisonRhythmPainter oldDelegate) =>
      oldDelegate.palette != palette ||
      oldDelegate.markers != markers ||
      oldDelegate.timelineStartTick != timelineStartTick ||
      oldDelegate.timelineEndTick != timelineEndTick ||
      oldDelegate.hollow != hollow;
}

class _ResultMetric extends StatelessWidget {
  const _ResultMetric(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      Text(label, style: Theme.of(context).textTheme.labelSmall),
      Text(value, style: Theme.of(context).textTheme.titleSmall),
    ],
  );
}

class _SettingsValue extends StatelessWidget {
  const _SettingsValue({
    required this.label,
    required this.value,
    required this.icon,
    required this.onPressed,
  });

  final String label;
  final String value;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Material(
    color: context.studio.surface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadii.md),
      side: BorderSide(color: context.studio.border),
    ),
    child: InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(AppRadii.md),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: AppSpacing.xs,
        ),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(label, style: Theme.of(context).textTheme.labelMedium),
                  Text(value, style: Theme.of(context).textTheme.bodyMedium),
                ],
              ),
            ),
            Icon(icon, size: 19, color: context.studio.textSecondary),
          ],
        ),
      ),
    ),
  );
}

class _MidiInputSetting extends StatefulWidget {
  const _MidiInputSetting({required this.state, required this.controller});

  final RhythmDictationState state;
  final RhythmDictationController controller;

  @override
  State<_MidiInputSetting> createState() => _MidiInputSettingState();
}

class _MidiInputSettingState extends State<_MidiInputSetting> {
  Timer? _midiFlashTimer;
  bool _midiFlash = false;

  @override
  void didUpdateWidget(covariant _MidiInputSetting oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Only a parsed MIDI Note On should flash the device indicator. Some
    // controllers also emit clock/active-sensing traffic while idle.
    if (oldWidget.state.midiNoteOnActivity != widget.state.midiNoteOnActivity) {
      _midiFlashTimer?.cancel();
      setState(() => _midiFlash = true);
      _midiFlashTimer = Timer(const Duration(milliseconds: 100), () {
        if (mounted) setState(() => _midiFlash = false);
      });
    }
  }

  @override
  void dispose() {
    _midiFlashTimer?.cancel();
    super.dispose();
  }

  Future<void> _showDeviceMenu(TapDownDetails details) async {
    final List<MidiInputDevice> devices = await widget.controller
        .refreshMidiDevices();
    if (!mounted) return;
    final Size screen = MediaQuery.sizeOf(context);
    final Offset point = details.globalPosition;
    final MidiInputDevice? selected = await showMenu<MidiInputDevice>(
      context: context,
      position: RelativeRect.fromLTRB(
        point.dx,
        point.dy,
        screen.width - point.dx,
        screen.height - point.dy,
      ),
      color: context.studio.surfaceElevated,
      elevation: 8,
      items: devices.isEmpty
          ? <PopupMenuEntry<MidiInputDevice>>[
              const PopupMenuItem<MidiInputDevice>(
                enabled: false,
                child: Text('No MIDI input devices found'),
              ),
            ]
          : <PopupMenuEntry<MidiInputDevice>>[
              for (final MidiInputDevice device in devices)
                PopupMenuItem<MidiInputDevice>(
                  value: device,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(
                        widget.state.midiDeviceId == device.id
                            ? Icons.radio_button_checked_rounded
                            : Icons.piano_rounded,
                        size: 16,
                        color: widget.state.midiDeviceId == device.id
                            ? context.studio.textPrimary
                            : context.studio.textSecondary,
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Text(device.name),
                      if (widget.state.midiDeviceId == device.id) ...<Widget>[
                        const SizedBox(width: AppSpacing.md),
                        Icon(
                          Icons.check_rounded,
                          size: 15,
                          color: context.studio.textPrimary,
                        ),
                      ],
                    ],
                  ),
                ),
            ],
    );
    if (selected != null && mounted) {
      await widget.controller.connectMidi(deviceId: selected.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final StudioPalette palette = context.studio;
    final bool connected = widget.state.midiConnected;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onSecondaryTapDown: _showDeviceMenu,
      child: Tooltip(
        message: 'Left-click to connect · right-click to choose a device',
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: Material(
            color: palette.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadii.md),
              side: BorderSide(color: palette.border),
            ),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => widget.controller.connectMidi(),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: AppSpacing.xs,
                ),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            connected
                                ? (widget.state.midiDeviceName ?? 'MIDI input')
                                : 'MIDI input',
                            style: Theme.of(context).textTheme.labelMedium,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            connected ? 'Connected' : 'Connect device',
                            style: Theme.of(context).textTheme.bodyMedium,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    Container(
                      width: 32,
                      height: 32,
                      alignment: Alignment.center,
                      child: Icon(
                        connected
                            ? Icons.piano_rounded
                            : Icons.piano_off_rounded,
                        size: 19,
                        color: _midiFlash
                            ? palette.textPrimary
                            : palette.textSecondary,
                        shadows: _midiFlash
                            ? <Shadow>[
                                Shadow(
                                  color: palette.textPrimary.withValues(
                                    alpha: .28,
                                  ),
                                  blurRadius: 3,
                                ),
                                Shadow(
                                  color: palette.textPrimary.withValues(
                                    alpha: .32,
                                  ),
                                  blurRadius: 1.3,
                                ),
                              ]
                            : null,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MidiTimingCalibration extends StatelessWidget {
  const _MidiTimingCalibration({required this.state, required this.controller});

  final RhythmDictationState state;
  final RhythmDictationController controller;

  @override
  Widget build(BuildContext context) {
    final bool canCalibrate =
        !state.isPlaying &&
        !state.midiCalibrationAppliedToLastTake &&
        (state.evaluation?.matches.length ?? 0) >= 4;
    final bool canAdjust = !state.isPlaying;
    return _SettingBlock(
      title: 'MIDI timing',
      child: Column(
        children: <Widget>[
          _StepperSetting(
            label: 'Input offset',
            value: '${state.midiInputCompensationMs} ms',
            enabled: canAdjust,
            onDecrease: () => controller.adjustMidiInputCompensation(-5),
            onIncrease: () => controller.adjustMidiInputCompensation(5),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: canCalibrate
                  ? () {
                      final int? applied = controller
                          .calibrateMidiInputFromLastTake();
                      if (applied == null || !context.mounted) return;
                      final String sign = applied > 0 ? '+' : '';
                      ScaffoldMessenger.of(context)
                        ..hideCurrentSnackBar()
                        ..showSnackBar(
                          SnackBar(
                            content: Text(
                              'MIDI input offset adjusted by $sign$applied ms. Try another take to check.',
                            ),
                            duration: const Duration(seconds: 3),
                          ),
                        );
                    }
                  : null,
              icon: const Icon(Icons.tune_rounded, size: 16),
              label: const Text('Align to last take'),
            ),
          ),
          Text(
            'Positive offset records MIDI hits earlier.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: context.studio.textDisabled,
              letterSpacing: 0,
            ),
          ),
        ],
      ),
    );
  }
}

class _SettingBlock extends StatelessWidget {
  const _SettingBlock({
    required this.title,
    required this.child,
    this.trailing,
  });

  final String title;
  final String? trailing;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.sm,
      AppSpacing.xs,
      AppSpacing.sm,
      AppSpacing.xxs,
    ),
    decoration: BoxDecoration(
      color: context.studio.surface,
      borderRadius: BorderRadius.circular(AppRadii.md),
      border: Border.all(color: context.studio.border),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(title, style: Theme.of(context).textTheme.labelLarge),
            ),
            if (trailing != null)
              Text(trailing!, style: Theme.of(context).textTheme.labelMedium),
          ],
        ),
        child,
      ],
    ),
  );
}

class _DurationToggle extends StatelessWidget {
  const _DurationToggle({
    required this.duration,
    required this.selected,
    required this.enabled,
    required this.onPressed,
    this.label,
  });

  final RhythmDuration? duration;
  final bool selected;
  final bool enabled;
  final VoidCallback onPressed;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final String text = label ?? duration!.label;
    return SizedBox(
      width: 112,
      child: InkWell(
        onTap: enabled ? onPressed : null,
        borderRadius: BorderRadius.circular(AppRadii.sm),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxs),
          child: Row(
            children: <Widget>[
              SizedBox(
                width: 22,
                height: 22,
                child: Checkbox(
                  value: selected,
                  onChanged: enabled ? (_) => onPressed() : null,
                  visualDensity: VisualDensity.compact,
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Flexible(
                child: Text(
                  text,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SwitchSetting extends StatelessWidget {
  const _SwitchSetting({
    required this.label,
    required this.value,
    required this.enabled,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Row(
    children: <Widget>[
      Expanded(
        child: Text(label, style: Theme.of(context).textTheme.bodySmall),
      ),
      Switch.adaptive(value: value, onChanged: enabled ? onChanged : null),
    ],
  );
}

class _StepperSetting extends StatelessWidget {
  const _StepperSetting({
    required this.label,
    required this.value,
    required this.enabled,
    required this.onDecrease,
    required this.onIncrease,
  });

  final String label;
  final String value;
  final bool enabled;
  final VoidCallback onDecrease;
  final VoidCallback onIncrease;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxs),
    child: Row(
      children: <Widget>[
        Expanded(
          child: Text(label, style: Theme.of(context).textTheme.bodySmall),
        ),
        AppIconButton(
          icon: Icons.remove_rounded,
          tooltip: 'Decrease $label',
          size: 30,
          iconSize: 17,
          onPressed: enabled ? onDecrease : null,
        ),
        SizedBox(
          width: 42,
          child: Text(
            value,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.labelLarge,
          ),
        ),
        AppIconButton(
          icon: Icons.add_rounded,
          tooltip: 'Increase $label',
          size: 30,
          iconSize: 17,
          onPressed: enabled ? onIncrease : null,
        ),
      ],
    ),
  );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.label);

  final String label;

  @override
  Widget build(BuildContext context) =>
      Text(label, style: StudioTypography.overline(context.studio));
}

class _PanelDivider extends StatelessWidget {
  const _PanelDivider();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
    child: Divider(height: 1, color: context.studio.border),
  );
}

class _VerticalRule extends StatelessWidget {
  const _VerticalRule();

  @override
  Widget build(BuildContext context) => Container(
    width: 1,
    height: 42,
    margin: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
    color: context.studio.border,
  );
}
