import 'package:flutter/material.dart';

import 'app_colors.dart';
import 'app_spacing.dart';
import 'app_typography.dart';

abstract final class AppTheme {
  static ThemeData dark() {
    const StudioPalette palette = StudioPalette.dark;
    final TextTheme textTheme = StudioTypography.textTheme(palette);

    final ColorScheme colorScheme = ColorScheme(
      brightness: Brightness.dark,
      primary: palette.accent,
      onPrimary: palette.background,
      primaryContainer: palette.surfaceInteractive,
      onPrimaryContainer: palette.textPrimary,
      secondary: palette.accentSecondary,
      onSecondary: palette.background,
      secondaryContainer: palette.surfaceElevated,
      onSecondaryContainer: palette.textPrimary,
      tertiary: palette.success,
      onTertiary: palette.background,
      error: palette.error,
      onError: palette.background,
      surface: palette.surface,
      onSurface: palette.textPrimary,
      surfaceContainerHighest: palette.surfaceElevated,
      onSurfaceVariant: palette.textSecondary,
      outline: palette.border,
      outlineVariant: palette.gridSecondary,
      shadow: Colors.black,
      scrim: palette.scrim,
      inverseSurface: palette.textPrimary,
      onInverseSurface: palette.background,
      inversePrimary: palette.background,
    );

    final RoundedRectangleBorder controlShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadii.md),
      side: BorderSide(color: palette.border),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: palette.background,
      canvasColor: palette.background,
      fontFamily: StudioTypography.family,
      textTheme: textTheme,
      extensions: <ThemeExtension<dynamic>>[palette],
      visualDensity: VisualDensity.standard,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
      hoverColor: palette.hoverOverlay,
      focusColor: palette.selectedOverlay,
      dividerColor: palette.border,
      dividerTheme: DividerThemeData(
        color: palette.border,
        thickness: 1,
        space: 1,
      ),
      iconTheme: IconThemeData(color: palette.textSecondary, size: 18),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: palette.surfaceInteractive,
          borderRadius: BorderRadius.circular(AppRadii.sm),
          border: Border.all(color: palette.borderStrong),
        ),
        textStyle: textTheme.labelMedium?.copyWith(
          color: palette.textPrimary,
          fontSize: 11,
          letterSpacing: 0.1,
        ),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: 5,
        ),
        waitDuration: const Duration(milliseconds: 500),
        showDuration: const Duration(seconds: 4),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: palette.surfaceElevated,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.md),
          side: BorderSide(color: palette.borderStrong),
        ),
        textStyle: textTheme.bodyMedium,
        menuPadding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: palette.surfaceElevated,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.lg),
          side: BorderSide(color: palette.border),
        ),
        titleTextStyle: textTheme.titleLarge,
        contentTextStyle: textTheme.bodyMedium?.copyWith(
          color: palette.textSecondary,
        ),
        insetPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.xl,
          vertical: AppSpacing.xl,
        ),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thumbColor: WidgetStateProperty.resolveWith((Set<WidgetState> states) {
          if (states.contains(WidgetState.hovered) ||
              states.contains(WidgetState.dragged)) {
            return palette.inactiveNote;
          }
          return palette.borderStrong;
        }),
        trackColor: const WidgetStatePropertyAll<Color>(Colors.transparent),
        radius: const Radius.circular(AppRadii.pill),
        thickness: const WidgetStatePropertyAll<double>(3),
        crossAxisMargin: 2,
        mainAxisMargin: 2,
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: palette.accent,
        inactiveTrackColor: palette.surfaceInteractive,
        thumbColor: palette.accent,
        overlayColor: palette.selectedOverlay,
        trackHeight: 2,
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
        valueIndicatorColor: palette.surfaceInteractive,
        valueIndicatorTextStyle: textTheme.bodySmall?.copyWith(
          color: palette.textPrimary,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: palette.canvas,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.md,
        ),
        hintStyle: textTheme.bodyMedium?.copyWith(color: palette.textDisabled),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.md),
          borderSide: BorderSide(color: palette.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.md),
          borderSide: BorderSide(color: palette.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.md),
          borderSide: BorderSide(color: palette.borderStrong),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: palette.textPrimary,
          textStyle: textTheme.titleSmall,
          shape: controlShape,
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: palette.textSecondary,
          highlightColor: Colors.transparent,
          hoverColor: palette.hoverOverlay,
          focusColor: palette.selectedOverlay,
          disabledForegroundColor: palette.textDisabled,
          minimumSize: const Size(AppHitTarget.minimum, AppHitTarget.minimum),
          padding: const EdgeInsets.all(AppSpacing.sm),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.sm),
          ),
        ),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: palette.accent,
        selectionColor: palette.surfaceInteractive,
        selectionHandleColor: palette.accent,
      ),
    );
  }
}
