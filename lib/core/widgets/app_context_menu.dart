import 'package:flutter/material.dart';

import '../../app/theme/app_spacing.dart';

class AppMenuItem<T> {
  const AppMenuItem({
    required this.value,
    required this.label,
    this.icon,
    this.enabled = true,
    this.destructive = false,
    this.checked = false,
    this.shortcut,
    this.key,
  });

  final T value;
  final String label;
  final IconData? icon;
  final bool enabled;
  final bool destructive;
  final bool checked;
  final String? shortcut;
  final Key? key;
}

/// A typed right-click/long-press menu with the same surface treatment as the
/// rest of the studio. Callers receive the chosen value, not a callback list.
Future<T?> showAppContextMenu<T>({
  required BuildContext context,
  required Offset globalPosition,
  required List<AppMenuItem<T>> items,
  ValueChanged<bool>? onHoverChanged,
}) async {
  final OverlayState overlay = Overlay.of(context);
  final RenderBox box = overlay.context.findRenderObject() as RenderBox;
  final RelativeRect position = RelativeRect.fromRect(
    Rect.fromLTWH(globalPosition.dx, globalPosition.dy, 0, 0),
    Offset.zero & box.size,
  );
  final ThemeData theme = Theme.of(context);

  return showMenu<T>(
    context: context,
    position: position,
    items: <PopupMenuEntry<T>>[
      for (final AppMenuItem<T> item in items)
        PopupMenuItem<T>(
          key: item.key,
          value: item.value,
          enabled: item.enabled,
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
          child: MouseRegion(
            onEnter: onHoverChanged == null
                ? null
                : (_) => onHoverChanged(true),
            onExit: onHoverChanged == null
                ? null
                : (_) => onHoverChanged(false),
            child: Row(
              children: <Widget>[
                SizedBox(
                  width: 24,
                  child: item.icon == null
                      ? null
                      : Icon(
                          item.icon,
                          size: 16,
                          color: item.enabled
                              ? (item.destructive
                                    ? theme.colorScheme.error
                                    : theme.colorScheme.onSurfaceVariant)
                              : theme.colorScheme.onSurface.withValues(
                                  alpha: 0.3,
                                ),
                        ),
                ),
                Expanded(
                  child: Text(
                    item.label,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: !item.enabled
                          ? theme.colorScheme.onSurface.withValues(alpha: 0.3)
                          : item.destructive
                          ? theme.colorScheme.error
                          : theme.colorScheme.onSurface,
                    ),
                  ),
                ),
                if (item.shortcut != null)
                  Text(
                    item.shortcut!,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      letterSpacing: 0.2,
                    ),
                  ),
                if (item.checked)
                  Padding(
                    padding: const EdgeInsets.only(left: AppSpacing.sm),
                    child: Icon(
                      Icons.check_rounded,
                      size: 15,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
              ],
            ),
          ),
        ),
    ],
    color: theme.colorScheme.surfaceContainerHighest,
    elevation: 0,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadii.md),
      side: BorderSide(color: theme.colorScheme.outline),
    ),
    constraints: const BoxConstraints(minWidth: 208),
  );
}
