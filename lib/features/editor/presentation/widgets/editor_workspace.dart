import 'dart:async';
import 'dart:math' as math;
import 'dart:js_interop';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:web/web.dart' as web;

import '../../../../core/widgets/app_dialog.dart';
import '../../../../core/widgets/app_button.dart';
import '../controllers/editor_controller.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../controllers/editor_state.dart';
import '../layout/notation_geometry.dart';
import 'instrument_rail.dart';
import 'measure_context_menu.dart';
import 'notation_canvas.dart';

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
  final GlobalKey _workspaceViewportKey = GlobalKey();
  JSFunction? _wheelListener;
  late int _measureCount;
  bool _canScrollMeasures = false;
  bool _canScrollInstruments = false;
  double _instrumentRowHeight = NotationMetrics.rowHeight;
  int? _verticalScrollTargetRow;
  String? _hoveredPreviewInstrumentId;
  double _gridZoom = 1;
  double _rowHeightScale = 1;
  _ZoomAnchor? _pendingZoomAnchor;

  double _geometryZoom(double viewportWidth) {
    final int visiblePairTicks = widget.state.pattern.measures
        .take(2)
        .fold<int>(0, (total, measure) => total + measure.lengthTicks);
    if (visiblePairTicks <= 0 || viewportWidth <= 0) {
      return widget.state.zoom * _gridZoom;
    }
    final double fitZoom =
        viewportWidth *
        960 /
        (NotationMetrics.quarterWidthAtFullZoom * visiblePairTicks);
    return math.max(widget.state.zoom, fitZoom) * _gridZoom;
  }

  double _fittedRowHeightScale({
    required double viewportHeight,
    required int rowCount,
    required bool compact,
  }) {
    if (rowCount == 0) return _rowHeightScale;
    final double baseRowHeight = compact
        ? NotationMetrics.compactRowHeight
        : NotationMetrics.rowHeight;
    final double availableRowsHeight = math.max(
      0,
      viewportHeight -
          NotationMetrics.measureHeaderHeight -
          NotationMetrics.beatLabelHeight,
    );
    final double fitScale = math.max(
      1,
      availableRowsHeight / (rowCount * baseRowHeight),
    );
    return _rowHeightScale * fitScale;
  }

  void _handleDomWheel(web.Event event) {
    if (!event.isA<web.WheelEvent>()) return;
    final web.WheelEvent wheel = event as web.WheelEvent;
    if (_canScrollInstruments &&
        !wheel.ctrlKey &&
        !wheel.altKey &&
        !wheel.shiftKey &&
        _vertical.hasClients) {
      final RenderObject? workspaceObject = _workspaceViewportKey.currentContext
          ?.findRenderObject();
      if (workspaceObject is RenderBox) {
        final Offset workspaceLocal = workspaceObject.globalToLocal(
          Offset(wheel.clientX.toDouble(), wheel.clientY.toDouble()),
        );
        if ((Offset.zero & workspaceObject.size).contains(workspaceLocal)) {
          double verticalDelta = wheel.deltaY != 0
              ? wheel.deltaY
              : wheel.deltaX;
          if (wheel.deltaMode == web.WheelEvent.DOM_DELTA_LINE) {
            verticalDelta *= 16;
          } else if (wheel.deltaMode == web.WheelEvent.DOM_DELTA_PAGE) {
            verticalDelta *= workspaceObject.size.height;
          }
          if (verticalDelta != 0) {
            wheel.preventDefault();
            wheel.stopImmediatePropagation();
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

    final Offset local = viewportObject.globalToLocal(
      Offset(wheel.clientX.toDouble(), wheel.clientY.toDouble()),
    );
    if (!(Offset.zero & viewportObject.size).contains(local)) return;
    final bool resizeRows = wheel.ctrlKey && !wheel.shiftKey && !wheel.altKey;
    final bool zoomGrid = wheel.altKey && !wheel.shiftKey && !wheel.ctrlKey;
    final bool panGrid =
        wheel.shiftKey && !wheel.ctrlKey && !wheel.altKey && _canScrollMeasures;
    if (!resizeRows && !zoomGrid && !panGrid) {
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

  void _scrollOneInstrumentRow(double delta) {
    if (!_vertical.hasClients || delta == 0) return;
    final ScrollPosition position = _vertical.position;
    final int currentRow =
        _verticalScrollTargetRow ??
        (_vertical.offset / _instrumentRowHeight).round();
    final int maxRows = (position.maxScrollExtent / _instrumentRowHeight)
        .round();
    final int nextRow = (currentRow + delta.sign.toInt()).clamp(0, maxRows);
    if (nextRow == currentRow) return;
    _verticalScrollTargetRow = nextRow;
    unawaited(
      _vertical
          .animateTo(
            nextRow * _instrumentRowHeight,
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
    final int measureIndex = currentState.pattern.indexOfMeasure(id);
    if (measureIndex < 0) return;
    final MeasureMenuResult? result = await showMeasureContextMenu(
      context: context,
      globalPosition: globalPosition,
      canDelete: currentState.pattern.measureCount > 1,
      visibleInstrumentIds: currentState.visibleInstrumentIds.toSet(),
      currentSection: currentState.pattern.measures[measureIndex].sectionName,
      hasTeacherNote:
          currentState.pattern.measures[measureIndex].teacherNote != null,
    );
    if (!mounted || result == null) return;
    final controller = ref.read(editorControllerProvider.notifier);
    controller.clearGridInsertionCursor();
    switch (result.action) {
      case MeasureMenuAction.add:
        controller.addMeasureAfter(id);
      case MeasureMenuAction.duplicateMeasure:
        controller.duplicateMeasure(id);
      case MeasureMenuAction.delete:
        await _deleteMeasure(id);
      case MeasureMenuAction.addInstrument:
        final String? instrumentId = result.instrumentId;
        if (instrumentId != null) controller.toggleInstrument(instrumentId);
      case MeasureMenuAction.setSection:
        controller.setMeasureSection(
          id,
          result.clearSection ? null : result.sectionName,
        );
      case MeasureMenuAction.duplicateSection:
        controller.duplicateSection(id);
      case MeasureMenuAction.editTeacherNote:
        final String? note = await _editTeacherNote(
          currentState.pattern.measures[measureIndex].teacherNote,
        );
        if (note != null && mounted) {
          ref
              .read(editorControllerProvider.notifier)
              .setMeasureTeacherNote(id, note);
        }
    }
  }

  Future<String?> _editTeacherNote(String? initialNote) async {
    final TextEditingController input = TextEditingController(
      text: initialNote ?? '',
    );
    final String? result = await showDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) => AppDialog(
        eyebrow: 'Measure note',
        title: initialNote == null ? 'Add teacher note' : 'Edit teacher note',
        description: 'Keep a reminder or teaching comment with this measure.',
        maxWidth: 480,
        content: TextField(
          controller: input,
          autofocus: true,
          minLines: 3,
          maxLines: 6,
          maxLength: 1000,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            hintText: 'Write a note for this measure…',
            alignLabelWithHint: true,
          ),
        ),
        actions: <Widget>[
          if (initialNote != null)
            AppButton(
              label: 'Clear',
              variant: AppButtonVariant.ghost,
              onPressed: () => Navigator.of(dialogContext).pop(''),
            ),
          AppButton(
            label: 'Cancel',
            variant: AppButtonVariant.ghost,
            onPressed: () => Navigator.of(dialogContext).pop(),
          ),
          AppButton(
            label: 'Save note',
            variant: AppButtonVariant.primary,
            onPressed: () => Navigator.of(dialogContext).pop(input.text),
          ),
        ],
      ),
    );
    input.dispose();
    return result;
  }

  Future<void> _deleteMeasure(String id) async {
    final pattern = ref.read(editorControllerProvider).pattern;
    final int index = pattern.indexOfMeasure(id);
    if (index < 0 || pattern.measureCount <= 1) return;
    final bool hasVisibleNotes = pattern.measures[index].notes.any(
      (note) => widget.state.visibleInstrumentIds.contains(note.instrumentId),
    );
    if (!hasVisibleNotes) {
      ref.read(editorControllerProvider.notifier).deleteMeasure(id);
      return;
    }
    final bool confirmed = await showAppConfirmation(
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
      zoom: _geometryZoom(math.max(0, viewportObject.size.width)),
      isCompact: MediaQuery.sizeOf(context).width < AppBreakpoints.compact,
      rowHeightScale: _rowHeightScale,
      viewportWidth: math.max(0, viewportObject.size.width),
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
        zoom: _geometryZoom(math.max(0, viewportObject.size.width)),
        isCompact: MediaQuery.sizeOf(context).width < AppBreakpoints.compact,
        rowHeightScale: _rowHeightScale,
        viewportWidth: math.max(0, viewportObject.size.width),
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
          constraints.maxHeight - margin.vertical,
        );
        final double railWidth = compact
            ? NotationMetrics.compactRowLabelWidth
            : NotationMetrics.rowLabelWidth;
        final double canvasViewport = math.max(0, surfaceWidth - railWidth);

        final double geometryZoom = _geometryZoom(canvasViewport);
        final double rowHeightScale = _fittedRowHeightScale(
          viewportHeight: viewportHeight,
          rowCount: widget.state.visibleInstrumentIds.length,
          compact: compact,
        );
        final NotationGeometry geometry = NotationGeometry(
          measures: widget.state.pattern.measures,
          instruments: widget.state.visibleInstruments,
          grid: widget.state.grid,
          zoom: geometryZoom,
          isCompact: compact,
          rowHeightScale: rowHeightScale,
          viewportWidth: canvasViewport,
          maxAutoGrowth: 0,
        );
        _canScrollMeasures = geometry.contentWidth > canvasViewport;
        final double canvasWidth = math.max(
          geometry.contentWidth,
          canvasViewport,
        );
        final double contentHeight = math.max(
          viewportHeight,
          geometry.contentHeight,
        );
        _canScrollInstruments = geometry.contentHeight > viewportHeight;
        _instrumentRowHeight = geometry.rowHeight;
        final double maxScrollHeight = _canScrollInstruments
            ? ((contentHeight - viewportHeight) / geometry.rowHeight).ceil() *
                  geometry.rowHeight
            : 0;
        final double scrollContentHeight = viewportHeight + maxScrollHeight;

        return Padding(
          padding: margin,
          child: Container(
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
              child: SizedBox(
                key: _workspaceViewportKey,
                height: viewportHeight,
                child: Scrollbar(
                  controller: _vertical,
                  child: SingleChildScrollView(
                    controller: _vertical,
                    child: SizedBox(
                      width: surfaceWidth,
                      height: scrollContentHeight,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          InstrumentRail(
                            geometry: geometry,
                            palette: palette,
                            height: contentHeight,
                            highlightedInstrumentId:
                                _hoveredPreviewInstrumentId,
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
                                    height: scrollContentHeight,
                                    child: Stack(
                                      children: [
                                        Positioned.fill(
                                          child: GestureDetector(
                                            behavior: HitTestBehavior.opaque,
                                            onTap: () {
                                              final controller = ref.read(
                                                editorControllerProvider
                                                    .notifier,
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
                                                ? widget
                                                      .state
                                                      .insertionCursorTick
                                                : null,
                                            onMeasureTap: widget.onMeasureTap,
                                            onCellTap: widget.onCellTap,
                                            onCellContext: widget.onCellContext,
                                            onMeasureContext:
                                                _openMeasureContext,
                                            onHoverInstrumentChanged: (instrumentId) {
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
