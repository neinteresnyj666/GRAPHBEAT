import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals, setEquals;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utilities/browser_wheel_event.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_typography.dart';
import '../../domain/entities/measure.dart';
import '../../domain/entities/grid_subdivision.dart';
import '../../domain/entities/pattern.dart';
import '../../domain/entities/tempo_region.dart';
import '../controllers/editor_controller.dart';
import '../controllers/editor_state.dart';
import '../layout/sheet_page_layout.dart';
import '../painters/staff_painter.dart';
import 'staff_playhead.dart';

/// Multi-system score overview. It uses the same engraving painter and pattern
/// snapshot as the editor, while measure selection/editing stays in the shared
/// editor controller.
class NotationSheetView extends ConsumerStatefulWidget {
  const NotationSheetView({
    super.key,
    this.active = true,
    this.paginated = false,
    this.pageZoom = 1,
    required this.pageSettings,
    this.editingPageLayout = false,
    required this.pattern,
    required this.zoom,
    required this.selectedMeasureId,
    required this.onMeasureSelected,
    required this.onClearSelection,
    required this.onEditMeasure,
    required this.onMeasureContext,
    required this.onZoomStep,
  });

  final DrumPattern pattern;
  final bool active;
  final bool paginated;
  final double pageZoom;
  final SheetPageSettings pageSettings;
  final bool editingPageLayout;
  final double zoom;
  final String selectedMeasureId;
  final void Function(
    String measureId, {
    bool extend,
    bool toggle,
    bool preserveRange,
  })
  onMeasureSelected;
  final VoidCallback onClearSelection;
  final ValueChanged<String> onEditMeasure;
  final void Function(String measureId, Offset globalPosition) onMeasureContext;

  /// Positive values zoom in; negative values zoom out by one UI step.
  final ValueChanged<int> onZoomStep;

  @override
  ConsumerState<NotationSheetView> createState() => NotationSheetViewState();
}

class NotationSheetViewState extends ConsumerState<NotationSheetView> {
  final GlobalKey _sheetKey = GlobalKey();
  final _pageScroll = ScrollController();
  final _continuousScroll = ScrollController();
  double _continuousPitch = 0;
  double _continuousTopInset = 0;
  int _pageColumns = 1;
  int _pageSystemsPerPage = 1;
  double _pagePitch = 0;
  ({int columns, double pitch})? _pageViewport;
  final _hoveredMeasure = ValueNotifier<String?>(null);
  (DrumPattern, bool, double, double)? _layoutKey;
  late List<_SheetSystem> _systems;
  late Map<int, int> _tempoMarks;
  final _fragments = <int, DrumPattern>{};
  String? _doubleTapMeasureId;
  VoidCallback? _removeWheelListener;
  double _wheelRemainder = 0;
  bool _measureSelectionCleared = false;
  Offset? _selectionStart;
  Offset? _selectionCurrent;
  final _selectionSystems = <String, ({GlobalKey key, StaffPainter painter})>{};
  final Map<String, GlobalKey> _systemScrollKeys = <String, GlobalKey>{};
  final Map<String, GlobalKey> _measureScrollKeys = <String, GlobalKey>{};
  double _paperSystemPitch = 0;
  double _paperTopInset = 0;

  String? adjacentMeasure(
    String current, {
    required int horizontal,
    required int vertical,
  }) {
    if (_layoutKey == null) return null;
    final index = widget.pattern.indexOfMeasure(current);
    if (index < 0) return null;
    if (horizontal != 0) {
      return widget.pattern.measures.elementAtOrNull(index + horizontal)?.id;
    }
    final row = _systems.indexWhere(
      (system) =>
          index >= system.firstMeasureIndex &&
          index < system.firstMeasureIndex + system.measures.length,
    );
    if (row < 0 || row + vertical < 0 || row + vertical >= _systems.length) {
      return null;
    }
    final from = _systems[row];
    final target = _systems[row + vertical];
    final center = _measureCenters(from)[index - from.firstMeasureIndex];
    final centers = _measureCenters(target);
    var closest = 0;
    for (var i = 1; i < centers.length; i++) {
      if ((centers[i] - center).abs() < (centers[closest] - center).abs()) {
        closest = i;
      }
    }
    return target.measures[closest].id;
  }

  List<double> _measureCenters(_SheetSystem system) {
    final paper = widget.paginated;
    final widths = paper ? _paperBarWidths(system) : null;
    final painter =
        _selectionSystems[system.measures.first.id]?.painter ??
        StaffPainter(
          pattern: _fragmentFor(system, widget.pattern, _tempoMarks),
          palette: context.studio,
          zoom: paper ? 1 : widget.zoom,
          sheetBarWidths: widths,
        );
    var left = paper
        ? 60.0
        : 60 +
              math.max(
                0,
                (_layoutKey!.$4 - painter.width) / (2 * StaffPainter.scale),
              );
    return [
      for (var i = 0; i < system.measures.length; i++)
        (left += painter.barWidth(i)) - painter.barWidth(i) / 2,
    ];
  }

  Rect? get _selectionRect {
    final Offset? start = _selectionStart;
    final Offset? current = _selectionCurrent;
    if (start == null || current == null) return null;
    final double left = math.min(start.dx, current.dx);
    final double top = math.min(start.dy, current.dy);
    final double right = math.max(start.dx, current.dx);
    final double bottom = math.max(start.dy, current.dy);
    return Rect.fromLTRB(
      left,
      top,
      math.max(right, left + 1),
      math.max(bottom, top + 1),
    );
  }

  Rect? _selectionRectInSheet() {
    final Rect? selection = _selectionRect;
    final RenderObject? object = _sheetKey.currentContext?.findRenderObject();
    if (selection == null || object is! RenderBox || !object.hasSize) {
      return null;
    }
    return Rect.fromPoints(
      object.globalToLocal(selection.topLeft),
      object.globalToLocal(selection.bottomRight),
    ).intersect(Offset.zero & object.size);
  }

  void _clearSheetSelection() {
    setState(() {
      _measureSelectionCleared = true;
      _selectionStart = null;
      _selectionCurrent = null;
    });
    widget.onClearSelection();
  }

  @override
  void initState() {
    super.initState();
    _removeWheelListener = BrowserWheelEvent.listen(_handleDomWheel);
  }

  void _handleDomWheel(BrowserWheelEvent wheel) {
    if (!mounted ||
        !widget.active ||
        ModalRoute.of(context)?.isCurrent == false) {
      return;
    }
    if (!wheel.alt || wheel.control || wheel.shift) return;
    final RenderObject? object = _sheetKey.currentContext?.findRenderObject();
    if (object is! RenderBox) return;
    final Offset local = object.globalToLocal(wheel.position);
    if (!(Offset.zero & object.size).contains(local)) return;

    final double delta = wheel.pixels(object.size.height);
    if (delta == 0) return;

    wheel.consume();
    _wheelRemainder += delta;
    const double deltaPerStep = 80;
    final int steps = (_wheelRemainder / deltaPerStep).truncate();
    if (steps == 0) return;
    _wheelRemainder -= steps * deltaPerStep;
    // Keep high-resolution trackpads smooth while preventing one event from
    // jumping across the complete zoom range.
    widget.onZoomStep(-steps.clamp(-4, 4));
  }

  @override
  void didUpdateWidget(covariant NotationSheetView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.paginated != widget.paginated ||
        oldWidget.pattern.id != widget.pattern.id) {
      _selectionStart = null;
      _selectionCurrent = null;
      _selectionSystems.clear();
      _pageViewport = null;
    }
    if (oldWidget.selectedMeasureId != widget.selectedMeasureId ||
        oldWidget.pattern.indexOfMeasure(widget.selectedMeasureId) !=
            widget.pattern.indexOfMeasure(widget.selectedMeasureId)) {
      _measureSelectionCleared = false;
      revealMeasure(widget.selectedMeasureId);
    }
  }

  void revealMeasure(String measureId) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final targetContext = _measureScrollKeys[measureId]?.currentContext;
      final viewport = _sheetKey.currentContext?.findRenderObject();
      final target = targetContext?.findRenderObject();
      if (viewport is RenderBox && target is RenderBox && target.hasSize) {
        final center = target.localToGlobal(target.size.center(Offset.zero));
        if ((Offset.zero & viewport.size).contains(
          viewport.globalToLocal(center),
        )) {
          return;
        }
        Scrollable.ensureVisible(
          targetContext!,
          alignment: .5,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
        );
        return;
      }
      final int index = _systems.indexWhere(
        (system) =>
            system.measures.any((Measure measure) => measure.id == measureId),
      );
      if (index < 0) return;
      if (widget.paginated && _pageScroll.hasClients && _pagePitch > 0) {
        final int pageIndex = index ~/ _pageSystemsPerPage;
        final int row = pageIndex ~/ _pageColumns;
        final ScrollPosition position = _pageScroll.position;
        final double target =
            SheetPageLayout.viewportInset +
            row * _pagePitch +
            _paperTopInset +
            (index % _pageSystemsPerPage) * _paperSystemPitch -
            (position.viewportDimension - _paperSystemPitch) / 2;
        _pageScroll.animateTo(
          target.clamp(position.minScrollExtent, position.maxScrollExtent),
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
        );
      } else if (!widget.paginated &&
          _continuousScroll.hasClients &&
          _continuousPitch > 0) {
        final ScrollPosition position = _continuousScroll.position;
        final double target =
            _continuousTopInset +
            index * _continuousPitch -
            (position.viewportDimension - _continuousPitch) / 2;
        _continuousScroll.animateTo(
          target.clamp(position.minScrollExtent, position.maxScrollExtent),
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  @override
  void dispose() {
    _removeWheelListener?.call();
    _hoveredMeasure.dispose();
    _pageScroll.dispose();
    _continuousScroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final StudioPalette palette = context.studio;
    final EditorState editorState = ref.watch(editorControllerProvider);
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool compact = constraints.maxWidth < 700;
        final double horizontalPadding = compact ? 12 : 28;
        final double contentInset = compact ? 8 : 18;
        final double devicePixelRatio = MediaQuery.devicePixelRatioOf(context);
        final double rawStaffHeight = StaffPainter.height * StaffPainter.scale;
        final double staffHeight =
            (rawStaffHeight * devicePixelRatio).ceil() / devicePixelRatio;
        final double preferredSystemGap = compact ? 14 : 24;
        final double systemPitch =
            ((rawStaffHeight + preferredSystemGap) * devicePixelRatio).round() /
            devicePixelRatio;
        final double systemGap = systemPitch - staffHeight;
        _continuousPitch = staffHeight + systemGap;
        _continuousTopInset = compact ? 12 : 18;
        final double availableWidth = math.max(
          1,
          constraints.maxWidth - horizontalPadding * 2 - contentInset * 2,
        );
        final engravingZoom = widget.paginated ? 1.0 : widget.zoom;
        final engravingWidth = widget.paginated
            ? SheetPageLayout.engravingWidth
            : availableWidth;
        final layoutKey = (
          widget.pattern,
          widget.paginated,
          engravingZoom,
          engravingWidth,
        );
        if (_layoutKey != layoutKey) {
          _layoutKey = layoutKey;
          final metrics = StaffPainter(
            pattern: widget.pattern,
            palette: palette,
            zoom: engravingZoom,
          );
          _systems = _layoutSystems(widget.pattern, metrics, engravingWidth);
          _tempoMarks = _displayTempoMarks(widget.pattern);
          _fragments.clear();
          final systemIds = _systems
              .map((system) => system.measures.first.id)
              .toSet();
          _selectionSystems.removeWhere((id, _) => !systemIds.contains(id));
          _measureScrollKeys.removeWhere(
            (id, _) => widget.pattern.indexOfMeasure(id) < 0,
          );
        }

        return GestureDetector(
          excludeFromSemantics: true,
          behavior: HitTestBehavior.opaque,
          onTap: _clearSheetSelection,
          supportedDevices: const {
            PointerDeviceKind.mouse,
            PointerDeviceKind.stylus,
          },
          dragStartBehavior: DragStartBehavior.down,
          onPanStart: (details) => setState(() {
            _selectionStart = details.globalPosition;
            _selectionCurrent = details.globalPosition;
          }),
          onPanUpdate: (details) => setState(() {
            _selectionCurrent = details.globalPosition;
          }),
          onPanEnd: (_) => _finishSelection(),
          onPanCancel: _resetMarquee,
          child: Container(
            key: _sheetKey,
            margin: EdgeInsets.fromLTRB(
              horizontalPadding,
              compact ? 8 : 14,
              horizontalPadding,
              compact ? 8 : 14,
            ),
            decoration: BoxDecoration(
              color: palette.canvas,
              border: Border.all(
                color: palette.borderStrong.withValues(alpha: .7),
              ),
              borderRadius: BorderRadius.circular(14),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(13),
              child: Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  widget.paginated
                      ? _buildPages(editorState, rawStaffHeight)
                      : ListView.builder(
                          key: PageStorageKey<String>(
                            'notation-sheet-${widget.pattern.id}',
                          ),
                          controller: _continuousScroll,
                          padding: EdgeInsets.symmetric(
                            horizontal: contentInset,
                            vertical: compact ? 12 : 18,
                          ),
                          itemExtent: staffHeight + systemGap,
                          itemCount: _systems.length,
                          itemBuilder: (context, index) {
                            final _SheetSystem system = _systems[index];
                            final GlobalKey key = _systemScrollKeys.putIfAbsent(
                              system.measures.first.id,
                              GlobalKey.new,
                            );
                            return Padding(
                              padding: EdgeInsets.only(bottom: systemGap),
                              child: KeyedSubtree(
                                key: key,
                                child: _buildSystem(
                                  context,
                                  system,
                                  palette,
                                  staffHeight,
                                  editorState,
                                  availableWidth,
                                ),
                              ),
                            );
                          },
                        ),
                  if (_selectionRectInSheet() case final Rect selection)
                    IgnorePointer(
                      child: CustomPaint(
                        painter: _SheetMarqueePainter(
                          selection,
                          palette.textPrimary,
                        ),
                      ),
                    ),
                  if (_rangeSelectionGapRects(editorState)
                      case final List<Rect> gaps when gaps.isNotEmpty)
                    IgnorePointer(
                      child: CustomPaint(
                        painter: _SheetRangeGapsPainter(
                          gaps,
                          palette.textPrimary,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildPages(
    EditorState editorState,
    double staffHeight,
  ) => LayoutBuilder(
    builder: (context, constraints) {
      final viewportWidth = constraints.maxWidth;
      const inset = SheetPageLayout.viewportInset;
      const gap = SheetPageLayout.pageGap;
      final available = math.max(1.0, viewportWidth - 2 * inset);
      final fit = math.min(1.0, available / SheetPageLayout.width);
      final scale = fit * widget.pageZoom;
      final paperWidth = SheetPageLayout.width * scale;
      final paperHeight = SheetPageLayout.height * scale;
      final perPage = SheetPageLayout.systemsPerPage(staffHeight);
      final pages = (_systems.length / perPage).ceil();
      final columns = math.max(
        1,
        math.min(pages, SheetPageLayout.pagesPerRow(viewportWidth, paperWidth)),
      );
      final pitch = paperHeight + gap;
      _pageColumns = columns;
      _pageSystemsPerPage = perPage;
      _pagePitch = pitch;
      _paperSystemPitch =
          (staffHeight * SheetPageLayout.systemScale +
              SheetPageLayout.systemGap) *
          scale;
      _paperTopInset = SheetPageLayout.topMargin * scale;
      _anchorPageScroll(columns, pitch);
      final documentWidth = math.max(viewportWidth, paperWidth + 2 * inset);
      final list = SizedBox(
        width: documentWidth,
        height: constraints.maxHeight,
        child: ListView.builder(
          key: PageStorageKey<String>('notation-pages-${widget.pattern.id}'),
          controller: _pageScroll,
          itemExtent: pitch,
          padding: const EdgeInsets.only(top: inset),
          itemCount: (pages / columns).ceil(),
          itemBuilder: (context, row) => Align(
            alignment: Alignment.topCenter,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: gap,
              children: [
                for (var column = 0; column < columns; column++)
                  if (row * columns + column < pages)
                    _buildPaper(
                      context,
                      page: row * columns + column,
                      pages: pages,
                      perPage: perPage,
                      scale: scale,
                      staffHeight: staffHeight,
                      editorState: editorState,
                    ),
              ],
            ),
          ),
        ),
      );
      return documentWidth > viewportWidth + .01
          ? _ScrollableSheetSystem(
              key: const ValueKey('scrollable-sheet-pages'),
              child: list,
            )
          : list;
    },
  );

  void _anchorPageScroll(int columns, double pitch) {
    final previous = _pageViewport;
    final next = (columns: columns, pitch: pitch);
    if (previous == next) return;
    _pageViewport = next;
    if (previous == null || !_pageScroll.hasClients) return;

    const padding = SheetPageLayout.viewportInset;
    if (_pageScroll.offset <= padding) return;
    final oldRow = (_pageScroll.offset - padding) / previous.pitch;
    final page = oldRow.floor() * previous.columns;
    final target = padding + (page ~/ columns + oldRow % 1) * pitch;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _pageViewport != next || !_pageScroll.hasClients) return;
      final position = _pageScroll.position;
      _pageScroll.jumpTo(
        target.clamp(position.minScrollExtent, position.maxScrollExtent),
      );
    });
  }

  Widget _buildPaper(
    BuildContext context, {
    required int page,
    required int pages,
    required int perPage,
    required double scale,
    required double staffHeight,
    required EditorState editorState,
  }) {
    final palette = context.studio;
    final left = SheetPageLayout.sideMargin * scale;
    final contentWidth =
        (SheetPageLayout.width - SheetPageLayout.sideMargin * 2) * scale;
    final first = page * perPage;
    final end = math.min(first + perPage, _systems.length);
    return Container(
      key: ValueKey('sheet-page-$page'),
      width: SheetPageLayout.width * scale,
      height: SheetPageLayout.height * scale,
      decoration: BoxDecoration(
        color: palette.surface,
        border: Border.fromBorderSide(BorderSide(color: palette.borderStrong)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x66000000),
            blurRadius: 12,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned(
            top: SheetPageLayout.topMargin * scale,
            left: left,
            width: contentWidth + left - 4 * scale,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: SheetPageLayout.systemGap * scale,
              children: [
                for (var index = first; index < end; index++)
                  _buildPageRow(
                    context,
                    index,
                    palette,
                    staffHeight,
                    editorState,
                    contentWidth,
                    scale,
                  ),
              ],
            ),
          ),
          Positioned(
            bottom: 26 * scale,
            right: left,
            child: Text(
              '${page + 1}/$pages',
              style: TextStyle(
                color: palette.textSecondary,
                fontSize: 12 * scale,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPageRow(
    BuildContext context,
    int index,
    StudioPalette palette,
    double staffHeight,
    EditorState editorState,
    double contentWidth,
    double scale,
  ) {
    final system = _systems[index];
    final count = system.measures.length;
    final controlSize = math.min(32.0, 22 * scale);
    return Stack(
      children: [
        if (widget.editingPageLayout)
          SizedBox(width: contentWidth + 2 * scale + controlSize),
        KeyedSubtree(
          key: _systemScrollKeys.putIfAbsent(
            system.measures.first.id,
            GlobalKey.new,
          ),
          child: _buildSystem(
            context,
            system,
            palette,
            staffHeight,
            editorState,
            contentWidth,
            paperScale: SheetPageLayout.systemScale * scale,
            pageRowIndex: index,
          ),
        ),
        if (widget.editingPageLayout)
          Positioned(
            key: ValueKey('sheet-row-controls-$index'),
            top: 0,
            left: contentWidth + 2 * scale,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _rowLayoutButton(
                  'Add a measure to row ${index + 1}',
                  Icons.add_rounded,
                  controlSize,
                  count < SheetPageLayout.maxMeasuresPerRow &&
                          system.firstMeasureIndex + count <
                              widget.pattern.measureCount
                      ? () => _setRowCount(index, count + 1)
                      : null,
                ),
                _rowLayoutButton(
                  'Move a measure to the next row from row ${index + 1}',
                  Icons.remove_rounded,
                  controlSize,
                  count > 1 ? () => _setRowCount(index, count - 1) : null,
                ),
                _rowLayoutButton(
                  'Reset row ${index + 1}',
                  Icons.restart_alt_rounded,
                  controlSize,
                  widget.pageSettings.measuresPerRow.containsKey(index) ||
                          widget.pageSettings.widthsByRow.containsKey(
                            system.rowKey,
                          )
                      ? () => _setRowCount(index, null)
                      : null,
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _rowLayoutButton(
    String tooltip,
    IconData icon,
    double size,
    VoidCallback? onPressed,
  ) => IconButton(
    tooltip: tooltip,
    onPressed: onPressed,
    icon: Icon(icon, size: size * .65),
    padding: EdgeInsets.zero,
    constraints: BoxConstraints.tightFor(width: size, height: size),
    style: IconButton.styleFrom(
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    ),
  );

  void _setRowCount(int index, int? count) => setState(() {
    final settings = widget.pageSettings;
    if (count == null) {
      settings.measuresPerRow.remove(index);
      settings.widthsByRow.remove(_systems[index].rowKey);
    } else {
      settings.measuresPerRow[index] = count;
    }
    _layoutKey = null;
  });

  List<double> _widthsFor(_SheetSystem system) =>
      widget.pageSettings.widthsByRow[system.rowKey] ??
      List.filled(system.measures.length, 1 / system.measures.length);

  List<double> _paperBarWidths(_SheetSystem system) =>
      _widthsFor(system)
          .map((fraction) => fraction * SheetPageLayout.measureAreaWidth)
          .toList(growable: false);

  Widget _buildSystem(
    BuildContext context,
    _SheetSystem system,
    StudioPalette palette,
    double staffHeight,
    EditorState editorState,
    double availableWidth, {
    double? paperScale,
    int? pageRowIndex,
  }) {
    final index = system.firstMeasureIndex;
    final cached = _fragments.remove(index);
    final fragment =
        cached ?? _fragmentFor(system, widget.pattern, _tempoMarks);
    _fragments[index] = fragment;
    if (_fragments.length > 24) _fragments.remove(_fragments.keys.first);
    final showTempoAtStart =
        system.startTick == 0 || _tempoMarks.containsKey(system.startTick);
    final barWidths = pageRowIndex == null ? null : _paperBarWidths(system);
    final StaffPainter painter = StaffPainter(
      pattern: fragment,
      tieContext: widget.pattern,
      palette: palette,
      zoom: paperScale == null ? widget.zoom : 1,
      sheetBarWidths: barWidths,
      devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
      voicing: editorState.voicing,
      highlightedMeasureId: _measureSelectionCleared
          ? null
          : widget.selectedMeasureId,
      measureNumberOffset: system.firstMeasureIndex,
      showTempoAtStart: showTempoAtStart,
      firstMeasureContinuesSection: system.continuesSection,
    );
    final Set<NoteSelection> selectedNotes =
        <NoteSelection>{
              ...editorState.selectedNotes,
              if (editorState.selection != null) editorState.selection!,
            }
            .where(
              (NoteSelection selection) => system.measures.any(
                (Measure measure) => measure.id == selection.measureId,
              ),
            )
            .toSet();
    if (_selectionSystems.length > 24) {
      _selectionSystems.removeWhere(
        (_, slot) => slot.key.currentContext == null,
      );
    }
    final id = system.measures.first.id;
    final key = _selectionSystems[id]?.key ?? GlobalKey();
    _selectionSystems[id] = (key: key, painter: painter);
    final range = editorState.selectionOrigin == SelectionOrigin.scoreTime
        ? editorState.selectionRange
        : null;
    TimelineRangeSelection? localRange;
    if (range != null &&
        range.startTick < system.endTick &&
        range.endTick > system.startTick) {
      localRange = TimelineRangeSelection(
        startTick: math.max(0, range.startTick - system.startTick),
        endTick:
            math.min(system.endTick.toDouble(), range.endTick) -
            system.startTick,
      );
    }
    final selectionRect = _selectionRect == null && localRange == null
        ? painter.boundsForNotes(selectedNotes)
        : null;
    final caret = editorState.insertionCursorSurface == CursorSurface.score
        ? editorState.insertionCursorTick
        : null;
    final double painterWidth = math.max(painter.width, 180);
    final score = SizedBox(
      key: key,
      width: math.max(painterWidth, 1),
      height: staffHeight,
      child: MouseRegion(
        onHover: (event) =>
            _hoveredMeasure.value = painter.measureAtStaff(event.localPosition),
        onExit: (_) => _hoveredMeasure.value = null,
        child: GestureDetector(
          excludeFromSemantics: true,
          behavior: HitTestBehavior.opaque,
          onTapUp: (TapUpDetails details) {
            final String? measureId = painter.measureAtStaff(
              details.localPosition,
            );
            if (measureId != null) {
              if (_measureSelectionCleared) {
                setState(() => _measureSelectionCleared = false);
              }
              final bool toggle =
                  HardwareKeyboard.instance.isControlPressed ||
                  HardwareKeyboard.instance.isMetaPressed;
              final extend =
                  !toggle && HardwareKeyboard.instance.isShiftPressed;
              final note = painter.noteAt(details.localPosition);
              final placeCursor = !toggle && !extend && note == null;
              widget.onMeasureSelected(
                measureId,
                extend: extend,
                toggle: toggle,
                preserveRange: placeCursor,
              );
              if (placeCursor) {
                ref
                    .read(editorControllerProvider.notifier)
                    .setGridInsertionCursor(
                      measureId: measureId,
                      tick: painter.snappedMeasureTickForX(
                        measureId,
                        details.localPosition.dx,
                        editorState.grid.tickStep,
                      ),
                      surface: CursorSurface.score,
                    );
              } else if (!toggle && !extend && note != null) {
                ref
                    .read(editorControllerProvider.notifier)
                    .selectNote(measureId: note.measureId, noteId: note.noteId);
              }
            } else {
              _clearSheetSelection();
            }
          },
          onDoubleTapDown: (TapDownDetails details) {
            _doubleTapMeasureId = painter.measureAtStaff(details.localPosition);
            if (_doubleTapMeasureId != null) {
              if (_measureSelectionCleared) {
                setState(() => _measureSelectionCleared = false);
              }
              widget.onMeasureSelected(_doubleTapMeasureId!);
            }
          },
          onDoubleTap: () {
            final String? measureId = _doubleTapMeasureId;
            _doubleTapMeasureId = null;
            if (measureId != null) widget.onEditMeasure(measureId);
          },
          onSecondaryTapUp: (TapUpDetails details) {
            final String? measureId = painter.measureAtStaff(
              details.localPosition,
            );
            if (measureId != null) {
              widget.onMeasureContext(measureId, details.globalPosition);
            }
          },
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              RepaintBoundary(
                child: CustomPaint(
                  painter: StaffPainter(
                    pattern: fragment,
                    tieContext: widget.pattern,
                    palette: palette,
                    zoom: paperScale == null ? widget.zoom : 1,
                    sheetBarWidths: barWidths,
                    devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
                    voicing: editorState.voicing,
                    selectedNotes: selectedNotes,
                    selectionRect: selectionRect,
                    selectionRange: localRange,
                    insertionCursorTick:
                        caret != null &&
                            caret >= system.startTick &&
                            caret < system.endTick
                        ? caret - system.startTick
                        : null,
                    highlightedMeasureId: _measureSelectionCleared
                        ? null
                        : widget.selectedMeasureId,
                    highlightedMeasureIds: _measureSelectionCleared
                        ? const <String>{}
                        : editorState.selectedMeasureIds
                              .where(
                                (String id) => system.measures.any(
                                  (Measure measure) => measure.id == id,
                                ),
                              )
                              .toSet(),
                    measureNumberOffset: system.firstMeasureIndex,
                    showTempoAtStart: showTempoAtStart,
                    firstMeasureContinuesSection: system.continuesSection,
                  ),
                ),
              ),
              if (widget.active)
                StaffPlayhead(
                  metrics: painter,
                  scoreStartTick: system.startTick,
                  color: paperScale == null
                      ? palette.textPrimary
                      : palette.accent,
                ),
              RepaintBoundary(
                child: ValueListenableBuilder<String?>(
                  valueListenable: _hoveredMeasure,
                  builder: (context, hovered, _) => CustomPaint(
                    painter: _MeasureFocusPainter(
                      measureMetrics: painter,
                      selectedMeasureId: _measureSelectionCleared
                          ? ''
                          : widget.selectedMeasureId,
                      selectedMeasureIds: _measureSelectionCleared
                          ? const <String>{}
                          : editorState.selectedMeasureIds,
                      hoveredMeasureId:
                          system.measures.any(
                            (measure) => measure.id == hovered,
                          )
                          ? hovered
                          : null,
                      palette: palette,
                    ),
                  ),
                ),
              ),
              ..._measureKeyboardTargets(system, painter, palette),
              if (widget.editingPageLayout && pageRowIndex != null)
                ..._barlineHandles(pageRowIndex, painter, palette),
            ],
          ),
        ),
      ),
    );
    if (paperScale != null) {
      return SizedBox(
        width: availableWidth,
        height: staffHeight * paperScale,
        child: FittedBox(alignment: Alignment.topLeft, child: score),
      );
    }
    if (painterWidth + .01 > availableWidth) {
      return _ScrollableSheetSystem(
        key: ValueKey(system.measures.first.id),
        child: score,
      );
    }
    return Center(child: score);
  }

  List<Widget> _barlineHandles(
    int row,
    StaffPainter painter,
    StudioPalette palette,
  ) {
    var measureLeft = 60.0;
    final double devicePixelRatio = MediaQuery.devicePixelRatioOf(context);
    final handles = <Widget>[];
    for (
      var boundary = 1;
      boundary < painter.pattern.measureCount;
      boundary++
    ) {
      measureLeft += painter.barWidth(boundary - 1);
      final double dividerX =
          (measureLeft * StaffPainter.scale * devicePixelRatio).round() /
          devicePixelRatio;
      const double handleWidth = 32 * StaffPainter.scale;
      handles.add(
        Positioned(
          key: ValueKey('sheet-barline-$row-$boundary'),
          left: dividerX - handleWidth / 2,
          top: 4 * StaffPainter.scale,
          width: handleWidth,
          height: 47 * StaffPainter.scale,
          child: _SheetBarlineHandle(
            color: palette.accent,
            onDrag: (delta, align) =>
                _resizeBoundary(row, boundary, delta, align),
          ),
        ),
      );
    }
    return handles;
  }

  void _resizeBoundary(int row, int boundary, double delta, bool align) {
    final system = _systems[row];
    final widths = _widthsFor(system);
    var target =
        widths.take(boundary).fold(0.0, (sum, width) => sum + width) +
        delta / (SheetPageLayout.measureAreaWidth * StaffPainter.scale);
    final affected = align
        ? _systems.where((system) => system.measures.length > boundary)
        : [system];
    if (align) {
      const minimum = SheetPageLayout.minMeasureFraction;
      final largest = affected.fold(
        0,
        (count, system) => math.max(count, system.measures.length),
      );
      target = target.clamp(
        boundary * minimum,
        1 - (largest - boundary) * minimum,
      );
    }
    setState(() {
      for (final system in affected) {
        widget.pageSettings.widthsByRow[system.rowKey] = resizeSheetMeasures(
          _widthsFor(system),
          boundary,
          target,
          align: align,
        );
      }
    });
  }

  List<Widget> _measureKeyboardTargets(
    _SheetSystem system,
    StaffPainter painter,
    StudioPalette palette,
  ) {
    var left = 60 * StaffPainter.scale;
    final targets = <Widget>[];
    for (final (index, measure) in system.measures.indexed) {
      final width = painter.barWidth(index) * StaffPainter.scale;
      targets.add(
        _measureKeyboardTarget(system, index, measure, left, width, palette),
      );
      left += width;
    }
    return targets;
  }

  Widget _measureKeyboardTarget(
    _SheetSystem system,
    int index,
    Measure measure,
    double left,
    double width,
    StudioPalette palette,
  ) {
    final number = system.firstMeasureIndex + index + 1;
    void edit() => widget.onEditMeasure(measure.id);
    return Positioned(
      key: ValueKey('sheet-measure-${number - 1}'),
      left: left,
      top: 38 * StaffPainter.scale,
      width: width,
      height: 147 * StaffPainter.scale,
      child: _MeasureKeyboardTarget(
        key: _measureScrollKeys.putIfAbsent(measure.id, GlobalKey.new),
        label: 'Edit measure $number',
        selected:
            !_measureSelectionCleared && widget.selectedMeasureId == measure.id,
        onActivate: edit,
        color: palette.textPrimary,
      ),
    );
  }

  Rect? _localMarquee(GlobalKey key) {
    final rect = _selectionRect;
    if (rect == null) return null;
    final element = key.currentContext;
    final box = element is RenderObjectElement ? element.renderObject : null;
    if (box is! RenderBox || !box.attached || !box.hasSize) {
      return null;
    }
    final local = Rect.fromPoints(
      box.globalToLocal(rect.topLeft),
      box.globalToLocal(rect.bottomRight),
    ).intersect(Offset.zero & box.size);
    return local.isEmpty ? null : local;
  }

  Set<String> _measuresTouchedByMarquee(Rect globalMarquee) {
    final Set<String> measureIds = <String>{};
    for (final entry in _selectionSystems.entries) {
      final render = entry.value.key.currentContext?.findRenderObject();
      if (render is! RenderBox || !render.attached || !render.hasSize) {
        continue;
      }
      final Rect local = Rect.fromPoints(
        render.globalToLocal(globalMarquee.topLeft),
        render.globalToLocal(globalMarquee.bottomRight),
      ).intersect(Offset.zero & render.size);
      final double staffTop = StaffPainter.staffLinesTop * StaffPainter.scale;
      final double staffBottom =
          (StaffPainter.staffLinesTop + 40) * StaffPainter.scale;
      if (local.isEmpty ||
          local.bottom <= staffTop ||
          local.top >= staffBottom) {
        continue;
      }

      final _SheetSystem system = _systems.firstWhere(
        (item) => item.measures.first.id == entry.key,
      );
      final StaffPainter painter = entry.value.painter;
      var measureLeft = 60 * StaffPainter.scale;
      for (var index = 0; index < system.measures.length; index++) {
        final double measureRight =
            measureLeft + painter.barWidth(index) * StaffPainter.scale;
        if (local.right > measureLeft && local.left < measureRight) {
          measureIds.add(system.measures[index].id);
        }
        measureLeft = measureRight;
      }
    }
    return measureIds;
  }

  List<Rect> _rangeSelectionGapRects(EditorState editorState) {
    if (widget.paginated ||
        editorState.selectionOrigin != SelectionOrigin.scoreTime ||
        editorState.selectionRange == null) {
      return const <Rect>[];
    }
    final RenderObject? sheetObject = _sheetKey.currentContext
        ?.findRenderObject();
    if (sheetObject is! RenderBox || !sheetObject.attached) {
      return const <Rect>[];
    }
    final TimelineRangeSelection range = editorState.selectionRange!;
    final segments = <(int startTick, Rect selection, Rect system)>[];
    for (final _SheetSystem system in _systems) {
      if (range.startTick >= system.endTick ||
          range.endTick <= system.startTick) {
        continue;
      }
      final slot = _selectionSystems[system.measures.first.id];
      final render = slot?.key.currentContext?.findRenderObject();
      if (slot == null || render is! RenderBox || !render.attached) continue;
      final TimelineRangeSelection localRange = TimelineRangeSelection(
        startTick: math.max(0, range.startTick - system.startTick),
        endTick:
            math.min(system.endTick.toDouble(), range.endTick) -
            system.startTick,
      );
      final Rect? localSelection = slot.painter.rangeSelectionRectForTimeline(
        localRange,
      );
      if (localSelection == null) continue;
      Rect toSheet(Rect localRect) => Rect.fromPoints(
        sheetObject.globalToLocal(render.localToGlobal(localRect.topLeft)),
        sheetObject.globalToLocal(render.localToGlobal(localRect.bottomRight)),
      );
      segments.add((
        system.startTick,
        toSheet(localSelection),
        toSheet(Rect.fromLTWH(0, 0, render.size.width, render.size.height)),
      ));
    }
    segments.sort((a, b) => a.$1.compareTo(b.$1));
    final gaps = <Rect>[];
    for (var index = 0; index + 1 < segments.length; index++) {
      final current = segments[index];
      final next = segments[index + 1];
      if (current.$2.bottom >= next.$2.top ||
          next.$2.top - current.$2.bottom > 80 ||
          (current.$3.left - next.$3.left).abs() > 4) {
        continue;
      }
      final Rect gap = Rect.fromLTRB(
        math.min(current.$2.left, next.$2.left),
        current.$2.bottom,
        math.max(current.$2.right, next.$2.right),
        next.$2.top,
      ).intersect(Offset.zero & sheetObject.size);
      if (!gap.isEmpty) gaps.add(gap);
    }
    return gaps;
  }

  void _resetMarquee() => setState(() {
    _selectionStart = null;
    _selectionCurrent = null;
  });

  void _finishSelection() {
    final Rect? marquee = _selectionRect;
    final selected = <NoteSelection>{
      for (final system in _selectionSystems.values)
        if (_localMarquee(system.key) case final Rect rect)
          ...system.painter.notesInRect(rect),
    };
    final controller = ref.read(editorControllerProvider.notifier);
    controller.clearMeasureSelection();
    final Set<String> touchedMeasures = marquee == null
        ? <String>{}
        : _measuresTouchedByMarquee(marquee);
    final start = _selectionStart;
    final current = _selectionCurrent;
    final firstPoint = start == null
        ? null
        : _timeAtGlobal(start, requireStaffLineBand: true);
    final lastPoint = current == null
        ? null
        : _timeAtGlobal(current, requireStaffLineBand: true);
    final touchedIndexes =
        touchedMeasures
            .map(widget.pattern.indexOfMeasure)
            .where((index) => index >= 0)
            .toList()
          ..sort();
    if (touchedIndexes.isNotEmpty) {
      final firstTouched = touchedIndexes.first;
      final lastTouched = touchedIndexes.last;
      final crossesEmptyBar = widget.pattern.measures
          .getRange(firstTouched, lastTouched + 1)
          .any((measure) => measure.notes.isEmpty);
      if ((selected.isEmpty || crossesEmptyBar) &&
          firstPoint != null &&
          lastPoint != null) {
        final forward =
            firstPoint.index < lastPoint.index ||
            (firstPoint.index == lastPoint.index &&
                firstPoint.tick <= lastPoint.tick);
        final first = forward ? firstPoint : lastPoint;
        final last = forward ? lastPoint : firstPoint;
        final step = GridSubdivision.sixteenth.tickStep;
        var startTick = first.offset + (first.tick / step).floor() * step;
        var endTick =
            last.offset +
            math.min(last.length, (last.tick / step).ceil() * step);
        if (startTick == endTick) {
          final barEnd = last.offset + last.length;
          if (endTick < barEnd) {
            endTick = math.min(barEnd, endTick + step);
          } else {
            startTick = last.offset + ((last.length - 1) ~/ step) * step;
          }
        }
        controller.selectNoteRange(
          selected,
          origin: SelectionOrigin.scoreTime,
          rulerRange: TimelineRangeSelection(
            startTick: startTick.toDouble(),
            endTick: endTick.toDouble(),
          ),
        );
      } else if ((selected.isEmpty || crossesEmptyBar) &&
          touchedMeasures.isNotEmpty) {
        final int startTick = widget.pattern.measures
            .take(firstTouched)
            .fold<int>(0, (sum, measure) => sum + measure.lengthTicks);
        final int endTick =
            startTick +
            widget.pattern.measures
                .skip(firstTouched)
                .take(lastTouched - firstTouched + 1)
                .fold<int>(0, (sum, measure) => sum + measure.lengthTicks);
        controller.selectNoteRange(
          selected,
          origin: SelectionOrigin.scoreTime,
          rulerRange: TimelineRangeSelection(
            startTick: startTick.toDouble(),
            endTick: endTick.toDouble(),
          ),
        );
      } else {
        controller.selectNoteRange(selected, origin: SelectionOrigin.score);
      }
      if (_measureSelectionCleared) {
        setState(() => _measureSelectionCleared = false);
      }
      controller.selectMeasureSet(touchedMeasures);
      _resetMarquee();
      return;
    }
    controller.selectNoteRange(selected, origin: SelectionOrigin.score);
    _resetMarquee();
  }

  ({int index, int offset, int length, double tick})? _timeAtGlobal(
    Offset pointer, {
    bool requireStaffLineBand = false,
  }) {
    StaffPainter? painter;
    RenderBox? box;
    String? systemId;
    var nearest = double.infinity;
    for (final entry in _selectionSystems.entries) {
      final render = entry.value.key.currentContext?.findRenderObject();
      if (render is! RenderBox || !render.attached || !render.hasSize) continue;
      final a = render.localToGlobal(Offset.zero);
      final b = render.localToGlobal(render.size.bottomRight(Offset.zero));
      final bounds = Rect.fromPoints(a, b);
      final dx = pointer.dx - pointer.dx.clamp(bounds.left, bounds.right);
      final dy = pointer.dy - pointer.dy.clamp(bounds.top, bounds.bottom);
      final distance = dx * dx + dy * dy;
      if (distance < nearest) {
        nearest = distance;
        painter = entry.value.painter;
        box = render;
        systemId = entry.key;
        if (distance == 0) break;
      }
    }
    if (painter == null || box == null) return null;
    final local = box.globalToLocal(pointer);
    if (requireStaffLineBand && !painter.isWithinStaffLineBand(local)) {
      return null;
    }
    final system = _systems.firstWhere(
      (item) => item.measures.first.id == systemId,
    );
    final id = painter.measureAt(local);
    final index = id == null
        ? (local.dx < 60 * StaffPainter.scale ? 0 : system.measures.length - 1)
        : painter.pattern.indexOfMeasure(id);
    var offset = system.startTick;
    for (var i = 0; i < index; i++) {
      offset += system.measures[i].lengthTicks;
    }
    return (
      index: system.firstMeasureIndex + index,
      offset: offset,
      length: system.measures[index].lengthTicks,
      tick: painter.measureTickForX(index, local.dx),
    );
  }

  List<_SheetSystem> _layoutSystems(
    DrumPattern pattern,
    StaffPainter metrics,
    double availableWidth,
  ) {
    final List<_SheetSystem> systems = <_SheetSystem>[];
    int firstIndex = 0;
    int startTick = 0;
    while (firstIndex < pattern.measureCount) {
      int endIndex = firstIndex;
      double usedWidth = 72 * StaffPainter.scale;
      if (widget.paginated) {
        final count =
            widget.pageSettings.measuresPerRow[systems.length] ??
            SheetPageLayout.defaultMeasuresPerRow;
        endIndex = math.min(firstIndex + count, pattern.measureCount);
      }
      while (!widget.paginated && endIndex < pattern.measureCount) {
        final double nextWidth =
            metrics.barWidth(endIndex) * StaffPainter.scale;
        if (endIndex > firstIndex && usedWidth + nextWidth > availableWidth) {
          break;
        }
        usedWidth += nextWidth;
        endIndex++;
      }
      endIndex = math.max(endIndex, firstIndex + 1);
      final List<Measure> measures = pattern.measures.sublist(
        firstIndex,
        endIndex,
      );
      final int endTick =
          startTick +
          measures.fold<int>(
            0,
            (int sum, Measure measure) => sum + measure.lengthTicks,
          );
      final String? firstSection = measures.first.sectionName;
      final bool continuesSection =
          firstIndex > 0 &&
          firstSection != null &&
          pattern.measures[firstIndex - 1].sectionName == firstSection;
      systems.add(
        _SheetSystem(
          firstMeasureIndex: firstIndex,
          startTick: startTick,
          endTick: endTick,
          measures: measures,
          continuesSection: continuesSection,
        ),
      );
      startTick = endTick;
      firstIndex = endIndex;
    }
    return systems;
  }

  /// BPM changes take effect at their exact tick in playback. In sheet
  /// notation, a change made inside a measure is announced at the next barline
  /// so the marking remains aligned with the measure it governs visually.
  Map<int, int> _displayTempoMarks(DrumPattern source) {
    final Map<int, int> marks = <int, int>{};
    for (final TempoMark mark in source.tempoMarks) {
      if (mark.tick == 0) continue;
      var measureStart = 0;
      var displayTick = mark.tick;
      for (final Measure measure in source.measures) {
        final int measureEnd = measureStart + measure.lengthTicks;
        if (mark.tick == measureStart) {
          displayTick = measureStart;
          break;
        }
        if (mark.tick < measureEnd) {
          displayTick = measureEnd;
          break;
        }
        measureStart = measureEnd;
      }
      if (displayTick < source.totalTicks) {
        marks[displayTick] = source.tempoAtTick(displayTick);
      }
    }
    // Several changes inside one measure collapse to its final tempo at the
    // following barline. Drop labels that would merely repeat the prior BPM.
    final List<int> ticks = marks.keys.toList()..sort();
    final Map<int, int> visibleMarks = <int, int>{};
    var activeTempo = source.tempoAtTick(0);
    for (final int tick in ticks) {
      final int bpm = marks[tick]!;
      if (bpm == activeTempo) continue;
      visibleMarks[tick] = bpm;
      activeTempo = bpm;
    }
    return visibleMarks;
  }

  DrumPattern _fragmentFor(
    _SheetSystem system,
    DrumPattern source,
    Map<int, int> displayTempoMarks,
  ) {
    final int startTick = system.startTick;
    final int endTick = system.endTick;
    final List<MapEntry<int, int>> systemTempoMarks =
        displayTempoMarks.entries
            .where(
              (MapEntry<int, int> entry) =>
                  entry.key > startTick && entry.key < endTick,
            )
            .toList(growable: false)
          ..sort((a, b) => a.key.compareTo(b.key));
    final List<TempoRegion> regions = <TempoRegion>[
      for (var index = 0; index < systemTempoMarks.length; index++)
        TempoRegion(
          startTick: systemTempoMarks[index].key - startTick,
          endTick: index + 1 < systemTempoMarks.length
              ? systemTempoMarks[index + 1].key - startTick
              : endTick - startTick,
          bpm: systemTempoMarks[index].value,
        ),
    ];
    return DrumPattern(
      id: source.id,
      name: source.name,
      tempo: source.tempoAtTick(startTick),
      grid: source.grid,
      tempoRegions: regions,
      kitInstrumentIds: source.effectiveKitInstrumentIds,
      instrumentMix: source.instrumentMix,
      instrumentSamples: source.instrumentSamples,
      measures: system.measures,
      createdAt: source.createdAt,
      modifiedAt: source.modifiedAt,
    );
  }
}

final class _SheetSystem {
  const _SheetSystem({
    required this.firstMeasureIndex,
    required this.startTick,
    required this.endTick,
    required this.measures,
    required this.continuesSection,
  });

  final int firstMeasureIndex;
  final int startTick;
  final int endTick;
  final List<Measure> measures;
  final bool continuesSection;

  (String, String, int) get rowKey =>
      (measures.first.id, measures.last.id, measures.length);
}

class _SheetBarlineHandle extends StatelessWidget {
  const _SheetBarlineHandle({required this.color, required this.onDrag});

  final Color color;
  final void Function(double delta, bool align) onDrag;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: 'Drag to resize measures · Shift aligns this column',
    child: MouseRegion(
      cursor: SystemMouseCursors.resizeColumn,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragUpdate: (details) => onDrag(
          details.primaryDelta!,
          HardwareKeyboard.instance.isShiftPressed,
        ),
        child: Center(
          child: Container(
            width: 6,
            height: 32,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
        ),
      ),
    ),
  );
}

class _ScrollableSheetSystem extends StatefulWidget {
  const _ScrollableSheetSystem({super.key, required this.child});

  final Widget child;

  @override
  State<_ScrollableSheetSystem> createState() => _ScrollableSheetSystemState();
}

class _ScrollableSheetSystemState extends State<_ScrollableSheetSystem> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ScrollConfiguration(
    behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
    child: Scrollbar(
      controller: _scroll,
      thumbVisibility: true,
      child: SingleChildScrollView(
        controller: _scroll,
        scrollDirection: Axis.horizontal,
        child: widget.child,
      ),
    ),
  );
}

class _SheetMarqueePainter extends CustomPainter {
  const _SheetMarqueePainter(this.selection, this.color);

  final Rect selection;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (selection.isEmpty) return;
    final RRect shape = RRect.fromRectAndRadius(
      selection,
      const Radius.circular(11),
    );
    canvas.drawRRect(shape, Paint()..color = color.withValues(alpha: .11));
    canvas.drawRRect(
      shape,
      Paint()
        ..color = color.withValues(alpha: .15)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(covariant _SheetMarqueePainter oldDelegate) =>
      selection != oldDelegate.selection || color != oldDelegate.color;
}

class _SheetRangeGapsPainter extends CustomPainter {
  const _SheetRangeGapsPainter(this.gaps, this.color);

  final List<Rect> gaps;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint fill = Paint()..color = color.withValues(alpha: .11);
    for (final Rect gap in gaps) {
      if (!gap.isEmpty) canvas.drawRect(gap, fill);
    }
  }

  @override
  bool shouldRepaint(covariant _SheetRangeGapsPainter oldDelegate) =>
      color != oldDelegate.color || !listEquals(gaps, oldDelegate.gaps);
}

class _MeasureKeyboardTarget extends StatefulWidget {
  const _MeasureKeyboardTarget({
    super.key,
    required this.label,
    required this.selected,
    required this.onActivate,
    required this.color,
  });

  final String label;
  final bool selected;
  final VoidCallback onActivate;
  final Color color;

  @override
  State<_MeasureKeyboardTarget> createState() => _MeasureKeyboardTargetState();
}

class _MeasureKeyboardTargetState extends State<_MeasureKeyboardTarget> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) => FocusableActionDetector(
    actions: {
      ActivateIntent: CallbackAction<ActivateIntent>(
        onInvoke: (_) {
          widget.onActivate();
          return null;
        },
      ),
    },
    onFocusChange: (focused) {
      setState(() => _focused = focused);
      if (focused) Scrollable.ensureVisible(context);
    },
    child: Semantics(
      button: true,
      focusable: true,
      focused: _focused,
      selected: widget.selected,
      label: widget.label,
      customSemanticsActions: {
        const CustomSemanticsAction(label: 'Edit measure'): widget.onActivate,
      },
      child: IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            border: _focused ? Border.all(color: widget.color, width: 2) : null,
          ),
        ),
      ),
    ),
  );
}

class _MeasureFocusPainter extends CustomPainter {
  const _MeasureFocusPainter({
    required this.measureMetrics,
    required this.selectedMeasureId,
    required this.selectedMeasureIds,
    required this.hoveredMeasureId,
    required this.palette,
  });

  final StaffPainter measureMetrics;
  final String selectedMeasureId;
  final Set<String> selectedMeasureIds;
  final String? hoveredMeasureId;
  final StudioPalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(StaffPainter.scale);
    double left = 60;
    for (int index = 0; index < measureMetrics.pattern.measureCount; index++) {
      final Measure measure = measureMetrics.pattern.measures[index];
      final double width = measureMetrics.barWidth(index);
      final bool selected =
          measure.id == selectedMeasureId ||
          selectedMeasureIds.contains(measure.id);
      if (selected || measure.id == hoveredMeasureId) {
        final bool hovered = measure.id == hoveredMeasureId;
        final TextPainter number = TextPainter(
          text: TextSpan(
            text: '${measureMetrics.measureNumberOffset + index + 1}',
            style:
                StudioTypography.figure(
                  palette,
                  size: 12,
                  color: hovered
                      ? palette.accent
                      : palette.textPrimary.withValues(
                          alpha: selected ? .96 : .84,
                        ),
                ).copyWith(
                  shadows: hovered
                      ? <Shadow>[
                          Shadow(
                            color: palette.textPrimary.withValues(alpha: .28),
                            blurRadius: 3,
                          ),
                          Shadow(
                            color: palette.textPrimary.withValues(alpha: .32),
                            blurRadius: 1.3,
                          ),
                        ]
                      : <Shadow>[
                          Shadow(
                            color: palette.textPrimary.withValues(
                              alpha: selected ? .22 : .14,
                            ),
                            blurRadius: selected ? 4 : 3,
                          ),
                          Shadow(
                            color: palette.textPrimary.withValues(
                              alpha: selected ? .18 : .1,
                            ),
                            blurRadius: 1.5,
                          ),
                        ],
                ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        number.paint(
          canvas,
          Offset(left - 5 - number.width / 2, 76 - number.height / 2),
        );
        number.dispose();
      }
      left += width;
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _MeasureFocusPainter oldDelegate) =>
      measureMetrics.pattern != oldDelegate.measureMetrics.pattern ||
      measureMetrics.zoom != oldDelegate.measureMetrics.zoom ||
      selectedMeasureId != oldDelegate.selectedMeasureId ||
      !setEquals(selectedMeasureIds, oldDelegate.selectedMeasureIds) ||
      hoveredMeasureId != oldDelegate.hoveredMeasureId ||
      palette != oldDelegate.palette;
}
