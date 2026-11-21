import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../domain/entities/note.dart';
import '../../domain/entities/note_duration.dart';
import '../painters/staff_glyphs.dart';
import 'rhythm_tools.dart';
import 'studio_menu.dart';

/// Editing commands shown in the existing empty gutter left of the instrument
/// rail. Symbols use the same Bravura SMuFL note/rest glyph set as the score.
class NotationToolsDock extends StatelessWidget {
  const NotationToolsDock({
    super.key,
    required this.selectedCount,
    required this.durationTicks,
    required this.restSelected,
    required this.rollEnabled,
    this.accentSelected = false,
    this.strongAccentSelected = false,
    this.ghostSelected = false,
    this.crescendoSelected = false,
    this.diminuendoSelected = false,
    this.graceSelected = false,
    this.dragSelected = false,
    this.onDrag,
    this.graceEnabled = true,
    required this.onDuration,
    required this.onToggleDot,
    required this.canSetDuration,
    this.canToggleDot,
    required this.onArticulation,
    required this.onStrongAccent,
    required this.onDynamic,
    required this.onBeam,
    required this.onGrace,
    required this.onRoll,
    this.rollSpec,
    this.onCycleRoll,
    required this.onStemDirection,
    required this.onRest,
    this.onResetDurations,
    this.stemControlsEnabled = false,
    this.selectedStemDirection,
    this.onTriplet,
    this.onTripletFeel,
    this.onTie,
    this.tieSelected = false,
  });

  final int selectedCount;
  final int durationTicks;
  final bool restSelected;
  final bool rollEnabled;
  final bool accentSelected;
  final bool strongAccentSelected;
  final bool ghostSelected;
  final bool crescendoSelected;
  final bool diminuendoSelected;
  final bool graceSelected;
  final bool dragSelected;
  final VoidCallback? onDrag;
  final bool graceEnabled;
  final ValueChanged<int> onDuration;
  final VoidCallback onToggleDot;
  final bool Function(int ticks) canSetDuration;
  final bool Function()? canToggleDot;
  final ValueChanged<NoteArticulation> onArticulation;
  final VoidCallback onStrongAccent;
  final ValueChanged<bool> onDynamic;
  final ValueChanged<BeamDirective> onBeam;
  final ValueChanged<bool> onGrace;
  final ValueChanged<RollSpec?> onRoll;
  final RollSpec? rollSpec;
  final VoidCallback? onCycleRoll;
  final ValueChanged<StemDirection> onStemDirection;
  final VoidCallback onRest;
  final ValueChanged<bool>? onResetDurations;
  final bool stemControlsEnabled;
  final StemDirection? selectedStemDirection;
  final VoidCallback? onTriplet, onTripletFeel, onTie;
  final bool tieSelected;

  @override
  Widget build(BuildContext context) {
    final StudioPalette p = Theme.of(context).extension<StudioPalette>()!;
    final bool hasSelection = selectedCount > 0;
    final bool multi = selectedCount > 1;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 222),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            LayoutBuilder(
              builder: (context, constraints) {
                final buttonWidth = ((constraints.maxWidth - 4) / 3).clamp(
                  36.0,
                  64.0,
                );
                return _ToolGroup(
                  title: 'RHYTHM',
                  children: <Widget>[
                    _ToolButton(
                      width: buttonWidth,
                      height: 48,
                      label: 'Make triplet',
                      selected: false,
                      enabled: multi && onTriplet != null,
                      palette: p,
                      onTap: () => onTriplet?.call(),
                      child: RhythmSymbol(
                        kind: RhythmSymbolKind.triplet,
                        color: p.textPrimary,
                        width: buttonWidth - 8,
                        height: 40,
                      ),
                    ),
                    _ToolButton(
                      width: buttonWidth,
                      height: 48,
                      label: 'Triplet Feel',
                      selected: false,
                      enabled: onTripletFeel != null,
                      palette: p,
                      onTap: () => onTripletFeel?.call(),
                      child: RhythmSymbol(
                        kind: RhythmSymbolKind.feelButton,
                        color: p.textPrimary,
                        width: buttonWidth - 8,
                        height: 40,
                      ),
                    ),
                    _ToolButton(
                      width: buttonWidth,
                      height: 48,
                      label: 'Tie selected notes',
                      selected: tieSelected,
                      enabled: (multi || tieSelected) && onTie != null,
                      palette: p,
                      onTap: () => onTie?.call(),
                      child: RhythmSymbol(
                        kind: RhythmSymbolKind.tie,
                        color: p.textPrimary,
                        width: buttonWidth - 8,
                        height: 40,
                      ),
                    ),
                  ],
                );
              },
            ),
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
                    selected: ticks == NoteDuration.base(durationTicks),
                    enabled: canSetDuration(
                      NoteDuration.isDotted(durationTicks)
                          ? ticks * 3 ~/ 2
                          : ticks,
                    ),
                    palette: p,
                    child: SizedBox(
                      width: 24,
                      height: 24,
                      child: CustomPaint(
                        painter: _DurationPainter(p.textPrimary, flags, open),
                      ),
                    ),
                    onTap: () => onDuration(
                      NoteDuration.isDotted(durationTicks)
                          ? ticks * 3 ~/ 2
                          : ticks,
                    ),
                  ),
                _ToolButton(
                  label: 'Rest',
                  selected: restSelected,
                  enabled: true,
                  palette: p,
                  onTap: onRest,
                  child: SizedBox(
                    width: 24,
                    height: 24,
                    child: CustomPaint(
                      painter: _RestPainter(p.textPrimary, 960),
                    ),
                  ),
                ),
                _ToolButton(
                  label: 'Dotted duration',
                  selected: NoteDuration.isDotted(durationTicks),
                  enabled:
                      canToggleDot?.call() ??
                      canSetDuration(NoteDuration.toggleDot(durationTicks)),
                  palette: p,
                  onTap: onToggleDot,
                  child: SizedBox(
                    width: 24,
                    height: 24,
                    child: Center(
                      child: Container(
                        width: 5,
                        height: 5,
                        decoration: BoxDecoration(
                          color: p.textPrimary,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            _ToolGroup(
              title: 'DYNAMICS',
              children: <Widget>[
                _ToolButton(
                  label: 'Accent',
                  selected: accentSelected,
                  enabled: hasSelection,
                  palette: p,
                  selectedGlow: true,
                  child: _AccentGlyph(color: p.textPrimary),
                  onTap: () => onArticulation(NoteArticulation.accent),
                ),
                _ToolButton(
                  label: 'Strong accent (marcato)',
                  selected: strongAccentSelected,
                  enabled: hasSelection,
                  palette: p,
                  selectedGlow: true,
                  onTap: onStrongAccent,
                  child: _MarcatoGlyph(color: p.textPrimary),
                ),
                _ToolButton(
                  label: 'Crescendo',
                  selected: crescendoSelected,
                  enabled: multi || crescendoSelected,
                  palette: p,
                  selectedGlow: true,
                  child: _HairpinGlyph(color: p.textPrimary, crescendo: true),
                  onTap: () => onDynamic(true),
                ),
                _ToolButton(
                  label: 'Diminuendo',
                  selected: diminuendoSelected,
                  enabled: multi || diminuendoSelected,
                  palette: p,
                  selectedGlow: true,
                  child: _HairpinGlyph(color: p.textPrimary, crescendo: false),
                  onTap: () => onDynamic(false),
                ),
              ],
            ),
            _ToolGroup(
              title: 'ARTICULATION & GRACE',
              children: <Widget>[
                _ToolButton(
                  label: 'Ghost note',
                  selected: ghostSelected,
                  enabled: hasSelection,
                  palette: p,
                  selectedGlow: true,
                  child: Text(
                    '(•)',
                    style: TextStyle(fontSize: 14, color: p.textPrimary),
                  ),
                  onTap: () => onArticulation(NoteArticulation.ghost),
                ),
                _ToolButton(
                  label: 'Flam grace note',
                  selected: graceSelected && graceEnabled,
                  enabled: hasSelection && graceEnabled,
                  palette: p,
                  selectedGlow: true,
                  child: _GraceGlyph(color: p.textPrimary),
                  onTap: () => onGrace(true),
                ),
                _ToolButton(
                  label: 'Drag grace notes',
                  selected: dragSelected && graceEnabled,
                  enabled: hasSelection && graceEnabled && onDrag != null,
                  palette: p,
                  selectedGlow: true,
                  child: _GraceGlyph(color: p.textPrimary, drag: true),
                  onTap: () => onDrag?.call(),
                ),
                MenuAnchor(
                  style: studioMenuStyle(p),
                  menuChildren: [
                    MenuItemButton(
                      style: studioMenuButtonStyle(p),
                      onPressed: rollSpec == null
                          ? null
                          : () => onRoll(
                              rollSpec!.withExpanded(!rollSpec!.expanded),
                            ),
                      child: Text(
                        rollSpec?.expanded == true
                            ? 'Compact notation'
                            : 'Expanded notation',
                      ),
                    ),
                    MenuItemButton(
                      style: studioMenuButtonStyle(p),
                      onPressed: rollSpec == null ? null : () => onRoll(null),
                      child: const Text('Remove roll'),
                    ),
                  ],
                  builder: (context, menu, _) => _ToolButton(
                    label: 'Drum roll',
                    selected: rollSpec != null,
                    enabled: rollEnabled,
                    palette: p,
                    child: _RollGlyph(
                      slashes: rollSpec?.notationSlashCount ?? 1,
                    ),
                    onTap: () {
                      if (onCycleRoll != null) {
                        onCycleRoll!();
                      } else {
                        onRoll(
                          RollSpec(
                            writtenDurationTicks: durationTicks,
                            slashes: rollSpec == null
                                ? RollSpec.automaticSlashes(durationTicks)
                                : rollSpec!.slashes %
                                          RollSpec.maxSlashesFor(
                                            durationTicks,
                                          ) +
                                      1,
                          ),
                        );
                      }
                    },
                    onSecondaryTap: () =>
                        menu.isOpen ? menu.close() : menu.open(),
                  ),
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
                    selected:
                        stemControlsEnabled &&
                        selectedStemDirection == direction,
                    enabled: hasSelection && stemControlsEnabled,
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
                GestureDetector(
                  onSecondaryTapUp: onResetDurations == null
                      ? null
                      : (details) async {
                          final all = await showMenu<bool>(
                            context: context,
                            position: RelativeRect.fromLTRB(
                              details.globalPosition.dx,
                              details.globalPosition.dy,
                              0,
                              0,
                            ),
                            items: [
                              PopupMenuItem(
                                value: false,
                                enabled: hasSelection,
                                child: const Text(
                                  'Automatic durations: selected notes',
                                ),
                              ),
                              const PopupMenuItem(
                                value: true,
                                child: Text(
                                  'Automatic durations: whole project',
                                ),
                              ),
                            ],
                          );
                          if (all != null) onResetDurations?.call(all);
                        },
                  child: _ToolButton(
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
                ),
                _ToolButton(
                  label: 'Beam selected notes',
                  selected: false,
                  enabled: multi,
                  palette: p,
                  child: Icon(
                    Icons.link_rounded,
                    size: 18,
                    color: p.textPrimary,
                  ),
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
                  child: _BreakSecondaryGlyph(color: p.textPrimary),
                  onTap: () => onBeam(BeamDirective.breakSecondary),
                ),
              ],
            ),
          ],
        ),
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
    this.selectedGlow = false,
    this.width = 30,
    this.height = 30,
    required this.child,
    required this.onTap,
    this.onSecondaryTap,
  });
  final String label;
  final bool selected;
  final bool enabled;
  final StudioPalette palette;
  final bool selectedGlow;
  final double width, height;
  final Widget child;
  final VoidCallback onTap;
  final VoidCallback? onSecondaryTap;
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
        onSecondaryTap: widget.enabled ? widget.onSecondaryTap : null,
        child: Transform.translate(
          // Shift the complete cell, including its hover outline, so glyphs
          // stay centered in their buttons while clearing the panel edge.
          offset: const Offset(2, 0),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 110),
            width: widget.width,
            height: widget.height,
            decoration: BoxDecoration(
              color: widget.selectedGlow
                  ? Colors.transparent
                  : widget.selected || (hovered && widget.enabled)
                  ? widget.palette.surfaceInteractive
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(5),
              border: widget.selectedGlow && hovered && widget.enabled
                  ? Border.all(color: widget.palette.border, width: 1)
                  : null,
            ),
            alignment: Alignment.center,
            child: Opacity(
              opacity: widget.enabled ? 1 : .38,
              child: widget.selectedGlow && widget.selected
                  ? Stack(
                      alignment: Alignment.center,
                      children: <Widget>[
                        ImageFiltered(
                          imageFilter: ImageFilter.blur(
                            sigmaX: 2.4,
                            sigmaY: 2.4,
                          ),
                          child: Opacity(opacity: .82, child: widget.child),
                        ),
                        widget.child,
                      ],
                    )
                  : widget.child,
            ),
          ),
        ),
      ),
    ),
  );
}

class _GraceGlyph extends StatelessWidget {
  const _GraceGlyph({required this.color, this.drag = false});
  final Color color;
  final bool drag;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: 21,
    height: 20,
    child: CustomPaint(painter: _GracePainter(color, drag)),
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
      ..strokeWidth = 1.35
      ..strokeCap = StrokeCap.square;
    StaffGlyphs.drawCentered(
      canvas,
      String.fromCharCode(0xE0A4),
      const Offset(4.5, 14),
      color,
      size: 25,
    );
    canvas.drawLine(const Offset(8, 14), const Offset(8, 4), ink);
    if (direction == StemDirection.automatic) {
      final text = TextPainter(
        text: TextSpan(
          text: 'A',
          style: TextStyle(
            color: color,
            fontSize: 10,
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      text.paint(
        canvas,
        Offset(size.width - text.width - 1, (size.height - text.height) / 2),
      );
      return;
    }
    final bool up = direction == StemDirection.up;
    final double x = 16;
    final double endpoint = up ? 4 : 17;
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

class _RestPainter extends CustomPainter {
  const _RestPainter(this.color, this.ticks);
  final Color color;
  final int ticks;
  @override
  void paint(Canvas canvas, Size size) {
    final String glyph = switch (ticks) {
      >= 3840 => '\uE4E3',
      >= 1920 => '\uE4E4',
      >= 960 => '\uE4E5',
      >= 480 => '\uE4E6',
      >= 240 => '\uE4E7',
      >= 120 => '\uE4E8',
      _ => '\uE4E9',
    };
    StaffGlyphs.drawCentered(
      canvas,
      glyph,
      Offset(size.width / 2, size.height / 2),
      color,
      size: 30,
    );
  }

  @override
  bool shouldRepaint(covariant _RestPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.ticks != ticks;
}

class _GracePainter extends CustomPainter {
  const _GracePainter(this.color, this.drag);
  final Color color;
  final bool drag;
  @override
  void paint(Canvas canvas, Size size) {
    final Paint ink = Paint()
      ..color = color
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.butt;
    if (drag) {
      const List<double> noteCenters = <double>[4.5, 14.5];
      const double stemOffset = 2.8;
      for (final x in noteCenters) {
        StaffGlyphs.drawCentered(
          canvas,
          String.fromCharCode(0xE0A4),
          Offset(x, 15.5),
          color,
          size: 17,
        );
        canvas.drawLine(
          Offset(x + stemOffset, 15),
          Offset(x + stemOffset, 3),
          ink,
        );
      }
      for (final y in [3.5, 6.5]) {
        canvas.drawLine(
          Offset(noteCenters.first + stemOffset, y),
          Offset(noteCenters.last + stemOffset, y),
          ink,
        );
      }
      return;
    }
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
      oldDelegate.color != color || oldDelegate.drag != drag;
}

class _RollGlyph extends StatelessWidget {
  const _RollGlyph({this.slashes = 2});
  final int slashes;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Image.asset(
        'assets/icons/roll.png',
        width: 18,
        height: 30,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.none,
        isAntiAlias: false,
      ),
      Text('$slashes', style: const TextStyle(fontSize: 9)),
    ],
  );
}

class _AccentGlyph extends StatelessWidget {
  const _AccentGlyph({required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 22,
    height: 22,
    child: CustomPaint(painter: _AccentGlyphPainter(color)),
  );
}

class _AccentGlyphPainter extends CustomPainter {
  const _AccentGlyphPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint ink = Paint()
      ..color = color
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.square
      ..style = PaintingStyle.stroke;
    // Mirrored from the previous chevron and centered in the button cell.
    canvas.drawPath(
      Path()
        ..moveTo(15.5, 5.5)
        ..lineTo(6.5, 11)
        ..lineTo(15.5, 16.5),
      ink,
    );
  }

  @override
  bool shouldRepaint(covariant _AccentGlyphPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _MarcatoGlyph extends StatelessWidget {
  const _MarcatoGlyph({required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 22,
    height: 22,
    child: CustomPaint(painter: _MarcatoGlyphPainter(color)),
  );
}

class _MarcatoGlyphPainter extends CustomPainter {
  const _MarcatoGlyphPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint ink = Paint()
      ..color = color
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.square
      ..style = PaintingStyle.stroke;
    canvas.drawPath(
      Path()
        ..moveTo(6, 15.5)
        ..lineTo(11, 6.5)
        ..lineTo(16, 15.5),
      ink,
    );
  }

  @override
  bool shouldRepaint(covariant _MarcatoGlyphPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _BreakSecondaryGlyph extends StatelessWidget {
  const _BreakSecondaryGlyph({required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 22,
    height: 22,
    child: CustomPaint(painter: _BreakSecondaryGlyphPainter(color)),
  );
}

class _BreakSecondaryGlyphPainter extends CustomPainter {
  const _BreakSecondaryGlyphPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint link = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8;
    final Paint center = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    // Match the chain/link pictogram: two short linked loops with a clean
    // interruption through the middle, never a slash across the chain.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTRB(2.5, 6, 9.5, 16),
        const Radius.circular(4.2),
      ),
      link,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTRB(12.5, 6, 19.5, 16),
        const Radius.circular(4.2),
      ),
      link,
    );
    // The two small ends emphasize that the secondary connection is broken.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTRB(8.6, 9.2, 10.1, 12.8),
        const Radius.circular(.5),
      ),
      center,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTRB(11.9, 9.2, 13.4, 12.8),
        const Radius.circular(.5),
      ),
      center,
    );
  }

  @override
  bool shouldRepaint(covariant _BreakSecondaryGlyphPainter oldDelegate) =>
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
