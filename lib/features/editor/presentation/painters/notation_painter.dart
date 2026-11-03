import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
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
    required this.selectedMeasureId,
    required this.selection,
    required this.hoveredCell,
    required this.measureNumberStyle,
    required this.timeSignatureStyle,
    required this.beatStyle,
    required this.subdivisionStyle,
  });

  final NotationGeometry geometry;
  final StudioPalette palette;
  final String selectedMeasureId;
  final NoteSelection? selection;
  final NotationCell? hoveredCell;
  final TextStyle measureNumberStyle;
  final TextStyle timeSignatureStyle;
  final TextStyle beatStyle;
  final TextStyle subdivisionStyle;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = palette.canvas);

    for (final MeasureLayout layout in geometry.measures) {
      _paintMeasure(canvas, layout);
    }
  }

  void _paintMeasure(Canvas canvas, MeasureLayout layout) {
    final bool selected = layout.measure.id == selectedMeasureId;
    final Rect headerRect = Rect.fromLTWH(
      layout.left,
      0,
      layout.width,
      geometry.measureHeaderHeight,
    );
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
    final tab = RRect.fromRectAndRadius(
      headerRect.deflate(.5),
      const Radius.circular(10),
    );
    canvas.drawRRect(
      tab,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            selected ? palette.surfaceElevated : palette.surface,
            palette.canvas,
          ],
        ).createShader(headerRect),
    );
    canvas.drawRRect(
      tab,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = selected ? palette.textSecondary : palette.borderStrong
        ..strokeWidth = .8,
    );

    _paintMeasureHeader(canvas, layout, selected);
    _paintBeatLabels(canvas, layout, selected);
    _paintGrid(canvas, layout, selected);
    _paintSelectionHighlight(canvas, layout);
    _paintHoverHighlight(canvas, layout);
    _paintNotes(canvas, layout);
  }

  void _paintMeasureHeader(Canvas canvas, MeasureLayout layout, bool selected) {
    final Color primary = selected
        ? palette.textPrimary
        : palette.textSecondary;
    final TextPainter number = _text(
      (layout.index + 1).toString().padLeft(2, '0'),
      measureNumberStyle.copyWith(color: primary),
    );
    number.paint(
      canvas,
      Offset(
        layout.left + AppSpacing.md,
        (geometry.measureHeaderHeight - number.height) / 2,
      ),
    );

    // A standard stacked time signature, kept secondary to the musical grid.
    final Color signatureColor = selected
        ? palette.accentSecondary
        : palette.textDisabled;
    final TextPainter numerator = _text(
      '${layout.measure.timeSignature.numerator}',
      timeSignatureStyle.copyWith(color: signatureColor),
    );
    final TextPainter denominator = _text(
      '${layout.measure.timeSignature.denominator}',
      timeSignatureStyle.copyWith(color: signatureColor),
    );
    final double stackHeight = numerator.height + denominator.height - 2;
    final double x = layout.right - AppSpacing.md - numerator.width;
    final double y = (geometry.measureHeaderHeight - stackHeight) / 2;
    numerator.paint(canvas, Offset(x, y));
    denominator.paint(canvas, Offset(x, y + numerator.height - 2));

    canvas.drawLine(
      Offset(layout.left, geometry.measureHeaderHeight - 0.5),
      Offset(layout.right, geometry.measureHeaderHeight - 0.5),
      Paint()
        ..color = selected
            ? palette.accent.withValues(alpha: 0.28)
            : palette.gridSecondary.withValues(alpha: 0.8)
        ..strokeWidth = 1,
    );
  }

  void _paintBeatLabels(Canvas canvas, MeasureLayout layout, bool selected) {
    // Отдельная рамка каждой доли связывает счёт с четырьмя шестнадцатыми.
    for (final tick in RhythmCalculator.pulseStartTicks(
      layout.measure.timeSignature,
    )) {
      final rightTick = math.min(
        tick + layout.measure.timeSignature.pulseTicks,
        layout.measure.lengthTicks,
      );
      final rect = Rect.fromLTRB(
        layout.xForTick(tick) + 2,
        geometry.measureHeaderHeight + 4,
        layout.xForTick(rightTick) - 2,
        geometry.gridTop - 5,
      );
      if (rect.width > 8) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(7)),
          Paint()
            ..color = palette.textSecondary
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1,
        );
      }
    }
    final List<SubdivisionLabel> labels = RhythmCalculator.subdivisionLabels(
      timeSignature: layout.measure.timeSignature,
      grid: geometry.grid,
      pixelsPerCell: layout.cellWidth,
    );

    if (labels.isEmpty) {
      final List<int> pulses = RhythmCalculator.pulseStartTicks(
        layout.measure.timeSignature,
      );
      for (var i = 0; i < pulses.length; i++) {
        final double x = layout.centerXForTick(pulses[i]);
        final TextPainter label = _text(
          '${i + 1}',
          beatStyle.copyWith(
            color: selected ? palette.textSecondary : palette.textDisabled,
          ),
        );
        label.paint(
          canvas,
          Offset(
            x - label.width / 2,
            geometry.measureHeaderHeight +
                (geometry.beatLabelHeight - label.height) / 2 -
                2,
          ),
        );
      }
      return;
    }

    for (final SubdivisionLabel label in labels) {
      final TextStyle style = label.isPulse
          ? beatStyle.copyWith(
              color: selected ? palette.textPrimary : palette.textSecondary,
            )
          : subdivisionStyle.copyWith(
              color: selected ? palette.textSecondary : palette.textDisabled,
            );
      final TextPainter painter = _text(
        label.text,
        style.copyWith(
          fontSize: math.min(
            style.fontSize ?? 16,
            layout.cellWidth / (label.text.length > 1 ? 2.1 : 1.3),
          ),
        ),
      );
      final double x = layout.centerXForTick(label.tick);
      painter.paint(
        canvas,
        Offset(
          x - painter.width / 2,
          geometry.measureHeaderHeight +
              (geometry.beatLabelHeight - painter.height) / 2 -
              1,
        ),
      );
    }
  }

  /// Пунктир проходит через центры ячеек, то есть точно через точки ввода.
  /// Координаты совпадают с hit-test даже для последней неполной ячейки.
  void _paintGrid(Canvas canvas, MeasureLayout layout, bool selected) {
    final paint = Paint()
      ..color = palette.textSecondary.withValues(alpha: selected ? .7 : .55)
      ..strokeWidth = 1;
    void dashed(Offset a, Offset b) {
      final distance = (b - a).distance;
      if (distance == 0) return;
      final direction = (b - a) / distance;
      for (double offset = 0; offset < distance; offset += 7) {
        canvas.drawLine(
          a + direction * offset,
          a + direction * math.min(offset + 3, distance),
          paint,
        );
      }
    }

    for (var cell = 0; cell < layout.stepCount; cell++) {
      final x = layout.centerXForTick(cell * geometry.grid.tickStep);
      dashed(
        Offset(x, geometry.gridTop + 6),
        Offset(x, geometry.contentHeight - 6),
      );
    }
    for (var row = 0; row < geometry.instruments.length; row++) {
      final y = geometry.gridTop + (row + .5) * geometry.rowHeight;
      dashed(Offset(layout.left, y), Offset(layout.right, y));
    }
  }

  void _paintSelectionHighlight(Canvas canvas, MeasureLayout layout) {
    final NoteSelection? current = selection;
    if (current == null || current.measureId != layout.measure.id) return;
    final DrumNote? note = layout.measure.noteById(current.noteId);
    if (note == null) return;
    final int? row = geometry.rowIndexById[note.instrumentId];
    if (row == null) return;
    final Rect cell = geometry.cellRectFor(
      measureIndex: layout.index,
      rowIndex: row,
      tick: note.tick,
    );
    final RRect highlight = RRect.fromRectAndRadius(
      cell.deflate(2.5),
      const Radius.circular(AppRadii.sm),
    );
    canvas.drawRRect(highlight, Paint()..color = palette.selectedOverlay);
    canvas.drawRRect(
      highlight,
      Paint()
        ..color = palette.accent.withValues(alpha: 0.32)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  void _paintHoverHighlight(Canvas canvas, MeasureLayout layout) {
    final NotationCell? hover = hoveredCell;
    if (hover == null || hover.measure.id != layout.measure.id) return;
    final RRect highlight = RRect.fromRectAndRadius(
      hover.cellRect.deflate(2.5),
      const Radius.circular(AppRadii.sm),
    );
    final bool isSelected =
        selection?.measureId == hover.measure.id &&
        selection?.noteId ==
            hover.measure.noteAt(hover.instrument.id, hover.tick)?.id;
    if (isSelected) return;
    canvas.drawRRect(highlight, Paint()..color = palette.hoverOverlay);
    canvas.drawRRect(
      highlight,
      Paint()
        ..color = palette.borderStrong.withValues(alpha: 0.65)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  void _paintNotes(Canvas canvas, MeasureLayout layout) {
    for (final DrumNote note in layout.measure.notes) {
      final int? row = geometry.rowIndexById[note.instrumentId];
      if (row == null) continue;
      final double x = layout.centerXForTick(note.tick);
      final double y =
          geometry.gridTop + row * geometry.rowHeight + geometry.rowHeight / 2;
      final bool isSelected =
          selection?.measureId == layout.measure.id &&
          selection?.noteId == note.id;

      GridHitPainter.paint(
        canvas: canvas,
        center: Offset(x, y),
        diameter: math.min(
          geometry.rowHeight * .72,
          geometry
                  .cellRectFor(
                    measureIndex: layout.index,
                    rowIndex: row,
                    tick: note.tick,
                  )
                  .width *
              .8,
        ),
        articulation: note.articulation,
        palette: palette,
        selected: isSelected,
      );
    }

    final NotationCell? hover = hoveredCell;
    if (hover == null || hover.measure.id != layout.measure.id) return;
    if (hover.measure.noteAt(hover.instrument.id, hover.tick) != null) return;
    GridHitPainter.paint(
      canvas: canvas,
      center: Offset(
        hover.cellRect.center.dx,
        geometry.gridTop +
            hover.rowIndex * geometry.rowHeight +
            geometry.rowHeight / 2,
      ),
      diameter: math.min(geometry.rowHeight * .72, hover.cellRect.width * .8),
      articulation: NoteArticulation.normal,
      palette: palette,
      preview: true,
    );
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
    return oldDelegate.geometry != geometry ||
        oldDelegate.selectedMeasureId != selectedMeasureId ||
        oldDelegate.selection != selection ||
        !_sameHover(oldDelegate.hoveredCell, hoveredCell) ||
        oldDelegate.palette != palette ||
        oldDelegate.measureNumberStyle != measureNumberStyle ||
        oldDelegate.timeSignatureStyle != timeSignatureStyle ||
        oldDelegate.beatStyle != beatStyle ||
        oldDelegate.subdivisionStyle != subdivisionStyle;
  }

  bool _sameHover(NotationCell? a, NotationCell? b) {
    if (a == null || b == null) return a == b;
    return a.measure.id == b.measure.id &&
        a.instrument.id == b.instrument.id &&
        a.tick == b.tick;
  }
}
