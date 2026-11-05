import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_typography.dart';

import '../../../../core/widgets/app_dropdown.dart';

import '../../domain/entities/grid_subdivision.dart';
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
        TempoControl(
          tempo: state.pattern.tempo,
          onChanged: onTempoChanged,
          palette: palette,
        ),
        const SizedBox(width: 8),
        IconButton(
          tooltip: 'Metronome',
          isSelected: playback.click,
          onPressed: controller.toggleClick,
          icon: const Icon(Icons.timer_outlined, size: 19),
        ),
        IconButton(
          tooltip: 'Loop playback',
          isSelected: playback.loop,
          onPressed: controller.toggleLoop,
          icon: const Icon(Icons.repeat, size: 19),
        ),
      ],
    );
  }
}
