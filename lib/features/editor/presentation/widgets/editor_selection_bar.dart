import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/widgets/app_dropdown.dart';
import '../../domain/entities/grid_subdivision.dart';
import '../controllers/editor_controller.dart';
import 'editor_choices.dart';
import 'editor_structure_bar.dart';

/// Lower control panel for measure position and grid subdivision.
class EditorSelectionBar extends ConsumerWidget {
  const EditorSelectionBar({
    super.key,
    required this.onGridChanged,
    required this.onGridModeChanged,
    this.sheetView = false,
    this.onNavigateToSection,
  });

  final ValueChanged<GridSubdivision> onGridChanged;
  final ValueChanged<GridMode> onGridModeChanged;
  final bool sheetView;
  final ValueChanged<String>? onNavigateToSection;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (sheetView) {
      return EditorStructureBar(onNavigate: onNavigateToSection ?? (_) {});
    }
    final StudioPalette palette = context.studio;
    final state = ref.watch(editorControllerProvider);
    final String measure =
        '${(state.selectedMeasureIndex + 1).toString().padLeft(2, '0')} / '
        '${state.pattern.measureCount.toString().padLeft(2, '0')}';
    const List<GridSubdivision> subdivisions = <GridSubdivision>[
      GridSubdivision.quarter,
      GridSubdivision.eighth,
      GridSubdivision.sixteenth,
      GridSubdivision.thirtySecond,
      GridSubdivision.sixtyFourth,
    ];

    void scrollSubdivision(int direction) {
      final int currentIndex = subdivisions.indexOf(
        state.grid.straightEquivalent,
      );
      final int nextIndex = (currentIndex + direction).clamp(
        0,
        subdivisions.length - 1,
      );
      final GridSubdivision subdivision = subdivisions[nextIndex];
      onGridChanged(
        state.grid.isTriplet ? subdivision.tripletEquivalent : subdivision,
      );
    }

    void scrollMode(int direction) {
      onGridModeChanged(direction > 0 ? GridMode.triplet : GridMode.straight);
    }

    return Container(
      width: double.infinity,
      margin: EdgeInsets.symmetric(horizontal: context.isCompact ? 10 : 22),
      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 3),
      decoration: BoxDecoration(
        color: palette.surface,
        border: Border.all(color: palette.border),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: <Widget>[
          Container(
            height: 34,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              border: Border.all(color: palette.borderStrong),
              borderRadius: BorderRadius.circular(7),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  'MEASURE',
                  style: StudioTypography.overline(
                    palette,
                    color: palette.textSecondary,
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  measure,
                  style: StudioTypography.figure(palette, size: 12),
                ),
              ],
            ),
          ),
          AppDropdown<GridSubdivision>(
            value: state.grid.straightEquivalent,
            items: EditorChoices.grids,
            onSelected: (GridSubdivision subdivision) {
              onGridChanged(
                state.grid.isTriplet
                    ? subdivision.tripletEquivalent
                    : subdivision,
              );
            },
            tooltip: 'Grid subdivision',
            eyebrow: 'GRID',
            minWidth: 140,
            triggerHeight: 34,
            autoCloseOnExit: true,
            onScroll: scrollSubdivision,
          ),
          AppDropdown<GridMode>(
            value: state.grid.isTriplet ? GridMode.triplet : GridMode.straight,
            items: EditorChoices.gridModes,
            onSelected: onGridModeChanged,
            tooltip: 'Grid mode',
            eyebrow: 'MODE',
            minWidth: 140,
            triggerHeight: 34,
            autoCloseOnExit: true,
            onScroll: scrollMode,
          ),
        ],
      ),
    );
  }
}
