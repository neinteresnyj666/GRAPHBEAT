import 'dart:math' as math;
import 'dart:ui';

import '../../../../app/theme/app_colors.dart';
import '../../domain/entities/instrument.dart';
import '../../domain/entities/note.dart';
import 'staff_glyphs.dart';

/// Маркер ввода отделён от нотной головки партитуры: все инструменты в сетке
/// имеют одинаковый ромб, а акцент, ghost и open читаются внутри него.
abstract final class GridHitPainter {
  static void paint({
    required Canvas canvas,
    required Offset center,
    required double diameter,
    required DrumInstrument instrument,
    required NoteArticulation articulation,
    DrumTechnique technique = DrumTechnique.standard,
    RollSpec? roll,
    int velocity = 96,
    required StudioPalette palette,
    bool selected = false,
    bool preview = false,
    Color? markerColor,
  }) {
    final r = diameter / 2;
    final effectiveArticulation = instrument.supportsArticulation(articulation)
        ? articulation
        : NoteArticulation.normal;
    final DrumTechnique effectiveTechnique =
        instrument.supportsTechnique(technique)
        ? technique
        : DrumTechnique.standard;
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
          ..color = (markerColor ?? palette.textPrimary).withValues(alpha: .28)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, diameter * .16),
      );
      canvas.drawPath(
        diamond(r),
        Paint()
          ..color = (markerColor ?? palette.textPrimary).withValues(alpha: .32)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, diameter * .07),
      );
    }
    canvas.drawPath(
      diamond(r),
      Paint()
        ..color = (markerColor ?? palette.textPrimary).withValues(
          alpha: preview ? .25 : 1,
        ),
    );
    _paintInstrument(
      canvas,
      instrument.id,
      effectiveArticulation,
      effectiveTechnique,
      center,
      diameter,
      palette,
    );
    if (!preview && roll != null) {
      final Paint rollInk = Paint()
        ..color = palette.background
        ..strokeWidth = (diameter * .12).clamp(1.4, 2.6)
        ..strokeCap = StrokeCap.round;
      if (roll.kind == RollKind.doubleStroke) {
        // Match the compact roll mark from the reference: one bold diagonal
        // across the centre of the diamond, independent of slash density.
        canvas.drawLine(
          center + Offset(-r * .32, r * .32),
          center + Offset(r * .32, -r * .32),
          rollInk,
        );
      } else {
        final int slashes = roll.notationSlashCount;
        for (var index = 0; index < slashes; index++) {
          final double x = center.dx + r * .25 + index * r * .18;
          final double y = center.dy - r * .88;
          canvas.drawLine(
            Offset(x, y + r * .28),
            Offset(x + r * .25, y),
            rollInk,
          );
        }
      }
    }
    if (!preview &&
        effectiveArticulation == NoteArticulation.accent &&
        !_usesAccentChevron(instrument.family)) {
      canvas.drawPath(
        diamond(r * .86),
        Paint()
          ..color = palette.background
          ..style = PaintingStyle.stroke
          ..strokeWidth = (diameter * .03).clamp(.7, 1.2),
      );
    }
    if (!preview && effectiveTechnique != DrumTechnique.standard) {
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.scale(diameter / 40);
      final Paint techniqueInk = Paint()
        ..color = palette.background
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;
      switch (effectiveTechnique) {
        case DrumTechnique.standard:
          break;
        case DrumTechnique.sideStick:
          canvas.drawLine(
            const Offset(-3, -3),
            const Offset(3, 3),
            techniqueInk,
          );
          canvas.drawLine(
            const Offset(3, -3),
            const Offset(-3, 3),
            techniqueInk,
          );
        case DrumTechnique.rimshot:
          canvas.drawPath(
            Path()
              ..moveTo(0, -4)
              ..lineTo(4, 0)
              ..lineTo(0, 4)
              ..lineTo(-4, 0)
              ..close(),
            techniqueInk,
          );
        case DrumTechnique.halfOpen:
          break;
        case DrumTechnique.open:
          canvas.drawCircle(Offset.zero, 9, techniqueInk);
        case DrumTechnique.pedal:
        case DrumTechnique.bell:
        case DrumTechnique.edge:
          break;
        case DrumTechnique.choked:
          canvas.drawCircle(
            const Offset(0, -12),
            1.8,
            Paint()..color = palette.background,
          );
      }
      canvas.restore();
    }
    if (preview ||
        _instrumentOwnsItsSymbol(instrument.id) ||
        effectiveArticulation == NoteArticulation.normal) {
      return;
    }
    // Масштабируется вместе с маркером, чтобы символ не выходил за ромб
    // в плотных триолях и в укороченной последней ячейке нечётного такта.
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(diameter / 40);
    final ink = Paint()
      ..color = palette.background
      ..strokeWidth = 1.7
      ..style = PaintingStyle.stroke;
    switch (effectiveArticulation) {
      case NoteArticulation.accent:
        canvas.drawPath(
          velocity >= 127
              ? (Path()
                  ..moveTo(-5, -1)
                  ..lineTo(0, 3)
                  ..lineTo(5, -1))
              : (Path()
                  ..moveTo(-6, -4)
                  ..lineTo(6, 0)
                  ..lineTo(-6, 4)),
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
      case NoteArticulation.footSplash:
        canvas.drawCircle(Offset.zero, 5, ink);
      case NoteArticulation.normal:
        break;
    }
    canvas.restore();
  }

  static bool _usesAccentChevron(InstrumentFamily family) =>
      family == InstrumentFamily.bassDrum ||
      family == InstrumentFamily.snare ||
      family == InstrumentFamily.tom;

  static bool _instrumentOwnsItsSymbol(String id) => switch (id) {
    'hi-hat' ||
    'closed-hi-hat' ||
    'open-hi-hat' ||
    'half-open-hi-hat' ||
    'pedal-hi-hat' ||
    'hi-hat-splash' ||
    'ride' ||
    'ride-bell' ||
    'cowbell' ||
    'crash' ||
    'china' ||
    'stack' ||
    'splash' => true,
    _ => false,
  };

  static void _paintInstrument(
    Canvas canvas,
    String id,
    NoteArticulation articulation,
    DrumTechnique technique,
    Offset center,
    double diameter,
    StudioPalette palette,
  ) {
    final scale = diameter / 40;
    final ink = Paint()
      ..color = palette.background
      ..strokeWidth = math.max(1, 1.8 * scale)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    final fill = Paint()
      ..color = palette.background
      ..style = PaintingStyle.fill;
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(scale);
    switch (id) {
      case 'hi-hat' ||
          'closed-hi-hat' ||
          'open-hi-hat' ||
          'half-open-hi-hat' ||
          'pedal-hi-hat' ||
          'hi-hat-splash':
        final bool halfOpen =
            id == 'half-open-hi-hat' || technique == DrumTechnique.halfOpen;
        if (halfOpen) {
          canvas.drawCircle(Offset.zero, 9, ink);
          canvas.drawLine(
            const Offset(-4.5, 4.5),
            const Offset(4.5, -4.5),
            ink,
          );
          break;
        }
        canvas.drawLine(const Offset(-6, -6), const Offset(6, 6), ink);
        canvas.drawLine(const Offset(6, -6), const Offset(-6, 6), ink);
        if (id == 'open-hi-hat' ||
            id == 'hi-hat-splash' ||
            articulation == NoteArticulation.open ||
            articulation == NoteArticulation.footSplash) {
          canvas.drawCircle(Offset.zero, 9, ink);
        }
      case 'ride':
        if (technique == DrumTechnique.bell) {
          canvas.drawPath(
            Path()
              ..moveTo(0, -7)
              ..lineTo(7, 0)
              ..lineTo(0, 7)
              ..lineTo(-7, 0)
              ..close(),
            fill,
          );
        } else {
          canvas.drawLine(const Offset(-6, -6), const Offset(6, 6), ink);
          canvas.drawLine(const Offset(6, -6), const Offset(-6, 6), ink);
          canvas.drawLine(const Offset(-8, 0), const Offset(8, 0), ink);
        }
      case 'ride-bell':
        canvas.drawPath(
          Path()
            ..moveTo(0, -7)
            ..lineTo(7, 0)
            ..lineTo(0, 7)
            ..lineTo(-7, 0)
            ..close(),
          fill,
        );
      case 'cowbell':
        StaffGlyphs.draw(
          canvas,
          String.fromCharCode(0xE0BE),
          Offset(0, 40 / diameter),
          palette.background,
          size: 48,
        );
      case 'stack':
      case 'china' || 'splash':
        StaffGlyphs.drawInstrumentHead(
          canvas,
          Offset.zero,
          DrumKit.requireById(id),
          240,
          technique,
          palette.background,
          size: 48,
          useStaffHead: false,
        );
      case 'crash':
        StaffGlyphs.drawInstrumentHead(
          canvas,
          Offset.zero,
          DrumKit.requireById(id),
          240,
          technique,
          palette.background,
          size: 48,
          useStaffHead: false,
        );
      default:
        break;
    }
    canvas.restore();
  }
}
