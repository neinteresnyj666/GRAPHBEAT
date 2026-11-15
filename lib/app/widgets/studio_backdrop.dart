import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

class StudioBackdrop extends StatelessWidget {
  const StudioBackdrop({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned.fill(
        child: RepaintBoundary(
          child: FutureBuilder<ui.Image>(
            future: _GrainTile.atDensity(
              MediaQuery.devicePixelRatioOf(context) >= 1.5 ? 2 : 1,
            ),
            builder: (context, snapshot) =>
                CustomPaint(painter: _BackdropPainter(snapshot.data)),
          ),
        ),
      ),
      child,
    ],
  );
}

abstract final class _GrainTile {
  static const size = 512.0;
  static const radius = .45;

  // The two shared tiles occupy at most 5 MiB of uncompressed RGBA. They
  // survive resize and tab changes without retaining full-screen textures.
  static final _images = <int, Future<ui.Image>>{};

  static Future<ui.Image> atDensity(int density) =>
      _images.putIfAbsent(density, () => _rasterize(density));

  static Future<ui.Image> _rasterize(int density) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(density.toDouble());
    final random = math.Random(960);
    final paint = Paint()..color = const Color(0x09FFFFFF);
    for (var i = 0; i < size * size / 38; i++) {
      final x = random.nextDouble() * size;
      final y = random.nextDouble() * size;
      // Copy circles that touch an edge so the repeated tile has no seams.
      final xs = [x, if (x < radius) x + size, if (x > size - radius) x - size];
      final ys = [y, if (y < radius) y + size, if (y > size - radius) y - size];
      for (final tileX in xs) {
        for (final tileY in ys) {
          canvas.drawCircle(Offset(tileX, tileY), radius, paint);
        }
      }
    }
    final picture = recorder.endRecording();
    final pixels = (size * density).round();
    try {
      return await picture.toImage(pixels, pixels);
    } finally {
      picture.dispose();
    }
  }
}

class _BackdropPainter extends CustomPainter {
  const _BackdropPainter(this.grain);

  final ui.Image? grain;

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
    final tile = grain;
    if (tile == null) return;
    const tileSize = _GrainTile.size;
    final source = Rect.fromLTWH(
      0,
      0,
      tile.width.toDouble(),
      tile.height.toDouble(),
    );
    final paint = Paint()..filterQuality = FilterQuality.low;
    canvas.save();
    canvas.clipRect(rect);
    for (var y = 0.0; y < size.height; y += tileSize) {
      for (var x = 0.0; x < size.width; x += tileSize) {
        canvas.drawImageRect(
          tile,
          source,
          Rect.fromLTWH(x, y, tileSize, tileSize),
          paint,
        );
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BackdropPainter oldDelegate) =>
      grain != oldDelegate.grain;
}
