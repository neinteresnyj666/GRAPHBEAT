import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../domain/entities/note.dart';
import 'tuplet_dialog.dart';

/// Compact horizontal palette for manual beam grouping.
class NotationGroupingPalette extends StatefulWidget {
  const NotationGroupingPalette({
    super.key,
    required this.visible,
    required this.selectedCount,
    required this.onApply,
    required this.onCreateTuplet,
  });

  final bool visible;
  final int selectedCount;
  final ValueChanged<BeamDirective> onApply;
  final ValueChanged<TupletSettings> onCreateTuplet;

  @override
  State<NotationGroupingPalette> createState() =>
      _NotationGroupingPaletteState();
}

class _NotationGroupingPaletteState extends State<NotationGroupingPalette> {
  bool _open = false;

  @override
  void didUpdateWidget(covariant NotationGroupingPalette oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.visible && !widget.visible) _open = false;
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.visible) return const SizedBox.shrink();
    final StudioPalette palette = Theme.of(context).extension<StudioPalette>()!;
    final bool hasSelection = widget.selectedCount > 0;
    final bool canGroup = widget.selectedCount > 1;
    return Material(
      color: Colors.transparent,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Tooltip(
            message: _open ? 'Hide note grouping' : 'Note grouping tools',
            child: _PaletteButton(
              icon: Icons.tune_rounded,
              enabled: true,
              selected: _open,
              palette: palette,
              onPressed: () => setState(() => _open = !_open),
            ),
          ),
          ClipRect(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 230),
              curve: Curves.easeOutCubic,
              width: _open ? 236 : 0,
              height: 44,
              margin: EdgeInsets.only(left: _open ? 7 : 0),
              decoration: BoxDecoration(
                color: palette.surfaceElevated.withValues(alpha: .98),
                border: Border.all(
                  color: _open ? palette.borderStrong : Colors.transparent,
                ),
                borderRadius: BorderRadius.circular(10),
                boxShadow: _open
                    ? <BoxShadow>[
                        BoxShadow(
                          color: Colors.black.withValues(alpha: .28),
                          blurRadius: 16,
                          offset: const Offset(0, 5),
                        ),
                      ]
                    : const <BoxShadow>[],
              ),
              child: _open
                  ? Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: <Widget>[
                        _action(
                          palette,
                          icon: Icons.auto_awesome_rounded,
                          tooltip: 'Automatic grouping',
                          enabled: hasSelection,
                          onPressed: () =>
                              widget.onApply(BeamDirective.automatic),
                        ),
                        _action(
                          palette,
                          icon: Icons.link_rounded,
                          tooltip: 'Beam selected neighbouring notes together',
                          enabled: canGroup,
                          onPressed: () =>
                              widget.onApply(BeamDirective.connect),
                        ),
                        _action(
                          palette,
                          icon: Icons.link_off_rounded,
                          tooltip: 'Break the beam between selected notes',
                          enabled: canGroup,
                          onPressed: () =>
                              widget.onApply(BeamDirective.breakBeam),
                        ),
                        _action(
                          palette,
                          icon: Icons.horizontal_rule_rounded,
                          tooltip: 'Break secondary beams only',
                          enabled: canGroup,
                          onPressed: () =>
                              widget.onApply(BeamDirective.breakSecondary),
                        ),
                        _action(
                          palette,
                          icon: Icons.more_time_rounded,
                          tooltip: 'Create a tuplet from selected notes',
                          enabled: canGroup,
                          onPressed: _createTuplet,
                        ),
                      ],
                    )
                  : const SizedBox.shrink(),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _createTuplet() async {
    final TupletSettings? settings = await showTupletDialog(context: context);
    if (!mounted || settings == null) return;
    widget.onCreateTuplet(settings);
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
