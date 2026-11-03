import 'package:flutter/material.dart';

import '../../app/theme/app_spacing.dart';

enum AppButtonVariant { primary, secondary, ghost, danger }

enum AppButtonSize { compact, regular, large }

/// Shared action button. TextButton is used deliberately: Material already
/// provides correct focus traversal, keyboard activation, hover, press and
/// disabled semantics on every desktop platform.
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.variant = AppButtonVariant.secondary,
    this.size = AppButtonSize.regular,
    this.expand = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final AppButtonVariant variant;
  final AppButtonSize size;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool enabled = onPressed != null;
    final Color foreground = switch (variant) {
      AppButtonVariant.primary => theme.colorScheme.onPrimary,
      AppButtonVariant.danger => theme.colorScheme.error,
      _ => theme.colorScheme.onSurface,
    };
    final Color background = switch (variant) {
      AppButtonVariant.primary => theme.colorScheme.primary,
      AppButtonVariant.secondary => theme.colorScheme.surfaceContainerHighest,
      AppButtonVariant.ghost => Colors.transparent,
      AppButtonVariant.danger => Colors.transparent,
    };
    final double height = switch (size) {
      AppButtonSize.compact => 30,
      AppButtonSize.regular => 36,
      AppButtonSize.large => 42,
    };
    final EdgeInsets padding = switch (size) {
      AppButtonSize.compact => const EdgeInsets.symmetric(horizontal: 10),
      _ => const EdgeInsets.symmetric(horizontal: AppSpacing.md),
    };

    final Widget button = TextButton(
      onPressed: onPressed,
      style: ButtonStyle(
        minimumSize: WidgetStatePropertyAll<Size>(Size(0, height)),
        padding: WidgetStatePropertyAll<EdgeInsets>(padding),
        backgroundColor: WidgetStateProperty.resolveWith((
          Set<WidgetState> states,
        ) {
          if (!enabled) {
            return variant == AppButtonVariant.primary
                ? theme.colorScheme.surfaceContainerHighest
                : Colors.transparent;
          }
          return background;
        }),
        foregroundColor: WidgetStateProperty.resolveWith((
          Set<WidgetState> states,
        ) {
          if (!enabled) {
            return theme.colorScheme.onSurface.withValues(alpha: 0.34);
          }
          return foreground;
        }),
        overlayColor: WidgetStateProperty.resolveWith((
          Set<WidgetState> states,
        ) {
          if (variant == AppButtonVariant.primary) {
            if (states.contains(WidgetState.pressed)) {
              return Colors.black.withValues(alpha: 0.12);
            }
            if (states.contains(WidgetState.hovered)) {
              return Colors.black.withValues(alpha: 0.06);
            }
          } else {
            if (states.contains(WidgetState.pressed)) {
              return theme.hoverColor.withValues(alpha: 0.14);
            }
            if (states.contains(WidgetState.hovered)) {
              return theme.hoverColor;
            }
          }
          return Colors.transparent;
        }),
        shape: WidgetStatePropertyAll<OutlinedBorder>(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.md),
          ),
        ),
        side: WidgetStatePropertyAll<BorderSide>(
          variant == AppButtonVariant.secondary && enabled
              ? BorderSide(color: theme.colorScheme.outline)
              : BorderSide.none,
        ),
        textStyle: WidgetStatePropertyAll<TextStyle?>(
          theme.textTheme.titleSmall?.copyWith(
            color: enabled
                ? foreground
                : theme.colorScheme.onSurface.withValues(alpha: 0.34),
          ),
        ),
        iconColor: WidgetStatePropertyAll<Color>(
          enabled ? foreground : theme.colorScheme.onSurface,
        ),
      ),
      child: Row(
        mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          if (icon != null) ...<Widget>[
            Icon(icon, size: size == AppButtonSize.compact ? 15 : 16),
            const SizedBox(width: 7),
          ],
          Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleSmall?.copyWith(
              color: enabled ? foreground : null,
            ),
          ),
        ],
      ),
    );

    return expand ? SizedBox(width: double.infinity, child: button) : button;
  }
}
