import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../domain/entities/note.dart';

/// Compact selection tools for editorial marks; command behavior stays in the
/// editor controller so each multi-note action remains one undoable edit.
class SelectedNoteTools extends StatelessWidget {
  const SelectedNoteTools({
    super.key,
    required this.selectedCount,
    required this.rollEligibleCount,
    required this.onRoll,
    required this.onGrace,
    required this.onSticking,
  });

  final int selectedCount;
  final int rollEligibleCount;
  final ValueChanged<bool> onRoll;
  final ValueChanged<bool> onGrace;
  final ValueChanged<StickingHand?> onSticking;

  @override
  Widget build(BuildContext context) {
    if (selectedCount == 0) return const SizedBox.shrink();
    final StudioPalette palette = context.studio;
    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: palette.surfaceElevated.withValues(alpha: .96),
        border: Border.all(color: palette.border),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (rollEligibleCount != selectedCount)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 7),
              child: Tooltip(
                message:
                    'Roll applies to $rollEligibleCount of $selectedCount selected notes (snare and toms only).',
                child: Text(
                  '$rollEligibleCount/$selectedCount',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: palette.textSecondary,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
              ),
            ),
          _ToolMenu(
            icon: Icons.multiline_chart_rounded,
            label: 'Roll',
            palette: palette,
            items: <_ToolOption>[
              _ToolOption(
                'Double-stroke roll',
                Icons.multiline_chart_rounded,
                () => onRoll(true),
              ),
              _ToolOption(
                'Remove roll',
                Icons.remove_circle_outline_rounded,
                () => onRoll(false),
              ),
            ],
          ),
          _ToolMenu(
            icon: Icons.more_horiz_rounded,
            label: 'Grace notes',
            palette: palette,
            items: <_ToolOption>[
              _ToolOption(
                'Add flam',
                Icons.more_horiz_rounded,
                () => onGrace(true),
              ),
              _ToolOption(
                'Remove flam',
                Icons.link_off_rounded,
                () => onGrace(false),
              ),
            ],
          ),
          _ToolMenu(
            icon: Icons.front_hand_outlined,
            label: 'Sticking',
            palette: palette,
            items: <_ToolOption>[
              _ToolOption(
                'Right hand (R)',
                Icons.front_hand_outlined,
                () => onSticking(StickingHand.right),
              ),
              _ToolOption(
                'Left hand (L)',
                Icons.back_hand_outlined,
                () => onSticking(StickingHand.left),
              ),
              _ToolOption(
                'Clear sticking',
                Icons.remove_circle_outline_rounded,
                () => onSticking(null),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ToolOption {
  const _ToolOption(this.label, this.icon, this.onSelected);
  final String label;
  final IconData icon;
  final VoidCallback onSelected;
}

class _ToolMenu extends StatelessWidget {
  const _ToolMenu({
    required this.icon,
    required this.label,
    required this.palette,
    required this.items,
  });
  final IconData icon;
  final String label;
  final StudioPalette palette;
  final List<_ToolOption> items;

  @override
  Widget build(BuildContext context) => PopupMenuButton<_ToolOption>(
    tooltip: label,
    onSelected: (option) => option.onSelected(),
    color: palette.surfaceElevated,
    itemBuilder: (context) => <PopupMenuEntry<_ToolOption>>[
      for (final option in items)
        PopupMenuItem<_ToolOption>(
          value: option,
          height: 38,
          child: Row(
            children: <Widget>[
              Icon(option.icon, size: 16, color: palette.textSecondary),
              const SizedBox(width: 9),
              Text(
                option.label,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: palette.textPrimary, fontSize: 12),
              ),
            ],
          ),
        ),
    ],
    child: SizedBox.square(
      dimension: 36,
      child: Icon(icon, size: 18, color: palette.textPrimary),
    ),
  );
}
