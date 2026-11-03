import 'package:flutter/material.dart';

import 'app_colors.dart';

/// Layout rhythm is built on a 4-point base grid.
abstract final class AppSpacing {
  static const double xxs = 2;
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
  static const double xxxl = 48;
}

abstract final class AppRadii {
  static const double xs = 4;
  static const double sm = 6;
  static const double md = 8;
  static const double lg = 12;
  static const double pill = 999;
}

abstract final class AppDurations {
  static const Duration fast = Duration(milliseconds: 90);
  static const Duration normal = Duration(milliseconds: 160);
  static const Duration slow = Duration(milliseconds: 240);
}

abstract final class AppBreakpoints {
  static const double compact = 600;
  static const double medium = 900;
}

/// Shared hit target sizes. Visual controls may be smaller, but their
/// interactive area should not fall below these values.
abstract final class AppHitTarget {
  static const double minimum = 40;
  static const double touch = 44;
}

extension StudioThemeContext on BuildContext {
  StudioPalette get studio => Theme.of(this).extension<StudioPalette>()!;

  TextTheme get type => Theme.of(this).textTheme;

  bool get isCompact => MediaQuery.sizeOf(this).width < AppBreakpoints.compact;
}
