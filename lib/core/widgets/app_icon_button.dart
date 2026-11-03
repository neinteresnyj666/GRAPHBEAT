import 'package:flutter/material.dart';

import '../../app/theme/app_spacing.dart';

/// A compact icon button with consistent hover, pressed, focus, selected and
/// disabled treatment. Touch targets stay at least 40 logical pixels.
class AppIconButton extends StatelessWidget {
  const AppIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.selected = false,
    this.iconSize = 20,
    this.size = AppHitTarget.minimum,
    this.foregroundColor,
    this.selectedForegroundColor,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool selected;
  final double iconSize;
  final double size;
  final Color? foregroundColor;
  final Color? selectedForegroundColor;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool enabled = onPressed != null;
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        enabled: enabled,
        selected: selected,
        label: tooltip,
        child: ExcludeSemantics(
          child: IconButton(
            onPressed: onPressed,
            icon: Icon(icon, size: iconSize),
            style:
                IconButton.styleFrom(
                  minimumSize: Size(size, size),
                  maximumSize: Size(size, size),
                  padding: EdgeInsets.zero,
                  foregroundColor:
                      foregroundColor ?? theme.colorScheme.onSurfaceVariant,
                  backgroundColor: selected
                      ? theme.colorScheme.surfaceContainerHighest
                      : Colors.transparent,
                  disabledForegroundColor: theme.colorScheme.onSurface
                      .withValues(alpha: 0.34),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadii.sm),
                  ),
                ).copyWith(
                  foregroundColor: WidgetStateProperty.resolveWith((
                    Set<WidgetState> states,
                  ) {
                    if (states.contains(WidgetState.disabled)) {
                      return theme.colorScheme.onSurface.withValues(
                        alpha: 0.34,
                      );
                    }
                    if (selected) {
                      return selectedForegroundColor ??
                          theme.colorScheme.onSurface;
                    }
                    return foregroundColor ??
                        theme.colorScheme.onSurfaceVariant;
                  }),
                  backgroundColor: WidgetStateProperty.resolveWith((
                    Set<WidgetState> states,
                  ) {
                    if (selected && !states.contains(WidgetState.disabled)) {
                      return theme.colorScheme.surfaceContainerHighest;
                    }
                    if (states.contains(WidgetState.pressed)) {
                      return theme.hoverColor.withValues(alpha: 0.14);
                    }
                    if (states.contains(WidgetState.hovered)) {
                      return theme.hoverColor;
                    }
                    return Colors.transparent;
                  }),
                  overlayColor: const WidgetStatePropertyAll<Color>(
                    Colors.transparent,
                  ),
                ),
          ),
        ),
      ),
    );
  }
}
