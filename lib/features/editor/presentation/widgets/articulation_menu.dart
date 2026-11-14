import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../domain/entities/note.dart';

/// Compact visual key for an articulation. The mark is a miniature of the
/// symbol drawn on the notation canvas.
class ArticulationGlyph extends StatelessWidget {
  const ArticulationGlyph({
    super.key,
    required this.articulation,
    required this.palette,
    this.color,
    this.size = 18,
  });

  final NoteArticulation articulation;
  final StudioPalette palette;
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _ArticulationGlyphPainter(
        articulation: articulation,
        color: color ?? palette.textPrimary,
      ),
    );
  }
}

class _ArticulationGlyphPainter extends CustomPainter {
  const _ArticulationGlyphPainter({
    required this.articulation,
    required this.color,
  });

  final NoteArticulation articulation;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset center = size.center(Offset.zero);
    final Paint stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    switch (articulation) {
      case NoteArticulation.normal:
        canvas.drawOval(
          Rect.fromCenter(center: center, width: 10, height: 7.5),
          Paint()..color = color,
        );
      case NoteArticulation.accent:
        final Path accent = Path()
          ..moveTo(center.dx - 3.5, center.dy - 6)
          ..lineTo(center.dx + 4, center.dy)
          ..lineTo(center.dx - 3.5, center.dy + 6);
        canvas.drawPath(accent, stroke);
      case NoteArticulation.ghost:
        canvas.drawOval(
          Rect.fromCenter(center: center, width: 9, height: 6.5),
          stroke..strokeWidth = 1.2,
        );
        canvas.drawArc(
          Rect.fromCenter(
            center: center.translate(-4, 0),
            width: 4,
            height: 14,
          ),
          -1.2,
          2.4,
          false,
          stroke,
        );
        canvas.drawArc(
          Rect.fromCenter(center: center.translate(4, 0), width: 4, height: 14),
          1.9,
          2.4,
          false,
          stroke,
        );
      case NoteArticulation.open:
        canvas.drawCircle(center, 5.2, stroke);
        canvas.drawCircle(center, 1.2, Paint()..color = color);
      case NoteArticulation.footSplash:
        canvas.drawCircle(center, 5.2, stroke);
        canvas.drawLine(
          center.translate(-2.2, 1.5),
          center.translate(2.2, -1.5),
          stroke,
        );
    }
  }

  @override
  bool shouldRepaint(covariant _ArticulationGlyphPainter oldDelegate) {
    return oldDelegate.articulation != articulation ||
        oldDelegate.color != color;
  }
}

/// The horizontal articulation chooser shown for the selected note.
class ArticulationMenu extends StatelessWidget {
  const ArticulationMenu({
    super.key,
    required this.articulations,
    required this.selected,
    required this.onSelected,
    required this.palette,
    this.compact = false,
  });

  final List<NoteArticulation> articulations;
  final NoteArticulation selected;
  final ValueChanged<NoteArticulation> onSelected;
  final StudioPalette palette;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: palette.background,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (final NoteArticulation articulation in articulations)
            _ArticulationChoice(
              articulation: articulation,
              selected: articulation == selected,
              onSelected: () => onSelected(articulation),
              palette: palette,
              theme: theme,
              compact: compact,
            ),
        ],
      ),
    );
  }
}

class _ArticulationChoice extends StatelessWidget {
  const _ArticulationChoice({
    required this.articulation,
    required this.selected,
    required this.onSelected,
    required this.palette,
    required this.theme,
    required this.compact,
  });

  final NoteArticulation articulation;
  final bool selected;
  final VoidCallback onSelected;
  final StudioPalette palette;
  final ThemeData theme;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: 'Use ${articulation.label.toLowerCase()} articulation',
      child: Tooltip(
        message: articulation.label,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onSelected,
            borderRadius: BorderRadius.circular(AppRadii.sm),
            hoverColor: palette.hoverOverlay,
            focusColor: palette.selectedOverlay,
            splashFactory: NoSplash.splashFactory,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 100),
              curve: Curves.easeOut,
              height: 34,
              padding: const EdgeInsets.symmetric(horizontal: 9),
              decoration: BoxDecoration(
                color: selected
                    ? palette.surfaceInteractive
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(AppRadii.sm),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  ArticulationGlyph(
                    articulation: articulation,
                    palette: palette,
                    color: selected ? palette.accent : palette.textSecondary,
                    size: 16,
                  ),
                  if (!compact) ...<Widget>[
                    const SizedBox(width: 5),
                    Text(
                      articulation.label,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: selected
                            ? palette.textPrimary
                            : palette.textSecondary,
                        fontWeight: selected
                            ? FontWeight.w600
                            : FontWeight.w500,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
