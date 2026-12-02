import '../../domain/entities/musical_position.dart';
import '../../domain/services/tuplet_grid.dart';

import 'dart:math' as math;
import 'dart:ui';

import '../../domain/entities/grid_subdivision.dart';
import '../../domain/entities/instrument.dart';
import '../../domain/entities/measure.dart';
import '../../domain/entities/musical_time.dart';
import '../../domain/entities/note.dart';

/// Fixed visual constants for the notation surface.
abstract final class NotationMetrics {
  static const double measureHeaderHeight = 0;
  static const double beatLabelHeight = 30;
  static const double measureGap = 0;
  static const double quarterWidthAtFullZoom = 104;

  /// Marker diameter matching the current visual size at a 1/16 grid.
  static const double gridMarkerDiameter = 20.8;
  static const double minZoom = 0.65;
  static const double maxZoom = 1.6;
  static const double rowHeight = 47;
  static const double compactRowHeight = 43;
  static const double groupedChildMaxRowHeight = 30;
  static const double rowLabelWidth = 104;
  static const double compactRowLabelWidth = 68;
  static const double beatNumberBaseline = 16;
  static const double rowGuideOpacity = .24;

  static double snapGuide(double coordinate, double devicePixelRatio) =>
      ((coordinate * devicePixelRatio - .5).round() + .5) / devicePixelRatio;
}

/// The mapped position under a pointer. [tick] is always a valid onset on the
/// current grid, never an arbitrary pixel-derived value.
final class NotationCell {
  const NotationCell({
    required this.measure,
    required this.measureIndex,
    required this.instrument,
    required this.rowIndex,
    required this.tick,
    required this.cellRect,
    this.existingNoteId,
    this.familyRow = false,
    this.exactPosition,
  });

  final Measure measure;
  final int measureIndex;
  final DrumInstrument instrument;
  final int rowIndex;
  final int tick;
  final Rect cellRect;
  final String? existingNoteId;
  final bool familyRow;
  final MusicalPosition? exactPosition;
  MusicalPosition get musicalPosition =>
      exactPosition ?? MusicalPosition.fromTicks(tick);

  Offset get center => cellRect.center;
  DrumNote? get existingNote => existingNoteId == null
      ? measure.notes
            .where(
              (n) =>
                  n.musicalPosition == musicalPosition &&
                  (familyRow
                      ? DrumKit.rowGroupId(n.instrumentId) ==
                            DrumKit.rowGroupId(instrument.id)
                      : DrumKit.expandedRowId(n.instrumentId, n.technique) ==
                            instrument.id),
            )
            .firstOrNull
      : measure.noteById(existingNoteId!);

  @override
  String toString() =>
      'NotationCell(${measure.id}, ${instrument.id}, tick=$tick)';

  @override
  bool operator ==(Object other) =>
      other is NotationCell &&
      other.measure.id == measure.id &&
      other.instrument.id == instrument.id &&
      other.tick == tick;

  @override
  int get hashCode => Object.hash(measure.id, instrument.id, tick);
}

final class MeasureLayout {
  const MeasureLayout({
    required this.measure,
    required this.index,
    required this.left,
    required this.width,
    required this.cellWidth,
    required this.stepCount,
    required this.gridTicks,
  });

  final Measure measure;
  final int index;
  final double left;
  final double width;
  final double cellWidth;
  final int stepCount;
  final List<int> gridTicks;

  double get right => left + width;

  double xForTick(num tick) {
    return left + (tick / measure.lengthTicks) * width;
  }

  /// Stable visual position for the onset at [tick]. Beat starts use a fixed
  /// anchor; subdivisions are distributed between adjacent beat anchors.
  double centerXForTick(num tick) {
    return centerXForTimelineTick(tick.toDouble());
  }

  double centerXForTimelineTick(double tick) {
    final double boundedTick = tick
        .clamp(0.0, measure.lengthTicks.toDouble())
        .toDouble();
    if (boundedTick >= measure.lengthTicks) return right;

    final int pulseTicks = measure.timeSignature.pulseTicks;
    final int pulseStart = (boundedTick ~/ pulseTicks) * pulseTicks;
    final int pulseEnd = math.min(pulseStart + pulseTicks, measure.lengthTicks);
    final int offset = math.min(
      MusicalTime.ticksPerSixteenthNote ~/ 2,
      pulseEnd - pulseStart,
    );
    final double leftAnchor = xForTick(pulseStart + offset);
    final double rightAnchor = pulseEnd == measure.lengthTicks
        ? right
        : xForTick(pulseEnd + offset);
    final double progress =
        (boundedTick - pulseStart) / (pulseEnd - pulseStart);
    return leftAnchor + (rightAnchor - leftAnchor) * progress;
  }

  int? cellIndexForX(double x, GridSubdivision grid) {
    if (x < left || x >= right) return null;
    var low = 0;
    var high = stepCount - 1;
    while (low < high) {
      final int middle = (low + high) ~/ 2;
      final double center = centerXForTick(gridTicks[middle]);
      if (center < x) {
        low = middle + 1;
      } else {
        high = middle;
      }
    }
    if (low == 0) return 0;
    final double current = centerXForTick(gridTicks[low]);
    final double previous = centerXForTick(gridTicks[low - 1]);
    return (x - previous) <= (current - x) ? low - 1 : low;
  }

  /// Maps an exact event onset to its nearest visible cell without changing
  /// the event's stored timing or snapping it to the entry grid.
  int? cellIndexForTimelineTick(double tick, GridSubdivision grid) {
    if (tick < 0 || tick >= measure.lengthTicks) return null;
    var low = 0;
    var high = stepCount - 1;
    final double targetX = centerXForTimelineTick(tick);
    while (low < high) {
      final int middle = (low + high) ~/ 2;
      if (centerXForTick(gridTicks[middle]) < targetX) {
        low = middle + 1;
      } else {
        high = middle;
      }
    }
    if (low == 0) return 0;
    final double current = centerXForTick(gridTicks[low]);
    final double previous = centerXForTick(gridTicks[low - 1]);
    return (targetX - previous).abs() <= (current - targetX).abs()
        ? low - 1
        : low;
  }

  Rect cellRectFor(int index, GridSubdivision grid, double top, double height) {
    final double center = centerXForTick(gridTicks[index]);
    final double cellLeft = index == 0
        ? left
        : (centerXForTick(gridTicks[index - 1]) + center) / 2;
    final double cellRight = index == stepCount - 1
        ? right
        : (center + centerXForTick(gridTicks[index + 1])) / 2;
    return Rect.fromLTRB(cellLeft, top, cellRight, top + height);
  }

  int? tickForX(double x, GridSubdivision grid) {
    final int? index = cellIndexForX(x, grid);
    return index == null ? null : gridTicks[index];
  }

  bool contains(double x) => x >= left && x < right;
}

/// Immutable geometry for one viewport/zoom level.
///
/// The painter and gesture layer share this mapping, so the same pattern and
/// viewport always produce identical note placement and hit testing.
final class NotationGeometry {
  factory NotationGeometry({
    required List<Measure> measures,
    required List<DrumInstrument> instruments,
    required GridSubdivision grid,
    required double zoom,
    required bool isCompact,
    int timelineStartTick = 0,
    double rowHeightScale = 1,
    double viewportWidth = 0,
    double maxAutoGrowth = 0.5,
  }) {
    assert(measures.isNotEmpty);
    final double rowHeight =
        (isCompact
            ? NotationMetrics.compactRowHeight
            : NotationMetrics.rowHeight) *
        rowHeightScale;
    final double rowLabelWidth = isCompact
        ? NotationMetrics.compactRowLabelWidth
        : NotationMetrics.rowLabelWidth;

    final List<double> baseWidths = <double>[
      for (final Measure measure in measures)
        NotationMetrics.quarterWidthAtFullZoom *
            zoom *
            measure.lengthTicks /
            960,
    ];
    final double gapTotal = (measures.length - 1) * NotationMetrics.measureGap;
    final double baseTotal = baseWidths.fold<double>(
      0,
      (double sum, double width) => sum + width,
    );
    final double available = viewportWidth - gapTotal;
    final double growth = available > baseTotal && baseTotal > 0
        ? ((available / baseTotal) - 1).clamp(0, maxAutoGrowth)
        : 0;

    final List<MeasureLayout> layouts = <MeasureLayout>[];
    double left = 0;
    for (var index = 0; index < measures.length; index++) {
      final Measure measure = measures[index];
      final double width = baseWidths[index] * (1 + growth);
      final List<int> gridTicks = grid.points(measure.lengthTicks);
      final int stepCount = gridTicks.length;
      layouts.add(
        MeasureLayout(
          measure: measure,
          index: index,
          left: left,
          width: width,
          cellWidth: stepCount == 0 ? width : width / stepCount,
          stepCount: stepCount,
          gridTicks: List<int>.unmodifiable(gridTicks),
        ),
      );
      left += width + NotationMetrics.measureGap;
    }

    return NotationGeometry._(
      measures: List<MeasureLayout>.unmodifiable(layouts),
      instruments: List<DrumInstrument>.unmodifiable(instruments),
      grid: grid,
      zoom: zoom,
      timelineStartTick: timelineStartTick,
      isCompact: isCompact,
      measureHeaderHeight: NotationMetrics.measureHeaderHeight,
      beatLabelHeight: NotationMetrics.beatLabelHeight,
      rowHeight: rowHeight,
      rowLabelWidth: rowLabelWidth,
    );
  }

  NotationGeometry._({
    required this.measures,
    required this.instruments,
    required this.grid,
    required this.zoom,
    required this.timelineStartTick,
    required this.isCompact,
    required this.measureHeaderHeight,
    required this.beatLabelHeight,
    required this.rowHeight,
    required this.rowLabelWidth,
  });

  final List<MeasureLayout> measures;
  final List<DrumInstrument> instruments;
  final GridSubdivision grid;
  final double zoom;

  /// Absolute timeline offset when the viewport shows a focused measure/system.
  final int timelineStartTick;
  final bool isCompact;
  final double measureHeaderHeight;
  final double beatLabelHeight;
  final double rowHeight;
  final double rowLabelWidth;

  late final Map<String, int> rowIndexById = <String, int>{
    for (var i = 0; i < instruments.length; i++) ...{
      if (instruments[i].id == 'hi-hat') 'closed-hi-hat': i,
      instruments[i].id: i,
      if (!instruments.any(
        (other) =>
            other.id != instruments[i].id &&
            DrumKit.familyId(other.id) == DrumKit.familyId(instruments[i].id),
      ))
        for (final id in DrumKit.members(instruments[i].id)) id: i,
    },
  };

  int? rowForNote(DrumNote note) {
    final group = DrumKit.rowGroupId(note.instrumentId);
    final summaryId = switch (group) {
      'hi-hat' => 'hi-hat-summary',
      'crash' => 'crash-summary',
      'ride' => 'ride-summary',
      'toms' => 'toms-summary',
      'kick' => 'kick-summary',
      _ => null,
    };
    final summaryRow = summaryId == null ? null : rowIndexById[summaryId];
    if (summaryRow != null) {
      final childId = switch (group) {
        'toms' || 'kick' => note.instrumentId,
        'ride' when note.instrumentId == 'ride-choked' => summaryId,
        _ => DrumKit.expandedRowId(note.instrumentId, note.technique),
      };
      return rowIndexById[childId] ?? summaryRow;
    }
    return rowIndexById[DrumKit.expandedRowId(
          note.instrumentId,
          note.technique,
        )] ??
        rowIndexById[note.instrumentId];
  }

  bool rowContainsNote(int rowIndex, DrumNote note) {
    final id = instruments[rowIndex].id;
    return DrumKit.summaries.containsKey(id)
        ? DrumKit.rowGroupId(note.instrumentId) == DrumKit.rowGroupId(id)
        : rowForNote(note) == rowIndex;
  }

  double get gridTop => measureHeaderHeight + beatLabelHeight;

  static double rowWeight(String id) {
    if (DrumKit.summaries.containsKey(id)) return 1;
    return isGroupedChildRow(id) ? .48 : 1;
  }

  static bool isGroupedChildRow(String id) {
    if (DrumKit.summaries.containsKey(id)) return false;
    if (const {'hi-hat', 'crash', 'ride', 'kick'}.contains(id) ||
        DrumKit.tomIds.contains(id)) {
      return true;
    }
    return id != DrumKit.familyId(id);
  }

  static double rowHeightFor(String id, double scaledRowHeight) {
    final double height = rowWeight(id) * scaledRowHeight;
    return isGroupedChildRow(id)
        ? math.min(height, NotationMetrics.groupedChildMaxRowHeight)
        : height;
  }

  late final List<double> _rowBoundaries = (() {
    var y = gridTop;
    return [
      y,
      for (final instrument in instruments)
        y += rowHeightFor(instrument.id, rowHeight),
    ];
  })();
  double get contentHeight => _rowBoundaries.last;
  double rowBoundary(int row) => _rowBoundaries[row];
  double rowCenter(int row) => (rowBoundary(row) + rowBoundary(row + 1)) / 2;

  double get contentWidth {
    final MeasureLayout last = measures.last;
    return last.right;
  }

  /// Maps a timeline tick to its horizontal marker position. Exact grid
  /// onsets land at their cell centres; fractional ticks stay continuous.
  double xForTimelineTick(double timelineTick) {
    var measureStartTick = timelineStartTick.toDouble();
    for (var index = 0; index < measures.length; index++) {
      final MeasureLayout layout = measures[index];
      final double measureEndTick =
          measureStartTick + layout.measure.lengthTicks;
      if (timelineTick < measureEndTick || index == measures.length - 1) {
        final double localTick = (timelineTick - measureStartTick)
            .clamp(0.0, layout.measure.lengthTicks.toDouble())
            .toDouble();
        return layout.centerXForTimelineTick(localTick);
      }
      measureStartTick = measureEndTick;
    }
    return contentWidth;
  }

  /// Converts a pointer position to an unsnapped absolute musical tick.
  ///
  /// Grid markers sit at the centre of each cell, so remove half a cell width
  /// before mapping the pointer to the measure's continuous timeline.
  double continuousTimelineTickForX(double x) {
    MeasureLayout? nearestLayout;
    var nearestMeasureStartTick = 0;
    var measureStartTick = timelineStartTick;
    double nearestDistance = double.infinity;
    for (final MeasureLayout layout in measures) {
      final double distance = x < layout.left
          ? layout.left - x
          : x > layout.right
          ? x - layout.right
          : 0;
      if (distance < nearestDistance) {
        nearestDistance = distance;
        nearestLayout = layout;
        nearestMeasureStartTick = measureStartTick;
      }
      if (distance == 0) break;
      measureStartTick += layout.measure.lengthTicks;
    }
    final layout = nearestLayout;
    if (layout == null) return 0;
    final double boundedX = x.clamp(layout.left, layout.right).toDouble();
    var low = 0.0;
    var high = layout.measure.lengthTicks.toDouble();
    for (var iteration = 0; iteration < 32; iteration++) {
      final double middle = (low + high) / 2;
      if (layout.centerXForTimelineTick(middle) < boundedX) {
        low = middle;
      } else {
        high = middle;
      }
    }
    final double localTick = (low + high) / 2;
    return nearestMeasureStartTick + localTick;
  }

  /// Converts a pointer position to the nearest grid-cell onset.
  double timelineTickForX(double x) {
    var measureStartTick = timelineStartTick.toDouble();
    double nearestTick = 0;
    double nearestDistance = double.infinity;
    for (final MeasureLayout layout in measures) {
      for (var cellIndex = 0; cellIndex < layout.stepCount; cellIndex++) {
        final int localTick = layout.gridTicks[cellIndex];
        final double distance = (layout.centerXForTick(localTick) - x).abs();
        if (distance < nearestDistance) {
          nearestDistance = distance;
          nearestTick = measureStartTick + localTick;
        }
      }
      measureStartTick += layout.measure.lengthTicks;
    }
    return nearestTick;
  }

  bool get needsHorizontalScroll => contentWidth > 0;

  MeasureLayout? measureAtX(double x) {
    for (final MeasureLayout layout in measures) {
      if (layout.contains(x)) return layout;
    }
    return null;
  }

  MeasureLayout? measureHeaderAt(Offset position) {
    if (position.dy < 0 || position.dy >= measureHeaderHeight) return null;
    final MeasureLayout? measure = measureAtX(position.dx);
    return measure;
  }

  /// Maps a point in canvas coordinates to a musical cell.
  ///
  /// Returns `null` in the ruler area, the measure gutters, or outside rows.
  NotationCell? cellAt(Offset position) {
    if (position.dy < gridTop || position.dy >= contentHeight) return null;
    final MeasureLayout? measure = measureAtX(position.dx);
    if (measure == null) return null;
    final int rowIndex = _rowBoundaries.indexWhere((y) => y > position.dy) - 1;
    if (rowIndex < 0 || rowIndex >= instruments.length) return null;
    final points = pointsForRow(measure, rowIndex);
    var cellIndex = 0;
    for (var i = 1; i < points.length; i++) {
      if ((measure.centerXForTick(points[i].approximateTicks) - position.dx)
              .abs() <
          (measure.centerXForTick(points[cellIndex].approximateTicks) -
                  position.dx)
              .abs()) {
        cellIndex = i;
      }
    }
    final exact = points[cellIndex];
    final tick = exact.approximateTicks.round();
    final cellRect = _localCellRect(measure, rowIndex, points, cellIndex);
    var entryInstrument = instruments[rowIndex];
    entryInstrument = switch (entryInstrument.id) {
      'hi-hat-summary' => DrumKit.hiHat,
      'crash-summary' => DrumKit.crash,
      'ride-summary' => DrumKit.ride,
      'toms-summary' => DrumKit.highTom,
      'kick-summary' => DrumKit.kick,
      _ => entryInstrument,
    };
    final local = TupletGrid.groups(measure.measure)
        .where(
          (g) =>
              g.localGrid &&
              g.contains(exact) &&
              TupletGrid.appliesToRow(
                g,
                entryInstrument.id,
                instruments.map((i) => i.id),
              ) &&
              TupletGrid.snapIn(g, exact) == exact,
        )
        .firstOrNull;
    if (local != null &&
        local.instruments.isNotEmpty &&
        !local.instruments.contains(entryInstrument.id)) {
      final variant = local.instruments
          .where(
            (id) =>
                DrumKit.familyId(id) == DrumKit.familyId(entryInstrument.id),
          )
          .firstOrNull;
      if (variant != null) entryInstrument = DrumKit.requireById(variant);
    }
    final familyRow =
        DrumKit.summaries.containsKey(instruments[rowIndex].id) ||
        !instruments.any(
          (other) =>
              other.id != instruments[rowIndex].id &&
              DrumKit.rowGroupId(other.id) ==
                  DrumKit.rowGroupId(instruments[rowIndex].id),
        );
    return NotationCell(
      measure: measure.measure,
      measureIndex: measure.index,
      instrument: entryInstrument,
      familyRow: familyRow,
      rowIndex: rowIndex,
      tick: tick,
      exactPosition: exact,
      cellRect: cellRect,
    );
  }

  Rect rowRect(int rowIndex) {
    return Rect.fromLTWH(
      0,
      rowBoundary(rowIndex),
      contentWidth,
      rowBoundary(rowIndex + 1) - rowBoundary(rowIndex),
    );
  }

  Rect cellRectFor({
    required int measureIndex,
    required int rowIndex,
    required int tick,
  }) {
    final measure = measures[measureIndex];
    final points = pointsForRow(measure, rowIndex);
    var index = 0;
    for (var i = 1; i < points.length; i++) {
      if ((points[i].approximateTicks - tick).abs() <
          (points[index].approximateTicks - tick).abs()) {
        index = i;
      }
    }
    return _localCellRect(measure, rowIndex, points, index);
  }

  final _rulerPoints = <int, List<MusicalPosition>>{};
  List<MusicalPosition> pointsForRuler(
    MeasureLayout bar,
  ) => _rulerPoints.putIfAbsent(
    bar.index,
    () => (<MusicalPosition>{
      for (var row = 0; row < instruments.length; row++)
        ...pointsForRow(bar, row),
      for (var beat = 0; beat < bar.measure.timeSignature.pulseCount; beat++)
        MusicalPosition.fromTicks(beat * bar.measure.timeSignature.pulseTicks),
    }.toList()..sort()),
  );

  final _entryPoints = <String, List<MusicalPosition>>{};
  List<MusicalPosition> pointsForRow(MeasureLayout bar, int row) =>
      _entryPoints.putIfAbsent(
        '${bar.index}:$row',
        () => TupletGrid.points(
          bar.measure,
          instruments[row].id,
          instruments.map((i) => i.id),
          grid,
        ),
      );

  Rect _localCellRect(
    MeasureLayout bar,
    int row,
    List<MusicalPosition> points,
    int i,
  ) {
    final x = bar.centerXForTick(points[i].approximateTicks);
    final left = i == 0
        ? bar.left
        : (bar.centerXForTick(points[i - 1].approximateTicks) + x) / 2;
    final right = i == points.length - 1
        ? bar.right
        : (bar.centerXForTick(points[i + 1].approximateTicks) + x) / 2;
    return Rect.fromLTRB(left, rowBoundary(row), right, rowBoundary(row + 1));
  }

  Rect noteRectFor({
    required int measureIndex,
    required int rowIndex,
    required int tick,
  }) {
    final Rect cell = cellRectFor(
      measureIndex: measureIndex,
      rowIndex: rowIndex,
      tick: tick,
    );
    return Rect.fromCenter(
      center: cell.center,
      width: math.min(cell.width, 28),
      height: math.min(cell.height, 30),
    );
  }

  NotationGeometry copyWith({
    List<Measure>? measures,
    List<DrumInstrument>? instruments,
    GridSubdivision? grid,
    double? zoom,
    bool? isCompact,
  }) {
    return NotationGeometry(
      measures:
          measures ??
          this.measures
              .map((MeasureLayout l) => l.measure)
              .toList(growable: false),
      instruments: instruments ?? this.instruments,
      grid: grid ?? this.grid,
      zoom: zoom ?? this.zoom,
      isCompact: isCompact ?? this.isCompact,
    );
  }
}
