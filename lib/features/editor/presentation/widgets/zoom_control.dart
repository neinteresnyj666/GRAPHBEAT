import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_typography.dart';

/// Compact zoom group for the score header. Zoom changes only the viewport;
/// it never alters musical values.
class ZoomControl extends StatelessWidget {
  const ZoomControl({
    super.key,
    required this.zoomPercent,
    this.gridZoomPercent = 100,
    required this.onZoomOut,
    required this.onZoomIn,
    required this.onReset,
    required this.palette,
  });

  final int zoomPercent;
  final int gridZoomPercent;
  final VoidCallback? onZoomOut;
  final VoidCallback? onZoomIn;
  final VoidCallback onReset;
  final StudioPalette palette;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 34,
      decoration: BoxDecoration(
        border: Border.all(color: palette.border),
        borderRadius: BorderRadius.circular(AppRadii.sm),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          _ZoomButton(
            icon: Icons.remove_rounded,
            tooltip: 'Zoom out',
            onPressed: onZoomOut,
            palette: palette,
          ),
          Tooltip(
            message: gridZoomPercent == 100
                ? 'Reset zoom'
                : 'Reset zoom. Score $zoomPercent%, grid $gridZoomPercent%',
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: onReset,
                hoverColor: palette.hoverOverlay,
                child: SizedBox(
                  width: gridZoomPercent == 100 ? 42 : 90,
                  height: 32,
                  child: Center(
                    child: Text(
                      gridZoomPercent == 100
                          ? '$zoomPercent%'
                          : '$zoomPercent% · $gridZoomPercent%',
                      style: StudioTypography.figure(
                        palette,
                        size: 10.5,
                      ).copyWith(color: palette.textPrimary, letterSpacing: 0),
                    ),
                  ),
                ),
              ),
            ),
          ),
          _ZoomButton(
            icon: Icons.add_rounded,
            tooltip: 'Zoom in',
            onPressed: onZoomIn,
            palette: palette,
          ),
        ],
      ),
    );
  }
}

class _ZoomButton extends StatelessWidget {
  const _ZoomButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    required this.palette,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final StudioPalette palette;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onPressed,
          hoverColor: palette.hoverOverlay,
          focusColor: palette.selectedOverlay,
          borderRadius: BorderRadius.circular(AppRadii.xs),
          child: SizedBox(
            width: 30,
            height: 32,
            child: Icon(
              icon,
              size: 15,
              color: onPressed == null
                  ? palette.textDisabled
                  : palette.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}
