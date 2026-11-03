import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_dropdown.dart';
import '../../../../core/widgets/app_icon_button.dart';
import '../../domain/entities/grid_subdivision.dart';
import '../controllers/editor_state.dart';
import 'editor_choices.dart';
import 'zoom_control.dart';

/// Secondary header for the score workspace: measure context and view controls.
class EditorScoreHeader extends StatelessWidget {
  const EditorScoreHeader({
    super.key,
    required this.state,
    required this.onGridChanged,
    required this.onAddMeasure,
    required this.onZoomIn,
    required this.onZoomOut,
    required this.onZoomReset,
  });

  final EditorState state;
  final ValueChanged<GridSubdivision> onGridChanged;
  final VoidCallback onAddMeasure;
  final VoidCallback onZoomIn;
  final VoidCallback onZoomOut;
  final VoidCallback onZoomReset;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final StudioPalette palette = theme.extension<StudioPalette>()!;
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool compact = constraints.maxWidth < 600;
        final bool showZoom = constraints.maxWidth >= 340;
        final String measure =
            '${(state.selectedMeasureIndex + 1).toString().padLeft(2, '0')} / '
            '${state.pattern.measureCount.toString().padLeft(2, '0')}';

        return SizedBox(
          height: 40,
          child: Row(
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
                    children: [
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
              const SizedBox(width: AppSpacing.sm),
              if (compact)
                AppIconButton(
                  icon: Icons.add_rounded,
                  tooltip: 'Add measure',
                  onPressed: onAddMeasure,
                  size: 38,
                )
              else
                AppButton(
                  label: 'Add measure',
                  icon: Icons.add_rounded,
                  variant: AppButtonVariant.secondary,
                  size: AppButtonSize.regular,
                  onPressed: onAddMeasure,
                ),
            ],
          ),
        );
      },
    );
  }
}
