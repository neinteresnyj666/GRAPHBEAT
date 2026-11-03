import 'package:flutter/material.dart';

import '../../app/theme/app_spacing.dart';

/// The horizontal studio bars. A single bottom hairline separates chrome from
/// the score without stacking shadows or gradients.
class AppToolbar extends StatelessWidget {
  const AppToolbar({
    super.key,
    required this.child,
    this.height,
    this.padding,
    this.border = true,
    this.color,
  });

  final Widget child;
  final double? height;
  final EdgeInsetsGeometry? padding;
  final bool border;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Container(
      height: height,
      padding:
          padding ??
          EdgeInsets.symmetric(
            horizontal:
                MediaQuery.sizeOf(context).width < AppBreakpoints.compact
                ? AppSpacing.md
                : 28,
          ),
      decoration: BoxDecoration(
        color: color ?? theme.colorScheme.surface,
        border: border
            ? Border(bottom: BorderSide(color: theme.colorScheme.outline))
            : null,
      ),
      child: child,
    );
  }
}
