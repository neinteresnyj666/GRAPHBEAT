import 'package:flutter/material.dart';

/// Standard delay and styling for short explanatory labels.
class AppTooltip extends StatelessWidget {
  const AppTooltip({
    super.key,
    required this.message,
    required this.child,
    this.preferBelow = true,
  });

  final String message;
  final Widget child;
  final bool preferBelow;

  @override
  Widget build(BuildContext context) {
    return Tooltip(message: message, preferBelow: preferBelow, child: child);
  }
}
