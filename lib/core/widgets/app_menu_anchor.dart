import 'package:flutter/material.dart';

import 'menu_activity.dart';

/// Shared lifetime tracking for menus which live outside Navigator routes.
/// Keeps global edge navigation dormant until the last menu is dismissed.
class AppMenuAnchor extends StatefulWidget {
  const AppMenuAnchor({
    super.key,
    this.controller,
    this.style,
    this.animated = false,
    this.alignmentOffset = Offset.zero,
    this.onOpen,
    this.onClose,
    this.builder,
    this.child,
    required this.menuChildren,
  });
  final MenuController? controller;
  final MenuStyle? style;
  final bool animated;
  final Offset alignmentOffset;
  final VoidCallback? onOpen;
  final VoidCallback? onClose;
  final MenuAnchorChildBuilder? builder;
  final Widget? child;
  final List<Widget> menuChildren;

  @override
  State<AppMenuAnchor> createState() => _AppMenuAnchorState();
}

class _AppMenuAnchorState extends State<AppMenuAnchor> {
  final _activity = MenuActivityLease();
  @override
  void dispose() {
    _activity.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MenuAnchor(
    controller: widget.controller,
    style: widget.style,
    animated: widget.animated,
    alignmentOffset: widget.alignmentOffset,
    builder: widget.builder,
    menuChildren: widget.menuChildren,
    child: widget.child,
    onOpen: () {
      _activity.open();
      widget.onOpen?.call();
    },
    onClose: () {
      _activity.close();
      widget.onClose?.call();
    },
  );
}
