import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../controllers/editor_state.dart';
import '../layout/notation_geometry.dart';
import 'instrument_rail.dart';
import 'notation_canvas.dart';

/// The scrollable score surface.
///
/// Voice labels stay pinned while the notation scrolls horizontally, and the
/// entire writing surface scrolls vertically together so row labels can never
/// drift away from their staff rows.
class EditorWorkspace extends StatefulWidget {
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
  State<EditorWorkspace> createState() => _EditorWorkspaceState();
}

class _EditorWorkspaceState extends State<EditorWorkspace> {
  final ScrollController _horizontal = ScrollController();
  final ScrollController _vertical = ScrollController();
  late int _measureCount;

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
          constraints.maxHeight - margin.vertical,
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
          viewportWidth: canvasViewport,
          maxAutoGrowth: .62,
        );
        final double canvasWidth = math.max(
          canvasViewport,
          geometry.contentWidth,
        );
        final double rowHeight = math.max(
          viewportHeight,
          geometry.contentHeight,
        );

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
                          child: Scrollbar(
                            controller: _horizontal,
                            child: SingleChildScrollView(
                              controller: _horizontal,
                              scrollDirection: Axis.horizontal,
                              child: SizedBox(
                                width: canvasWidth,
                                height: rowHeight,
                                child: Align(
                                  alignment: Alignment.topLeft,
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
