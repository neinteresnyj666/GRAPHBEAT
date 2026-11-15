import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import '../../editor/domain/entities/musical_time.dart';
import '../../editor/domain/entities/time_signature.dart';
import '../../editor/presentation/widgets/measure_time_menu.dart';
import 'standalone_metronome_controller.dart';

/// A separate in-app workspace for practicing against the shared Web Audio
/// clock. The editor remains mounted behind this route with its tab state intact.
class StandaloneMetronomeScreen extends ConsumerStatefulWidget {
  const StandaloneMetronomeScreen({super.key});

  @override
  ConsumerState<StandaloneMetronomeScreen> createState() =>
      _StandaloneMetronomeScreenState();
}

class _StandaloneMetronomeScreenState
    extends ConsumerState<StandaloneMetronomeScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _swing = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 500),
  );

  @override
  void initState() {
    super.initState();
    unawaited(ref.read(standaloneMetronomeProvider.notifier).warmUp());
  }

  @override
  void dispose() {
    _swing.dispose();
    super.dispose();
  }

  Future<void> _chooseMeter(StandaloneMetronomeState state) async {
    await showMeasureTimeMenu(
      context: context,
      globalPosition: Offset.zero,
      selected: state.timeSignature,
      onSelected: ref
          .read(standaloneMetronomeProvider.notifier)
          .setTimeSignature,
    );
  }

  void _syncSwing(
    StandaloneMetronomeState? previous,
    StandaloneMetronomeState next,
  ) {
    if (previous?.tempo != next.tempo ||
        previous?.beatsPerMeasure != next.beatsPerMeasure ||
        previous?.timeSignature != next.timeSignature) {
      final int beatTicks = math.max(
        1,
        next.timeSignature.measureTicks ~/ next.beatsPerMeasure,
      );
      final int beatDuration =
          (60000 * beatTicks / MusicalTime.ticksPerQuarterNote / next.tempo)
              .round();
      _swing.duration = Duration(milliseconds: math.max(80, beatDuration));
    }
    if (previous?.playing != next.playing) {
      if (next.playing) {
        _swing.repeat(reverse: true);
      } else {
        _swing.stop();
        _swing.value = 0;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final StandaloneMetronomeState state = ref.watch(
      standaloneMetronomeProvider,
    );
    ref.listen<StandaloneMetronomeState>(
      standaloneMetronomeProvider,
      _syncSwing,
    );
    final StudioPalette palette = context.studio;
    final bool compact = MediaQuery.sizeOf(context).width < 1080;

    return PopScope<void>(
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) return;
        final current = ref.read(standaloneMetronomeProvider);
        if (current.playing || current.busy) {
          ref.read(standaloneMetronomeProvider.notifier).stop();
        }
      },
      child: Focus(
        autofocus: true,
        onKeyEvent: (FocusNode node, KeyEvent event) {
          if (event is! KeyDownEvent) return KeyEventResult.ignored;
          if (event.logicalKey == LogicalKeyboardKey.space) {
            ref.read(standaloneMetronomeProvider.notifier).togglePlayback();
            return KeyEventResult.handled;
          }
          if (event.logicalKey == LogicalKeyboardKey.escape) {
            Navigator.of(context).maybePop();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: Scaffold(
          backgroundColor: palette.background,
          body: SafeArea(
            child: StudioBackdrop(
              child: Column(
                children: <Widget>[
                  _MetronomeHeader(
                    onBack: () => Navigator.of(context).maybePop(),
                  ),
                  Expanded(
                    child: compact
                        ? _buildCompactWorkspace(state)
                        : _buildWideWorkspace(state),
                  ),
                  _buildTransport(state),
                  if (state.error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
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
      ),
    );
  }

  Widget _buildWideWorkspace(StandaloneMetronomeState state) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double sideWidth = (constraints.maxWidth * .245)
            .clamp(292.0, 370.0)
            .toDouble();
        return Padding(
          padding: const EdgeInsets.fromLTRB(28, 22, 28, 18),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              SizedBox(width: sideWidth, child: _buildTempoPanel(state)),
              const SizedBox(width: AppSpacing.xl),
              Expanded(child: _buildDial(state, constraints.maxHeight)),
              const SizedBox(width: AppSpacing.xl),
              SizedBox(width: sideWidth, child: _buildOptionsPanel(state)),
            ],
          ),
        );
      },
    );
  }

  Widget _buildCompactWorkspace(StandaloneMetronomeState state) =>
      LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) =>
            SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                children: <Widget>[
                  SizedBox(
                    width: double.infinity,
                    height: 520,
                    child: _buildDial(state, constraints.maxHeight),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  _buildTempoPanel(state),
                  const SizedBox(height: AppSpacing.md),
                  _buildOptionsPanel(state),
                ],
              ),
            ),
      );

  Widget _buildTempoPanel(StandaloneMetronomeState state) => AppCard(
    padding: const EdgeInsets.all(AppSpacing.lg),
    child: SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const _SectionLabel('PRESETS'),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: <Widget>[
              for (final TimeSignature signature in const <TimeSignature>[
                TimeSignature.threeFour,
                TimeSignature.fourFour,
                TimeSignature.fiveFour,
                TimeSignature.sixEight,
              ])
                _MeterChip(
                  label: signature.label,
                  selected: signature == state.timeSignature,
                  onPressed: () => ref
                      .read(standaloneMetronomeProvider.notifier)
                      .setTimeSignature(signature),
                ),
              _MeterChip(
                label: 'CUSTOM',
                icon: Icons.add_rounded,
                selected: false,
                onPressed: () => _chooseMeter(state),
              ),
            ],
          ),
          const _SectionDivider(),
          const _SectionLabel('TEMPO'),
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: <Widget>[
              _OutlinedSquareButton(
                icon: Icons.remove_rounded,
                tooltip: 'Decrease tempo',
                onPressed: state.tempo > MusicalTime.minTempo
                    ? () => ref
                          .read(standaloneMetronomeProvider.notifier)
                          .setTempo(state.tempo - 1)
                    : null,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _TempoNumber(
                  tempo: state.tempo,
                  onSubmitted: ref
                      .read(standaloneMetronomeProvider.notifier)
                      .setTempo,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              _OutlinedSquareButton(
                icon: Icons.add_rounded,
                tooltip: 'Increase tempo',
                onPressed: state.tempo < MusicalTime.maxTempo
                    ? () => ref
                          .read(standaloneMetronomeProvider.notifier)
                          .setTempo(state.tempo + 1)
                    : null,
              ),
            ],
          ),
          Text(
            'BPM  ·  ${MusicalTime.minTempo}–${MusicalTime.maxTempo}',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.labelSmall,
          ),
          Slider(
            value: state.tempo.toDouble(),
            min: MusicalTime.minTempo.toDouble(),
            max: MusicalTime.maxTempo.toDouble(),
            onChanged: (double value) => ref
                .read(standaloneMetronomeProvider.notifier)
                .setTempo(value.round()),
          ),
          const _SectionLabel('TIME SIGNATURE'),
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  state.timeSignature.label,
                  style: StudioTypography.figure(context.studio, size: 21),
                ),
              ),
              AppButton(
                label: 'Change',
                size: AppButtonSize.compact,
                onPressed: () => _chooseMeter(state),
              ),
            ],
          ),
          const _SectionDivider(),
          const _SectionLabel('SOUND'),
          const SizedBox(height: AppSpacing.sm),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              for (final MetronomeSound sound in MetronomeSound.values)
                _SoundButton(
                  sound: sound,
                  selected: sound == state.sound,
                  onPressed: () => ref
                      .read(standaloneMetronomeProvider.notifier)
                      .setSound(sound),
                ),
            ],
          ),
          const _SectionDivider(),
          Row(
            children: <Widget>[
              Icon(
                Icons.volume_down_rounded,
                size: 17,
                color: context.studio.textSecondary,
              ),
              Expanded(
                child: Slider(
                  value: state.volume,
                  min: 0,
                  max: 1,
                  onChanged: ref
                      .read(standaloneMetronomeProvider.notifier)
                      .setVolume,
                ),
              ),
              SizedBox(
                width: 38,
                child: Text(
                  '${(state.volume * 100).round()}%',
                  textAlign: TextAlign.right,
                  style: Theme.of(context).textTheme.labelMedium,
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );

  Widget _buildOptionsPanel(StandaloneMetronomeState state) => AppCard(
    padding: const EdgeInsets.all(AppSpacing.lg),
    child: SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const _SectionLabel('OPTIONS'),
          const SizedBox(height: AppSpacing.lg),
          const _SectionLabel('BEATS PER MEASURE'),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: <Widget>[
              for (var beats = 1; beats <= 6; beats++)
                _CountButton(
                  value: beats,
                  selected: state.beatsPerMeasure == beats,
                  onPressed: () => ref
                      .read(standaloneMetronomeProvider.notifier)
                      .setBeatsPerMeasure(beats),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xxl),
          const _SectionLabel('ACCENT'),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            children: <Widget>[
              for (var beat = 0; beat < state.beatsPerMeasure; beat++)
                _AccentDot(
                  index: beat,
                  accented: state.accentedBeats[beat],
                  onPressed: () => ref
                      .read(standaloneMetronomeProvider.notifier)
                      .toggleAccent(beat),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xxl),
          const _SectionLabel('MODE'),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: <Widget>[
              for (final MetronomeClickMode mode in MetronomeClickMode.values)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(right: AppSpacing.xs),
                    child: _ModeButton(
                      label: switch (mode) {
                        MetronomeClickMode.normal => 'Normal',
                        MetronomeClickMode.double => 'Double',
                        MetronomeClickMode.half => 'Half',
                      },
                      selected: state.mode == mode,
                      onPressed: () => ref
                          .read(standaloneMetronomeProvider.notifier)
                          .setMode(mode),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xxl),
          const _SectionLabel('DISPLAY'),
          const SizedBox(height: AppSpacing.sm),
          _SwitchRow(
            label: 'Visual beat',
            value: state.visualBeat,
            onChanged: ref
                .read(standaloneMetronomeProvider.notifier)
                .setVisualBeat,
          ),
          _SwitchRow(
            label: 'Sound accent',
            value: state.soundAccent,
            onChanged: ref
                .read(standaloneMetronomeProvider.notifier)
                .setSoundAccent,
          ),
        ],
      ),
    ),
  );

  Widget _buildDial(StandaloneMetronomeState state, double availableHeight) {
    final double diameter = math
        .min(520, availableHeight * .83)
        .clamp(290, 520)
        .toDouble();
    final int beatTicks = math.max(
      1,
      state.timeSignature.measureTicks ~/ state.beatsPerMeasure,
    );
    final int beatIndex =
        (state.tick / beatTicks).floor() % state.beatsPerMeasure;
    final bool accented = state.accentedBeats[beatIndex];
    final double measureProgress =
        (state.tick / state.timeSignature.measureTicks).clamp(0.0, 1.0);

    return Center(
      child: SizedBox.square(
        dimension: diameter,
        child: AnimatedBuilder(
          animation: _swing,
          builder: (BuildContext context, Widget? child) => Stack(
            fit: StackFit.expand,
            children: <Widget>[
              CustomPaint(
                painter: _MetronomeDialPainter(
                  palette: context.studio,
                  swing: state.playing ? _swing.value : 0,
                  measureProgress: measureProgress,
                  visualBeat: state.visualBeat,
                  accented: accented,
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: diameter * .17,
                child: IgnorePointer(
                  child: Column(
                    children: <Widget>[
                      Text(
                        '${state.tempo}',
                        style:
                            StudioTypography.figure(
                              context.studio,
                              size: diameter * .105,
                            ).copyWith(
                              fontWeight: FontWeight.w500,
                              letterSpacing: -1,
                            ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'BPM',
                        style: StudioTypography.overline(
                          context.studio,
                          color: context.studio.textSecondary,
                        ).copyWith(letterSpacing: 2.2),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTransport(StandaloneMetronomeState state) {
    final StudioPalette palette = context.studio;
    final controller = ref.read(standaloneMetronomeProvider.notifier);
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 0, 28, AppSpacing.lg),
      child: AppCard(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.sm,
        ),
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final bool narrow = constraints.maxWidth < 680;
            return Row(
              children: <Widget>[
                if (!narrow)
                  AppButton(
                    label: 'TAP TEMPO',
                    icon: Icons.touch_app_outlined,
                    onPressed: controller.tapTempo,
                  )
                else
                  AppIconButton(
                    icon: Icons.touch_app_outlined,
                    tooltip: 'Tap tempo',
                    onPressed: controller.tapTempo,
                  ),
                const Spacer(),
                AppIconButton(
                  icon: Icons.skip_previous_rounded,
                  tooltip: 'Previous beat',
                  onPressed: () => controller.stepBeat(-1),
                ),
                const SizedBox(width: AppSpacing.sm),
                _MainPlayButton(
                  playing: state.playing,
                  busy: state.busy,
                  onPressed: controller.togglePlayback,
                ),
                const SizedBox(width: AppSpacing.sm),
                AppIconButton(
                  icon: Icons.skip_next_rounded,
                  tooltip: 'Next beat',
                  onPressed: () => controller.stepBeat(1),
                ),
                const Spacer(),
                _LoopButton(
                  selected: state.loop,
                  onPressed: () => controller.setLoop(!state.loop),
                ),
                if (narrow) ...<Widget>[
                  const SizedBox(width: AppSpacing.xs),
                  Text(
                    'Loop',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: state.loop
                          ? palette.textPrimary
                          : palette.textSecondary,
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _MetronomeHeader extends StatelessWidget {
  const _MetronomeHeader({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final StudioPalette palette = context.studio;
    return AppToolbar(
      height: 82,
      color: Colors.transparent,
      child: Row(
        children: <Widget>[
          const StudioBrand(),
          const SizedBox(width: AppSpacing.xl),
          Container(width: 1, height: 22, color: palette.border),
          const SizedBox(width: AppSpacing.xl),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'METRONOME',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    letterSpacing: 1.2,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'PRECISE RHYTHM. ALWAYS.',
                  style: StudioTypography.overline(
                    palette,
                    color: palette.textDisabled,
                  ).copyWith(fontSize: 9, letterSpacing: .9),
                ),
              ],
            ),
          ),
          AppIconButton(
            icon: Icons.arrow_back_rounded,
            tooltip: 'Return to groove editor',
            onPressed: onBack,
            size: 38,
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) =>
      Text(text, style: StudioTypography.overline(context.studio));
}

class _SectionDivider extends StatelessWidget {
  const _SectionDivider();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
    child: Divider(
      height: 1,
      color: context.studio.border.withValues(alpha: .85),
    ),
  );
}

class _MeterChip extends StatelessWidget {
  const _MeterChip({
    required this.label,
    required this.selected,
    required this.onPressed,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => _SelectableSurface(
    selected: selected,
    onPressed: onPressed,
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (icon != null) ...<Widget>[
          Icon(icon, size: 14),
          const SizedBox(width: 4),
        ],
        Text(label, style: Theme.of(context).textTheme.labelLarge),
      ],
    ),
  );
}

class _TempoNumber extends StatefulWidget {
  const _TempoNumber({required this.tempo, required this.onSubmitted});

  final int tempo;
  final ValueChanged<int> onSubmitted;

  @override
  State<_TempoNumber> createState() => _TempoNumberState();
}

class _TempoNumberState extends State<_TempoNumber> {
  late final TextEditingController _text = TextEditingController(
    text: '${widget.tempo}',
  );
  late final FocusNode _focus = FocusNode();

  @override
  void didUpdateWidget(covariant _TempoNumber oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_focus.hasFocus && oldWidget.tempo != widget.tempo) {
      _text.text = '${widget.tempo}';
    }
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _submit(String value) {
    final int? tempo = int.tryParse(value);
    if (tempo == null) {
      _text.text = '${widget.tempo}';
      return;
    }
    widget.onSubmitted(tempo);
    _focus.unfocus();
  }

  @override
  Widget build(BuildContext context) => TextField(
    controller: _text,
    focusNode: _focus,
    keyboardType: TextInputType.number,
    textAlign: TextAlign.center,
    textInputAction: TextInputAction.done,
    inputFormatters: <TextInputFormatter>[
      FilteringTextInputFormatter.digitsOnly,
      LengthLimitingTextInputFormatter(3),
    ],
    onSubmitted: _submit,
    onTapOutside: (_) => _submit(_text.text),
    style: StudioTypography.figure(
      context.studio,
      size: 31,
    ).copyWith(fontWeight: FontWeight.w700, letterSpacing: -1),
    decoration: const InputDecoration(
      border: InputBorder.none,
      enabledBorder: InputBorder.none,
      focusedBorder: InputBorder.none,
      filled: false,
      contentPadding: EdgeInsets.zero,
      isDense: true,
    ),
  );
}

class _OutlinedSquareButton extends StatelessWidget {
  const _OutlinedSquareButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => AppCard(
    radius: AppRadii.md,
    child: SizedBox.square(
      dimension: 44,
      child: AppIconButton(
        icon: icon,
        tooltip: tooltip,
        onPressed: onPressed,
        size: 42,
      ),
    ),
  );
}

class _SoundButton extends StatelessWidget {
  const _SoundButton({
    required this.sound,
    required this.selected,
    required this.onPressed,
  });

  final MetronomeSound sound;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final IconData icon = switch (sound) {
      MetronomeSound.classic => Icons.music_note_rounded,
      MetronomeSound.kick => Icons.circle_outlined,
      MetronomeSound.snare => Icons.album_outlined,
      MetronomeSound.hiHat => Icons.graphic_eq_rounded,
    };
    return Tooltip(
      message: sound.label,
      child: _SelectableSurface(
        selected: selected,
        onPressed: onPressed,
        padding: const EdgeInsets.all(AppSpacing.sm),
        child: SizedBox(width: 31, height: 26, child: Icon(icon, size: 19)),
      ),
    );
  }
}

class _CountButton extends StatelessWidget {
  const _CountButton({
    required this.value,
    required this.selected,
    required this.onPressed,
  });

  final int value;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => _SelectableSurface(
    selected: selected,
    onPressed: onPressed,
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
    child: SizedBox(
      width: 18,
      child: Text(
        '$value',
        textAlign: TextAlign.center,
        style: StudioTypography.figure(
          context.studio,
          size: 14,
        ).copyWith(color: selected ? context.studio.background : null),
      ),
    ),
  );
}

class _AccentDot extends StatelessWidget {
  const _AccentDot({
    required this.index,
    required this.accented,
    required this.onPressed,
  });

  final int index;
  final bool accented;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final StudioPalette palette = context.studio;
    return Tooltip(
      message: 'Beat ${index + 1}${accented ? ' · accented' : ''}',
      child: Semantics(
        button: true,
        selected: accented,
        label: 'Accent beat ${index + 1}',
        child: InkWell(
          onTap: onPressed,
          customBorder: const CircleBorder(),
          splashFactory: NoSplash.splashFactory,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            width: 29,
            height: 29,
            margin: const EdgeInsets.only(right: AppSpacing.xxs),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: accented ? palette.textPrimary : palette.surface,
              border: Border.all(
                color: accented ? palette.textPrimary : palette.borderStrong,
              ),
              boxShadow: accented
                  ? <BoxShadow>[
                      BoxShadow(
                        color: palette.textPrimary.withValues(alpha: .16),
                        blurRadius: 8,
                      ),
                    ]
                  : null,
            ),
            alignment: Alignment.center,
            child: Text(
              '${index + 1}',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: accented ? palette.background : palette.textSecondary,
                fontSize: 10,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ModeButton extends StatelessWidget {
  const _ModeButton({
    required this.label,
    required this.selected,
    required this.onPressed,
  });

  final String label;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => _SelectableSurface(
    selected: selected,
    onPressed: onPressed,
    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
    child: Center(
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
          color: selected ? context.studio.background : null,
          fontSize: 11,
        ),
      ),
    ),
  );
}

class _SelectableSurface extends StatefulWidget {
  const _SelectableSurface({
    required this.selected,
    required this.onPressed,
    required this.child,
    this.padding = EdgeInsets.zero,
  });

  final bool selected;
  final VoidCallback onPressed;
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  State<_SelectableSurface> createState() => _SelectableSurfaceState();
}

class _SelectableSurfaceState extends State<_SelectableSurface> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final StudioPalette palette = context.studio;
    final bool highlighted = widget.selected || _hovered;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: widget.onPressed,
          borderRadius: BorderRadius.circular(AppRadii.md),
          splashFactory: NoSplash.splashFactory,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 130),
            padding: widget.padding,
            decoration: BoxDecoration(
              color: widget.selected
                  ? palette.textPrimary
                  : _hovered
                  ? palette.hoverOverlay
                  : palette.surface.withValues(alpha: .48),
              borderRadius: BorderRadius.circular(AppRadii.md),
              border: Border.all(
                color: highlighted ? palette.borderStrong : palette.border,
              ),
            ),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Row(
    children: <Widget>[
      Expanded(
        child: Text(label, style: Theme.of(context).textTheme.bodyMedium),
      ),
      Switch.adaptive(value: value, onChanged: onChanged),
    ],
  );
}

class _MainPlayButton extends StatelessWidget {
  const _MainPlayButton({
    required this.playing,
    required this.busy,
    required this.onPressed,
  });

  final bool playing;
  final bool busy;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final StudioPalette palette = context.studio;
    return Tooltip(
      message: playing ? 'Stop metronome (Space)' : 'Start metronome (Space)',
      child: Semantics(
        button: true,
        label: playing ? 'Stop metronome' : 'Start metronome',
        child: Material(
          color: palette.textPrimary,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: busy ? null : onPressed,
            splashFactory: NoSplash.splashFactory,
            child: SizedBox.square(
              dimension: 68,
              child: Center(
                child: busy
                    ? SizedBox.square(
                        dimension: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: palette.background,
                        ),
                      )
                    : Icon(
                        playing ? Icons.stop_rounded : Icons.play_arrow_rounded,
                        size: 34,
                        color: palette.background,
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LoopButton extends StatelessWidget {
  const _LoopButton({required this.selected, required this.onPressed});

  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final StudioPalette palette = context.studio;
    return _SelectableSurface(
      selected: selected,
      onPressed: onPressed,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(
            Icons.all_inclusive_rounded,
            size: 19,
            color: selected ? palette.background : palette.textSecondary,
          ),
          const SizedBox(width: AppSpacing.sm),
          Text(
            'Loop',
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: selected ? palette.background : palette.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _MetronomeDialPainter extends CustomPainter {
  const _MetronomeDialPainter({
    required this.palette,
    required this.swing,
    required this.measureProgress,
    required this.visualBeat,
    required this.accented,
  });

  final StudioPalette palette;
  final double swing;
  final double measureProgress;
  final bool visualBeat;
  final bool accented;

  @override
  void paint(Canvas canvas, Size size) {
    final double unit = math.min(size.width, size.height);
    final Offset center = Offset(size.width / 2, size.height / 2);
    final double outerRadius = unit * .46;
    final double dialRadius = unit * .37;
    final Paint tickPaint = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = unit * .004;

    for (var index = 0; index < 72; index++) {
      final bool major = index % 6 == 0;
      final double angle = -math.pi / 2 + index * math.pi * 2 / 72;
      final double inner = outerRadius - (major ? unit * .036 : unit * .019);
      tickPaint.color = palette.textSecondary.withValues(
        alpha: major ? .64 : .33,
      );
      canvas.drawLine(
        center + Offset(math.cos(angle) * inner, math.sin(angle) * inner),
        center +
            Offset(
              math.cos(angle) * outerRadius,
              math.sin(angle) * outerRadius,
            ),
        tickPaint,
      );
    }

    final Rect dialRect = Rect.fromCircle(center: center, radius: dialRadius);
    canvas.drawCircle(
      center,
      dialRadius,
      Paint()
        ..color = palette.borderStrong.withValues(alpha: .65)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
    canvas.drawArc(
      dialRect,
      -math.pi / 2,
      math.pi * 2 * measureProgress,
      false,
      Paint()
        ..color = palette.textPrimary.withValues(alpha: .92)
        ..style = PaintingStyle.stroke
        ..strokeWidth = unit * .014
        ..strokeCap = StrokeCap.round,
    );

    final double bodyTop = center.dy - unit * .19;
    final double bodyBottom = center.dy + unit * .015;
    final Path body = Path()
      ..moveTo(center.dx - unit * .042, bodyBottom)
      ..lineTo(center.dx - unit * .008, bodyTop + unit * .005)
      ..quadraticBezierTo(
        center.dx,
        bodyTop - unit * .012,
        center.dx + unit * .012,
        bodyTop + unit * .005,
      )
      ..lineTo(center.dx + unit * .053, bodyBottom)
      ..quadraticBezierTo(
        center.dx + unit * .056,
        bodyBottom + unit * .018,
        center.dx + unit * .034,
        bodyBottom + unit * .02,
      )
      ..lineTo(center.dx - unit * .028, bodyBottom + unit * .02)
      ..quadraticBezierTo(
        center.dx - unit * .052,
        bodyBottom + unit * .018,
        center.dx - unit * .042,
        bodyBottom,
      )
      ..close();
    canvas.drawPath(
      body,
      Paint()
        ..color = palette.textPrimary
        ..style = PaintingStyle.stroke
        ..strokeWidth = unit * .008
        ..strokeJoin = StrokeJoin.round,
    );

    final double angle = (swing - .5) * math.pi * .68 - math.pi / 2;
    final Offset pivot = Offset(center.dx, center.dy - unit * .012);
    final Offset tip =
        pivot +
        Offset(math.cos(angle) * unit * .18, math.sin(angle) * unit * .18);
    final bool beatPulse = swing > .82 || swing < .18;
    final Color armColor = visualBeat && accented && beatPulse
        ? palette.textPrimary
        : palette.textPrimary.withValues(alpha: .95);
    canvas.drawLine(
      pivot,
      tip,
      Paint()
        ..color = armColor
        ..strokeWidth = unit * .009
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(pivot, unit * .014, Paint()..color = palette.textPrimary);

    if (visualBeat && beatPulse) {
      canvas.drawCircle(
        center,
        dialRadius + unit * .025,
        Paint()
          ..color = palette.textPrimary.withValues(alpha: accented ? .12 : .07)
          ..style = PaintingStyle.stroke
          ..strokeWidth = unit * .012,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _MetronomeDialPainter oldDelegate) =>
      oldDelegate.palette != palette ||
      oldDelegate.swing != swing ||
      oldDelegate.measureProgress != measureProgress ||
      oldDelegate.visualBeat != visualBeat ||
      oldDelegate.accented != accented;
}
