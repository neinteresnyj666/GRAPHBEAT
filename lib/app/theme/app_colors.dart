import 'package:flutter/material.dart';

/// The single source of truth for the Dark Studio palette.
///
/// Values live in a [ThemeExtension] rather than as loose constants so every
/// surface, painter, and component reads from the same theme and a future
/// alternate theme can be introduced without touching widget code.
@immutable
class StudioPalette extends ThemeExtension<StudioPalette> {
  const StudioPalette({
    required this.background,
    required this.surface,
    required this.surfaceElevated,
    required this.surfaceInteractive,
    required this.canvas,
    required this.canvasRaised,
    required this.textPrimary,
    required this.textSecondary,
    required this.textDisabled,
    required this.accent,
    required this.accentSecondary,
    required this.gridPrimary,
    required this.gridSecondary,
    required this.border,
    required this.borderStrong,
    required this.activeNote,
    required this.inactiveNote,
    required this.error,
    required this.success,
    required this.hoverOverlay,
    required this.pressedOverlay,
    required this.selectedOverlay,
    required this.scrim,
  });

  final Color background;
  final Color surface;
  final Color surfaceElevated;
  final Color surfaceInteractive;

  /// The notation field is intentionally a touch lighter than the page so the
  /// score reads as the working document without adding a decorative border.
  final Color canvas;
  final Color canvasRaised;

  final Color textPrimary;
  final Color textSecondary;
  final Color textDisabled;

  final Color accent;
  final Color accentSecondary;

  final Color gridPrimary;
  final Color gridSecondary;
  final Color border;
  final Color borderStrong;

  final Color activeNote;
  final Color inactiveNote;

  final Color error;
  final Color success;

  final Color hoverOverlay;
  final Color pressedOverlay;
  final Color selectedOverlay;
  final Color scrim;

  static const StudioPalette dark = StudioPalette(
    background: Color(0xFF10100F),
    surface: Color(0xFF151514),
    surfaceElevated: Color(0xFF242423),
    surfaceInteractive: Color(0xFF2C2C2A),
    canvas: Color(0xFF141413),
    canvasRaised: Color(0xFF161615),
    textPrimary: Color(0xFFF4F3ED),
    textSecondary: Color(0xFFAEADA7),
    textDisabled: Color(0xFF777770),
    accent: Color(0xFFFFFFFF),
    accentSecondary: Color(0xFFDEDCD5),
    gridPrimary: Color(0xFF65655F),
    gridSecondary: Color(0xFF30302D),
    border: Color(0xFF30302D),
    borderStrong: Color(0xFF4C4C46),
    activeNote: Color(0xFFFFFFFF),
    inactiveNote: Color(0xFF81817A),
    error: Color(0xFFE06C75),
    success: Color(0xFFDEDED5),
    hoverOverlay: Color(0x0AFFFFFF),
    pressedOverlay: Color(0x14FFFFFF),
    selectedOverlay: Color(0x12FFFFFF),
    scrim: Color(0xB3000000),
  );

  @override
  StudioPalette copyWith({
    Color? background,
    Color? surface,
    Color? surfaceElevated,
    Color? surfaceInteractive,
    Color? canvas,
    Color? canvasRaised,
    Color? textPrimary,
    Color? textSecondary,
    Color? textDisabled,
    Color? accent,
    Color? accentSecondary,
    Color? gridPrimary,
    Color? gridSecondary,
    Color? border,
    Color? borderStrong,
    Color? activeNote,
    Color? inactiveNote,
    Color? error,
    Color? success,
    Color? hoverOverlay,
    Color? pressedOverlay,
    Color? selectedOverlay,
    Color? scrim,
  }) {
    return StudioPalette(
      background: background ?? this.background,
      surface: surface ?? this.surface,
      surfaceElevated: surfaceElevated ?? this.surfaceElevated,
      surfaceInteractive: surfaceInteractive ?? this.surfaceInteractive,
      canvas: canvas ?? this.canvas,
      canvasRaised: canvasRaised ?? this.canvasRaised,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textDisabled: textDisabled ?? this.textDisabled,
      accent: accent ?? this.accent,
      accentSecondary: accentSecondary ?? this.accentSecondary,
      gridPrimary: gridPrimary ?? this.gridPrimary,
      gridSecondary: gridSecondary ?? this.gridSecondary,
      border: border ?? this.border,
      borderStrong: borderStrong ?? this.borderStrong,
      activeNote: activeNote ?? this.activeNote,
      inactiveNote: inactiveNote ?? this.inactiveNote,
      error: error ?? this.error,
      success: success ?? this.success,
      hoverOverlay: hoverOverlay ?? this.hoverOverlay,
      pressedOverlay: pressedOverlay ?? this.pressedOverlay,
      selectedOverlay: selectedOverlay ?? this.selectedOverlay,
      scrim: scrim ?? this.scrim,
    );
  }

  @override
  StudioPalette lerp(covariant StudioPalette? other, double t) {
    if (other == null) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return StudioPalette(
      background: mix(background, other.background),
      surface: mix(surface, other.surface),
      surfaceElevated: mix(surfaceElevated, other.surfaceElevated),
      surfaceInteractive: mix(surfaceInteractive, other.surfaceInteractive),
      canvas: mix(canvas, other.canvas),
      canvasRaised: mix(canvasRaised, other.canvasRaised),
      textPrimary: mix(textPrimary, other.textPrimary),
      textSecondary: mix(textSecondary, other.textSecondary),
      textDisabled: mix(textDisabled, other.textDisabled),
      accent: mix(accent, other.accent),
      accentSecondary: mix(accentSecondary, other.accentSecondary),
      gridPrimary: mix(gridPrimary, other.gridPrimary),
      gridSecondary: mix(gridSecondary, other.gridSecondary),
      border: mix(border, other.border),
      borderStrong: mix(borderStrong, other.borderStrong),
      activeNote: mix(activeNote, other.activeNote),
      inactiveNote: mix(inactiveNote, other.inactiveNote),
      error: mix(error, other.error),
      success: mix(success, other.success),
      hoverOverlay: mix(hoverOverlay, other.hoverOverlay),
      pressedOverlay: mix(pressedOverlay, other.pressedOverlay),
      selectedOverlay: mix(selectedOverlay, other.selectedOverlay),
      scrim: mix(scrim, other.scrim),
    );
  }
}
