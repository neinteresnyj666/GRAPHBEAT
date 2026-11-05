import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_typography.dart';

import '../../../../core/widgets/app_dropdown.dart';

import '../../domain/entities/grid_subdivision.dart';
import '../../domain/entities/pattern.dart';
import '../controllers/editor_state.dart';
import 'editor_choices.dart';
import 'zoom_control.dart';
import 'tempo_control.dart';
import '../../../playback/presentation/playback_controller.dart';

/// Secondary header for the score workspace: measure context and view controls.
class EditorScoreHeader extends ConsumerWidget {
  const EditorScoreHeader({
    super.key,
    required this.state,
    required this.onGridChanged,
    required this.onTempoChanged,

    required this.onZoomIn,
    required this.onZoomOut,
    required this.onZoomReset,
  });

  final EditorState state;
  final ValueChanged<GridSubdivision> onGridChanged;
  final ValueChanged<int> onTempoChanged;

  final VoidCallback onZoomIn;
  final VoidCallback onZoomOut;
  final VoidCallback onZoomReset;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final StudioPalette palette = theme.extension<StudioPalette>()!;
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool compact = constraints.maxWidth < 600;
        final bool showZoom = constraints.maxWidth >= 340;
        final String measure =
            '${(state.selectedMeasureIndex + 1).toString().padLeft(2, '0')} / '
            '${state.pattern.measureCount.toString().padLeft(2, '0')}';

        final controls = _PlaybackControls(
          state: state,
          onTempoChanged: onTempoChanged,
          palette: palette,
        );
        final settings = Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (compact)
              Expanded(
                child: Row(
                  children: <Widget>[
                    Flexible(
                      child: Text(
                        state.pattern.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontSize: 12,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Text(
                      measure,
                      style: StudioTypography.figure(
                        palette,
                        size: 10.5,
                      ).copyWith(color: palette.textSecondary),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                  ],
                ),
              )
            else ...<Widget>[
              Container(
                height: 38,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  border: Border.all(color: palette.borderStrong),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Row(
                  children: <Widget>[
                    Text(
                      'MEASURE',
                      style: TextStyle(
                        fontSize: 12,
                        color: palette.textSecondary,
                      ),
                    ),
                    const SizedBox(width: 18),
                    Text(
                      measure,
                      style: StudioTypography.figure(palette, size: 14),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 24),
              Text(
                'GRID',
                style: StudioTypography.overline(
                  palette,
                  color: palette.textDisabled,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
            ],
            AppDropdown<GridSubdivision>(
              value: state.grid,
              items: EditorChoices.grids,
              onSelected: onGridChanged,
              tooltip: 'Grid subdivision',
              eyebrow: compact ? null : 'SNAP',
              minWidth: 160,
            ),
            if (showZoom) ...<Widget>[
              const SizedBox(width: AppSpacing.sm),
              ZoomControl(
                zoomPercent: state.zoomPercent,
                onZoomOut: state.zoomPercent > 65 ? onZoomOut : null,
                onZoomIn: state.zoomPercent < 160 ? onZoomIn : null,
                onReset: onZoomReset,
                palette: palette,
              ),
            ],
          ],
        );

        return SizedBox(
          height: 40,
          child: Stack(
            alignment: Alignment.center,
            children: <Widget>[
              Align(alignment: Alignment.centerLeft, child: settings),
              Align(alignment: Alignment.center, child: controls),
              if (constraints.maxWidth >= 900)
                Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    '${state.pattern.totalNotes.toString().padLeft(2, '0')} HITS   ·   ${state.pattern.measureCount.toString().padLeft(2, '0')} MEASURES',
                    style: StudioTypography.overline(
                      palette,
                      color: palette.textSecondary,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _PlaybackControls extends ConsumerWidget {
  const _PlaybackControls({
    required this.state,
    required this.onTempoChanged,
    required this.palette,
  });

  final EditorState state;
  final ValueChanged<int> onTempoChanged;
  final StudioPalette palette;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playback = ref.watch(playbackProvider);
    final controller = ref.read(playbackProvider.notifier);
    final beat = _beatAtTick(state.pattern, playback.tick);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        IconButton(
          style: IconButton.styleFrom(
            minimumSize: const Size(40, 38),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
            side: BorderSide(color: palette.borderStrong),
          ),
          tooltip: playback.playing ? 'Stop playback' : 'Play pattern',
          onPressed: controller.toggle,
          icon: Icon(
            playback.playing || playback.busy
                ? Icons.stop_rounded
                : Icons.play_arrow_rounded,
          ),
        ),
        const SizedBox(width: 8),
        _TempoPulse(
          tempo: state.pattern.tempo,
          onTempoChanged: onTempoChanged,
          palette: palette,
          active: playback.playing && playback.click,
          beatKey: '${beat.$1}:${beat.$2}',
          downbeat: beat.$2 == 0,
        ),
        const SizedBox(width: 8),
        IconButton(
          style: IconButton.styleFrom(
            minimumSize: const Size(40, 38),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
            side: BorderSide(color: palette.borderStrong),
          ),
          tooltip: playback.click ? 'Turn metronome off' : 'Turn metronome on',
          onPressed: controller.toggleClick,
          icon: Icon(
            Icons.timer_outlined,
            size: 19,
            color: playback.click ? palette.textPrimary : null,
          ),
        ),
        IconButton(
          tooltip: 'Loop playback',
          onPressed: controller.toggleLoop,
          icon: Icon(
            Icons.repeat,
            size: 19,
            color: playback.loop ? palette.textPrimary : null,
            shadows: playback.loop
                ? <Shadow>[
                    Shadow(
                      color: palette.textPrimary.withValues(alpha: .28),
                      blurRadius: 3,
                    ),
                    Shadow(
                      color: palette.textPrimary.withValues(alpha: .32),
                      blurRadius: 1.3,
                    ),
                  ]
                : null,
          ),
        ),
      ],
    );
  }
}

/// A soft white shadow gives the tempo display a short pulse on each metronome
/// beat. Beat changes come from the audio player's playhead position.
class _TempoPulse extends StatefulWidget {
  const _TempoPulse({
    required this.tempo,
    required this.onTempoChanged,
    required this.palette,
    required this.active,
    required this.beatKey,
    required this.downbeat,
  });

  final int tempo;
  final ValueChanged<int> onTempoChanged;
  final StudioPalette palette;
  final bool active;
  final String beatKey;
  final bool downbeat;

  @override
  State<_TempoPulse> createState() => _TempoPulseState();
}

class _TempoPulseState extends State<_TempoPulse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 360),
  );

  @override
  void didUpdateWidget(covariant _TempoPulse oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.active) {
      _pulse.value = 0;
    } else if (!oldWidget.active || widget.beatKey != oldWidget.beatKey) {
      _pulse.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _pulse,
    builder: (BuildContext context, Widget? child) {
      final intensity = widget.active
          ? (1 - Curves.easeOut.transform(_pulse.value)) *
                (widget.downbeat ? 0.82 : 0.56)
          : 0.0;
      return TempoControl(
        tempo: widget.tempo,
        onChanged: widget.onTempoChanged,
        palette: widget.palette,
        pulseIntensity: intensity,
      );
    },
  );
}

(int, int) _beatAtTick(DrumPattern pattern, double tick) {
  var offset = 0;
  for (
    var measureIndex = 0;
    measureIndex < pattern.measures.length;
    measureIndex++
  ) {
    final measure = pattern.measures[measureIndex];
    final end = offset + measure.lengthTicks;
    if (tick < end || measureIndex == pattern.measures.length - 1) {
      final beat =
          ((tick - offset).clamp(0, measure.lengthTicks - 1) /
                  measure.timeSignature.pulseTicks)
              .floor();
      return (measureIndex, beat);
    }
    offset = end;
  }
  return (0, 0);
}
