import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/features/editor/domain/entities/grid_subdivision.dart';
import 'package:ostinato/features/editor/domain/entities/instrument.dart';
import 'package:ostinato/features/editor/domain/entities/measure.dart';
import 'package:ostinato/features/editor/domain/entities/time_signature.dart';
import 'package:ostinato/features/editor/presentation/layout/notation_geometry.dart';

void main() {
  test('partial final triplet cell and notehead stay inside a 7/8 bar', () {
    final g = NotationGeometry(
      measures: [Measure(id: 'odd', timeSignature: TimeSignature.sevenEight)],
      instruments: [DrumKit.hiHat],
      grid: GridSubdivision.eighthTriplet,
      zoom: 1,
      isCompact: false,
    );
    final bar = g.measures.single;
    final cell = g.cellAt(Offset(bar.right - 1, g.gridTop + 10))!;
    expect(cell.tick, 3200);
    expect(cell.cellRect.right, closeTo(bar.right, .001));
    expect(bar.centerXForTick(3200), closeTo(cell.center.dx, .001));
    expect(bar.centerXForTick(3200), lessThan(bar.right));
    expect(
      g.cellRectFor(measureIndex: 0, rowIndex: 0, tick: 3200).right,
      closeTo(bar.right, .001),
    );
  });
  NotationGeometry geometry({double viewportWidth = 0}) {
    return NotationGeometry(
      measures: <Measure>[
        Measure(id: 'm1', timeSignature: TimeSignature.fourFour),
      ],
      instruments: const <DrumInstrument>[
        DrumKit.hiHat,
        DrumKit.snare,
        DrumKit.kick,
      ],
      grid: GridSubdivision.sixteenth,
      zoom: 1,
      isCompact: false,
      viewportWidth: viewportWidth,
    );
  }

  test('maps pixels to snapped musical cells', () {
    final NotationGeometry layout = geometry();
    expect(layout.contentWidth, 416);
    expect(
      layout.contentHeight,
      NotationMetrics.beatLabelHeight + 3 * NotationMetrics.rowHeight,
    );

    final NotationCell cell = layout.cellAt(
      Offset(39, layout.gridTop + layout.rowHeight / 2),
    )!;
    expect(cell.instrument.id, 'hi-hat');
    expect(cell.rowIndex, 0);
    expect(cell.tick, 240);
    expect(cell.measure.id, 'm1');
  });

  test('returns no cell in the ruler, gutters, or below the staff', () {
    final NotationGeometry layout = geometry();
    expect(layout.cellAt(const Offset(10, 10)), isNull);
    expect(layout.cellAt(const Offset(-1, 100)), isNull);
    expect(layout.cellAt(const Offset(10, 1000)), isNull);
    expect(layout.measureHeaderAt(const Offset(10, 10)), isNull);
  });

  test('auto-grows measures to fill the viewport within the cap', () {
    final NotationGeometry layout = geometry(viewportWidth: 1000);
    expect(layout.contentWidth, closeTo(416 * 1.5, 0.01));
    expect(layout.measures.single.cellWidth, closeTo(624 / 16, 0.01));
  });

  test('centers note markers inside their cell', () {
    final NotationGeometry layout = geometry();
    final Offset center = Offset(
      layout.measures.single.centerXForTick(0),
      layout.gridTop + 58 / 2,
    );
    expect(center.dx, closeTo(13, 0.01));
    expect(layout.measures.single.xForTick(240), closeTo(26, 0.01));
  });

  test(
    'maps fractional musical positions without snapping the display position',
    () {
      final NotationGeometry layout = geometry();
      final MeasureLayout bar = layout.measures.single;
      final double exactX = bar.centerXForTimelineTick(960 / 5);
      expect(exactX, closeTo(bar.centerXForTick(192), .001));
      expect(
        bar.cellIndexForTimelineTick(960 / 5, GridSubdivision.sixteenth),
        1,
      );
    },
  );

  test('row labels and canvas use the compact metrics together', () {
    final NotationGeometry compact = NotationGeometry(
      measures: <Measure>[
        Measure(id: 'm1', timeSignature: TimeSignature.fourFour),
      ],
      instruments: const <DrumInstrument>[DrumKit.hiHat, DrumKit.kick],
      grid: GridSubdivision.eighth,
      zoom: 0.8,
      isCompact: true,
      viewportWidth: 300,
    );
    expect(compact.rowHeight, NotationMetrics.compactRowHeight);
    expect(compact.rowLabelWidth, NotationMetrics.compactRowLabelWidth);
    expect(compact.gridTop, 30);
  });
}
