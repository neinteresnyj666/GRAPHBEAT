import 'dart:math' as math;
import 'dart:ui';

import '../../../../app/theme/app_colors.dart';
import '../../domain/entities/note.dart';

/// Маркер ввода отделён от нотной головки партитуры: все инструменты в сетке
/// имеют одинаковый ромб, а акцент, ghost и open читаются внутри него.
abstract final class GridHitPainter {
  static void paint({
    required Canvas canvas,
    required Offset center,
    required double diameter,
    required NoteArticulation articulation,
    required StudioPalette palette,
    bool selected = false,
    bool preview = false,
  }) {
    final r = diameter / 2;
    Path diamond(double radius) => Path()
      ..moveTo(center.dx, center.dy - radius)
      ..lineTo(center.dx + radius, center.dy)
      ..lineTo(center.dx, center.dy + radius)
      ..lineTo(center.dx - radius, center.dy)
      ..close();
    if (selected) {
      canvas.drawPath(
        diamond(r + 1.5),
        Paint()
          ..color = palette.textPrimary.withValues(alpha: .28)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, diameter * .16),
      );
      canvas.drawPath(
        diamond(r),
        Paint()
          ..color = palette.textPrimary.withValues(alpha: .32)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, diameter * .07),
      );
    }
    canvas.drawPath(
      diamond(r),
      Paint()..color = palette.textPrimary.withValues(alpha: preview ? .25 : 1),
    );
    if (selected && !preview) {
      canvas.drawPath(
        diamond(r * .86),
        Paint()
          ..color = palette.background
          ..style = PaintingStyle.stroke
          ..strokeWidth = (diameter * .03).clamp(.7, 1.2),
      );
    }
    if (preview || articulation == NoteArticulation.normal) return;
    // Масштабируется вместе с маркером, чтобы символ не выходил за ромб
    // в плотных триолях и в укороченной последней ячейке нечётного такта.
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(diameter / 40);
    final ink = Paint()
      ..color = palette.background
      ..strokeWidth = 1.7
      ..style = PaintingStyle.stroke;
    switch (articulation) {
      case NoteArticulation.accent:
        canvas.drawPath(
          Path()
            ..moveTo(-6, -4)
            ..lineTo(6, 0)
            ..lineTo(-6, 4),
          ink,
        );
      case NoteArticulation.ghost:
        canvas.drawOval(
          const Rect.fromLTWH(-4, -4, 8, 8),
          Paint()..color = palette.background,
        );
        canvas.drawArc(
          const Rect.fromLTWH(-7, -6, 9, 12),
          math.pi * .65,
          math.pi * .7,
          false,
          ink,
        );
        canvas.drawArc(
          const Rect.fromLTWH(-2, -6, 9, 12),
          -math.pi * .35,
          math.pi * .7,
          false,
          ink,
        );
      case NoteArticulation.open:
        canvas.drawCircle(Offset.zero, 5, ink);
      case NoteArticulation.normal:
        break;
    }
    canvas.restore();
  }
}
