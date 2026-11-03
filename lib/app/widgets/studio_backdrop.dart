import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Статичная фактура: repaint boundary отделяет зерно от курсора playback,
/// а постоянный seed предотвращает мерцание при изменении размера окна.
class StudioBackdrop extends StatelessWidget {
  const StudioBackdrop({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Stack(
    children: [
      const Positioned.fill(
        child: RepaintBoundary(child: CustomPaint(painter: _GrainPainter())),
      ),
      child,
    ],
  );
}

class _GrainPainter extends CustomPainter {
  const _GrainPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const RadialGradient(
          radius: 1,
          colors: [Color(0xFF171716), Color(0xFF0D0D0C)],
        ).createShader(rect),
    );
    final random = math.Random(960);
    final paint = Paint()..color = const Color(0x09FFFFFF);
    for (var i = 0; i < size.width * size.height / 38; i++) {
      canvas.drawCircle(
        Offset(
          random.nextDouble() * size.width,
          random.nextDouble() * size.height,
        ),
        .45,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _GrainPainter oldDelegate) => false;
}
