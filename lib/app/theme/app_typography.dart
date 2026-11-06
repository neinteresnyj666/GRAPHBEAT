import 'package:flutter/material.dart';

import 'app_colors.dart';

/// Inter is bundled as a variable font. Weight is applied through the `wght`
/// axis as well as `fontWeight` so all platforms render the same typographic
/// hierarchy (some platforms ignore synthetic weights for variable fonts).
abstract final class StudioTypography {
  static const String family = 'Inter';

  static final List<FontFeature> _numericFeatures = <FontFeature>[
    FontFeature.tabularFigures(),
    FontFeature.slashedZero(),
  ];

  static TextStyle _style({
    required double size,
    required double weight,
    double letterSpacing = 0,
    double height = 1.3,
    Color? color,
    List<FontFeature>? features,
  }) {
    return TextStyle(
      fontFamily: family,
      fontSize: size,
      fontWeight: _fontWeight(weight),
      fontVariations: <FontVariation>[
        FontVariation('wght', weight),
        const FontVariation('opsz', 16),
      ],
      letterSpacing: letterSpacing,
      height: height,
      color: color,
      // Keep every UI numeral consistent with the measure counter reference.
      // Music-font time signatures are drawn separately with Bravura glyphs.
      fontFeatures: features ?? _numericFeatures,
      leadingDistribution: TextLeadingDistribution.even,
    );
  }

  static FontWeight _fontWeight(double weight) {
    return switch (weight) {
      <= 150 => FontWeight.w100,
      <= 250 => FontWeight.w200,
      <= 350 => FontWeight.w300,
      <= 450 => FontWeight.w400,
      <= 550 => FontWeight.w500,
      <= 650 => FontWeight.w600,
      <= 750 => FontWeight.w700,
      <= 850 => FontWeight.w800,
      _ => FontWeight.w900,
    };
  }

  /// Numerals in musical metadata must not shift width while they change.
  static TextStyle numeric(TextStyle style) {
    final List<FontFeature> features = <FontFeature>[...?style.fontFeatures];
    for (final FontFeature feature in _numericFeatures) {
      if (!features.contains(feature)) features.add(feature);
    }
    return style.copyWith(fontFamily: family, fontFeatures: features);
  }

  static TextTheme textTheme(StudioPalette palette) {
    final Color primary = palette.textPrimary;
    final Color secondary = palette.textSecondary;

    return TextTheme(
      displayLarge: _style(
        size: 40,
        weight: 600,
        letterSpacing: -1.2,
        height: 1.1,
        color: primary,
      ),
      displayMedium: _style(
        size: 32,
        weight: 600,
        letterSpacing: -0.8,
        height: 1.15,
        color: primary,
      ),
      displaySmall: _style(
        size: 26,
        weight: 600,
        letterSpacing: -0.5,
        height: 1.2,
        color: primary,
      ),
      headlineLarge: _style(
        size: 24,
        weight: 600,
        letterSpacing: -0.4,
        height: 1.2,
        color: primary,
      ),
      headlineMedium: _style(
        size: 20,
        weight: 600,
        letterSpacing: -0.25,
        height: 1.25,
        color: primary,
      ),
      headlineSmall: _style(
        size: 18,
        weight: 600,
        letterSpacing: -0.15,
        height: 1.25,
        color: primary,
      ),
      titleLarge: _style(
        size: 16,
        weight: 600,
        letterSpacing: -0.1,
        height: 1.3,
        color: primary,
      ),
      titleMedium: _style(
        size: 14,
        weight: 600,
        letterSpacing: 0,
        height: 1.35,
        color: primary,
      ),
      titleSmall: _style(
        size: 13,
        weight: 600,
        letterSpacing: 0,
        height: 1.35,
        color: primary,
      ),
      bodyLarge: _style(size: 14, weight: 400, height: 1.45, color: primary),
      bodyMedium: _style(size: 13, weight: 400, height: 1.4, color: primary),
      bodySmall: _style(size: 12, weight: 400, height: 1.4, color: secondary),
      labelLarge: _style(
        size: 12,
        weight: 600,
        letterSpacing: 0.5,
        height: 1.2,
        color: primary,
      ),
      labelMedium: _style(
        size: 11,
        weight: 500,
        letterSpacing: 0.2,
        height: 1.25,
        color: secondary,
      ),
      labelSmall: _style(
        size: 10,
        weight: 600,
        letterSpacing: 0.8,
        height: 1.2,
        color: secondary,
      ),
    );
  }

  /// Small uppercase section label used throughout the studio chrome.
  static TextStyle overline(StudioPalette palette, {Color? color}) {
    return _style(
      size: 11,
      weight: 600,
      letterSpacing: 1.1,
      height: 1.2,
      color: color ?? palette.textSecondary,
    );
  }

  /// High-contrast numeral used for BPM, measure number and zoom.
  static TextStyle figure(
    StudioPalette palette, {
    double size = 13,
    Color? color,
  }) {
    return _style(
      size: size,
      weight: 600,
      letterSpacing: 0.1,
      height: 1.15,
      color: color ?? palette.textPrimary,
      features: _numericFeatures,
    );
  }
}
