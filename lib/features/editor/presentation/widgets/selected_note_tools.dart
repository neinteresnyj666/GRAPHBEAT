import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';

/// Compact selection tools for editorial marks; command behavior stays in the
/// editor controller so each multi-note action remains one undoable edit.
class SelectedNoteTools extends StatelessWidget {
  const SelectedNoteTools({
    super.key,
    required this.selectedCount,
    required this.rollEligibleCount,
    required this.onRoll,
    required this.onGrace,
    required this.stickingMode,
    required this.onStickingModeChanged,
    this.vertical = false,
  });

  final int selectedCount;
  final int rollEligibleCount;
  final ValueChanged<bool> onRoll;
  final ValueChanged<bool> onGrace;
  final bool stickingMode;
  final ValueChanged<bool> onStickingModeChanged;
  final bool vertical;

  @override
  Widget build(BuildContext context) {
    final StudioPalette palette = Theme.of(context).extension<StudioPalette>()!;
    final bool hasSelection = selectedCount > 0;
    final List<Widget> tools = <Widget>[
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
        enabled: hasSelection && rollEligibleCount > 0,
        disabledMessage: 'Select a snare or tom note to edit its roll.',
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
        enabled: hasSelection,
        disabledMessage: 'Select one or more notes to add or remove flams.',
      ),
      _StickingModeButton(
        palette: palette,
        selected: stickingMode,
        onPressed: () => onStickingModeChanged(!stickingMode),
      ),
    ];
    if (vertical) {
      return Container(
        width: 44,
        padding: const EdgeInsets.symmetric(vertical: 4),
        decoration: BoxDecoration(
          color: palette.surfaceElevated.withValues(alpha: .96),
          border: Border.all(color: palette.border),
          borderRadius: BorderRadius.circular(9),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (rollEligibleCount != selectedCount)
              Tooltip(
                message:
                    'Roll applies to $rollEligibleCount of $selectedCount selected notes (snare and toms only).',
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 3),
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
            for (final Widget tool in tools) tool,
          ],
        ),
      );
    }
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
          for (final Widget tool in tools) tool,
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
    this.enabled = true,
    this.disabledMessage,
  });
  final IconData icon;
  final String label;
  final StudioPalette palette;
  final List<_ToolOption> items;
  final bool enabled;
  final String? disabledMessage;

  @override
  Widget build(BuildContext context) => PopupMenuButton<_ToolOption>(
    tooltip: label,
    enabled: enabled,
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
    child: Tooltip(
      message: enabled ? label : disabledMessage ?? label,
      child: SizedBox.square(
        dimension: 36,
        child: Icon(
          icon,
          size: 18,
          color: enabled ? palette.textPrimary : palette.textDisabled,
        ),
      ),
    ),
  );
}

class _StickingModeButton extends StatelessWidget {
  const _StickingModeButton({
    required this.palette,
    required this.selected,
    required this.onPressed,
  });

  final StudioPalette palette;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: selected
        ? 'Sticking mode: left click sets L, right click sets R'
        : 'Sticking: click a note head to set L or right-click to set R',
    child: IconButton(
      onPressed: onPressed,
      isSelected: selected,
      visualDensity: VisualDensity.compact,
      style: IconButton.styleFrom(
        foregroundColor: selected ? palette.textPrimary : palette.textSecondary,
        backgroundColor: selected
            ? palette.surfaceInteractive
            : Colors.transparent,
      ),
      icon: const Icon(Icons.front_hand_outlined, size: 18),
    ),
  );
}
