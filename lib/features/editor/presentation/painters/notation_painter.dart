import '../../domain/services/tuplet_grid.dart';

import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../domain/entities/grid_subdivision.dart';
import '../../domain/entities/instrument.dart';
import '../../domain/entities/musical_time.dart';
import '../../domain/entities/note.dart';
import '../../domain/services/rhythm_calculator.dart';
import '../controllers/editor_state.dart';
import '../layout/notation_geometry.dart';
import 'grid_hit_painter.dart';

/// Renders the complete notation surface in a single canvas.
///
/// The painter never mutates domain state and never stores positions. Every
/// coordinate is derived from [NotationGeometry] for the current viewport.
class NotationPainter extends CustomPainter {
  const NotationPainter({
    required this.geometry,
    required this.palette,
    required this.devicePixelRatio,
    required this.selectedMeasureId,
    required this.beatStyle,
    required this.subdivisionStyle,
    this.insertionCursorTick,
    this.hoveredRulerTick,
  });

  final NotationGeometry geometry;
  final StudioPalette palette;
  final double devicePixelRatio;
  final String selectedMeasureId;
  final TextStyle beatStyle;
  final TextStyle subdivisionStyle;
  final int? insertionCursorTick;
  final int? hoveredRulerTick;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = palette.canvas);

    for (final MeasureLayout layout in geometry.measures) {
      _paintMeasure(canvas, layout);
    }
    final int? cursorTick = insertionCursorTick;
    if (cursorTick != null) _paintInsertionCursor(canvas, cursorTick);
  }

  void _paintInsertionCursor(Canvas canvas, int tick) {
    final double x = geometry.xForTimelineTick(tick.toDouble());
    final double top = geometry.gridTop;
    final Offset start = Offset(x, top);
    final Offset end = Offset(x, geometry.contentHeight);
    canvas.drawLine(
      start,
      end,
      Paint()
        ..color = palette.textPrimary.withValues(alpha: .32)
        ..strokeWidth = 6
        ..strokeCap = StrokeCap.round
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );
    canvas.drawLine(
      start,
      end,
      Paint()
        ..color = palette.textPrimary
        ..strokeWidth = 1
        ..strokeCap = StrokeCap.round,
    );
  }

  void _paintMeasure(Canvas canvas, MeasureLayout layout) {
    final bool selected = layout.measure.id == selectedMeasureId;
    final Rect bodyRect = Rect.fromLTWH(
      layout.left,
      geometry.measureHeaderHeight,
      layout.width,
      geometry.contentHeight - geometry.measureHeaderHeight,
    );

    canvas.drawRect(
      bodyRect,
      Paint()
        ..color = layout.index.isEven ? palette.canvasRaised : palette.canvas,
    );
    _paintBeatLabels(canvas, layout, selected);
    _paintGrid(canvas, layout, selected);
  }

  void _paintBeatLabels(Canvas canvas, MeasureLayout layout, bool selected) {
    final timeSignature = layout.measure.timeSignature;
    final int measureStartTick = geometry.measures
        .take(layout.index)
        .fold<int>(0, (sum, item) => sum + item.measure.lengthTicks);
    final TextPainter beatMetrics = _text(
      '1',
      beatStyle.copyWith(
        color: selected ? palette.textPrimary : palette.textSecondary,
      ),
    );
    final double beatLabelTop =
        geometry.measureHeaderHeight +
        (geometry.beatLabelHeight - beatMetrics.height) / 2;
    final double tickCenterY = beatLabelTop + beatMetrics.height / 2;
    final bool emphasizeEAndA =
        geometry.grid == GridSubdivision.sixteenth ||
        geometry.grid == GridSubdivision.thirtySecond ||
        geometry.grid == GridSubdivision.sixtyFourth;
    final Paint tickPaint = Paint()
      ..color = selected ? palette.textSecondary : palette.textDisabled
      ..strokeWidth = layout.cellWidth < 12 ? 1 : 1.5
      ..strokeCap = StrokeCap.round;

    final rulerTicks = geometry
        .pointsForRuler(layout)
        .map((p) => p.approximateTicks);

    for (final double tick in rulerTicks) {
      final bool wholeTick = tick == tick.roundToDouble();
      final int integralTick = tick.round();
      final double x = layout.centerXForTick(tick);
      final bool hovered = hoveredRulerTick == measureStartTick + integralTick;

      if (wholeTick &&
          RhythmCalculator.isPulseStart(integralTick, timeSignature)) {
        final int pulseNumber = integralTick ~/ timeSignature.pulseTicks + 1;
        final TextPainter label = _text(
          '$pulseNumber',
          beatStyle.copyWith(
            color: selected ? palette.textPrimary : palette.textSecondary,
            shadows: hovered
                ? <Shadow>[
                    Shadow(
                      color: palette.textPrimary.withValues(alpha: .52),
                      blurRadius: 8,
                    ),
                  ]
                : null,
          ),
        );
        label.paint(canvas, Offset(x - label.width / 2, beatLabelTop));
      } else {
        // Short ruler ticks replace subdivision text at every grid density,
        // including 1/32T where text labels would overlap.
        final int quarterPosition =
            integralTick % MusicalTime.ticksPerQuarterNote;
        final bool isEOrA =
            quarterPosition == MusicalTime.ticksPerQuarterNote ~/ 4 ||
            quarterPosition == MusicalTime.ticksPerQuarterNote * 3 ~/ 4;
        final double halfHeight = emphasizeEAndA && isEOrA ? 2.5 : 4;
        final Offset tickStart = Offset(x, tickCenterY - halfHeight);
        final Offset tickEnd = Offset(x, tickCenterY + halfHeight);
        if (hovered) {
          canvas.drawLine(
            tickStart,
            tickEnd,
            Paint()
              ..color = palette.textPrimary.withValues(alpha: .28)
              ..strokeWidth = 6
              ..strokeCap = StrokeCap.round
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
          );
        }
        canvas.drawLine(
          tickStart,
          tickEnd,
          hovered
              ? (Paint()
                  ..color = palette.textPrimary.withValues(alpha: .9)
                  ..strokeWidth = layout.cellWidth < 12 ? 1 : 1.5
                  ..strokeCap = StrokeCap.round)
              : tickPaint,
        );
      }
    }
  }

  /// Вертикали совпадают с центрами временных ячеек, горизонтали идут по
  /// границам рядов, чтобы ромбики стояли между линиями. Сильные доли
  /// выделены чуть более светлой вертикалью.
  void _paintGrid(Canvas canvas, MeasureLayout layout, bool selected) {
    final double screenPixel = 1 / devicePixelRatio;
    final Paint subdivisionLine = Paint()
      ..color = palette.textSecondary.withValues(alpha: selected ? .21 : .15)
      ..strokeWidth = screenPixel;
    final Paint beatLine = Paint()
      ..color = palette.textPrimary.withValues(alpha: selected ? .34 : .28)
      ..strokeWidth = screenPixel;
    final Paint rowLine = Paint()
      ..color = palette.textSecondary.withValues(
        alpha: NotationMetrics.rowGuideOpacity,
      )
      ..strokeWidth = screenPixel;

    // Local input ratios are intentionally not printed in the first grid cell;
    // their exact subdivision is communicated by the aligned grid marks.
    for (final g in layout.measure.notation.inputGrids) {
      final left = layout.centerXForTick(g.start.approximateTicks);
      final right = layout.centerXForTick(g.end.approximateTicks);
      canvas.drawRect(
        Rect.fromLTRB(left, geometry.gridTop - 8, right, geometry.gridTop),
        Paint()..color = palette.textPrimary.withValues(alpha: .12),
      );
      canvas.drawLine(
        Offset(left, geometry.gridTop - 8),
        Offset(left, geometry.gridTop),
        beatLine,
      );
      canvas.drawLine(
        Offset(right, geometry.gridTop - 8),
        Offset(right, geometry.gridTop),
        beatLine,
      );
    }
    final rowIds = geometry.instruments.map((i) => i.id).toList();
    for (var row = 0; row < rowIds.length; row++) {
      final top = geometry.rowBoundary(row);
      final bottom = geometry.rowBoundary(row + 1);
      if (NotationGeometry.isGroupedChildRow(rowIds[row])) {
        canvas.drawRect(
          Rect.fromLTRB(layout.left, top, layout.right, bottom),
          Paint()..color = palette.background.withValues(alpha: .5),
        );
      }
      for (final group in TupletGrid.groups(layout.measure).where(
        (g) => g.localGrid && TupletGrid.appliesToRow(g, rowIds[row], rowIds),
      )) {
        final left = layout.centerXForTick(group.start.approximateTicks);
        final right = layout.centerXForTick(group.end.approximateTicks);
        canvas.drawRect(
          Rect.fromLTRB(left, top, right, bottom),
          Paint()..color = palette.textPrimary.withValues(alpha: .035),
        );
        canvas.drawLine(Offset(right, top), Offset(right, bottom), beatLine);
      }
      for (final point in geometry.pointsForRow(layout, row)) {
        final strong =
            point.isWholeTick &&
            RhythmCalculator.isPulseStart(
              point.wholeTicks,
              layout.measure.timeSignature,
            );
        final x = NotationMetrics.snapGuide(
          layout.centerXForTick(point.approximateTicks),
          devicePixelRatio,
        );
        canvas.drawLine(
          Offset(x, top),
          Offset(x, bottom),
          strong ? beatLine : subdivisionLine,
        );
      }
    }
    // Row guides follow lane boundaries so markers sit between the lines.
    for (var row = 1; row < geometry.instruments.length; row++) {
      final double pixelAlignedY = NotationMetrics.snapGuide(
        geometry.rowBoundary(row),
        devicePixelRatio,
      );
      canvas.drawLine(
        Offset(layout.left, pixelAlignedY),
        Offset(layout.right, pixelAlignedY),
        rowLine,
      );
    }
  }

  TextPainter _text(String value, TextStyle style) {
    return TextPainter(
      text: TextSpan(text: value, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
  }

  @override
  bool shouldRepaint(covariant NotationPainter oldDelegate) {
    return !_sameGridGeometry(oldDelegate.geometry, geometry) ||
        oldDelegate.selectedMeasureId != selectedMeasureId ||
        oldDelegate.palette != palette ||
        oldDelegate.beatStyle != beatStyle ||
        oldDelegate.subdivisionStyle != subdivisionStyle ||
        oldDelegate.insertionCursorTick != insertionCursorTick ||
        oldDelegate.hoveredRulerTick != hoveredRulerTick;
  }

  bool _sameGridGeometry(NotationGeometry a, NotationGeometry b) {
    if (a.grid != b.grid ||
        a.contentWidth != b.contentWidth ||
        a.contentHeight != b.contentHeight ||
        a.instruments.length != b.instruments.length ||
        a.measures.length != b.measures.length) {
      return false;
    }
    for (var i = 0; i < a.instruments.length; i++) {
      if (a.instruments[i].id != b.instruments[i].id) return false;
    }
    for (var i = 0; i < a.measures.length; i++) {
      final first = a.measures[i];
      final second = b.measures[i];
      if (first.measure.id != second.measure.id ||
          first.measure.lengthTicks != second.measure.lengthTicks ||
          !listEquals(
            first.measure.notation.tuplets,
            second.measure.notation.tuplets,
          ) ||
          !listEquals(
            first.measure.notation.inputGrids,
            second.measure.notation.inputGrids,
          ) ||
          first.measure.timeSignature != second.measure.timeSignature ||
          first.left != second.left ||
          first.width != second.width ||
          first.cellWidth != second.cellWidth ||
          first.stepCount != second.stepCount) {
        return false;
      }
    }
    return true;
  }
}

class NotationNotesPainter extends CustomPainter {
  const NotationNotesPainter({
    required this.geometry,
    required this.palette,
    required this.selection,
    this.selectedNotes = const <NoteSelection>{},
    this.selectedGraceHitId,
  });

  final NotationGeometry geometry;
  final StudioPalette palette;
  final NoteSelection? selection;
  final Set<NoteSelection> selectedNotes;
  final String? selectedGraceHitId;

  @override
  void paint(Canvas canvas, Size size) {
    for (final layout in geometry.measures) {
      for (final note in layout.measure.notes) {
        final row = geometry.rowForNote(note);
        if (row == null) continue;
        final double x = layout.centerXForTick(
          note.musicalPosition.approximateTicks,
        );
        final double y = geometry.rowCenter(row);
        final summaryId = switch (DrumKit.rowGroupId(note.instrumentId)) {
          'hi-hat' => 'hi-hat-summary',
          'crash' => 'crash-summary',
          'ride' => 'ride-summary',
          'toms' => 'toms-summary',
          'kick' => 'kick-summary',
          _ => null,
        };
        final summaryRow = summaryId == null
            ? null
            : geometry.rowIndexById[summaryId];
        final childId =
            const {
              'toms',
              'kick',
            }.contains(DrumKit.rowGroupId(note.instrumentId))
            ? note.instrumentId
            : DrumKit.expandedRowId(note.instrumentId, note.technique);
        final shade = switch (childId) {
          'open-hi-hat' || 'ride-bell' => .34,
          'half-open-hi-hat' => .59,
          'pedal-hi-hat' || 'very-low-tom' => .91,
          'crash-2' || 'ride-edge' || 'kick-f' => .73,
          'low-tom' => .55,
          'mid-tom' => .32,
          _ => 0.0,
        };
        final markerColor = Color.lerp(
          palette.textPrimary,
          palette.inactiveNote,
          shade,
        );
        final isSelected = selectedNotes.contains(
          NoteSelection(measureId: layout.measure.id, noteId: note.id),
        );
        GridHitPainter.paint(
          canvas: canvas,
          center: Offset(x, y),
          diameter: NotationMetrics.gridMarkerDiameter,
          instrument: DrumKit.requireById(note.instrumentId),
          articulation: note.articulation,
          technique: note.technique,
          roll: note.roll,
          velocity: note.velocity,
          palette: palette,
          markerColor: summaryRow == row ? markerColor : null,
          selected: isSelected,
        );
        if (summaryRow != null && summaryRow != row) {
          // Expanded families keep their full-strength child marker and show
          // a shaded family marker. Collapsed rows shade the actual marker.
          GridHitPainter.paint(
            canvas: canvas,
            center: Offset(x, geometry.rowCenter(summaryRow)),
            diameter: NotationMetrics.gridMarkerDiameter,
            instrument: DrumKit.requireById(note.instrumentId),
            articulation: note.articulation,
            technique: note.technique,
            roll: note.roll,
            velocity: note.velocity,
            palette: palette,
            markerColor: markerColor,
            selected: isSelected,
          );
        }
        if (note.roll case final RollSpec roll) {
          for (final (index, offset)
              in roll.strokePositions(note.musicalDuration).skip(1).indexed) {
            GridHitPainter.paint(
              canvas: canvas,
              center: Offset(
                layout.centerXForTick(
                  (note.musicalPosition + offset).approximateTicks,
                ),
                y,
              ),
              diameter: NotationMetrics.gridMarkerDiameter * .62,
              instrument: DrumKit.requireById(note.instrumentId),
              articulation: note.articulation,
              technique: note.technique,
              velocity: roll.velocityForStroke(index + 1, note.velocity),
              palette: palette,
              selected: selectedNotes.contains(
                NoteSelection(measureId: layout.measure.id, noteId: note.id),
              ),
            );
          }
        }
        final GraceGroup? graceGroup = note.graceGroup;
        if (graceGroup == null) continue;
        final double graceDiameter = NotationMetrics.gridMarkerDiameter * .62;
        for (var index = 0; index < graceGroup.hits.length; index++) {
          final GraceHit grace = graceGroup.hits[index];
          final int? graceRow = geometry.rowIndexById[grace.instrumentId];
          if (graceRow == null) continue;
          final double graceX = math.min(
            layout.centerXForTick(note.tick - grace.delayTicksBefore),
            x - graceDiameter * .8 - index * graceDiameter,
          );
          final double graceY = geometry.rowCenter(graceRow);
          GridHitPainter.paint(
            canvas: canvas,
            center: Offset(graceX, graceY),
            diameter: graceDiameter,
            instrument: DrumKit.requireById(grace.instrumentId),
            articulation: grace.articulation,
            technique: grace.technique,
            palette: palette,
            selected: grace.id == selectedGraceHitId,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant NotationNotesPainter oldDelegate) =>
      oldDelegate.selection != selection ||
      !setEquals(oldDelegate.selectedNotes, selectedNotes) ||
      oldDelegate.selectedGraceHitId != selectedGraceHitId ||
      !_sameNoteGeometry(oldDelegate.geometry, geometry) ||
      oldDelegate.palette != palette;

  bool _sameNoteGeometry(NotationGeometry a, NotationGeometry b) {
    if (a.measures.length != b.measures.length ||
        a.instruments.length != b.instruments.length ||
        a.grid != b.grid) {
      return false;
    }
    for (var i = 0; i < a.instruments.length; i++) {
      if (a.instruments[i].id != b.instruments[i].id) return false;
    }
    for (var i = 0; i < a.measures.length; i++) {
      final first = a.measures[i];
      final second = b.measures[i];
      if (first.measure.id != second.measure.id ||
          first.left != second.left ||
          first.width != second.width ||
          !identical(first.measure.notes, second.measure.notes)) {
        return false;
      }
    }
    return true;
  }
}

class NotationInteractionPainter extends CustomPainter {
  const NotationInteractionPainter({
    required this.geometry,
    required this.palette,
    required this.hoveredCell,
    required this.selection,
    this.selectedNotes = const <NoteSelection>{},
    this.rangeSelectionRect,
  });

  final NotationGeometry geometry;
  final StudioPalette palette;
  final NotationCell? hoveredCell;
  final NoteSelection? selection;
  final Set<NoteSelection> selectedNotes;
  final Rect? rangeSelectionRect;

  @override
  void paint(Canvas canvas, Size size) {
    final Rect? rangeRect = rangeSelectionRect;
    if (rangeRect != null && !rangeRect.isEmpty) {
      final RRect selection = RRect.fromRectAndRadius(
        Rect.fromLTRB(
          rangeRect.left - 12,
          rangeRect.top,
          rangeRect.right + 12,
          rangeRect.bottom,
        ),
        const Radius.circular(11),
      );
      canvas.drawRRect(
        selection,
        Paint()..color = palette.textPrimary.withValues(alpha: .11),
      );
      canvas.drawRRect(
        selection,
        Paint()
          ..color = palette.textPrimary.withValues(alpha: .15)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
    }
    final hover = hoveredCell;
    if (hover == null) return;

    final note = hover.measure.noteAt(hover.instrument.id, hover.tick);
    final bool isSelected =
        note != null &&
        selectedNotes.contains(
          NoteSelection(measureId: hover.measure.id, noteId: note.id),
        );
    if (!isSelected) {
      final double diameter = math.min(
        NotationMetrics.gridMarkerDiameter,
        math.max(
          0.0,
          math.min(hover.cellRect.width, hover.cellRect.height) - 4,
        ),
      );
      final double half = diameter / 2;
      final Offset center = Offset(
        geometry.measures[hover.measureIndex].centerXForTick(hover.tick),
        hover.cellRect.center.dy,
      );
      final Path previewDiamond = Path()
        ..moveTo(center.dx, center.dy - half)
        ..lineTo(center.dx + half, center.dy)
        ..lineTo(center.dx, center.dy + half)
        ..lineTo(center.dx - half, center.dy)
        ..close();
      canvas.drawPath(
        previewDiamond,
        Paint()..color = palette.textPrimary.withValues(alpha: .2),
      );
      canvas.drawPath(
        previewDiamond,
        Paint()
          ..color = palette.textPrimary.withValues(alpha: .48)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
    }
  }

  @override
  bool shouldRepaint(covariant NotationInteractionPainter oldDelegate) =>
      oldDelegate.geometry != geometry ||
      oldDelegate.palette != palette ||
      oldDelegate.selection != selection ||
      !setEquals(oldDelegate.selectedNotes, selectedNotes) ||
      oldDelegate.rangeSelectionRect != rangeSelectionRect ||
      oldDelegate.hoveredCell != hoveredCell;
}
