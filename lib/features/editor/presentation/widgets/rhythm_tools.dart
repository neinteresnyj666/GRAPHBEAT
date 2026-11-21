import 'package:flutter/material.dart';

import 'dart:math' as math;

import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_dialog.dart';
import '../../domain/entities/triplet_feel.dart';
import '../painters/staff_glyphs.dart';

enum RhythmSymbolKind { triplet, feel, feelButton, tie }

class RhythmSymbol extends StatelessWidget {
  const RhythmSymbol({
    super.key,
    required this.kind,
    required this.color,
    this.feel = TripletFeel.triplet8th,
    this.width = 28,
    this.height = 24,
  });
  final RhythmSymbolKind kind;
  final Color color;
  final TripletFeel feel;
  final double width, height;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    height: height,
    child: CustomPaint(painter: _RhythmSymbolPainter(kind, color, feel)),
  );
}

class _RhythmSymbolPainter extends CustomPainter {
  const _RhythmSymbolPainter(this.kind, this.color, this.feel);
  final RhythmSymbolKind kind;
  final Color color;
  final TripletFeel feel;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    final design = switch (kind) {
      RhythmSymbolKind.triplet => const Size(80, 56),
      RhythmSymbolKind.tie => const Size(64, 72),
      RhythmSymbolKind.feelButton => const Size(96, 76),
      RhythmSymbolKind.feel => const Size(144, 76),
    };
    // Preserve Bravura's native proportions in every button and menu cell.
    final scale = math.min(
      size.width / design.width,
      size.height / design.height,
    );
    canvas.translate(
      (size.width - design.width * scale) / 2,
      (size.height - design.height * scale) / 2,
    );
    canvas.scale(scale);
    // The feel button now contains only the note pair. Recenter that pair and
    // its triplet bracket in the button instead of leaving equation spacing.
    if (kind == RhythmSymbolKind.feelButton) canvas.translate(-14, 0);
    // Optical centering leaves breathing room above the raised tuplet digit.
    // Use the same baseline shift for every equation so the menu stays aligned.
    if (kind == RhythmSymbolKind.feel) canvas.translate(0, 8);
    final stroke = Paint()
      ..color = color
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;
    final beam = Paint()
      ..color = color
      ..strokeWidth = 3;
    final fill = Paint()..color = color;
    void bracket(double x, double right, double y, {double digitOffsetY = 0}) {
      canvas.drawPath(
        Path()
          ..moveTo(x, y + 5)
          ..lineTo(x, y)
          ..lineTo((x + right) / 2 - 8, y),
        stroke,
      );
      canvas.drawPath(
        Path()
          ..moveTo((x + right) / 2 + 8, y)
          ..lineTo(right, y)
          ..lineTo(right, y + 5),
        stroke,
      );
      StaffGlyphs.drawCentered(
        canvas,
        '\uE883',
        Offset((x + right) / 2, y + digitOffsetY),
        color,
        size: 40,
      );
    }

    void pair(
      double x,
      double right, {
      int beams = 1,
      int leftBeams = 0,
      int rightBeams = 0,
      bool dotLeft = false,
      bool dotRight = false,
    }) {
      for (final xx in [x, right]) {
        StaffGlyphs.drawCentered(
          canvas,
          '\uE0A4',
          Offset(xx, 51),
          color,
          size: 40,
        );
        canvas.drawLine(Offset(xx + 5, 51), Offset(xx + 5, 20), stroke);
      }
      for (var b = 0; b < beams; b++) {
        canvas.drawLine(
          Offset(x + 5, 20 + b * 5),
          Offset(right + 5, 20 + b * 5),
          beam,
        );
      }
      for (var b = beams; b < leftBeams; b++) {
        canvas.drawLine(
          Offset(x + 5, 20 + b * 5),
          Offset(x + 15, 20 + b * 5),
          beam,
        );
      }
      for (var b = beams; b < rightBeams; b++) {
        if (beams == 0) {
          StaffGlyphs.flag(
            canvas,
            Offset(right + 5, 20),
            rightBeams,
            true,
            color,
          );
          break;
        }
        canvas.drawLine(
          Offset(right - 5, 20 + b * 5),
          Offset(right + 5, 20 + b * 5),
          beam,
        );
      }
      if (dotLeft) canvas.drawCircle(Offset(x + 11, 51), 1.6, fill);
      if (dotRight) canvas.drawCircle(Offset(right + 11, 51), 1.6, fill);
    }

    if (kind == RhythmSymbolKind.triplet) {
      // The tuplet digit is vertically centered on the bracket line, as in
      // the reference; the compact bracket span keeps the whole mark centered.
      bracket(13, 67, 31);
    } else if (kind == RhythmSymbolKind.tie) {
      pair(16, 43, beams: 0);
      canvas.drawPath(
        Path()
          ..moveTo(16, 59)
          ..quadraticBezierTo(29.5, 75, 43, 59),
        stroke,
      );
    } else if (kind == RhythmSymbolKind.feelButton) {
      pair(43, 76, beams: 1, rightBeams: 2, dotLeft: true);
      bracket(43, 81, 7);
    } else {
      final sixteenth = feel.unit == 240;
      final beams = sixteenth ? 2 : 1;
      pair(10, 36, beams: beams);
      canvas.drawLine(const Offset(58, 33), const Offset(70, 33), stroke);
      canvas.drawLine(const Offset(58, 40), const Offset(70, 40), stroke);
      final triplet =
          feel == TripletFeel.triplet8th || feel == TripletFeel.triplet16th;
      final dotted =
          feel == TripletFeel.dotted8th || feel == TripletFeel.dotted16th;
      final scottish =
          feel == TripletFeel.scottish8th || feel == TripletFeel.scottish16th;
      pair(
        91,
        123,
        beams: triplet ? beams - 1 : beams,
        rightBeams: triplet
            ? beams
            : dotted
            ? beams + 1
            : beams,
        leftBeams: triplet
            ? beams - 1
            : scottish
            ? beams + 1
            : beams,
        dotLeft: dotted,
        dotRight: scottish,
      );
      if (triplet) bracket(91, 133, 7);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RhythmSymbolPainter old) =>
      kind != old.kind || color != old.color || feel != old.feel;
}

Future<TripletFeel?> showTripletFeel(
  BuildContext context,
  TripletFeel current,
) => showDialog<TripletFeel>(
  context: context,
  builder: (_) => _FeelDialog(current),
);

class _FeelDialog extends StatefulWidget {
  const _FeelDialog(this.current);
  final TripletFeel current;
  @override
  State<_FeelDialog> createState() => _FeelDialogState();
}

class _FeelDialogState extends State<_FeelDialog> {
  late TripletFeel selected = widget.current;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget tile(TripletFeel feel) => Semantics(
      selected: selected == feel,
      child: Material(
        color: selected == feel
            ? scheme.onSurface.withValues(alpha: .14)
            : scheme.onSurface.withValues(alpha: .035),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(6),
          side: BorderSide(
            color: selected == feel
                ? scheme.onSurface.withValues(alpha: .65)
                : scheme.outline,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => setState(() => selected = feel),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                RhythmSymbol(
                  kind: RhythmSymbolKind.feel,
                  color: scheme.onSurface,
                  feel: feel,
                  width: 132,
                  height: 70,
                ),
                const SizedBox(height: 6),
                Text(feel.label, style: const TextStyle(fontSize: 12)),
              ],
            ),
          ),
        ),
      ),
    );
    final values = TripletFeel.values.skip(1).toList();
    return AppDialog(
      title: 'TRIPLET FEEL',
      maxWidth: 380,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var row = 0; row < 3; row++)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  Expanded(child: tile(values[row * 2])),
                  const SizedBox(width: 6),
                  Expanded(child: tile(values[row * 2 + 1])),
                ],
              ),
            ),
          SizedBox(width: 162, child: tile(TripletFeel.none)),
        ],
      ),
      actions: [
        AppButton(
          label: 'Cancel',
          variant: AppButtonVariant.ghost,
          onPressed: () => Navigator.of(context).pop(),
        ),
        AppButton(
          label: 'OK',
          variant: AppButtonVariant.primary,
          onPressed: () => Navigator.of(context).pop(selected),
        ),
      ],
    );
  }
}
