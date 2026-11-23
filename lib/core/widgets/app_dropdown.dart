import 'app_menu_anchor.dart';

import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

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
    this.autoCloseOnExit = false,
    this.onScroll,
  });

  final T value;
  final List<AppDropdownItem<T>> items;
  final ValueChanged<T> onSelected;
  final String tooltip;
  final String? eyebrow;
  final IconData? icon;
  final double minWidth;
  final double triggerHeight;
  final bool autoCloseOnExit;

  /// Receives -1 for wheel-up and 1 for wheel-down over the trigger.
  final ValueChanged<int>? onScroll;

  @override
  Widget build(BuildContext context) {
    if (autoCloseOnExit) {
      return _HoverCloseDropdown<T>(dropdown: this);
    }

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

class _HoverCloseDropdown<T> extends StatefulWidget {
  const _HoverCloseDropdown({required this.dropdown});

  final AppDropdown<T> dropdown;

  @override
  State<_HoverCloseDropdown<T>> createState() => _HoverCloseDropdownState<T>();
}

class _HoverCloseDropdownState<T> extends State<_HoverCloseDropdown<T>> {
  static const Duration _closeDelay = Duration(milliseconds: 250);

  final MenuController _controller = MenuController();
  Timer? _closeTimer;

  void _onHover(bool hovering) {
    _closeTimer?.cancel();
    if (!hovering) {
      _closeTimer = Timer(_closeDelay, () {
        if (mounted && _controller.isOpen) _controller.close();
      });
    }
  }

  @override
  void dispose() {
    _closeTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppDropdown<T> dropdown = widget.dropdown;
    final ThemeData theme = Theme.of(context);
    final MenuStyle menuStyle = MenuStyle(
      backgroundColor: WidgetStatePropertyAll(
        theme.colorScheme.surfaceContainerHighest,
      ),
      surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
      elevation: const WidgetStatePropertyAll(0),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      ),
      minimumSize: WidgetStatePropertyAll(Size(dropdown.minWidth, 0)),
      maximumSize: const WidgetStatePropertyAll(Size(300, double.infinity)),
      alignment: AlignmentDirectional.topStart,
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.md),
          side: BorderSide(color: theme.colorScheme.outline),
        ),
      ),
    );
    final ButtonStyle itemStyle = ButtonStyle(
      minimumSize: WidgetStatePropertyAll(Size(dropdown.minWidth - 12, 40)),
      fixedSize: const WidgetStatePropertyAll(Size.fromHeight(40)),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: AppSpacing.sm),
      ),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      alignment: Alignment.centerLeft,
      foregroundColor: WidgetStatePropertyAll(theme.colorScheme.onSurface),
      backgroundColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.hovered) ||
            states.contains(WidgetState.focused)) {
          return theme.colorScheme.onSurface.withValues(alpha: 0.06);
        }
        return Colors.transparent;
      }),
      overlayColor: const WidgetStatePropertyAll(Colors.transparent),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.sm),
        ),
      ),
    );

    return AppMenuAnchor(
      controller: _controller,
      style: menuStyle,
      alignmentOffset: const Offset(0, 6),
      onClose: () => _closeTimer?.cancel(),
      menuChildren: <Widget>[
        for (final AppDropdownItem<T> item in dropdown.items)
          MenuItemButton(
            onPressed: () => dropdown.onSelected(item.value),
            onHover: _onHover,
            style: itemStyle,
            child: _DropdownMenuRow<T>(
              item: item,
              selected: item.value == dropdown.value,
            ),
          ),
      ],
      builder:
          (BuildContext context, MenuController controller, Widget? child) {
            final AppDropdownItem<T>? current = dropdown._findCurrent();
            return Listener(
              onPointerSignal: (event) {
                if (event is PointerScrollEvent && event.scrollDelta.dy != 0) {
                  dropdown.onScroll?.call(event.scrollDelta.dy.sign.toInt());
                }
              },
              child: MouseRegion(
                onEnter: (_) => _onHover(true),
                onExit: (_) => _onHover(false),
                child: Tooltip(
                  message: dropdown.tooltip,
                  child: Semantics(
                    button: true,
                    expanded: controller.isOpen,
                    child: InkWell(
                      onTap: () {
                        _closeTimer?.cancel();
                        if (controller.isOpen) {
                          controller.close();
                        } else {
                          controller.open();
                        }
                      },
                      borderRadius: BorderRadius.circular(AppRadii.sm),
                      child: _DropdownTrigger(
                        eyebrow: dropdown.eyebrow,
                        label: current?.label ?? dropdown.value.toString(),
                        icon: dropdown.icon,
                        height: dropdown.triggerHeight,
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
    );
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
