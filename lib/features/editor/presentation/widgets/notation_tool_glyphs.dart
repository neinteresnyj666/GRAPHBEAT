import 'package:flutter/material.dart';

import '../painters/staff_glyphs.dart';

/// The user supplied the exact pictogram used for breaking secondary beams.
/// Keep the source artwork intact and tint only its transparent pixels.
class BreakSecondaryBeamGlyph extends StatelessWidget {
  const BreakSecondaryBeamGlyph({super.key, required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/icons/break_secondary_beams.png',
    width: 30,
    height: 30,
    fit: BoxFit.contain,
    color: color,
    filterQuality: FilterQuality.high,
  );
}

enum NotationToolIcon {
  accent,
  marcato,
  crescendo,
  diminuendo,
  ghost,
  flam,
  drag,
  buzz,
  roll,
  autoStem,
  stemUp,
  stemDown,
  autoBeam,
  beam,
  breakBeam,
  breakSecondary,
}

/// Dock symbols share a 24 px height and the duration buttons' noteheads.
class NotationToolGlyph extends StatelessWidget {
  const NotationToolGlyph(
    this.icon, {
    super.key,
    required this.color,
    this.slashes = 1,
  });

  final NotationToolIcon icon;
  final Color color;
  final int slashes;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: icon == NotationToolIcon.autoBeam ? 28 : 24,
    height: 24,
    child: CustomPaint(painter: _NotationToolPainter(icon, color, slashes)),
  );
}

class _NotationToolPainter extends CustomPainter {
  const _NotationToolPainter(this.icon, this.color, this.slashes);

  final NotationToolIcon icon;
  final Color color;
  final int slashes;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = color
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    final fill = Paint()..color = color;

    void line(double x1, double y1, double x2, double y2) =>
        canvas.drawLine(Offset(x1, y1), Offset(x2, y2), stroke);

    void head(double x, double y) => StaffGlyphs.drawCentered(
      canvas,
      '\uE0A4',
      Offset(x, y),
      color,
      size: 19,
    );

    void note(double x, double y, double stemEnd) {
      final stemX = x + (stemEnd > y ? -2.3 : 2.3);
      head(x, y);
      line(stemX, y, stemX, stemEnd);
    }

    void beam(double left, double right, double y) =>
        canvas.drawRect(Rect.fromLTRB(left, y, right, y + 2.2), fill);

    void connectedPair() {
      note(4.5, 18, 5.5);
      note(17, 18, 5.5);
      beam(6.1, 20, 4.8);
    }

    void autoLabel(double x, double y) {
      final label = TextPainter(
        text: TextSpan(
          text: 'A',
          style: TextStyle(
            color: color,
            fontSize: 8,
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      label.paint(canvas, Offset(x, y));
      label.dispose();
    }

    switch (icon) {
      case NotationToolIcon.accent:
      case NotationToolIcon.marcato:
        final marcato = icon == NotationToolIcon.marcato;
        stroke.strokeWidth = 2;
        canvas.drawPath(
          marcato
              ? (Path()
                  ..moveTo(7, 16)
                  ..lineTo(12, 7)
                  ..lineTo(17, 16))
              : (Path()
                  ..moveTo(7, 8)
                  ..lineTo(17, 12)
                  ..lineTo(7, 16)),
          stroke,
        );
      case NotationToolIcon.crescendo:
      case NotationToolIcon.diminuendo:
        final crescendo = icon == NotationToolIcon.crescendo;
        final tip = crescendo ? 3.0 : 21.0;
        final mouth = crescendo ? 21.0 : 3.0;
        canvas.drawPath(
          Path()
            ..moveTo(mouth, 7)
            ..lineTo(tip, 12)
            ..lineTo(mouth, 17),
          stroke,
        );
      case NotationToolIcon.ghost:
        head(12, 12);
        canvas.drawPath(
          Path()
            ..moveTo(6, 6.5)
            ..quadraticBezierTo(1, 12, 6, 17.5)
            ..moveTo(18, 6.5)
            ..quadraticBezierTo(23, 12, 18, 17.5),
          stroke,
        );
      case NotationToolIcon.flam:
        note(9, 19, 4);
        StaffGlyphs.flag(
          canvas,
          const Offset(11.3, 4),
          1,
          true,
          color,
          size: 22,
        );
        line(7, 12, 16, 7.5);
      case NotationToolIcon.drag:
        note(5, 18.5, 4.5);
        note(16, 18.5, 4.5);
        beam(6.6, 19, 3.8);
        beam(6.6, 19, 8);
      case NotationToolIcon.buzz:
      case NotationToolIcon.roll:
        const stemBottom = 20.0;
        const stemTop = 3.0;
        const stemX = 12.0;
        note(stemX - 2.3, stemBottom, stemTop);
        if (icon == NotationToolIcon.buzz) {
          StaffGlyphs.drawCentered(
            canvas,
            '\uE22A',
            const Offset(
              stemX + StaffGlyphs.buzzRollCenteringOffset * 24 / 40,
              (stemTop + stemBottom) / 2 - 0.6,
            ),
            color,
            size: 24,
          );
        } else {
          stroke.strokeWidth = 1.8;
          for (int i = 0; i < slashes; i++) {
            final y = 8.5 + (i - (slashes - 1) / 2) * 3.3;
            line(stemX - 3.1, y + 1.3, stemX + 3.1, y - 1.3);
          }
        }
      case NotationToolIcon.autoStem:
        note(6.5, 19, 3.5);
        autoLabel(14, 6);
      case NotationToolIcon.stemUp:
      case NotationToolIcon.stemDown:
        final up = icon == NotationToolIcon.stemUp;
        note(up ? 6.5 : 8.5, up ? 19 : 5, up ? 3.5 : 20.5);
        final tip = up ? 6.5 : 17.5;
        final base = up ? 10.0 : 14.0;
        line(17.5, base, 20.5, tip);
        line(20.5, tip, 23, base);
      case NotationToolIcon.autoBeam:
        canvas.save();
        canvas.translate(-2.2, 0);
        connectedPair();
        canvas.restore();
        autoLabel(22.3, 7);
      case NotationToolIcon.beam:
        connectedPair();
      case NotationToolIcon.breakBeam:
      case NotationToolIcon.breakSecondary:
        note(4.5, 18, 5.5);
        note(17, 18, 5.5);
        if (icon != NotationToolIcon.breakBeam) {
          beam(6.1, 20, 4.8);
        }
        final y = icon == NotationToolIcon.breakBeam ? 4.8 : 9.3;
        beam(6.1, 10.8, y);
        beam(15.3, 20, y);
    }
  }

  @override
  bool shouldRepaint(covariant _NotationToolPainter oldDelegate) =>
      oldDelegate.icon != icon ||
      oldDelegate.color != color ||
      oldDelegate.slashes != slashes;
}
