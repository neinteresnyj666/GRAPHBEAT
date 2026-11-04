import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';

import '../../../../core/widgets/app_dialog.dart';
import '../controllers/editor_controller.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_typography.dart';
import '../controllers/editor_state.dart';
import '../../domain/entities/time_signature.dart';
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
    required this.onTimeSignatureChanged,
    required this.onCellTap,
    required this.onCellContext,
  });

  final EditorState state;
  final ValueChanged<String> onMeasureTap;
  final void Function(String measureId, TimeSignature signature)
  onTimeSignatureChanged;
  final ValueChanged<NotationCell> onCellTap;
  final void Function(NotationCell cell, Offset globalPosition) onCellContext;

  @override
  ConsumerState<EditorWorkspace> createState() => _EditorWorkspaceState();
}

class _EditorWorkspaceState extends ConsumerState<EditorWorkspace> {
  final ScrollController _horizontal = ScrollController();
  final ScrollController _vertical = ScrollController();
  late int _measureCount;
  bool _canScrollMeasures = false;
  String? _hoveredTimeSignatureMeasureId;

  void _handleHorizontalScrollSignal(PointerSignalEvent event) {
    if (!kIsWeb ||
        event is! PointerScrollEvent ||
        !HardwareKeyboard.instance.isAltPressed ||
        !_canScrollMeasures ||
        !_horizontal.hasClients) {
      return;
    }

    GestureBinding.instance.pointerSignalResolver.register(event, (
      PointerSignalEvent resolvedEvent,
    ) {
      if (resolvedEvent is! PointerScrollEvent || !_horizontal.hasClients) {
        return;
      }
      final ScrollPosition position = _horizontal.position;
      final double delta = resolvedEvent.scrollDelta.dy != 0
          ? resolvedEvent.scrollDelta.dy
          : resolvedEvent.scrollDelta.dx;
      _horizontal.jumpTo(
        (_horizontal.offset + delta)
            .clamp(position.minScrollExtent, position.maxScrollExtent)
            .toDouble(),
      );
      resolvedEvent.respond(allowPlatformDefault: false);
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

  @override
  void initState() {
    super.initState();
    _measureCount = widget.state.pattern.measureCount;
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
          zoom: widget.state.zoom,
          isCompact: compact,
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
                            borderRadius: BorderRadius.circular(12),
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
                                child: Listener(
                                  onPointerSignal:
                                      _handleHorizontalScrollSignal,
                                  child: SizedBox(
                                    width: canvasWidth,
                                    height: rowHeight,
                                    child: Stack(
                                      children: [
                                        Positioned(
                                          left: 0,
                                          top: 0,
                                          child: NotationCanvas(
                                            geometry: geometry,
                                            pattern: widget.state.pattern,
                                            selectedMeasureId:
                                                widget.state.selectedMeasureId,
                                            selection: widget.state.selection,
                                            onMeasureTap: widget.onMeasureTap,
                                            onCellTap: widget.onCellTap,
                                            onCellContext: widget.onCellContext,
                                          ),
                                        ),
                                        for (final measure in geometry.measures)
                                          Positioned(
                                            left:
                                                measure.left +
                                                (measure.width - 116) / 2,
                                            top: 0,
                                            width: 116,
                                            height:
                                                geometry.measureHeaderHeight,
                                            child: PopupMenuButton<TimeSignature>(
                                              tooltip: 'Time signature',
                                              padding: EdgeInsets.zero,
                                              onOpened: () =>
                                                  widget.onMeasureTap(
                                                    measure.measure.id,
                                                  ),
                                              onSelected: (signature) =>
                                                  widget.onTimeSignatureChanged(
                                                    measure.measure.id,
                                                    signature,
                                                  ),
                                              itemBuilder: (context) => [
                                                for (final signature
                                                    in TimeSignature.presets)
                                                  PopupMenuItem(
                                                    value: signature,
                                                    child: Text(
                                                      signature.label,
                                                    ),
                                                  ),
                                              ],
                                              child: Center(
                                                child: MouseRegion(
                                                  onEnter: (_) => setState(() {
                                                    _hoveredTimeSignatureMeasureId =
                                                        measure.measure.id;
                                                  }),
                                                  onExit: (_) => setState(() {
                                                    if (_hoveredTimeSignatureMeasureId ==
                                                        measure.measure.id) {
                                                      _hoveredTimeSignatureMeasureId =
                                                          null;
                                                    }
                                                  }),
                                                  child: Container(
                                                    height: 27,
                                                    padding:
                                                        const EdgeInsets.symmetric(
                                                          horizontal: 7,
                                                        ),
                                                    decoration: BoxDecoration(
                                                      color: Colors.transparent,
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            4,
                                                          ),
                                                      border: Border.all(
                                                        color:
                                                            _hoveredTimeSignatureMeasureId ==
                                                                measure
                                                                    .measure
                                                                    .id
                                                            ? palette
                                                                  .borderStrong
                                                                  .withValues(
                                                                    alpha: .65,
                                                                  )
                                                            : Colors
                                                                  .transparent,
                                                      ),
                                                    ),
                                                    child: Row(
                                                      mainAxisAlignment:
                                                          MainAxisAlignment
                                                              .center,
                                                      mainAxisSize:
                                                          MainAxisSize.min,
                                                      children: [
                                                        Text(
                                                          'TIME',
                                                          style:
                                                              StudioTypography.overline(
                                                                palette,
                                                                color: palette
                                                                    .textSecondary,
                                                              ).copyWith(
                                                                fontSize: 9,
                                                                letterSpacing:
                                                                    .7,
                                                              ),
                                                        ),
                                                        const SizedBox(
                                                          width: 5,
                                                        ),
                                                        Text(
                                                          measure
                                                              .measure
                                                              .timeSignature
                                                              .label,
                                                          style:
                                                              StudioTypography.figure(
                                                                palette,
                                                                size: 21,
                                                              ),
                                                        ),
                                                        const SizedBox(
                                                          width: 2,
                                                        ),
                                                        Icon(
                                                          Icons
                                                              .expand_more_rounded,
                                                          size: 16,
                                                          color: palette
                                                              .textSecondary,
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        for (final measure in geometry.measures)
                                          Positioned(
                                            left: measure.left,
                                            top: 0,
                                            width: (measure.width - 116) / 2,
                                            height:
                                                geometry.measureHeaderHeight,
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
                                                behavior:
                                                    HitTestBehavior.opaque,
                                                onTap: () =>
                                                    widget.onMeasureTap(
                                                      measure.measure.id,
                                                    ),
                                                child: const SizedBox.expand(),
                                              ),
                                            ),
                                          ),
                                        for (final measure in geometry.measures)
                                          Positioned(
                                            left:
                                                measure.left +
                                                (measure.width + 116) / 2,
                                            top: 0,
                                            width: math.max(
                                              0,
                                              (measure.width - 116) / 2 - 42,
                                            ),
                                            height:
                                                geometry.measureHeaderHeight,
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
                                                behavior:
                                                    HitTestBehavior.opaque,
                                                onTap: () =>
                                                    widget.onMeasureTap(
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
                                            height:
                                                geometry.measureHeaderHeight,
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
                                                  ? () => _deleteMeasure(
                                                      measure.measure.id,
                                                    )
                                                  : null,
                                              icon: const Icon(
                                                Icons.close_rounded,
                                                size: 19,
                                              ),
                                            ),
                                          ),
                                        Positioned(
                                          left: math.min(
                                            geometry.contentWidth + 12,
                                            math.max(0, canvasWidth - 72),
                                          ),
                                          top: geometry.gridTop,
                                          width: 72,
                                          height: math.max(
                                            72,
                                            geometry.contentHeight -
                                                geometry.gridTop,
                                          ),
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
                                      ],
                                    ),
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
