import 'app_menu_anchor.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'menu_activity.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_spacing.dart';

class AppMenuItem<T> {
  const AppMenuItem({
    this.value,
    required this.label,
    this.icon,
    this.enabled = true,
    this.destructive = false,
    this.destructiveOnHoverOnly = false,
    this.checked = false,
    this.accent,
    this.shortcut,
    this.key,
    this.children,
    this.iconOnly = false,
  });

  final T? value;
  final String label;
  final IconData? icon;
  final bool iconOnly;
  final bool enabled;
  final bool destructive;
  final bool destructiveOnHoverOnly;
  final bool checked;

  /// Highlight color for a positive, forwarding action (add/insert). Uses the
  /// same tone as the "Add instrument" entry of the rail menu.
  final Color? accent;
  final String? shortcut;
  final Key? key;

  /// Nested menu rows. A non-empty list makes this item a submenu trigger.
  final List<AppMenuItem<T>>? children;
}

/// Visual overrides for a context menu. Menus that should match another
/// surface of the studio (for example the instrument rail) pass its tokens
/// here instead of restyling every item.
class AppContextMenuSkin {
  const AppContextMenuSkin({this.menu, this.item});

  /// Surface of the floating menu itself. When null the hit-menu default is used.
  final MenuStyle? menu;

  /// Row style. Hover, disabled and destructive colors are still applied on top.
  final ButtonStyle? item;
}

/// Opens a context menu in its own overlay so the pointer can move smoothly
/// between the target note and the menu without a modal barrier dropping hover.
Future<T?> showAppContextMenu<T>({
  required BuildContext context,
  required Offset globalPosition,
  required List<AppMenuItem<T>> items,
  AppContextMenuSkin? skin,
  ValueChanged<bool>? onHoverChanged,
  bool menuAtPointer = false,
  // Structural actions stay open until explicitly dismissed; note hover menus
  // retain their established leave-to-close behavior.
  bool closeOnPointerExit = true,
}) {
  final Completer<T?> result = Completer<T?>();
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _AppContextMenuLayer<T>(
      globalPosition: globalPosition,
      items: items,
      skin: skin,
      onHoverChanged: onHoverChanged,
      closeOnPointerExit: closeOnPointerExit,
      menuAtPointer: menuAtPointer,
      onDismiss: (value) {
        entry.remove();
        entry.dispose();
        MenuActivity.closed();
        if (!result.isCompleted) result.complete(value);
      },
    ),
  );
  Overlay.of(context).insert(entry);
  MenuActivity.opened();
  return result.future;
}

/// Disabled wins over accent and destructive so a row never looks actionable
/// while it cannot run.
Color _itemForeground(
  StudioPalette palette,
  AppMenuItem<Object?> item,
  Set<WidgetState> states,
) {
  if (!item.enabled) return palette.textDisabled;
  if (item.accent != null) return item.accent!;
  if (item.destructive &&
      (!item.destructiveOnHoverOnly ||
          states.contains(WidgetState.hovered) ||
          states.contains(WidgetState.focused))) {
    return palette.error;
  }
  return palette.textPrimary;
}

class _AppContextMenuLayer<T> extends StatefulWidget {
  const _AppContextMenuLayer({
    required this.globalPosition,
    required this.items,
    required this.onDismiss,
    this.skin,
    this.onHoverChanged,
    required this.menuAtPointer,
    required this.closeOnPointerExit,
  });

  final Offset globalPosition;
  final List<AppMenuItem<T>> items;
  final AppContextMenuSkin? skin;
  final ValueChanged<bool>? onHoverChanged;
  final bool menuAtPointer;
  final bool closeOnPointerExit;
  final ValueChanged<T?> onDismiss;

  @override
  State<_AppContextMenuLayer<T>> createState() =>
      _AppContextMenuLayerState<T>();
}

class _AppContextMenuLayerState<T> extends State<_AppContextMenuLayer<T>> {
  static const double _anchorSize = 28;
  static const Duration _closeDelay = Duration(milliseconds: 250);

  final MenuController _controller = MenuController();
  Timer? _closeTimer;
  bool _dismissed = false;
  Object? _hoveredMenuItemValue;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_controller.isOpen) {
        _controller.open(
          position: widget.menuAtPointer
              ? Offset.zero
              : const Offset(_anchorSize + 8, 0),
        );
      }
    });
  }

  void _onHover(bool hovering) {
    _closeTimer?.cancel();
    widget.onHoverChanged?.call(hovering);
    if (!hovering && widget.closeOnPointerExit) {
      _closeTimer = Timer(_closeDelay, () {
        if (!mounted || _dismissed) return;
        if (_controller.isOpen) {
          _controller.close();
        } else {
          _dismiss();
        }
      });
    }
  }

  void _dismiss([T? value]) {
    if (_dismissed) return;
    _dismissed = true;
    _closeTimer?.cancel();
    widget.onDismiss(value);
  }

  @override
  void dispose() {
    _closeTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final StudioPalette palette = theme.extension<StudioPalette>()!;
    final MenuStyle menuStyle =
        widget.skin?.menu ??
        MenuStyle(
          backgroundColor: WidgetStatePropertyAll(
            theme.colorScheme.surfaceContainerHighest,
          ),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          elevation: const WidgetStatePropertyAll(0),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          ),
          minimumSize: const WidgetStatePropertyAll(Size(208, 0)),
          alignment: AlignmentDirectional.topStart,
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadii.md),
              side: BorderSide(color: theme.colorScheme.outline),
            ),
          ),
        );
    final ButtonStyle itemStyle =
        widget.skin?.item ??
        ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(Size(208, 38)),
          fixedSize: const WidgetStatePropertyAll(Size.fromHeight(38)),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: AppSpacing.sm),
          ),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          alignment: Alignment.centerLeft,
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) {
              return palette.textDisabled;
            }
            return palette.textPrimary;
          }),
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.hovered) ||
                states.contains(WidgetState.focused)) {
              return palette.hoverOverlay;
            }
            return Colors.transparent;
          }),
          overlayColor: const WidgetStatePropertyAll(Colors.transparent),
          shape: WidgetStateProperty.resolveWith<OutlinedBorder>((states) {
            final bool highlighted =
                states.contains(WidgetState.hovered) ||
                states.contains(WidgetState.focused);
            return RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadii.sm),
              side: BorderSide(
                color: highlighted ? palette.borderStrong : Colors.transparent,
                width: 1,
              ),
            );
          }),
        );

    return Positioned.fill(
      child: Focus(
        autofocus: !widget.closeOnPointerExit,
        onKeyEvent: (node, event) {
          if (event is KeyDownEvent &&
              event.logicalKey == LogicalKeyboardKey.escape) {
            _dismiss();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: Stack(
          children: [
            GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: () => _dismiss(),
              child: const SizedBox.expand(),
            ),
            Positioned(
              left: widget.menuAtPointer
                  ? widget.globalPosition.dx
                  : widget.globalPosition.dx - _anchorSize / 2,
              top: widget.menuAtPointer
                  ? widget.globalPosition.dy
                  : widget.globalPosition.dy - _anchorSize / 2,
              child: MouseRegion(
                onEnter: (_) => _onHover(true),
                onExit: (_) => _onHover(false),
                child: AppMenuAnchor(
                  controller: _controller,
                  style: menuStyle,
                  animated: true,
                  onClose: _dismiss,
                  menuChildren: [
                    for (final AppMenuItem<T> item in widget.items)
                      _buildMenuItem(
                        item,
                        palette: palette,
                        theme: theme,
                        itemStyle: itemStyle,
                        menuStyle: menuStyle,
                      ),
                  ],
                  builder: (context, controller, child) => SizedBox.square(
                    dimension: widget.menuAtPointer ? 1 : _anchorSize,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMenuItem(
    AppMenuItem<T> item, {
    required StudioPalette palette,
    required ThemeData theme,
    required ButtonStyle itemStyle,
    required MenuStyle menuStyle,
  }) {
    void handleHover(bool hovering) {
      _onHover(hovering);
      if (!item.destructiveOnHoverOnly) return;
      final Object? value = item.value;
      if (_hoveredMenuItemValue == value && !hovering) {
        setState(() => _hoveredMenuItemValue = null);
      } else if (hovering && _hoveredMenuItemValue != value) {
        setState(() => _hoveredMenuItemValue = value);
      }
    }

    final ButtonStyle style = itemStyle.copyWith(
      foregroundColor: WidgetStateProperty.resolveWith(
        (states) => _itemForeground(palette, item, states),
      ),
      backgroundColor: item.accent == null
          ? null
          : WidgetStateProperty.resolveWith<Color?>((states) {
              if (states.contains(WidgetState.hovered) ||
                  states.contains(WidgetState.focused)) {
                return item.accent!.withValues(alpha: .12);
              }
              return Colors.transparent;
            }),
    );
    final Widget leadingIcon = item.icon == null
        ? const SizedBox(width: 16)
        : Icon(
            item.icon,
            size: 16,
            color: item.destructiveOnHoverOnly
                ? (_hoveredMenuItemValue == item.value
                      ? palette.error
                      : palette.textSecondary)
                : item.enabled
                ? item.accent
                : null,
          );
    if (item.iconOnly) {
      return Tooltip(
        message: item.label,
        child: MenuItemButton(
          key: item.key,
          autofocus:
              !widget.closeOnPointerExit &&
              identical(item, widget.items.where((i) => i.enabled).firstOrNull),
          onPressed: item.enabled && item.value != null
              ? () => _dismiss(item.value)
              : null,
          onHover: handleHover,
          style: style.copyWith(
            minimumSize: const WidgetStatePropertyAll(Size(38, 38)),
            fixedSize: const WidgetStatePropertyAll(Size(38, 38)),
            alignment: Alignment.center,
            padding: const WidgetStatePropertyAll(EdgeInsets.zero),
          ),
          child: Semantics(label: item.label, child: leadingIcon),
        ),
      );
    }
    final List<AppMenuItem<T>>? children = item.children;
    if (children != null && children.isNotEmpty) {
      return SubmenuButton(
        key: item.key,
        onHover: handleHover,
        style: style,
        menuStyle: menuStyle.copyWith(alignment: AlignmentDirectional.topEnd),
        alignmentOffset: const Offset(12, 0),
        animated: true,
        leadingIcon: leadingIcon,
        menuChildren: [
          for (final child in children)
            _buildMenuItem(
              child,
              palette: palette,
              theme: theme,
              itemStyle: itemStyle,
              menuStyle: menuStyle,
            ),
        ],
        child: Text(item.label),
      );
    }
    return MenuItemButton(
      key: item.key,
      autofocus:
          !widget.closeOnPointerExit &&
          identical(item, widget.items.where((i) => i.enabled).firstOrNull),
      onPressed: item.enabled && item.value != null
          ? () => _dismiss(item.value)
          : null,
      onHover: handleHover,
      style: style,
      leadingIcon: leadingIcon,
      trailingIcon: item.checked
          ? const Icon(Icons.check_rounded, size: 15)
          : item.shortcut == null
          ? null
          : Text(
              item.shortcut!,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
      child: Text(item.label),
    );
  }
}
