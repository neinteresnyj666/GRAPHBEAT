import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../playback/presentation/playback_controller.dart';
import '../painters/staff_painter.dart';

/// An audio-clock driven overlay that repaints without rebuilding the score.
class StaffPlayhead extends ConsumerStatefulWidget {
  const StaffPlayhead({
    super.key,
    required this.metrics,
    required this.scoreStartTick,
    required this.color,
  });

  final StaffPainter metrics;
  final int scoreStartTick;
  final Color color;

  @override
  ConsumerState<StaffPlayhead> createState() => _StaffPlayheadState();
}

class _StaffPlayheadState extends ConsumerState<StaffPlayhead>
    with SingleTickerProviderStateMixin {
  final _position = ValueNotifier<double?>(null);
  late final Ticker _ticker = createTicker(_advance);

  void _advance(Duration _) {
    final tick = ref.read(playbackProvider.notifier).visualTickForFrame();
    final localTick = tick - widget.scoreStartTick;
    _position.value =
        localTick >= 0 && localTick < widget.metrics.timelineLength
        ? widget.metrics.xForTimelineTick(localTick)
        : null;
  }

  @override
  Widget build(BuildContext context) {
    final playing = ref.watch(
      playbackProvider.select((value) => value.playing),
    );
    if (!playing) {
      if (_ticker.isActive) _ticker.stop();
      _position.value = null;
      return const SizedBox.expand();
    }
    if (!_ticker.isActive) _ticker.start();
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(painter: _PlayheadPainter(_position, widget.color)),
      ),
    );
  }

  @override
  void dispose() {
    _ticker.dispose();
    _position.dispose();
    super.dispose();
  }
}

class _PlayheadPainter extends CustomPainter {
  _PlayheadPainter(this.position, this.color) : super(repaint: position);

  final ValueNotifier<double?> position;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final x = position.value;
    if (x == null) return;
    final start = Offset(x, 38 * StaffPainter.scale);
    final end = Offset(x, 185 * StaffPainter.scale);
    canvas.drawLine(
      start,
      end,
      Paint()
        ..color = color.withValues(alpha: .32)
        ..strokeWidth = 6 * StaffPainter.scale
        ..strokeCap = StrokeCap.round
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );
    canvas.drawLine(
      start,
      end,
      Paint()
        ..color = color
        ..strokeWidth = StaffPainter.scale
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_PlayheadPainter old) =>
      position != old.position || color != old.color;
}
