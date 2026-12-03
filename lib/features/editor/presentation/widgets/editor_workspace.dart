import '../../../learning/presentation/learning_targets.dart';

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../controllers/editor_controller.dart';

import '../../../../core/utilities/browser_wheel_event.dart';
import '../../../../core/utilities/studio_commands.dart';
import '../../../../core/widgets/modified_trackpad_scroll.dart';
import '../../../../core/widgets/trackpad_pinch.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../controllers/editor_state.dart';
import '../../domain/entities/grid_subdivision.dart';
import '../../domain/entities/instrument.dart';
import '../../domain/entities/measure.dart';
import '../../domain/entities/pattern.dart';
import '../layout/notation_geometry.dart';
import '../layout/viewport_zoom.dart';
import 'instrument_rail.dart';
import 'measure_context_menu.dart';
import 'notation_canvas.dart';

/// The scrollable score surface.
///
/// The notation and instrument rail scroll together to keep row labels aligned.
/// The editing tools dock is pinned to the viewport and scrolls independently.
class EditorWorkspace extends ConsumerStatefulWidget {
  const EditorWorkspace({
    super.key,
    required this.state,
    this.wheelInputEnabled = true,
    this.resetZoomSignal = 0,
    this.onGridZoomChanged,
    this.focusedMeasureId,
    this.stickingMode = false,
    this.toolsDock,
    this.structureDock,
    required this.onMeasureTap,
    required this.onCellTap,
    required this.onCellContext,
    this.onRulerContext,
  });

  final EditorState state;
  final bool wheelInputEnabled;
  final int resetZoomSignal;
  final ValueChanged<int>? onGridZoomChanged;
  final String? focusedMeasureId;
  final bool stickingMode;
  final Widget? toolsDock;
  final Widget? structureDock;
  final ValueChanged<String> onMeasureTap;
  final ValueChanged<NotationCell> onCellTap;
  final void Function(TimelineRangeSelection area, Offset globalPosition)?
  onRulerContext;
  final void Function(NotationCell cell, Offset globalPosition) onCellContext;

  @override
  ConsumerState<EditorWorkspace> createState() => _EditorWorkspaceState();
}

class _EditorWorkspaceState extends ConsumerState<EditorWorkspace> {
  final ScrollController _horizontal = ScrollController();
  final ScrollController _vertical = ScrollController();
  final GlobalKey _canvasViewportKey = GlobalKey();
  final GlobalKey _workspaceViewportKey = GlobalKey();
  final GlobalKey _toolsDockViewportKey = GlobalKey();
  final GlobalKey _structureDockViewportKey = GlobalKey();
  VoidCallback? _removeWheelListener;
  late int _measureCount;
  bool _canScrollMeasures = false;
  bool _canScrollInstruments = false;
  int? _verticalScrollTargetRow;
  String? _hoveredPreviewInstrumentId;
  final _gridZoom = ViewportZoom(maxFactor: 4);
  final _rowHeightScale = ViewportZoom(maxFactor: 2.1);
  NotationGeometry? _geometry;
  ({
    DrumPattern pattern,
    String? focusedMeasureId,
    GridSubdivision grid,
    double zoom,
    bool compact,
    double rowHeightScale,
    double viewportWidth,
  })?
  _geometryKey;
  List<String>? _geometryInstrumentIds;
  _ZoomAnchor? _pendingZoomAnchor;
  Drag? _rulerScroll;
  double _modifiedScrollRemainder = 0;

  List<Measure> get _visibleMeasures {
    final String? focusedId = widget.focusedMeasureId;
    if (focusedId == null) return widget.state.pattern.measures;
    final Measure? measure = widget.state.pattern.measureById(focusedId);
    return measure == null ? widget.state.pattern.measures : <Measure>[measure];
  }

  int get _timelineStartTick {
    final String? focusedId = widget.focusedMeasureId;
    if (focusedId == null) return 0;
    final int index = widget.state.pattern.indexOfMeasure(focusedId);
    if (index < 0) return 0;
    return widget.state.pattern.measures
        .take(index)
        .fold<int>(0, (sum, measure) => sum + measure.lengthTicks);
  }

  double _geometryZoom(double viewportWidth) {
    final visible = _visibleMeasures;
    final totalTicks = visible.fold<int>(0, (sum, m) => sum + m.lengthTicks);
    final initialTicks = visible
        .take(2)
        .fold<int>(0, (sum, m) => sum + m.lengthTicks);
    if (totalTicks <= 0 || viewportWidth <= 0) {
      return widget.state.zoom * _gridZoom.factor;
    }
    final unit = viewportWidth * 960 / NotationMetrics.quarterWidthAtFullZoom;
    return _gridZoom.resolve(
      fitScale: unit / totalTicks,
      baseScale: math.max(widget.state.zoom, unit / initialTicks),
    );
  }

  void _revealKeyboardCell(Rect cell) {
    void reveal(ScrollController controller, double start, double end) {
      if (!controller.hasClients) return;
      final position = controller.position;
      final offset = position.pixels;
      final target = start < offset
          ? start
          : end > offset + position.viewportDimension
          ? end - position.viewportDimension
          : offset;
      if (target == offset) return;
      controller.jumpTo(
        target.clamp(position.minScrollExtent, position.maxScrollExtent),
      );
    }

    reveal(_horizontal, cell.left, cell.right);
    reveal(_vertical, cell.top, cell.bottom);
  }

  double _fittedRowHeightScale({
    required double viewportHeight,
    required List<String> rows,
    required bool compact,
  }) {
    if (rows.isEmpty) return _rowHeightScale.factor;
    final double baseRowHeight = compact
        ? NotationMetrics.compactRowHeight
        : NotationMetrics.rowHeight;
    final double availableRowsHeight = math.max(
      0,
      viewportHeight -
          NotationMetrics.measureHeaderHeight -
          NotationMetrics.beatLabelHeight,
    );
    final fitRows = <String>[];
    final fittedGroups = <String>{};
    for (final id in rows) {
      final String group = DrumKit.rowGroupId(id);
      final String? summaryId = switch (group) {
        'hi-hat' => 'hi-hat-summary',
        'crash' => 'crash-summary',
        'ride' => 'ride-summary',
        'toms' => 'toms-summary',
        'kick' => 'kick-summary',
        _ => null,
      };
      if (summaryId != null) {
        if (fittedGroups.add(group)) fitRows.add(summaryId);
      } else if (DrumKit.expandedRows(id).isNotEmpty) {
        if (fittedGroups.add(group)) fitRows.add(group);
      } else {
        fitRows.add(id);
      }
    }
    final weight = fitRows.fold<double>(
      0,
      (sum, id) => sum + NotationGeometry.rowWeight(id),
    );
    final fitScale = availableRowsHeight / (weight * baseRowHeight);
    return _rowHeightScale.resolve(
      fitScale: fitScale,
      // Let the fitted row height dip slightly below its nominal size when
      // necessary, so the final instrument row meets the viewport edge
      // instead of slipping beneath the fixed selection bar.
      baseScale: fitScale,
      minimumFactorFloor: .55,
      preserveMinimumAcrossReflow: true,
    );
  }

  void _handleDomWheel(BrowserWheelEvent wheel) {
    if (!mounted ||
        !widget.wheelInputEnabled ||
        ModalRoute.of(context)?.isCurrent == false) {
      return;
    }
    final sidebar = _structureDockViewportKey.currentContext
        ?.findRenderObject();
    if (sidebar is RenderBox &&
        (Offset.zero & sidebar.size).contains(
          sidebar.globalToLocal(wheel.position),
        )) {
      return;
    }
    if (_canScrollInstruments &&
        wheel.verticalDelta.abs() > wheel.horizontalDelta.abs() &&
        !wheel.control &&
        !wheel.meta &&
        !wheel.alt &&
        !wheel.shift &&
        _vertical.hasClients) {
      final RenderObject? workspaceObject = _workspaceViewportKey.currentContext
          ?.findRenderObject();
      if (workspaceObject is RenderBox) {
        final Offset workspaceLocal = workspaceObject.globalToLocal(
          wheel.position,
        );
        if ((Offset.zero & workspaceObject.size).contains(workspaceLocal)) {
          final RenderObject? toolsObject = _toolsDockViewportKey.currentContext
              ?.findRenderObject();
          if (toolsObject is RenderBox) {
            final Offset toolsLocal = toolsObject.globalToLocal(wheel.position);
            if ((Offset.zero & toolsObject.size).contains(toolsLocal)) {
              return;
            }
          }
          final double verticalDelta = wheel.pixels(
            workspaceObject.size.height,
          );
          if (verticalDelta != 0) {
            wheel.consume();
            _scrollOneInstrumentRow(verticalDelta);
            return;
          }
        }
      }
    }

    if (!_horizontal.hasClients) return;
    final RenderObject? viewportObject = _canvasViewportKey.currentContext
        ?.findRenderObject();
    if (viewportObject is! RenderBox) return;

    final Offset local = viewportObject.globalToLocal(wheel.position);
    if (!(Offset.zero & viewportObject.size).contains(local)) return;
    final bool resizeRows =
        wheel.primaryModifier &&
        !wheel.otherModifier &&
        !wheel.shift &&
        !wheel.alt;
    final bool subdivision =
        wheel.primaryModifier &&
        !wheel.otherModifier &&
        wheel.shift &&
        !wheel.alt;
    final bool mode =
        wheel.alt &&
        !wheel.otherModifier &&
        ((wheel.shift && !wheel.primaryModifier) ||
            (StudioCommands.usesCommand &&
                wheel.primaryModifier &&
                !wheel.shift));
    final bool zoomGrid =
        wheel.alt && !wheel.shift && !wheel.control && !wheel.meta;
    final bool panGrid =
        wheel.shift &&
        !wheel.control &&
        !wheel.meta &&
        !wheel.alt &&
        _canScrollMeasures;
    if (!resizeRows && !subdivision && !mode && !zoomGrid && !panGrid) {
      return;
    }

    wheel.consume();
    final double delta = wheel.pixels(viewportObject.size.height);

    if (subdivision || mode) {
      if (delta != 0) {
        _stepGrid(subdivision: subdivision, direction: -delta.sign.toInt());
      }
      return;
    }

    if (resizeRows) {
      if (delta == 0) return;
      setState(() {
        _rowHeightScale.factor = _rowHeightScale.next(math.exp(-delta * .0015));
      });
      return;
    }

    if (zoomGrid) {
      _zoomAtPointer(local.dx, math.exp(-delta * .0018));
      return;
    }

    final ScrollPosition position = _horizontal.position;
    _horizontal.jumpTo(
      (_horizontal.offset + delta)
          .clamp(position.minScrollExtent, position.maxScrollExtent)
          .toDouble(),
    );
  }

  _GridScrollAction? _trackpadAction() {
    if (!StudioCommands.usesCommand || !widget.wheelInputEnabled) return null;
    final keys = HardwareKeyboard.instance;
    if (keys.isControlPressed) return null;
    if (keys.isMetaPressed) {
      if (keys.isShiftPressed && !keys.isAltPressed) {
        return _GridScrollAction.subdivision;
      }
      if (keys.isAltPressed && !keys.isShiftPressed) {
        return _GridScrollAction.mode;
      }
      if (!keys.isAltPressed && !keys.isShiftPressed) {
        return _GridScrollAction.rows;
      }
    }
    if (!keys.isMetaPressed && keys.isAltPressed && keys.isShiftPressed) {
      return _GridScrollAction.mode;
    }
    return null;
  }

  bool _canStartModifiedScroll(Offset position) {
    final viewport = _canvasViewportKey.currentContext?.findRenderObject();
    return _trackpadAction() != null &&
        viewport is RenderBox &&
        (Offset.zero & viewport.size).contains(
          viewport.globalToLocal(position),
        );
  }

  void _updateModifiedScroll(Offset _, double delta) {
    final action = _trackpadAction();
    if (action == null || delta == 0) return;
    if (action == _GridScrollAction.rows) {
      setState(() {
        _rowHeightScale.factor = _rowHeightScale.next(math.exp(delta * .0015));
      });
      return;
    }
    _modifiedScrollRemainder += delta;
    if (_modifiedScrollRemainder.abs() < 45) return;
    final direction = _modifiedScrollRemainder.sign.toInt();
    _modifiedScrollRemainder = 0;
    _stepGrid(
      subdivision: action == _GridScrollAction.subdivision,
      direction: direction,
    );
  }

  void _stepGrid({required bool subdivision, required int direction}) {
    final editor = ref.read(editorControllerProvider.notifier);
    final grid = ref.read(editorControllerProvider).grid;
    if (subdivision) {
      final values = GridSubdivision.values
          .where((value) => value.mode == grid.mode)
          .toList();
      editor.setGrid(
        values[(values.indexOf(grid) + direction).clamp(0, values.length - 1)],
      );
    } else {
      final values = GridMode.values;
      editor.setGridMode(values[(grid.mode.index + direction) % values.length]);
    }
  }

  void _scrollOneInstrumentRow(double delta) {
    if (!_vertical.hasClients || delta == 0) return;
    final ScrollPosition position = _vertical.position;
    final double end = position.maxScrollExtent;
    final geometry = _geometry;
    if (geometry == null || end <= 0) return;
    final stops = [
      for (var row = 0; row < geometry.instruments.length; row++)
        if (geometry.rowBoundary(row) - geometry.gridTop < end)
          geometry.rowBoundary(row) - geometry.gridTop,
      end,
    ];
    final int lastStop = stops.length - 1;
    final int currentRow =
        _verticalScrollTargetRow ??
        (_vertical.offset >= end - .01
            ? lastStop
            : List<int>.generate(stops.length, (i) => i).reduce(
                (a, b) =>
                    (_vertical.offset - stops[a]).abs() <=
                        (_vertical.offset - stops[b]).abs()
                    ? a
                    : b,
              ));
    final int nextRow = (currentRow + delta.sign.toInt()).clamp(0, lastStop);
    if (nextRow == currentRow) return;
    _verticalScrollTargetRow = nextRow;
    unawaited(
      _vertical
          .animateTo(
            stops[nextRow],
            duration: const Duration(milliseconds: 120),
            curve: Curves.easeOutCubic,
          )
          .whenComplete(() {
            if (_verticalScrollTargetRow == nextRow) {
              _verticalScrollTargetRow = null;
            }
          }),
    );
  }

  Future<void> _openMeasureContext(String id, Offset globalPosition) async {
    final currentState = ref.read(editorControllerProvider);
    if (currentState.pattern.indexOfMeasure(id) < 0) return;
    final MeasureMenuResult? result = await showMeasureContextMenu(
      context: context,
      globalPosition: globalPosition,
      visibleInstrumentIds: currentState.visibleNoteInstrumentIds,
    );
    if (!mounted || result == null) return;
    final controller = ref.read(editorControllerProvider.notifier);
    controller.clearGridInsertionCursor();
    switch (result.action) {
      case MeasureMenuAction.addInstrument:
        final String? instrumentId = result.instrumentId;
        if (instrumentId != null) controller.toggleInstrument(instrumentId);
    }
  }

  void _pinchGrid(Offset position, double factor, bool first) {
    final viewport = _canvasViewportKey.currentContext?.findRenderObject();
    if (viewport is! RenderBox || !_horizontal.hasClients) return;
    final x = viewport.globalToLocal(position).dx;
    if (x >= 0 && x < viewport.size.width) _zoomAtPointer(x, factor);
  }

  void _zoomAtPointer(double viewportX, double factor) {
    final double contentX = viewportX + _horizontal.offset;
    final geometry = _geometry;
    if (geometry == null) return;
    final MeasureLayout? anchorMeasure = geometry.measureAtX(contentX);
    if (anchorMeasure == null) return;

    final double nextZoom = _gridZoom.next(factor);
    if ((nextZoom - _gridZoom.factor).abs() < .0001) return;

    final anchorAlreadyPending = _pendingZoomAnchor != null;
    _pendingZoomAnchor = _ZoomAnchor(
      measureId: anchorMeasure.measure.id,
      measureFraction: ((contentX - anchorMeasure.left) / anchorMeasure.width)
          .clamp(0.0, 1.0)
          .toDouble(),
      viewportX: viewportX,
    );
    setState(() => _gridZoom.factor = nextZoom);
    widget.onGridZoomChanged?.call((nextZoom * 100).round());
    if (anchorAlreadyPending) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final _ZoomAnchor? anchor = _pendingZoomAnchor;
      _pendingZoomAnchor = null;
      if (!mounted || anchor == null || !_horizontal.hasClients) return;
      final layouts = _geometry?.measures;
      if (layouts == null) return;
      final index = layouts.indexWhere(
        (bar) => bar.measure.id == anchor.measureId,
      );
      if (index < 0) return;
      final measure = layouts[index];
      final double anchoredContentX =
          measure.left + measure.width * anchor.measureFraction;
      final ScrollPosition position = _horizontal.position;
      _horizontal.jumpTo(
        (anchoredContentX - anchor.viewportX)
            .clamp(position.minScrollExtent, position.maxScrollExtent)
            .toDouble(),
      );
    });
  }

  @override
  void initState() {
    super.initState();
    _measureCount = widget.state.pattern.measureCount;
    _removeWheelListener = BrowserWheelEvent.listen(_handleDomWheel);
  }

  @override
  void didUpdateWidget(covariant EditorWorkspace oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.resetZoomSignal != oldWidget.resetZoomSignal) {
      _gridZoom.reset();
      _pendingZoomAnchor = null;
    }
    final int nextMeasureCount = widget.state.pattern.measureCount;
    if (nextMeasureCount > _measureCount) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_horizontal.hasClients) return;
        if (!_canScrollMeasures) {
          _horizontal.jumpTo(0);
          return;
        }
        _horizontal.animateTo(
          _horizontal.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
        );
      });
    }
    _measureCount = nextMeasureCount;
  }

  @override
  void dispose() {
    _horizontal.dispose();
    _vertical.dispose();
    _removeWheelListener?.call();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final StudioPalette palette = context.studio;
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool compact = constraints.maxWidth < AppBreakpoints.compact;
        final EdgeInsets margin = EdgeInsets.fromLTRB(
          compact ? AppSpacing.sm + 2 : 22,
          compact ? AppSpacing.sm : AppSpacing.md,
          compact ? AppSpacing.sm + 2 : 22,
          compact ? AppSpacing.sm : AppSpacing.lg,
        );
        final double surfaceWidth = math.max(
          0,
          constraints.maxWidth - margin.horizontal,
        );
        // Center the sequencer block on wide screens, and use the full width
        // when the viewport is compact.
        final double originalPanelWidth = math.min(
          surfaceWidth,
          math.max(960, surfaceWidth * .742),
        );
        final double leftDockWidth = widget.structureDock != null
            ? math.min(220, surfaceWidth * .16)
            : (surfaceWidth - originalPanelWidth) / 2;
        final double centeredPanelWidth = widget.structureDock != null
            ? math.max(0, surfaceWidth - leftDockWidth - 220)
            : originalPanelWidth;
        final double viewportHeight = math.max(
          0,
          constraints.maxHeight - margin.vertical,
        );
        final double railWidth = compact
            ? NotationMetrics.compactRowLabelWidth
            : NotationMetrics.rowLabelWidth;
        final double canvasViewport = math.max(
          0,
          centeredPanelWidth - railWidth,
        );

        final double geometryZoom = _geometryZoom(canvasViewport);
        final double rowHeightScale = _fittedRowHeightScale(
          viewportHeight: viewportHeight,
          rows: widget.state.visibleInstrumentIds,
          compact: compact,
        );
        final geometryKey = (
          pattern: widget.state.pattern,
          focusedMeasureId: widget.focusedMeasureId,
          grid: widget.state.grid,
          zoom: geometryZoom,
          compact: compact,
          rowHeightScale: rowHeightScale,
          viewportWidth: canvasViewport,
        );
        if (_geometryKey != geometryKey ||
            !listEquals(
              _geometryInstrumentIds,
              widget.state.visibleInstrumentIds,
            )) {
          _geometry = NotationGeometry(
            measures: _visibleMeasures,
            instruments: widget.state.visibleInstruments,
            grid: widget.state.grid,
            zoom: geometryZoom,
            timelineStartTick: _timelineStartTick,
            isCompact: compact,
            rowHeightScale: rowHeightScale,
            viewportWidth: canvasViewport,
            maxAutoGrowth: 0,
          );
          _geometryKey = geometryKey;
          _geometryInstrumentIds = widget.state.visibleInstrumentIds;
        }
        final geometry = _geometry!;
        _canScrollMeasures = geometry.contentWidth > canvasViewport + .01;
        final double canvasWidth = math.max(
          geometry.contentWidth,
          canvasViewport,
        );
        final double contentHeight = math.max(
          viewportHeight,
          geometry.contentHeight,
        );
        _canScrollInstruments = geometry.contentHeight > viewportHeight + .01;

        final workspace = Padding(
          padding: margin,
          child: Container(
            foregroundDecoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: palette.gridPrimary.withValues(alpha: .9),
              ),
            ),
            decoration: BoxDecoration(
              color: palette.canvas,
              borderRadius: BorderRadius.circular(12),
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: Colors.black.withValues(alpha: .38),
                  blurRadius: 16,
                  spreadRadius: -3,
                  offset: const Offset(0, 4),
                ),
                BoxShadow(
                  color: palette.textPrimary.withValues(alpha: .025),
                  blurRadius: 7,
                  spreadRadius: -3,
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                key: _workspaceViewportKey,
                height: viewportHeight,
                child: Stack(
                  children: <Widget>[
                    Scrollbar(
                      controller: _vertical,
                      child: SingleChildScrollView(
                        controller: _vertical,
                        physics: const ClampingScrollPhysics(),
                        child: SizedBox(
                          width: surfaceWidth,
                          height: contentHeight,
                          child: Stack(
                            children: <Widget>[
                              Positioned(
                                left: leftDockWidth,
                                top: 0,
                                bottom: 0,
                                width: centeredPanelWidth,
                                child: Container(
                                  width: centeredPanelWidth,
                                  height: contentHeight,
                                  foregroundDecoration: BoxDecoration(
                                    border: Border.symmetric(
                                      vertical: BorderSide(
                                        color: palette.borderStrong.withValues(
                                          alpha: .55,
                                        ),
                                      ),
                                    ),
                                  ),
                                  decoration: BoxDecoration(
                                    color: palette.canvas,
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(
                                          alpha: .46,
                                        ),
                                        blurRadius: 13,
                                        spreadRadius: 1,
                                        offset: const Offset(0, 1),
                                      ),
                                    ],
                                  ),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: <Widget>[
                                      InstrumentRail(
                                        geometry: geometry,
                                        palette: palette,
                                        height: contentHeight,
                                        highlightedInstrumentId:
                                            _hoveredPreviewInstrumentId,
                                      ),
                                      Expanded(
                                        child: ClipRect(
                                          key: _canvasViewportKey,
                                          child: Scrollbar(
                                            controller: _horizontal,
                                            interactive: _canScrollMeasures,
                                            thumbVisibility: _canScrollMeasures,
                                            child: SingleChildScrollView(
                                              controller: _horizontal,
                                              scrollDirection: Axis.horizontal,
                                              physics: _canScrollMeasures
                                                  ? const ClampingScrollPhysics()
                                                  : const NeverScrollableScrollPhysics(),
                                              child: SizedBox(
                                                width: canvasWidth,
                                                height: contentHeight,
                                                child: Stack(
                                                  children: [
                                                    Positioned.fill(
                                                      child: GestureDetector(
                                                        behavior:
                                                            HitTestBehavior
                                                                .opaque,
                                                        onTap: () {
                                                          final controller = ref
                                                              .read(
                                                                editorControllerProvider
                                                                    .notifier,
                                                              );
                                                          controller
                                                              .clearSelection();
                                                          controller
                                                              .clearGridInsertionCursor();
                                                        },
                                                        child:
                                                            const SizedBox.expand(),
                                                      ),
                                                    ),
                                                    Positioned(
                                                      left: 0,
                                                      top: 0,
                                                      child: LearningTarget(
                                                        id: 'grid',
                                                        reveal: (target) {
                                                          final parts = target
                                                              .split(':');
                                                          final row =
                                                              parts.length == 3
                                                              ? geometry
                                                                    .rowIndexById[parts[1]]
                                                              : null;
                                                          if (row != null) {
                                                            _revealKeyboardCell(
                                                              geometry.cellRectFor(
                                                                measureIndex: 0,
                                                                rowIndex: row,
                                                                tick:
                                                                    int.tryParse(
                                                                      parts[2],
                                                                    ) ??
                                                                    0,
                                                              ),
                                                            );
                                                          }
                                                          final viewportContext =
                                                              _workspaceViewportKey
                                                                  .currentContext;
                                                          if (viewportContext !=
                                                              null) {
                                                            Scrollable.ensureVisible(
                                                              viewportContext,
                                                              duration:
                                                                  const Duration(
                                                                    milliseconds:
                                                                        220,
                                                                  ),
                                                              alignment: 1,
                                                            );
                                                          }
                                                        },
                                                        region: (target, size) {
                                                          if (target ==
                                                              'ruler') {
                                                            return Rect.fromLTWH(
                                                              0,
                                                              0,
                                                              size.width,
                                                              NotationMetrics
                                                                      .measureHeaderHeight +
                                                                  NotationMetrics
                                                                      .beatLabelHeight,
                                                            );
                                                          }
                                                          final parts = target
                                                              .split(':');
                                                          if (parts.length ==
                                                              3) {
                                                            final row = geometry
                                                                .rowIndexById[parts[1]];
                                                            if (row != null) {
                                                              return geometry
                                                                  .cellRectFor(
                                                                    measureIndex:
                                                                        0,
                                                                    rowIndex:
                                                                        row,
                                                                    tick:
                                                                        int.tryParse(
                                                                          parts[2],
                                                                        ) ??
                                                                        0,
                                                                  );
                                                            }
                                                          }
                                                          return Offset.zero &
                                                              size;
                                                        },
                                                        child: NotationCanvas(
                                                          geometry: geometry,
                                                          pattern: widget
                                                              .state
                                                              .pattern,
                                                          selectedMeasureId: widget
                                                              .state
                                                              .selectedMeasureId,
                                                          stickingMode: widget
                                                              .stickingMode,
                                                          selection: widget
                                                              .state
                                                              .selection,
                                                          selectedNotes: widget
                                                              .state
                                                              .selectedNotes,
                                                          selectionOrigin: widget
                                                              .state
                                                              .selectionOrigin,
                                                          selectionRange: widget
                                                              .state
                                                              .selectionRange,
                                                          loopRange: widget
                                                              .state
                                                              .loopRange,
                                                          insertionCursorTick:
                                                              widget
                                                                      .state
                                                                      .insertionCursorSurface ==
                                                                  CursorSurface
                                                                      .grid
                                                              ? widget
                                                                    .state
                                                                    .insertionCursorTick
                                                              : null,
                                                          onMeasureTap: widget
                                                              .onMeasureTap,
                                                          onCellTap:
                                                              widget.onCellTap,
                                                          onKeyboardCellChanged:
                                                              _revealKeyboardCell,
                                                          onRulerContext: widget
                                                              .onRulerContext,
                                                          onCellContext: widget
                                                              .onCellContext,
                                                          onMeasureContext:
                                                              _openMeasureContext,
                                                          onHoverInstrumentChanged:
                                                              (instrumentId) {
                                                                if (_hoveredPreviewInstrumentId ==
                                                                    instrumentId) {
                                                                  return;
                                                                }
                                                                setState(() {
                                                                  _hoveredPreviewInstrumentId =
                                                                      instrumentId;
                                                                });
                                                              },
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: leftDockWidth,
                      top: 0,
                      width: centeredPanelWidth,
                      height: geometry.gridTop,
                      child: Container(
                        decoration: BoxDecoration(color: palette.canvas),
                        foregroundDecoration: BoxDecoration(
                          border: Border(
                            bottom: BorderSide(
                              color: palette.borderStrong.withValues(
                                alpha: .72,
                              ),
                              width: 1,
                            ),
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            InstrumentRail(
                              geometry: geometry,
                              palette: palette,
                              height: geometry.gridTop,
                              headerOnly: true,
                            ),
                            Expanded(
                              child: ClipRect(
                                child: AnimatedBuilder(
                                  animation: _horizontal,
                                  builder: (context, child) {
                                    final double offset = _horizontal.hasClients
                                        ? _horizontal.offset
                                        : 0;
                                    return Transform.translate(
                                      offset: Offset(-offset, 0),
                                      child: child,
                                    );
                                  },
                                  child: GestureDetector(
                                    supportedDevices: const {
                                      PointerDeviceKind.trackpad,
                                    },
                                    onHorizontalDragStart: _canScrollMeasures
                                        ? (details) {
                                            if (_horizontal.hasClients) {
                                              _rulerScroll = _horizontal
                                                  .position
                                                  .drag(
                                                    details,
                                                    () => _rulerScroll = null,
                                                  );
                                            }
                                          }
                                        : null,
                                    onHorizontalDragUpdate: (details) =>
                                        _rulerScroll?.update(details),
                                    onHorizontalDragEnd: (details) =>
                                        _rulerScroll?.end(details),
                                    onHorizontalDragCancel: () =>
                                        _rulerScroll?.cancel(),
                                    child: SizedBox(
                                      width: geometry.contentWidth,
                                      height: geometry.gridTop,
                                      child: NotationCanvas(
                                        geometry: geometry,
                                        pattern: widget.state.pattern,
                                        selectedMeasureId:
                                            widget.state.selectedMeasureId,
                                        stickingMode: widget.stickingMode,
                                        selection: widget.state.selection,
                                        selectedNotes:
                                            widget.state.selectedNotes,
                                        selectionOrigin:
                                            widget.state.selectionOrigin,
                                        selectionRange:
                                            widget.state.selectionRange,
                                        loopRange: widget.state.loopRange,
                                        insertionCursorTick:
                                            widget
                                                    .state
                                                    .insertionCursorSurface ==
                                                CursorSurface.grid
                                            ? widget.state.insertionCursorTick
                                            : null,
                                        onMeasureTap: widget.onMeasureTap,
                                        onCellTap: widget.onCellTap,
                                        onCellContext: widget.onCellContext,
                                        onMeasureContext: _openMeasureContext,
                                        onRulerContext: widget.onRulerContext,
                                        rulerOnly: true,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Positioned(
                      left: leftDockWidth,
                      top: geometry.gridTop,
                      width: centeredPanelWidth,
                      height: 9,
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: <Color>[
                                Colors.black.withValues(alpha: .22),
                                Colors.black.withValues(alpha: 0),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (widget.toolsDock != null &&
                        surfaceWidth - centeredPanelWidth >= 60)
                      Positioned(
                        left: 0,
                        top: 0,
                        bottom: 0,
                        width: leftDockWidth,
                        child: SizedBox.expand(
                          key: _toolsDockViewportKey,
                          child: Center(child: widget.toolsDock!),
                        ),
                      ),
                    if (widget.structureDock != null)
                      Positioned(
                        right: 0,
                        top: 0,
                        bottom: 0,
                        width: 220,
                        child: SizedBox.expand(
                          key: _structureDockViewportKey,
                          child: widget.structureDock!,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
        return TrackpadPinch(
          enabled: widget.wheelInputEnabled,
          onZoom: _pinchGrid,
          child: ModifiedTrackpadScroll(
            canStart: _canStartModifiedScroll,
            onStart: () => _modifiedScrollRemainder = 0,
            onUpdate: _updateModifiedScroll,
            child: workspace,
          ),
        );
      },
    );
  }
}

enum _GridScrollAction { rows, subdivision, mode }

class _ZoomAnchor {
  const _ZoomAnchor({
    required this.measureId,
    required this.measureFraction,
    required this.viewportX,
  });

  final String measureId;
  final double measureFraction;
  final double viewportX;
}
