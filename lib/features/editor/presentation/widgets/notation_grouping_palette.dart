import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../domain/entities/note.dart';

/// Compact vertical score-side palette for manual beam grouping.
class NotationGroupingPalette extends StatelessWidget {
  const NotationGroupingPalette({
    super.key,
    required this.open,
    required this.selectedCount,
    required this.onToggle,
    required this.onApply,
  });

  final bool open;
  final int selectedCount;
  final VoidCallback onToggle;
  final ValueChanged<BeamDirective> onApply;

  @override
  Widget build(BuildContext context) {
    final StudioPalette palette = Theme.of(context).extension<StudioPalette>()!;
    final bool hasSelection = selectedCount > 0;
    final bool canGroup = selectedCount > 1;
    return Material(
      color: Colors.transparent,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Tooltip(
            message: open ? 'Hide note grouping' : 'Note grouping tools',
            child: _PaletteButton(
              icon: Icons.tune_rounded,
              enabled: true,
              selected: open,
              palette: palette,
              onPressed: onToggle,
            ),
          ),
          ClipRect(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 230),
              curve: Curves.easeOutCubic,
              width: 48,
              height: open ? 178 : 0,
              margin: EdgeInsets.only(top: open ? 7 : 0),
              decoration: BoxDecoration(
                color: palette.surfaceElevated.withValues(alpha: .98),
                border: Border.all(
                  color: open ? palette.borderStrong : Colors.transparent,
                ),
                borderRadius: BorderRadius.circular(10),
                boxShadow: open
                    ? <BoxShadow>[
                        BoxShadow(
                          color: Colors.black.withValues(alpha: .28),
                          blurRadius: 16,
                          offset: const Offset(0, 5),
                        ),
                      ]
                    : const <BoxShadow>[],
              ),
              child: open
                  ? AnimatedOpacity(
                      duration: const Duration(milliseconds: 120),
                      opacity: 1,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: <Widget>[
                          _action(
                            palette,
                            icon: Icons.auto_awesome_rounded,
                            tooltip: 'Automatic grouping',
                            enabled: hasSelection,
                            onPressed: () => onApply(BeamDirective.automatic),
                          ),
                          _action(
                            palette,
                            icon: Icons.link_rounded,
                            tooltip:
                                'Beam selected neighbouring notes together',
                            enabled: canGroup,
                            onPressed: () => onApply(BeamDirective.connect),
                          ),
                          _action(
                            palette,
                            icon: Icons.link_off_rounded,
                            tooltip: 'Break the beam between selected notes',
                            enabled: canGroup,
                            onPressed: () => onApply(BeamDirective.breakBeam),
                          ),
                          _action(
                            palette,
                            icon: Icons.horizontal_rule_rounded,
                            tooltip: 'Break secondary beams only',
                            enabled: canGroup,
                            onPressed: () =>
                                onApply(BeamDirective.breakSecondary),
                          ),
                        ],
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _action(
    StudioPalette palette, {
    required IconData icon,
    required String tooltip,
    required bool enabled,
    required VoidCallback onPressed,
  }) => Tooltip(
    message: tooltip,
    waitDuration: const Duration(milliseconds: 500),
    child: _PaletteButton(
      icon: icon,
      enabled: enabled,
      selected: false,
      palette: palette,
      onPressed: enabled ? onPressed : null,
    ),
  );
}

class _PaletteButton extends StatefulWidget {
  const _PaletteButton({
    required this.icon,
    required this.enabled,
    required this.selected,
    required this.palette,
    required this.onPressed,
  });

  final IconData icon;
  final bool enabled;
  final bool selected;
  final StudioPalette palette;
  final VoidCallback? onPressed;

  @override
  State<_PaletteButton> createState() => _PaletteButtonState();
}

class _PaletteButtonState extends State<_PaletteButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => setState(() => _hovered = true),
    onExit: (_) => setState(() => _hovered = false),
    child: Semantics(
      button: true,
      enabled: widget.enabled,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onPressed,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: widget.selected || (_hovered && widget.enabled)
                ? widget.palette.surfaceInteractive
                : Colors.transparent,
            borderRadius: BorderRadius.circular(7),
          ),
          child: Icon(
            widget.icon,
            size: 19,
            color: widget.enabled
                ? widget.palette.textPrimary
                : widget.palette.textDisabled.withValues(alpha: .55),
          ),
        ),
      ),
    ),
  );
}
