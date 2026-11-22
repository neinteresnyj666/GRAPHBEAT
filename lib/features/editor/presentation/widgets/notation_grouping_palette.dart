import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../domain/entities/note.dart';
import 'notation_tool_glyphs.dart';

/// Compact, always-visible horizontal palette for manual beam grouping.
class NotationGroupingPalette extends StatelessWidget {
  const NotationGroupingPalette({
    super.key,
    required this.visible,
    required this.selectedCount,
    required this.onApply,
  });

  final bool visible;
  final int selectedCount;
  final ValueChanged<BeamDirective> onApply;

  @override
  Widget build(BuildContext context) {
    if (!visible) return const SizedBox.shrink();
    final StudioPalette palette = Theme.of(context).extension<StudioPalette>()!;
    final bool hasSelection = selectedCount > 0;
    final bool canGroup = selectedCount > 1;
    final List<Widget> actions = <Widget>[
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
        tooltip: 'Beam selected neighbouring notes together',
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
        customChild: BreakSecondaryBeamGlyph(color: palette.textPrimary),
        tooltip: 'Break secondary beams only',
        enabled: canGroup,
        onPressed: () => onApply(BeamDirective.breakSecondary),
      ),
    ];
    return Material(
      color: Colors.transparent,
      child: Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        decoration: BoxDecoration(
          color: palette.surfaceElevated.withValues(alpha: .96),
          border: Border.all(color: palette.border),
          borderRadius: BorderRadius.circular(9),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: actions),
      ),
    );
  }

  Widget _action(
    StudioPalette palette, {
    required IconData icon,
    Widget? customChild,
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
      customChild: customChild,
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
    this.customChild,
  });

  final IconData icon;
  final bool enabled;
  final bool selected;
  final StudioPalette palette;
  final VoidCallback? onPressed;
  final Widget? customChild;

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
          child: widget.customChild == null
              ? Icon(
                  widget.icon,
                  size: 19,
                  color: widget.enabled
                      ? widget.palette.textPrimary
                      : widget.palette.textDisabled.withValues(alpha: .55),
                )
              : Opacity(
                  opacity: widget.enabled ? 1 : .38,
                  child: widget.customChild,
                ),
        ),
      ),
    ),
  );
}
