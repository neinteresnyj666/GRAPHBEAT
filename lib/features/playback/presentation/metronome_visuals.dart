import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_spacing.dart';
import '../domain/metronome_program.dart';
import 'standalone_metronome_controller.dart';

class MetronomePulseDisplay extends StatelessWidget {
  const MetronomePulseDisplay({
    super.key,
    required this.state,
    required this.phase,
    required this.quietBar,
    required this.reducedMotion,
    required this.large,
  });

  final StandaloneMetronomeState state;
  final ValueNotifier<double?> phase;
  final bool Function(int) quietBar;
  final bool reducedMotion, large;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final t = state.training;
      final rings = t.poly && !t.grid;
      final width = math.min(bounds.maxWidth, large ? 590.0 : 470.0);
      final height = math.min(bounds.maxHeight, large ? 450.0 : 274.0);
      return SizedBox(
        width: rings ? math.min(width, height) : width,
        height: height,
        child: RepaintBoundary(
          child: CustomPaint(
            painter: _PulsePainter(
              state,
              phase,
              quietBar,
              context.studio,
              reducedMotion,
            ),
          ),
        ),
      );
    },
  );
}

class _PulsePainter extends CustomPainter {
  _PulsePainter(
    this.state,
    this.phase,
    this.quietBar,
    this.palette,
    this.reduced,
  ) : lengths = state.pulseLengths,
      clicks = state.clicks.map((click) => click.tick).toList(),
      super(repaint: phase);

  final StandaloneMetronomeState state;
  final ValueNotifier<double?> phase;
  final bool Function(int) quietBar;
  final StudioPalette palette;
  final bool reduced;
  final List<int> lengths;
  final List<double> clicks;

  Paint get _outline => Paint()
    ..color = palette.textSecondary
    ..strokeWidth = 1.25
    ..style = PaintingStyle.stroke;
  Paint get _fill => Paint()..color = palette.textPrimary;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final t = state.training;
    final tick = phase.value;
    final bar = state.timeSignature.measureTicks;
    final quiet = tick != null && quietBar(tick ~/ bar);
    if (quiet && t.guide == MetronomeVisualGuide.hidden) return;
    final visible = quiet && t.guide == MetronomeVisualGuide.barOnly
        ? null
        : tick;
    if (!t.poly) {
      final center = size.center(Offset.zero);
      final radius = math.min(size.height * .35, 83.0);
      canvas.drawCircle(center, radius, _outline..color = palette.border);
      final fraction = (visible ?? 0) % bar / bar;
      if (visible != null && !reduced) {
        canvas.drawArc(
          Rect.fromCircle(center: center, radius: radius),
          -math.pi / 2,
          fraction * math.pi * 2,
          false,
          _outline,
        );
      }
      var start = 0;
      for (var i = 0; i < lengths.length; i++) {
        final angle = 2 * math.pi * start / bar - math.pi / 2;
        final mark = center + Offset(math.cos(angle), math.sin(angle)) * radius;
        final local = (visible ?? 0) % bar;
        final hit = clicks.lastWhere(
          (click) => click <= local,
          orElse: () => -1,
        );
        final active =
            visible != null && hit >= start && local < start + lengths[i];
        final strength = !active
            ? 0.0
            : reduced
            ? 1.0
            : math
                  .pow(
                    (1 - (local - hit) / (lengths[i] / state.mode.parts)).clamp(
                      0,
                      1,
                    ),
                    3,
                  )
                  .toDouble();
        canvas.drawCircle(
          mark,
          5 + strength * 2,
          _fill
            ..color = palette.textPrimary.withValues(alpha: .3 + strength * .7),
        );
        start += lengths[i];
      }
      _text(canvas, state.timeSignature.label, center, size: 31, bold: true);
      return;
    }

    final common = t.b * state.tempoUnit.ticks;
    final programTick = t.map && visible != null
        ? visible % (t.totalBars * bar)
        : visible;
    final cycle = programTick == null ? null : programTick % common / common;
    if (t.grid) {
      _grid(canvas, size, cycle, t);
    } else {
      _rings(canvas, size, cycle, t);
    }
  }

  void _rings(Canvas canvas, Size size, double? phase, MetronomeTraining t) {
    final center = size.center(Offset.zero);
    final outer = math.min(size.width, size.height) / 2 - 9;
    if (outer < 19) return;
    final inner = outer * .70;
    canvas.drawCircle(center, outer, _outline..color = palette.textPrimary);
    canvas.drawCircle(center, inner, _outline);
    if (phase != null && !reduced) {
      final angle = phase * 2 * math.pi - math.pi / 2;
      final ray = Offset(math.cos(angle), math.sin(angle));
      final start = center + ray * (inner * .60);
      final end = center + ray * outer;
      canvas.drawLine(
        start,
        end,
        Paint()
          ..strokeWidth = 1.4
          ..shader = LinearGradient(
            colors: [
              palette.textPrimary.withValues(alpha: 0),
              palette.textPrimary,
            ],
          ).createShader(Rect.fromPoints(start, end).inflate(.01)),
      );
    }
    void voice(int count, double radius, bool diamond, bool muted) {
      final pulse = (phase ?? 0) * count;
      final hot = pulse.floor() % count;
      final fade = phase == null
          ? 0.0
          : reduced
          ? 1.0
          : math.pow(1 - pulse % 1, 4).toDouble();
      for (var i = 0; i < count; i++) {
        final angle = 2 * math.pi * i / count - math.pi / 2;
        final at = center + Offset(math.cos(angle), math.sin(angle)) * radius;
        final strong = i == hot ? fade : 0.0;
        final r = 5.7 + 2.4 * strong;
        final ink = _fill
          ..color = palette.textPrimary.withValues(
            alpha: muted ? .24 : .75 + strong * .25,
          );
        if (diamond) {
          canvas.drawPath(
            Path()
              ..moveTo(at.dx, at.dy - r * 1.2)
              ..lineTo(at.dx + r, at.dy)
              ..lineTo(at.dx, at.dy + r * 1.2)
              ..lineTo(at.dx - r, at.dy)
              ..close(),
            ink,
          );
        } else {
          canvas.drawCircle(
            at,
            r,
            Paint()
              ..color = strong > .5 ? palette.textPrimary : palette.background,
          );
          canvas.drawCircle(
            at,
            r,
            ink
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.7,
          );
        }
      }
    }

    voice(t.a, outer, true, t.aMute || (t.bSolo && !t.aSolo));
    voice(t.b, inner, false, t.bMute || (t.aSolo && !t.bSolo));
    _text(
      canvas,
      '${t.a} : ${t.b}',
      center.translate(0, -13),
      size: 32,
      bold: true,
    );
    _text(
      canvas,
      'COMMON CYCLE',
      center.translate(0, 16),
      size: 9,
      spacing: 1.6,
    );
    _text(canvas, '${t.b} beats', center.translate(0, 34), size: 12);
  }

  void _grid(Canvas canvas, Size size, double? phase, MetronomeTraining t) {
    final left = 31.0, right = size.width - 22;
    final top = size.height * .38, bottom = size.height * .65;
    for (final (label, y, count, muted) in [
      ('A', top, t.a, t.aMute || (t.bSolo && !t.aSolo)),
      ('B', bottom, t.b, t.bMute || (t.aSolo && !t.bSolo)),
    ]) {
      _text(canvas, label, Offset(11, y), size: 12, bold: true);
      canvas.drawLine(Offset(left, y), Offset(right, y), _outline);
      for (var i = 0; i < count; i++) {
        final point = Offset(left + (right - left) * i / count, y);
        final active = phase != null && (phase * count).floor() == i;
        final strength = active
            ? (reduced ? 1.0 : math.pow(1 - phase * count % 1, 3).toDouble())
            : 0.0;
        canvas.drawCircle(
          point,
          4 + strength * 3,
          _fill
            ..color = palette.textPrimary.withValues(
              alpha: muted ? .25 : .69 + strength * .31,
            ),
        );
      }
    }
    if (phase != null && !reduced) {
      final x = left + (right - left) * phase;
      canvas.drawLine(
        Offset(x, top - 13),
        Offset(x, bottom + 13),
        _outline..color = palette.textPrimary,
      );
    }
    _text(
      canvas,
      '${t.a} : ${t.b}',
      Offset(size.width / 2, size.height * .19),
      size: 25,
      bold: true,
    );
    _text(
      canvas,
      'COMMON CYCLE · ${t.b} BEATS',
      Offset(size.width / 2, size.height * .82),
      size: 10,
      spacing: 1.2,
    );
  }

  void _text(
    Canvas canvas,
    String text,
    Offset center, {
    required double size,
    bool bold = false,
    double spacing = 0,
  }) => _drawText(
    canvas,
    text,
    center,
    palette.textPrimary,
    size,
    spacing: spacing,
    bold: bold,
  );

  @override
  bool shouldRepaint(covariant _PulsePainter old) =>
      old.state != state || old.palette != palette || old.reduced != reduced;
}

class MetronomeBarStrip extends StatelessWidget {
  const MetronomeBarStrip({
    super.key,
    required this.phase,
    required this.state,
    required this.quietBar,
  });

  final ValueNotifier<double?> phase;
  final StandaloneMetronomeState state;
  final bool Function(int) quietBar;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      painter: _BarPainter(phase, state, quietBar, context.studio),
    ),
  );
}

class _BarPainter extends CustomPainter {
  _BarPainter(this.phase, this.state, this.quietBar, this.palette)
    : lengths = state.pulseLengths,
      super(repaint: phase);

  final ValueNotifier<double?> phase;
  final StandaloneMetronomeState state;
  final bool Function(int) quietBar;
  final StudioPalette palette;
  final List<int> lengths;

  @override
  void paint(Canvas canvas, Size size) {
    final bar = state.timeSignature.measureTicks;
    final tick = phase.value;
    final quiet = tick != null && quietBar(tick ~/ bar);
    if (quiet && state.training.guide == MetronomeVisualGuide.hidden) return;
    final local =
        tick == null ||
            (quiet && state.training.guide == MetronomeVisualGuide.barOnly)
        ? null
        : tick % bar;
    final width = size.width / lengths.length;
    final outline = Paint()
      ..color = palette.border
      ..style = PaintingStyle.stroke;
    final fill = Paint()..color = palette.textPrimary;
    var start = 0;
    for (var i = 0; i < lengths.length; i++) {
      final end = start + lengths[i];
      final cell = RRect.fromRectAndRadius(
        Rect.fromLTWH(width * i + .5, .5, width - 1, size.height - 1),
        const Radius.circular(4),
      );
      final active = local != null && local >= start && local < end;
      if (active) canvas.drawRRect(cell, fill);
      canvas.drawRRect(cell, outline);
      _drawText(
        canvas,
        '${i + 1}',
        cell.center,
        active ? palette.background : palette.textPrimary,
        12,
        bold: true,
      );
      start = end;
    }
  }

  @override
  bool shouldRepaint(covariant _BarPainter old) =>
      old.state != state || old.palette != palette;
}

class TempoMapPlot extends StatelessWidget {
  const TempoMapPlot({super.key, required this.state, required this.phase});

  final StandaloneMetronomeState state;
  final ValueNotifier<double?> phase;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      RepaintBoundary(
        child: CustomPaint(painter: _MapPainter(state, context.studio)),
      ),
      IgnorePointer(
        child: RepaintBoundary(
          child: CustomPaint(painter: _MapCursor(state, phase, context.studio)),
        ),
      ),
    ],
  );
}

const _plotLeft = 34.0;
const _plotRight = 30.0;
const _plotTop = 13.0;
const _plotBottom = 23.0;

class _MapPainter extends CustomPainter {
  const _MapPainter(this.state, this.palette);
  final StandaloneMetronomeState state;
  final StudioPalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    final stages = state.training.stages;
    final total = state.training.totalBars;
    final scale = state.training.speed / 100;
    final numbers =
        stages
            .expand((stage) => [stage.from * scale, stage.to * scale])
            .toSet()
            .toList()
          ..sort();
    final min = numbers.first;
    final max = math.max(min + 10, numbers.last);
    final axis = Paint()
      ..color = palette.textSecondary
      ..strokeWidth = .75;
    final bottom = size.height - _plotBottom;
    final right = size.width - _plotRight;
    double x(int tick) => _plotLeft + (right - _plotLeft) * tick / total;
    double y(double bpm) =>
        bottom - 6 - (bottom - _plotTop - 15) * (bpm - min) / (max - min);
    canvas.drawLine(Offset(x(0), _plotTop), Offset(x(0), bottom), axis);
    canvas.drawLine(Offset(x(0), bottom), Offset(right, bottom), axis);
    _drawText(canvas, 'BPM', const Offset(14, 5), palette.textPrimary, 8);
    double? previousY;
    for (final value in numbers) {
      final yy = y(value);
      if (previousY != null && (previousY - yy).abs() < 12) continue;
      _drawText(
        canvas,
        value.round().toString(),
        Offset(14, yy),
        palette.textPrimary,
        9,
      );
      canvas.drawLine(Offset(x(0) - 5, yy), Offset(x(0), yy), axis);
      previousY = yy;
    }
    var cursor = 0;
    final line = Path()..moveTo(x(0), y(stages.first.from * scale));
    for (final stage in stages) {
      line.lineTo(x(cursor), y(stage.from * scale));
      cursor += stage.bars;
      line.lineTo(x(cursor), y(stage.to * scale));
    }
    canvas.drawPath(
      line,
      Paint()
        ..color = palette.textPrimary
        ..strokeWidth = 1.55
        ..style = PaintingStyle.stroke,
    );

    var bar = 0;
    var labelAt = -100.0;
    for (final count in [0, ...stages.map((s) => s.bars)]) {
      bar += count;
      final xx = x(bar);
      canvas.drawLine(Offset(xx, bottom), Offset(xx, bottom + 4), axis);
      if (xx - labelAt < 25) continue;
      _drawText(
        canvas,
        (bar == 0 ? 1 : bar).toString(),
        Offset(xx, bottom + 12),
        palette.textPrimary,
        9,
      );
      labelAt = xx;
    }
    _drawText(
      canvas,
      'Bar',
      Offset(size.width - 11, bottom + 10),
      palette.textSecondary,
      8,
    );
  }

  @override
  bool shouldRepaint(covariant _MapPainter old) =>
      old.state.training.stages != state.training.stages ||
      old.state.training.speed != state.training.speed ||
      old.palette != palette;
}

class _MapCursor extends CustomPainter {
  _MapCursor(this.state, this.phase, this.palette) : super(repaint: phase);
  final StandaloneMetronomeState state;
  final ValueNotifier<double?> phase;
  final StudioPalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    final total = state.training.totalBars * state.timeSignature.measureTicks;
    final tick = phase.value ?? state.tick;
    final fraction = state.completed ? 1.0 : tick % total / total;
    final x = _plotLeft + (size.width - _plotRight - _plotLeft) * fraction;
    final paint = Paint()..color = palette.textPrimary;
    canvas.drawPath(
      Path()
        ..moveTo(x - 5, _plotTop)
        ..lineTo(x + 5, _plotTop)
        ..lineTo(x, _plotTop + 6)
        ..close(),
      paint,
    );
    canvas.drawLine(
      Offset(x, _plotTop + 5),
      Offset(x, size.height - _plotBottom + 3),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _MapCursor old) =>
      old.state != state || old.palette != palette;
}

void _drawText(
  Canvas canvas,
  String text,
  Offset center,
  Color color,
  double size, {
  bool bold = false,
  double spacing = 0,
}) {
  final painter = TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
        fontFamily: 'Inter',
        color: color,
        fontSize: size,
        letterSpacing: spacing,
        fontWeight: bold ? FontWeight.w600 : FontWeight.w400,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  painter.paint(canvas, center - Offset(painter.width / 2, painter.height / 2));
  painter.dispose();
}
