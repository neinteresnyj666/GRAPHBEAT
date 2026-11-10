import 'dart:math' as math;
import 'dart:js_interop';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:web/web.dart' as web;

import '../../../../core/widgets/app_dialog.dart';
import '../../domain/entities/grid_subdivision.dart';
import '../controllers/editor_controller.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../controllers/editor_state.dart';
import '../layout/notation_geometry.dart';
import 'instrument_rail.dart';
import 'notation_canvas.dart';
import 'grid_drag_handle.dart';

/// The scrollable score surface.
///
/// Voice labels stay pinned while the notation scrolls horizontally, and the
/// entire writing surface scrolls vertically together so row labels can never
/// drift away from their staff rows.
class EditorWorkspace extends ConsumerStatefulWidget {
  const EditorWorkspace({
    super.key,
    required this.state,
    required this.onMeasureTap,
    required this.onCellTap,
    required this.onCellContext,
  });

  final EditorState state;
  final ValueChanged<String> onMeasureTap;
  final ValueChanged<NotationCell> onCellTap;
  final void Function(NotationCell cell, Offset globalPosition) onCellContext;

  @override
  ConsumerState<EditorWorkspace> createState() => _EditorWorkspaceState();
}

class _EditorWorkspaceState extends ConsumerState<EditorWorkspace> {
  final ScrollController _horizontal = ScrollController();
  final ScrollController _vertical = ScrollController();
  final GlobalKey _canvasViewportKey = GlobalKey();
  JSFunction? _wheelListener;
  late int _measureCount;
  bool _canScrollMeasures = false;
  double _gridZoom = 1;
  double _rowHeightScale = 1;
  _ZoomAnchor? _pendingZoomAnchor;

  void _handleDomWheel(web.Event event) {
    if (!event.isA<web.WheelEvent>() || !_horizontal.hasClients) return;
    final web.WheelEvent wheel = event as web.WheelEvent;
    final RenderObject? viewportObject = _canvasViewportKey.currentContext
        ?.findRenderObject();
    if (viewportObject is! RenderBox) return;

    final Offset local = viewportObject.globalToLocal(
      Offset(wheel.clientX.toDouble(), wheel.clientY.toDouble()),
    );
    if (!(Offset.zero & viewportObject.size).contains(local)) return;
    final bool resizeRows = wheel.ctrlKey && !wheel.shiftKey && !wheel.altKey;
    final bool adjustGrid = wheel.ctrlKey && wheel.shiftKey && !wheel.altKey;
    final bool adjustMode = wheel.altKey && wheel.shiftKey && !wheel.ctrlKey;
    final bool zoomGrid = wheel.altKey && !wheel.shiftKey && !wheel.ctrlKey;
    final bool panGrid =
        wheel.shiftKey && !wheel.ctrlKey && !wheel.altKey && _canScrollMeasures;
    if (!resizeRows && !adjustGrid && !adjustMode && !zoomGrid && !panGrid) {
      return;
    }

    wheel.preventDefault();
    wheel.stopImmediatePropagation();
    double delta = wheel.deltaY != 0 ? wheel.deltaY : wheel.deltaX;
    if (wheel.deltaMode == web.WheelEvent.DOM_DELTA_LINE) {
      delta *= 16;
    } else if (wheel.deltaMode == web.WheelEvent.DOM_DELTA_PAGE) {
      delta *= viewportObject.size.height;
    }

    if (resizeRows) {
      if (delta == 0) return;
      setState(() {
        _rowHeightScale = (_rowHeightScale * math.exp(-delta * .0015))
            .clamp(.55, 2.1)
            .toDouble();
      });
      return;
    }

    if (adjustGrid) {
      if (delta == 0) return;
      const List<GridSubdivision> subdivisions = <GridSubdivision>[
        GridSubdivision.quarter,
        GridSubdivision.eighth,
        GridSubdivision.sixteenth,
        GridSubdivision.thirtySecond,
      ];
      final int currentIndex = subdivisions.indexOf(
        widget.state.grid.straightEquivalent,
      );
      final int nextIndex = (currentIndex + delta.sign.toInt()).clamp(
        0,
        subdivisions.length - 1,
      );
      final GridSubdivision subdivision = subdivisions[nextIndex];
      ref
          .read(editorControllerProvider.notifier)
          .setGrid(
            widget.state.grid.isTriplet
                ? subdivision.tripletEquivalent
                : subdivision,
          );
      return;
    }

    if (adjustMode) {
      if (delta == 0) return;
      ref
          .read(editorControllerProvider.notifier)
          .setGridMode(delta > 0 ? GridMode.triplet : GridMode.straight);
      return;
    }

    if (zoomGrid) {
      _zoomAtPointer(local.dx, delta, viewportObject);
      return;
    }

    final ScrollPosition position = _horizontal.position;
    _horizontal.jumpTo(
      (_horizontal.offset + delta)
          .clamp(position.minScrollExtent, position.maxScrollExtent)
          .toDouble(),
    );
  }

  void _zoomAtPointer(
    double viewportX,
    double delta,
    RenderBox viewportObject,
  ) {
    final double contentX = viewportX + _horizontal.offset;
    final NotationGeometry geometry = NotationGeometry(
      measures: widget.state.pattern.measures,
      instruments: widget.state.visibleInstruments,
      grid: widget.state.grid,
      zoom: widget.state.zoom * _gridZoom,
      isCompact: MediaQuery.sizeOf(context).width < AppBreakpoints.compact,
      rowHeightScale: _rowHeightScale,
      viewportWidth: math.max(0, viewportObject.size.width - 96),
      maxAutoGrowth: .62,
    );
    final MeasureLayout? anchorMeasure = geometry.measureAtX(contentX);
    if (anchorMeasure == null) return;

    if (delta == 0) return;
    final double nextZoom = (_gridZoom * math.exp(-delta * .0018))
        .clamp(.5, 4.0)
        .toDouble();
    if ((nextZoom - _gridZoom).abs() < .0001) return;

    _pendingZoomAnchor = _ZoomAnchor(
      measureId: anchorMeasure.measure.id,
      measureFraction: ((contentX - anchorMeasure.left) / anchorMeasure.width)
          .clamp(0.0, 1.0)
          .toDouble(),
      viewportX: viewportX,
    );
    setState(() => _gridZoom = nextZoom);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final _ZoomAnchor? anchor = _pendingZoomAnchor;
      if (!mounted || anchor == null || !_horizontal.hasClients) return;
      final NotationGeometry updatedGeometry = NotationGeometry(
        measures: widget.state.pattern.measures,
        instruments: widget.state.visibleInstruments,
        grid: widget.state.grid,
        zoom: widget.state.zoom * _gridZoom,
        isCompact: MediaQuery.sizeOf(context).width < AppBreakpoints.compact,
        rowHeightScale: _rowHeightScale,
        viewportWidth: math.max(0, viewportObject.size.width - 96),
        maxAutoGrowth: .62,
      );
      final int index = widget.state.pattern.indexOfMeasure(anchor.measureId);
      if (index < 0 || index >= updatedGeometry.measures.length) return;
      final MeasureLayout measure = updatedGeometry.measures[index];
      final double anchoredContentX =
          measure.left + measure.width * anchor.measureFraction;
      final ScrollPosition position = _horizontal.position;
      _horizontal.jumpTo(
        (anchoredContentX - anchor.viewportX)
            .clamp(position.minScrollExtent, position.maxScrollExtent)
            .toDouble(),
      );
      _pendingZoomAnchor = null;
    });
  }

  Future<void> _deleteMeasure(String id) async {
    final pattern = ref.read(editorControllerProvider).pattern;
    final index = pattern.indexOfMeasure(id);
    if (index < 0 || pattern.measureCount <= 1) return;
    final visibleInstrumentIds = widget.state.visibleInstrumentIds;
    final hasVisibleNotes = pattern.measures[index].notes.any(
      (note) => visibleInstrumentIds.contains(note.instrumentId),
    );
    if (!hasVisibleNotes) {
      ref.read(editorControllerProvider.notifier).deleteMeasure(id);
      return;
    }
    final confirmed = await showAppConfirmation(
      context: context,
      title: 'Delete measure ${index + 1}?',
      description:
          'Delete this measure and all its notes? You can undo this action.',
      confirmLabel: 'Delete measure',
      destructive: true,
    );
    if (!mounted || !confirmed) return;
    ref.read(editorControllerProvider.notifier).deleteMeasure(id);
  }

  void _handleMeasureHeaderTap(String measureId) {
    ref.read(editorControllerProvider.notifier).clearGridInsertionCursor();
    widget.onMeasureTap(measureId);
  }

  @override
  void initState() {
    super.initState();
    _measureCount = widget.state.pattern.measureCount;
    if (kIsWeb) {
      _wheelListener = ((web.Event event) => _handleDomWheel(event)).toJS;
      // Capture at window level before Flutter's nested horizontal ScrollView
      // can translate a modified wheel gesture into its own pan.
      web.window.addEventListener(
        'wheel',
        _wheelListener,
        web.AddEventListenerOptions(capture: true, passive: false),
      );
    }
  }

  @override
  void didUpdateWidget(covariant EditorWorkspace oldWidget) {
    super.didUpdateWidget(oldWidget);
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
    final JSFunction? wheelListener = _wheelListener;
    if (wheelListener != null) {
      web.window.removeEventListener(
        'wheel',
        wheelListener,
        web.EventListenerOptions(capture: true),
      );
    }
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
        final double viewportHeight = math.max(
          0,
          constraints.maxHeight - margin.vertical - 9,
        );
        final double railWidth = compact
            ? NotationMetrics.compactRowLabelWidth
            : NotationMetrics.rowLabelWidth;
        final double canvasViewport = math.max(0, surfaceWidth - railWidth);

        final NotationGeometry geometry = NotationGeometry(
          measures: widget.state.pattern.measures,
          instruments: widget.state.visibleInstruments,
          grid: widget.state.grid,
          zoom: widget.state.zoom * _gridZoom,
          isCompact: compact,
          rowHeightScale: _rowHeightScale,
          viewportWidth: math.max(0, canvasViewport - 96),
          maxAutoGrowth: .62,
        );
        _canScrollMeasures = geometry.contentWidth > canvasViewport;
        final double canvasWidth = _canScrollMeasures
            ? geometry.contentWidth + 96
            : canvasViewport;
        final double rowHeight = math.max(
          viewportHeight,
          geometry.contentHeight + 56,
        );

        return Padding(
          padding: margin,
          child: Container(
            padding: const EdgeInsets.only(top: 9),
            foregroundDecoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: palette.borderStrong.withValues(alpha: .7),
              ),
            ),
            decoration: BoxDecoration(
              color: palette.canvas,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: palette.borderStrong.withValues(alpha: 0.7),
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(15),
              child: Scrollbar(
                controller: _vertical,
                child: SingleChildScrollView(
                  controller: _vertical,
                  child: SizedBox(
                    width: surfaceWidth,
                    height: rowHeight,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        InstrumentRail(
                          geometry: geometry,
                          palette: palette,
                          height: rowHeight,
                        ),
                        Expanded(
                          child: ClipRRect(
                            key: _canvasViewportKey,
                            borderRadius: BorderRadius.circular(8),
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
                                  height: rowHeight,
                                  child: Stack(
                                    children: [
                                      Positioned.fill(
                                        child: GestureDetector(
                                          behavior: HitTestBehavior.opaque,
                                          onTap: () {
                                            final controller = ref.read(
                                              editorControllerProvider.notifier,
                                            );
                                            controller.clearSelection();
                                            controller
                                                .clearGridInsertionCursor();
                                          },
                                          child: const SizedBox.expand(),
                                        ),
                                      ),
                                      Positioned(
                                        left: 0,
                                        top: 0,
                                        child: NotationCanvas(
                                          geometry: geometry,
                                          pattern: widget.state.pattern,
                                          selectedMeasureId:
                                              widget.state.selectedMeasureId,
                                          selection: widget.state.selection,
                                          selectedNotes:
                                              widget.state.selectedNotes,
                                          selectionOrigin:
                                              widget.state.selectionOrigin,
                                          selectionRange:
                                              widget.state.selectionRange,
                                          loopRange: widget.state.loopRange,
                                          insertionCursorTick:
                                              widget.state.loopRange == null
                                              ? widget.state.insertionCursorTick
                                              : null,
                                          onMeasureTap: widget.onMeasureTap,
                                          onCellTap: widget.onCellTap,
                                          onCellContext: widget.onCellContext,
                                        ),
                                      ),
                                      for (final measure in geometry.measures)
                                        Positioned(
                                          left: measure.left,
                                          top: 0,
                                          width: measure.width,
                                          height: geometry.measureHeaderHeight,
                                          child: GridDragHandle(
                                            group: 'measure',
                                            id: measure.measure.id,
                                            label:
                                                'Measure ${measure.index + 1}',
                                            onMove: ref
                                                .read(
                                                  editorControllerProvider
                                                      .notifier,
                                                )
                                                .moveMeasure,
                                            child: GestureDetector(
                                              behavior: HitTestBehavior.opaque,
                                              onTap: () =>
                                                  _handleMeasureHeaderTap(
                                                    measure.measure.id,
                                                  ),
                                              child: const SizedBox.expand(),
                                            ),
                                          ),
                                        ),
                                      for (final measure in geometry.measures)
                                        Positioned(
                                          left: measure.right - 40,
                                          top: 0,
                                          width: 40,
                                          height: geometry.measureHeaderHeight,
                                          child: IconButton(
                                            key: ValueKey(
                                              'delete-measure-${measure.measure.id}',
                                            ),
                                            tooltip:
                                                widget
                                                        .state
                                                        .pattern
                                                        .measureCount >
                                                    1
                                                ? 'Delete measure ${measure.index + 1}'
                                                : 'Keep at least one measure',
                                            onPressed:
                                                widget
                                                        .state
                                                        .pattern
                                                        .measureCount >
                                                    1
                                                ? () {
                                                    ref
                                                        .read(
                                                          editorControllerProvider
                                                              .notifier,
                                                        )
                                                        .clearGridInsertionCursor();
                                                    _deleteMeasure(
                                                      measure.measure.id,
                                                    );
                                                  }
                                                : null,
                                            icon: const Icon(
                                              Icons.close_rounded,
                                              size: 19,
                                            ),
                                          ),
                                        ),
                                      AnimatedBuilder(
                                        animation: _vertical,
                                        builder: (context, _) => Positioned(
                                          left: math.min(
                                            geometry.contentWidth + 12,
                                            math.max(0, canvasWidth - 72),
                                          ),
                                          top:
                                              (_vertical.hasClients
                                                  ? _vertical.offset
                                                  : 0) +
                                              (viewportHeight - 72) / 2,
                                          width: 72,
                                          height: 72,
                                          child: Center(
                                            child: IconButton(
                                              key: const Key('add-measure'),
                                              tooltip: 'Add measure',
                                              onPressed: ref
                                                  .read(
                                                    editorControllerProvider
                                                        .notifier,
                                                  )
                                                  .addMeasure,
                                              style: IconButton.styleFrom(
                                                minimumSize: const Size(64, 64),
                                              ),
                                              icon: const Icon(
                                                Icons.add_rounded,
                                                size: 48,
                                              ),
                                            ),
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
              ),
            ),
          ),
        );
      },
    );
  }
}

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
