import 'package:flutter/material.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_typography.dart';
import '../../app/theme/app_spacing.dart';

class AppDropdownItem<T> {
  const AppDropdownItem({
    required this.value,
    required this.label,
    this.detail,
    this.icon,
  });

  final T value;
  final String label;
  final String? detail;
  final IconData? icon;
}

/// A compact menu selector used for time signatures, grid values, and future
/// kit choices. The trigger is deliberately quieter than primary actions.
class AppDropdown<T> extends StatelessWidget {
  const AppDropdown({
    super.key,
    required this.value,
    required this.items,
    required this.onSelected,
    required this.tooltip,
    this.eyebrow,
    this.icon,
    this.minWidth = 168,
    this.triggerHeight = 38,
  });

  final T value;
  final List<AppDropdownItem<T>> items;
  final ValueChanged<T> onSelected;
  final String tooltip;
  final String? eyebrow;
  final IconData? icon;
  final double minWidth;
  final double triggerHeight;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final AppDropdownItem<T>? current = _findCurrent();

    return PopupMenuButton<T>(
      tooltip: tooltip,
      position: PopupMenuPosition.under,
      offset: const Offset(0, 6),
      constraints: BoxConstraints(minWidth: minWidth, maxWidth: 300),
      color: theme.colorScheme.surfaceContainerHighest,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.md),
        side: BorderSide(color: theme.colorScheme.outline),
      ),
      onSelected: onSelected,
      itemBuilder: (BuildContext context) {
        return <PopupMenuEntry<T>>[
          for (final AppDropdownItem<T> item in items)
            PopupMenuItem<T>(
              value: item.value,
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
              child: _DropdownMenuRow<T>(
                item: item,
                selected: item.value == value,
              ),
            ),
        ];
      },
      child: _DropdownTrigger(
        eyebrow: eyebrow,
        label: current?.label ?? value.toString(),
        icon: icon,
        height: triggerHeight,
      ),
    );
  }

  AppDropdownItem<T>? _findCurrent() {
    for (final AppDropdownItem<T> item in items) {
      if (item.value == value) return item;
    }
    return null;
  }
}

class _DropdownTrigger extends StatelessWidget {
  const _DropdownTrigger({
    required this.eyebrow,
    required this.label,
    required this.icon,
    required this.height,
  });

  final String? eyebrow;
  final String label;
  final IconData? icon;
  final double height;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final TextTheme text = theme.textTheme;
    return Container(
      height: height,
      padding: const EdgeInsets.only(left: 10, right: 6),
      decoration: BoxDecoration(
        color: Colors.transparent,
        border: Border.all(color: theme.colorScheme.outline),
        borderRadius: BorderRadius.circular(AppRadii.sm),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (icon != null) ...<Widget>[
            Icon(icon, size: 14, color: theme.colorScheme.onSurfaceVariant),
            const SizedBox(width: 6),
          ],
          if (eyebrow != null) ...<Widget>[
            Text(
              eyebrow!,
              style: text.labelSmall?.copyWith(
                fontSize: 8.5,
                letterSpacing: 0.9,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: 7),
          ],
          Text(
            label,
            style: StudioTypography.figure(
              context.studio,
              size: 12,
              color: theme.colorScheme.onSurface,
            ),
          ),
          const SizedBox(width: 5),
          Icon(
            Icons.keyboard_arrow_down_rounded,
            size: 15,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ],
      ),
    );
  }
}

class _DropdownMenuRow<T> extends StatelessWidget {
  const _DropdownMenuRow({required this.item, required this.selected});

  final AppDropdownItem<T> item;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final TextTheme text = theme.textTheme;
    return Row(
      children: <Widget>[
        if (item.icon != null) ...<Widget>[
          Icon(
            item.icon,
            size: 15,
            color: selected
                ? theme.colorScheme.onSurface
                : theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: AppSpacing.sm),
        ],
        Expanded(
          child: Text(
            item.label,
            style: text.bodyMedium?.copyWith(
              color: selected
                  ? theme.colorScheme.onSurface
                  : theme.colorScheme.onSurface,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ),
        if (item.detail != null) ...<Widget>[
          const SizedBox(width: AppSpacing.sm),
          Text(
            item.detail!,
            style: text.labelMedium?.copyWith(
              fontSize: 10,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
        const SizedBox(width: AppSpacing.sm),
        SizedBox(
          width: 16,
          child: selected
              ? Icon(
                  Icons.check_rounded,
                  size: 15,
                  color: theme.colorScheme.onSurface,
                )
              : null,
        ),
      ],
    );
  }
}
