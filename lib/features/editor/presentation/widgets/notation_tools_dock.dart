import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../domain/entities/note.dart';
import '../painters/staff_glyphs.dart';

/// Editing commands shown in the existing empty gutter left of the instrument
/// rail. Symbols use the same Bravura SMuFL note/rest glyph set as the score.
class NotationToolsDock extends StatelessWidget {
  const NotationToolsDock({
    super.key,
    required this.selectedCount,
    required this.durationTicks,
    required this.stickingMode,
    required this.rollEnabled,
    required this.onDuration,
    required this.onArticulation,
    required this.onStrongAccent,
    required this.onDynamic,
    required this.onBeam,
    required this.onGrace,
    required this.onRoll,
    required this.onToggleStickingMode,
    required this.onStemDirection,
  });

  final int selectedCount;
  final int durationTicks;
  final bool stickingMode;
  final bool rollEnabled;
  final ValueChanged<int> onDuration;
  final ValueChanged<NoteArticulation> onArticulation;
  final VoidCallback onStrongAccent;
  final ValueChanged<bool> onDynamic;
  final ValueChanged<BeamDirective> onBeam;
  final ValueChanged<bool> onGrace;
  final ValueChanged<bool> onRoll;
  final VoidCallback onToggleStickingMode;
  final ValueChanged<StemDirection> onStemDirection;

  @override
  Widget build(BuildContext context) {
    final StudioPalette p = Theme.of(context).extension<StudioPalette>()!;
    final bool hasSelection = selectedCount > 0;
    final bool multi = selectedCount > 1;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 222),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          _ToolGroup(
            title: 'DURATION',
            children: <Widget>[
              for (final (int ticks, int flags, bool open, String label)
                  in <(int, int, bool, String)>[
                    (3840, -1, true, 'Whole note'),
                    (1920, 0, true, 'Half note'),
                    (960, 0, false, 'Quarter note'),
                    (480, 1, false, 'Eighth note'),
                    (240, 2, false, 'Sixteenth note'),
                    (120, 3, false, 'Thirty-second note'),
                    (60, 4, false, 'Sixty-fourth note'),
                  ])
                _ToolButton(
                  label: label,
                  selected: ticks == durationTicks,
                  enabled: true,
                  palette: p,
                  child: SizedBox(
                    width: 24,
                    height: 24,
                    child: CustomPaint(
                      painter: _DurationPainter(p.textPrimary, flags, open),
                    ),
                  ),
                  onTap: () => onDuration(ticks),
                ),
            ],
          ),
          _ToolGroup(
            title: 'DYNAMICS',
            children: <Widget>[
              _ToolButton(
                label: 'Accent',
                selected: false,
                enabled: hasSelection,
                palette: p,
                child: Text(
                  '>',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w600,
                    color: p.textPrimary,
                  ),
                ),
                onTap: () => onArticulation(NoteArticulation.accent),
              ),
              _ToolButton(
                label: 'Strong accent (marcato)',
                selected: false,
                enabled: hasSelection,
                palette: p,
                onTap: onStrongAccent,
                child: Text(
                  '^',
                  style: TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w700,
                    color: p.textPrimary,
                  ),
                ),
              ),
              _ToolButton(
                label: 'Ghost note',
                selected: false,
                enabled: hasSelection,
                palette: p,
                child: Text(
                  '(•)',
                  style: TextStyle(fontSize: 14, color: p.textPrimary),
                ),
                onTap: () => onArticulation(NoteArticulation.ghost),
              ),
              _ToolButton(
                label: 'Flam grace note',
                selected: false,
                enabled: hasSelection,
                palette: p,
                child: _GraceGlyph(color: p.textPrimary),
                onTap: () => onGrace(true),
              ),
              _ToolButton(
                label: 'Crescendo',
                selected: false,
                enabled: multi,
                palette: p,
                child: _HairpinGlyph(color: p.textPrimary, crescendo: true),
                onTap: () => onDynamic(true),
              ),
              _ToolButton(
                label: 'Diminuendo',
                selected: false,
                enabled: multi,
                palette: p,
                child: _HairpinGlyph(color: p.textPrimary, crescendo: false),
                onTap: () => onDynamic(false),
              ),
            ],
          ),
          _ToolGroup(
            title: 'STEM DIRECTION',
            children: <Widget>[
              for (final (StemDirection direction, String label)
                  in <(StemDirection, String)>[
                    (StemDirection.automatic, 'Automatic stem direction'),
                    (StemDirection.up, 'Stems up'),
                    (StemDirection.down, 'Stems down'),
                  ])
                _ToolButton(
                  label: label,
                  selected: false,
                  enabled: hasSelection,
                  palette: p,
                  child: _StemDirectionGlyph(
                    color: p.textPrimary,
                    direction: direction,
                  ),
                  onTap: () => onStemDirection(direction),
                ),
            ],
          ),
          _ToolGroup(
            title: 'GROUPING & PERFORMANCE',
            children: <Widget>[
              _ToolButton(
                label: 'Automatic grouping',
                selected: false,
                enabled: hasSelection,
                palette: p,
                child: Icon(
                  Icons.auto_awesome_rounded,
                  size: 18,
                  color: p.textPrimary,
                ),
                onTap: () => onBeam(BeamDirective.automatic),
              ),
              _ToolButton(
                label: 'Beam selected notes',
                selected: false,
                enabled: multi,
                palette: p,
                child: Icon(Icons.link_rounded, size: 18, color: p.textPrimary),
                onTap: () => onBeam(BeamDirective.connect),
              ),
              _ToolButton(
                label: 'Break beam',
                selected: false,
                enabled: multi,
                palette: p,
                child: Icon(
                  Icons.link_off_rounded,
                  size: 18,
                  color: p.textPrimary,
                ),
                onTap: () => onBeam(BeamDirective.breakBeam),
              ),
              _ToolButton(
                label: 'Break secondary beams only',
                selected: false,
                enabled: multi,
                palette: p,
                child: Icon(
                  Icons.horizontal_rule_rounded,
                  size: 18,
                  color: p.textPrimary,
                ),
                onTap: () => onBeam(BeamDirective.breakSecondary),
              ),
              _ToolButton(
                label: 'Sticking marks',
                selected: stickingMode,
                enabled: true,
                palette: p,
                onTap: onToggleStickingMode,
                child: Icon(
                  Icons.front_hand_outlined,
                  size: 18,
                  color: p.textPrimary,
                ),
              ),
              _ToolButton(
                label: 'Double-stroke roll',
                selected: false,
                enabled: rollEnabled,
                palette: p,
                child: Icon(
                  Icons.multiline_chart_rounded,
                  size: 18,
                  color: p.textPrimary,
                ),
                onTap: () => onRoll(true),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DurationPainter extends CustomPainter {
  const _DurationPainter(this.color, this.flags, this.openHead);
  final Color color;
  final int flags;
  final bool openHead;

  @override
  void paint(Canvas canvas, Size size) {
    // Use the exact Bravura notehead and flag glyphs used by the score.
    canvas.save();
    canvas.scale(size.width / 32, size.height / 32);
    final int head = flags == -1
        ? 0xE0A2
        : openHead
        ? 0xE0A3
        : 0xE0A4;
    StaffGlyphs.drawCentered(
      canvas,
      String.fromCharCode(head),
      const Offset(9, 22),
      color,
      size: 32,
    );
    if (flags == -1) {
      canvas.restore();
      return;
    }
    final Paint stem = Paint()
      ..color = color
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.square;
    canvas.drawLine(const Offset(14, 21), const Offset(14, 4), stem);
    if (flags > 0) {
      StaffGlyphs.flag(
        canvas,
        const Offset(14, 4),
        flags,
        true,
        color,
        size: 32,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _DurationPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.flags != flags ||
      oldDelegate.openHead != openHead;
}

class _ToolGroup extends StatelessWidget {
  const _ToolGroup({required this.title, required this.children});
  final String title;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) {
    final StudioPalette p = Theme.of(context).extension<StudioPalette>()!;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(left: 5, bottom: 3),
            child: Text(
              title,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: p.textSecondary,
                fontSize: 9,
                letterSpacing: 1,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Wrap(spacing: 2, runSpacing: 2, children: children),
          const SizedBox(height: 5),
          Container(height: 1, color: p.border.withValues(alpha: .65)),
        ],
      ),
    );
  }
}

class _ToolButton extends StatefulWidget {
  const _ToolButton({
    required this.label,
    required this.selected,
    required this.enabled,
    required this.palette,
    required this.child,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final bool enabled;
  final StudioPalette palette;
  final Widget child;
  final VoidCallback onTap;
  @override
  State<_ToolButton> createState() => _ToolButtonState();
}

class _ToolButtonState extends State<_ToolButton> {
  bool hovered = false;
  @override
  Widget build(BuildContext context) => Tooltip(
    message: widget.label,
    waitDuration: const Duration(milliseconds: 400),
    child: MouseRegion(
      onEnter: (_) => setState(() => hovered = true),
      onExit: (_) => setState(() => hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.enabled ? widget.onTap : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: widget.selected || (hovered && widget.enabled)
                ? widget.palette.surfaceInteractive
                : Colors.transparent,
            borderRadius: BorderRadius.circular(5),
          ),
          alignment: Alignment.center,
          child: Opacity(
            opacity: widget.enabled ? 1 : .38,
            child: widget.child,
          ),
        ),
      ),
    ),
  );
}

class _GraceGlyph extends StatelessWidget {
  const _GraceGlyph({required this.color});
  final Color color;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: 21,
    height: 20,
    child: CustomPaint(painter: _GracePainter(color)),
  );
}

class _StemDirectionGlyph extends StatelessWidget {
  const _StemDirectionGlyph({required this.color, required this.direction});
  final Color color;
  final StemDirection direction;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: 20,
    height: 20,
    child: CustomPaint(painter: _StemDirectionPainter(color, direction)),
  );
}

class _StemDirectionPainter extends CustomPainter {
  const _StemDirectionPainter(this.color, this.direction);
  final Color color;
  final StemDirection direction;
  @override
  void paint(Canvas canvas, Size size) {
    final Paint ink = Paint()
      ..color = color
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.square;
    StaffGlyphs.drawCentered(
      canvas,
      String.fromCharCode(0xE0A4),
      const Offset(9, 10),
      color,
      size: 28,
    );
    if (direction == StemDirection.automatic) {
      const double upX = 13;
      const double downX = 5;
      canvas.drawLine(const Offset(upX, 10), const Offset(upX, 3), ink);
      canvas.drawLine(const Offset(downX, 10), const Offset(downX, 18), ink);
      _drawArrow(canvas, const Offset(upX, 2), up: true, paint: ink);
      _drawArrow(canvas, const Offset(downX, 19), up: false, paint: ink);
      return;
    }
    final bool up = direction == StemDirection.up;
    final double x = up ? 13 : 5;
    final double endpoint = up ? 2 : 19;
    canvas.drawLine(Offset(x, 10), Offset(x, endpoint), ink);
    _drawArrow(canvas, Offset(x, endpoint), up: up, paint: ink);
  }

  void _drawArrow(
    Canvas canvas,
    Offset tip, {
    required bool up,
    required Paint paint,
  }) {
    final double direction = up ? 1 : -1;
    canvas.drawLine(tip, tip.translate(-3, direction * 3), paint);
    canvas.drawLine(tip, tip.translate(3, direction * 3), paint);
  }

  @override
  bool shouldRepaint(covariant _StemDirectionPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.direction != direction;
}

class _GracePainter extends CustomPainter {
  const _GracePainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final Paint ink = Paint()
      ..color = color
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;
    // Match the score's small, flagged flam grace note, including its slash.
    StaffGlyphs.drawCentered(
      canvas,
      String.fromCharCode(0xE0A4),
      const Offset(5, 16),
      color,
      size: 20,
    );
    canvas.drawLine(const Offset(8, 15), const Offset(8, 3), ink);
    canvas.drawLine(const Offset(5, 11), const Offset(11, 5), ink);
    StaffGlyphs.flag(canvas, const Offset(8, 3), 1, true, color, size: 20);
  }

  @override
  bool shouldRepaint(covariant _GracePainter oldDelegate) =>
      oldDelegate.color != color;
}

class _HairpinGlyph extends StatelessWidget {
  const _HairpinGlyph({required this.color, required this.crescendo});
  final Color color;
  final bool crescendo;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: 21,
    height: 18,
    child: CustomPaint(painter: _HairpinPainter(color, crescendo)),
  );
}

class _HairpinPainter extends CustomPainter {
  const _HairpinPainter(this.color, this.crescendo);
  final Color color;
  final bool crescendo;
  @override
  void paint(Canvas canvas, Size size) {
    final Paint ink = Paint()
      ..color = color
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;
    final double fullGap = size.height / 2 - 2;
    final double startGap = crescendo ? 0 : fullGap;
    final double endGap = crescendo ? fullGap : 0;
    canvas.drawLine(
      Offset(1, size.height / 2 - startGap),
      Offset(size.width - 1, size.height / 2 - endGap),
      ink,
    );
    canvas.drawLine(
      Offset(1, size.height / 2 + startGap),
      Offset(size.width - 1, size.height / 2 + endGap),
      ink,
    );
  }

  @override
  bool shouldRepaint(covariant _HairpinPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.crescendo != crescendo;
}
