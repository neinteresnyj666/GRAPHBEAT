import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/widgets/app_icon_button.dart';
import '../../domain/entities/instrument.dart';
import '../../domain/entities/measure.dart';
import '../../domain/entities/note.dart';
import '../../domain/services/rhythm_calculator.dart';
import '../controllers/editor_state.dart';
import 'articulation_menu.dart';

/// Contextual bar for the selected hit. The bar keeps its height when nothing
/// is selected, so selecting a note never shifts the grid under the pointer.
class EditorSelectionBar extends StatelessWidget {
  const EditorSelectionBar({
    super.key,
    required this.state,
    required this.onArticulationChanged,
    required this.onDeleteSelected,
  });

  final EditorState state;
  final ValueChanged<NoteArticulation> onArticulationChanged;
  final VoidCallback onDeleteSelected;

  @override
  Widget build(BuildContext context) {
    final StudioPalette palette = context.studio;
    return Container(
      height: 42,
      margin: EdgeInsets.symmetric(horizontal: context.isCompact ? 10 : 18),
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      decoration: BoxDecoration(
        color: palette.surface,
        border: Border.all(color: palette.border),
        borderRadius: BorderRadius.circular(8),
      ),
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final bool compact = constraints.maxWidth < AppBreakpoints.compact;
          final DrumNote? note = state.selectedNote;
          final DrumInstrument? instrument = state.selectedInstrument;
          final Measure? measure = state.selectionMeasure;
          if (note == null || instrument == null || measure == null) {
            return _EmptyHints(compact: compact, palette: palette);
          }

          final int measureNumber =
              state.pattern.indexOfMeasure(measure.id) + 1;
          final String position = RhythmCalculator.describeTick(
            tick: note.tick,
            timeSignature: measure.timeSignature,
            grid: state.grid,
          );
          final String detail =
              'M${measureNumber.toString().padLeft(2, '0')}  ·  $position';
          final TextStyle nameStyle = Theme.of(context).textTheme.titleSmall!
              .copyWith(fontSize: 12, color: palette.textPrimary);
          final TextStyle detailStyle = StudioTypography.figure(
            palette,
            size: 10,
          ).copyWith(color: palette.textSecondary, letterSpacing: 0.2);

          return Row(
            children: <Widget>[
              if (!compact) ...<Widget>[
                Text(
                  'SELECTED',
                  style: StudioTypography.overline(
                    palette,
                    color: palette.textDisabled,
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
              ],
              Container(
                width: 5,
                height: 5,
                decoration: BoxDecoration(
                  color: palette.accent,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: <InlineSpan>[
                      TextSpan(text: instrument.name, style: nameStyle),
                      TextSpan(text: '   $detail', style: detailStyle),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              ArticulationMenu(
                articulations: instrument.supportedArticulations,
                selected: note.articulation,
                onSelected: onArticulationChanged,
                palette: palette,
                compact: compact,
              ),
              const SizedBox(width: AppSpacing.xs),
              AppIconButton(
                icon: Icons.delete_outline_rounded,
                tooltip: 'Delete selected note',
                onPressed: onDeleteSelected,
                size: 36,
              ),
            ],
          );
        },
      ),
    );
  }
}

class _EmptyHints extends StatelessWidget {
  const _EmptyHints({required this.compact, required this.palette});

  final bool compact;
  final StudioPalette palette;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Row(
      children: <Widget>[
        Icon(Icons.touch_app_outlined, size: 15, color: palette.textDisabled),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Text(
            compact
                ? 'Tap a cell to write a hit.'
                : 'Tap a cell to write a hit. Tap a hit to shape it.',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: palette.textSecondary,
              fontSize: 11.5,
            ),
          ),
        ),
        if (!compact) ...<Widget>[
          Icon(Icons.mouse_outlined, size: 14, color: palette.textDisabled),
          const SizedBox(width: 6),
          Text(
            'Right-click for articulations',
            style: theme.textTheme.labelMedium?.copyWith(
              color: palette.textDisabled,
              fontSize: 10,
            ),
          ),
        ],
      ],
    );
  }
}
