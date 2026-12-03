import '../../../../core/utilities/edit_drag_devices.dart';
import '../../../playback/presentation/playback_controller.dart';
import '../painters/staff_header_layout.dart';

import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals, mapEquals, setEquals;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utilities/browser_wheel_event.dart';
import '../../../../core/utilities/score_double_tap.dart';
import '../../../../core/utilities/studio_commands.dart';
import '../../../../core/widgets/trackpad_pinch.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_typography.dart';
import '../../domain/entities/measure.dart';
import '../../domain/entities/grid_subdivision.dart';
import '../../domain/entities/pattern.dart';
import '../../domain/entities/staff_voicing.dart';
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
    this.onPinchZoom,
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
  final void Function(Offset, double, bool)? onPinchZoom;

  @override
  ConsumerState<NotationSheetView> createState() => NotationSheetViewState();
}

class NotationSheetViewState extends ConsumerState<NotationSheetView>
    with SingleTickerProviderStateMixin {
  final GlobalKey _sheetKey = GlobalKey();
  final _pageScroll = ScrollController();
  final _continuousScroll = ScrollController();
  double _continuousPitch = 0;
  double _continuousTopInset = 0;
  int _pageColumns = 1;
  double _pagePitch = 0;
  final _paperPages = <(int, int)>[];
  final _paperRows =
      <({int page, double y, double height, double bodyTop, double header})>[];
  (StaffVoicing, bool)? _paperLayoutKey;
  ({int columns, double pitch})? _pageViewport;
  final _hoveredMeasure = ValueNotifier<String?>(null);
  (DrumPattern, bool, double, double)? _layoutKey;
  late List<_SheetSystem> _systems;
  late Map<int, int> _tempoMarks;
  final _fragments = <int, DrumPattern>{};
  final _measureTaps = ScoreDoubleTap<String>();
  late final Ticker _followTicker = createTicker(_followPlayhead);
  int? _scrollingToSystem;
  VoidCallback? _removeWheelListener;
  double _wheelRemainder = 0;
  bool _measureSelectionCleared = false;
  Offset? _selectionStart;
  Offset? _selectionCurrent;
  final _selectionSystems = <String, ({GlobalKey key, StaffPainter painter})>{};
  final Map<String, GlobalKey> _systemScrollKeys = <String, GlobalKey>{};
  final Map<String, GlobalKey> _measureScrollKeys = <String, GlobalKey>{};
  double _paperScale = 1;
  NoteSelection? _rulerDragNote;
  ({int row, int boundary})? _rulerDragBoundary;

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
    if (!wheel.alt || wheel.control || wheel.meta || wheel.shift) return;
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
    if (!identical(oldWidget.pattern, widget.pattern)) {
      final validNoteIds = widget.pattern.measures
          .expand((measure) => measure.notes)
          .map((note) => note.id)
          .toSet();
      widget.pageSettings.noteOffsets.removeWhere(
        (noteId, _) => !validNoteIds.contains(noteId),
      );
    }
    if (oldWidget.paginated != widget.paginated ||
        oldWidget.pattern.id != widget.pattern.id) {
      _selectionStart = null;
      _selectionCurrent = null;
      _selectionSystems.clear();
      _pageViewport = null;
      _measureTaps.reset();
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
        if (index >= _paperRows.length) return;
        final system = _paperRows[index];
        final int row = system.page ~/ _pageColumns;
        final ScrollPosition position = _pageScroll.position;
        final double target =
            SheetPageLayout.viewportInset +
            row * _pagePitch +
            (SheetPageLayout.topMargin + system.y) * _paperScale -
            (position.viewportDimension - system.height * _paperScale) / 2;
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

  void _followPlayhead(Duration _) {
    if (!widget.active || _layoutKey == null) return;
    final tick = ref.read(playbackProvider.notifier).visualTickForFrame();
    var low = 0;
    var high = _systems.length;
    while (low < high) {
      final mid = (low + high) ~/ 2;
      if (_systems[mid].endTick <= tick) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    if (low == _systems.length ||
        tick < _systems[low].startTick ||
        _scrollingToSystem == low) {
      return;
    }
    final scroll = widget.paginated ? _pageScroll : _continuousScroll;
    if (!scroll.hasClients || !scroll.position.hasContentDimensions) return;
    final position = scroll.position;
    final double top;
    final double height;
    if (widget.paginated) {
      if (low >= _paperRows.length) return;
      final row = _paperRows[low];
      top =
          SheetPageLayout.viewportInset +
          (row.page ~/ _pageColumns) * _pagePitch +
          (SheetPageLayout.topMargin + row.y) * _paperScale;
      height = row.height * _paperScale;
    } else {
      top = _continuousTopInset + low * _continuousPitch;
      height = _continuousPitch;
    }
    final staffCenter = top + height / 2;
    if (staffCenter >= position.pixels &&
        staffCenter <= position.pixels + position.viewportDimension) {
      return;
    }
    final target = (staffCenter - position.viewportDimension / 2).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if ((target - position.pixels).abs() < 1) return;
    _scrollingToSystem = low;
    final system = low;
    scroll
        .animateTo(
          target,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
        )
        .whenComplete(() {
          if (_scrollingToSystem == system) _scrollingToSystem = null;
        });
  }

  @override
  void dispose() {
    _measureTaps.reset();
    _followTicker.dispose();
    _removeWheelListener?.call();
    _hoveredMeasure.dispose();
    _pageScroll.dispose();
    _continuousScroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final following =
        widget.active &&
        ref.watch(playbackProvider.select((state) => state.playing));
    if (following && !_followTicker.isActive) {
      _followTicker.start();
    } else if (!following && _followTicker.isActive) {
      _followTicker.stop();
    }
    final StudioPalette palette = context.studio;
    final EditorState editorState = ref.watch(editorControllerProvider);
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool compact = constraints.maxWidth < 700;
        final double horizontalPadding = compact ? 12 : 28;
        final double contentInset = compact ? 8 : 18;
        final double devicePixelRatio = MediaQuery.devicePixelRatioOf(context);
        final double rawStaffHeight =
            (StaffPainter.heightFor(widget.pattern) +
                StaffHeaderLayout.heightFor(widget.pattern)) *
            StaffPainter.scale;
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
          _paperLayoutKey = null;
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

        final sheet = GestureDetector(
          excludeFromSemantics: true,
          behavior: HitTestBehavior.opaque,
          onTap: _clearSheetSelection,
          supportedDevices: const {
            PointerDeviceKind.mouse,
            PointerDeviceKind.stylus,
          },
          dragStartBehavior: DragStartBehavior.down,
          onPanStart: (details) => setState(() {
            _measureTaps.reset();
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
              0,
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
                      ? _buildPages(editorState)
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
                ],
              ),
            ),
          ),
        );
        final onPinchZoom = widget.onPinchZoom;
        return onPinchZoom == null
            ? sheet
            : TrackpadPinch(
                enabled: widget.active,
                onZoom: onPinchZoom,
                child: sheet,
              );
      },
    );
  }

  void _packPaper(StudioPalette palette, StaffVoicing voicing) {
    final key = (voicing, widget.editingPageLayout);
    if (_paperLayoutKey == key) return;
    _paperLayoutKey = key;
    _paperRows.clear();
    _paperPages.clear();
    var first = 0;
    var y = 0.0;
    const available =
        SheetPageLayout.height -
        SheetPageLayout.topMargin -
        SheetPageLayout.footerSpace;
    for (final (index, system) in _systems.indexed) {
      final fragment = _fragmentFor(system, widget.pattern, _tempoMarks);
      final painter = StaffPainter(
        pattern: fragment,
        palette: palette,
        voicing: voicing,
        showHeaderAnnotations: false,
        sheetBarWidths: _paperBarWidths(system),
      );
      final body = painter.paperBodyBounds(editing: widget.editingPageLayout);
      final labels = StaffHeaderLayout(
        fragment,
        painter.barWidth,
        showTempoAtStart:
            system.startTick == 0 || _tempoMarks.containsKey(system.startTick),
        continuesSection: system.continuesSection,
      );
      final header = labels.primitives.isEmpty
          ? 0.0
          : labels.height * StaffPainter.scale;
      final height =
          (header + body.bottom - body.top) * SheetPageLayout.systemScale;
      if (y > 0 && y + height > available) {
        _paperPages.add((first, index));
        first = index;
        y = 0;
      }
      _paperRows.add((
        page: _paperPages.length,
        y: y,
        height: height,
        bodyTop: body.top,
        header: header,
      ));
      y += height + SheetPageLayout.systemGap;
    }
    if (_paperRows.isNotEmpty) _paperPages.add((first, _paperRows.length));
  }

  Widget _buildPages(EditorState editorState) => LayoutBuilder(
    builder: (context, constraints) {
      _packPaper(context.studio, editorState.voicing);
      final viewportWidth = constraints.maxWidth;
      const inset = SheetPageLayout.viewportInset;
      const gap = SheetPageLayout.pageGap;
      final available = math.max(1.0, viewportWidth - 2 * inset);
      final fit = math.min(1.0, available / SheetPageLayout.width);
      final scale = fit * widget.pageZoom;
      final paperWidth = SheetPageLayout.width * scale;
      final paperHeight = SheetPageLayout.height * scale;
      final pages = _paperPages.length;
      final columns = math.max(
        1,
        math.min(pages, SheetPageLayout.pagesPerRow(viewportWidth, paperWidth)),
      );
      final pitch = paperHeight + gap;
      _pageColumns = columns;
      _pagePitch = pitch;
      _paperScale = scale;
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
                      scale: scale,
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
    required double scale,
    required EditorState editorState,
  }) {
    final palette = context.studio;
    final left = SheetPageLayout.sideMargin * scale;
    final contentWidth =
        (SheetPageLayout.width - SheetPageLayout.sideMargin * 2) * scale;
    final (first, end) = _paperPages[page];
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
            _paperRows[index].height / SheetPageLayout.systemScale,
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
                          ) ||
                          _systemHasNoteOffsets(system)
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

  bool _systemHasNoteOffsets(_SheetSystem system) {
    final measureIds = system.measures.map((measure) => measure.id).toSet();
    return widget.pattern.measures
        .where((measure) => measureIds.contains(measure.id))
        .expand((measure) => measure.notes)
        .any((note) => widget.pageSettings.noteOffsets.containsKey(note.id));
  }

  void _setRowCount(int index, int? count) => setState(() {
    final settings = widget.pageSettings;
    if (count == null) {
      settings.measuresPerRow.remove(index);
      final system = _systems[index];
      settings.widthsByRow.remove(system.rowKey);
      final measureIds = system.measures.map((measure) => measure.id).toSet();
      final noteIds = widget.pattern.measures
          .where((measure) => measureIds.contains(measure.id))
          .expand((measure) => measure.notes)
          .map((note) => note.id)
          .toSet();
      settings.noteOffsets.removeWhere((noteId, _) => noteIds.contains(noteId));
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
    final double engravingPixelRatio =
        MediaQuery.devicePixelRatioOf(context) * (paperScale ?? 1);
    final StaffPainter painter = StaffPainter(
      pattern: fragment,
      tieContext: widget.pattern,
      palette: palette,
      zoom: paperScale == null ? widget.zoom : 1,
      sheetBarWidths: barWidths,
      notePositionOffsets: Map<String, double>.of(
        widget.pageSettings.noteOffsets,
      ),
      devicePixelRatio: engravingPixelRatio,
      voicing: editorState.voicing,
      showHeaderAnnotations: false,
      measureNumberOffset: system.firstMeasureIndex,
      showTempoAtStart: showTempoAtStart,
      firstMeasureContinuesSection: system.continuesSection,
    );
    final bool gridObjectSelection =
        editorState.selectionOrigin == SelectionOrigin.gridNotes;
    final Set<NoteSelection> selectedNotes =
        <NoteSelection>{
              if (!gridObjectSelection) ...editorState.selectedNotes,
              if (!gridObjectSelection && editorState.selection != null)
                editorState.selection!,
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
    final selectionRect = _selectionRect == null
        ? painter.pinnedSheetSelectionRect(selectedNotes, range: localRange)
        : null;
    final caret = editorState.insertionCursorSurface == CursorSurface.score
        ? editorState.insertionCursorTick
        : null;
    final double painterWidth = math.max(painter.width, 180);
    final header = StaffHeaderLayout(
      fragment,
      painter.barWidth,
      showTempoAtStart: showTempoAtStart,
      continuesSection: system.continuesSection,
    );
    final paperRow = pageRowIndex == null ? null : _paperRows[pageRowIndex];
    final headerHeight =
        paperRow?.header ??
        StaffHeaderLayout.heightFor(widget.pattern) * StaffPainter.scale;
    final scoreBody = SizedBox(
      key: key,
      width: math.max(painterWidth, 1),
      height: paperRow == null
          ? staffHeight - headerHeight
          : StaffPainter.heightFor(fragment) * StaffPainter.scale,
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
              final bool toggle = StudioCommands.primaryModifierPressed(
                HardwareKeyboard.instance,
              );
              final extend =
                  !toggle && HardwareKeyboard.instance.isShiftPressed;
              final placeCursor = !toggle && !extend;
              if (!placeCursor) _measureTaps.reset();
              if (placeCursor &&
                  _measureTaps.register(measureId, details.globalPosition)) {
                widget.onEditMeasure(measureId);
                return;
              }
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
                      tick: painter.scoreCursorTickForPoint(
                        measureId,
                        details.localPosition,
                        editorState.grid,
                      ),
                      surface: CursorSurface.score,
                    );
              }
            } else {
              _clearSheetSelection();
            }
          },
          onSecondaryTapUp: (TapUpDetails details) {
            _measureTaps.reset();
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
                child: Consumer(
                  builder: (context, playbackRef, _) {
                    final playing =
                        widget.active &&
                        playbackRef.watch(
                          playbackProvider.select((state) => state.playing),
                        );
                    return CustomPaint(
                      painter: StaffPainter(
                        pattern: fragment,
                        tieContext: widget.pattern,
                        palette: palette,
                        zoom: paperScale == null ? widget.zoom : 1,
                        sheetBarWidths: barWidths,
                        notePositionOffsets: Map<String, double>.of(
                          widget.pageSettings.noteOffsets,
                        ),
                        devicePixelRatio: engravingPixelRatio,
                        voicing: editorState.voicing,
                        sheetSelectionStyle: true,
                        showHeaderAnnotations: false,
                        selectionRect: selectionRect,
                        selectionRange: localRange,
                        insertionCursorTick:
                            !playing &&
                                caret != null &&
                                caret >= system.startTick &&
                                caret < system.endTick
                            ? caret - system.startTick
                            : null,
                        measureNumberOffset: system.firstMeasureIndex,
                        showTempoAtStart: showTempoAtStart,
                        firstMeasureContinuesSection: system.continuesSection,
                      ),
                    );
                  },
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
              if (widget.editingPageLayout)
                _notePositionRuler(
                  system,
                  painter,
                  editorState,
                  palette,
                  row: pageRowIndex ?? _systems.indexOf(system),
                  paperScale: paperScale ?? 1,
                ),
            ],
          ),
        ),
      ),
    );
    final score = SizedBox(
      width: math.max(painterWidth, 1),
      height: staffHeight,
      child: Column(
        children: [
          SizedBox(
            height: headerHeight,
            width: double.infinity,
            child: CustomPaint(
              painter: StaffHeaderPainter(header, palette.textPrimary),
            ),
          ),
          if (paperRow == null)
            scoreBody
          else
            SizedBox(
              height: staffHeight - headerHeight,
              child: ClipRect(
                child: OverflowBox(
                  alignment: Alignment.topLeft,
                  maxHeight: double.infinity,
                  child: Transform.translate(
                    offset: Offset(0, -paperRow.bodyTop),
                    child: scoreBody,
                  ),
                ),
              ),
            ),
        ],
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

  Widget _notePositionRuler(
    _SheetSystem system,
    StaffPainter painter,
    EditorState editorState,
    StudioPalette palette, {
    required int row,
    required double paperScale,
  }) {
    final references = <NoteSelection>{
      for (final measure in system.measures)
        for (final note in measure.notes)
          NoteSelection(measureId: measure.id, noteId: note.id),
    };
    final centers = painter.noteCentersFor(references);
    const rulerHeight = 47.0 * StaffPainter.scale;
    const rulerTop = 4.0 * StaffPainter.scale;
    final double baselineY = rulerHeight / 2;
    final markers = _rulerMarkerPositions(centers, baselineY: baselineY);
    final boundaries = <double>[];
    var measureLeft = 60.0;
    for (
      var boundary = 1;
      boundary < painter.pattern.measureCount;
      boundary++
    ) {
      measureLeft += painter.barWidth(boundary - 1);
      boundaries.add((measureLeft - 8) * StaffPainter.scale);
    }
    return Positioned(
      left: 0,
      right: 0,
      top: rulerTop,
      height: rulerHeight,
      child: Tooltip(
        message: 'Drag a note marker to adjust its score position · Drag a measure handle to resize · Shift aligns',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          dragStartBehavior: DragStartBehavior.down,
          onTap: () {},
          supportedDevices: editDragDevices,
          onHorizontalDragStart: (details) {
            final point = details.localPosition;
            final boundaryDistances = <int, double>{
              for (final (index, x) in boundaries.indexed)
                index + 1: (x - point.dx).abs(),
            };
            final nearestBoundary = boundaryDistances.isEmpty
                ? null
                : boundaryDistances.entries.reduce(
                    (a, b) => a.value <= b.value ? a : b,
                  );
            final nearestNote = markers.entries.isEmpty
                ? null
                : markers.entries.reduce(
                    (a, b) =>
                        (a.value - point).distance <= (b.value - point).distance
                        ? a
                        : b,
                  );
            final double boundaryDistance =
                nearestBoundary?.value ?? double.infinity;
            final double noteDistance = nearestNote == null
                ? double.infinity
                : (nearestNote.value - point).distance;
            if (boundaryDistance <= 18 && boundaryDistance <= noteDistance) {
              _rulerDragBoundary = (row: row, boundary: nearestBoundary!.key);
              _rulerDragNote = null;
            } else if (noteDistance <= 9) {
              _rulerDragNote = nearestNote!.key;
              _rulerDragBoundary = null;
            } else {
              _rulerDragNote = null;
              _rulerDragBoundary = null;
            }
          },
          onHorizontalDragUpdate: (details) {
            final boundary = _rulerDragBoundary;
            if (boundary != null && details.primaryDelta != null) {
              _resizeBoundary(
                boundary.row,
                boundary.boundary,
                details.primaryDelta! / paperScale,
                HardwareKeyboard.instance.isShiftPressed,
              );
              return;
            }
            final target = _rulerDragNote;
            if (target == null || details.primaryDelta == null) return;
            _moveEngravingNote(
              target,
              details.primaryDelta! / (StaffPainter.scale * paperScale),
              align: HardwareKeyboard.instance.isShiftPressed,
              painter: painter,
              displayScale: StaffPainter.scale * paperScale,
            );
          },
          onHorizontalDragEnd: (_) {
            if (_rulerDragBoundary != null) {
              setState(() => _paperLayoutKey = null);
            }
            _rulerDragNote = null;
            _rulerDragBoundary = null;
          },
          onHorizontalDragCancel: () {
            if (_rulerDragBoundary != null) {
              setState(() => _paperLayoutKey = null);
            }
            _rulerDragNote = null;
            _rulerDragBoundary = null;
          },
          child: CustomPaint(
            painter: _NotePositionRulerPainter(
              painter: painter,
              grid: editorState.grid,
              markers: markers,
              boundaries: boundaries,
              palette: palette,
            ),
          ),
        ),
      ),
    );
  }

  void _moveEngravingNote(
    NoteSelection selection,
    double delta, {
    required bool align,
    required StaffPainter painter,
    required double displayScale,
  }) {
    final references = <NoteSelection>{selection};
    final selectedMeasureIndex = painter.pattern.indexOfMeasure(
      selection.measureId,
    );
    if (selectedMeasureIndex < 0) return;
    final selectedMeasure = painter.pattern.measures[selectedMeasureIndex];
    final note = selectedMeasure.notes
        .where((candidate) => candidate.id == selection.noteId)
        .firstOrNull;
    if (note == null) return;
    if (align) {
      final double relativePosition =
          note.musicalPosition.approximateTicks / selectedMeasure.lengthTicks;
      // Shift aligns the corresponding beat positions in this score system,
      // matching the existing row-local page-layout alignment behavior.
      for (final candidateMeasure in painter.pattern.measures) {
        for (final candidate in candidateMeasure.notes) {
          final double candidatePosition =
              candidate.musicalPosition.approximateTicks /
              candidateMeasure.lengthTicks;
          if (candidate.instrumentId == note.instrumentId &&
              (candidatePosition - relativePosition).abs() < 1e-9) {
            references.add(
              NoteSelection(
                measureId: candidateMeasure.id,
                noteId: candidate.id,
              ),
            );
          }
        }
      }
    }

    // Keep every engraving in chronological order across all instruments.
    // Preserve a visible minimum gap so adjacent noteheads cannot merge at
    // high zoom levels. The gap is specified in screen pixels and converted
    // back to painter coordinates for both continuous and paginated layouts.
    const minVisibleGapPixels = 24.0;
    final minimumGap = minVisibleGapPixels / displayScale;
    final events = <({double tick, NoteSelection reference})>[];
    final measureStartTicks = <double>[];
    var measureStartTick = 0.0;
    for (final measure in painter.pattern.measures) {
      measureStartTicks.add(measureStartTick);
      for (final candidate in measure.notes) {
        events.add((
          tick: measureStartTick + candidate.musicalPosition.approximateTicks,
          reference: NoteSelection(measureId: measure.id, noteId: candidate.id),
        ));
      }
      measureStartTick += measure.lengthTicks;
    }
    events.sort((a, b) => a.tick.compareTo(b.tick));
    var minDelta = double.negativeInfinity;
    var maxDelta = double.infinity;
    for (final reference in references) {
      final measureIndex = painter.pattern.indexOfMeasure(reference.measureId);
      if (measureIndex < 0) return;
      final measure = painter.pattern.measures[measureIndex];
      final moving = measure.notes
          .where((candidate) => candidate.id == reference.noteId)
          .firstOrNull;
      final center = painter.noteCenterFor(reference);
      if (moving == null || center == null) return;

      var measureLeft = 60.0;
      for (var i = 0; i < measureIndex; i++) {
        measureLeft += painter.barWidth(i);
      }
      final currentX = center.dx / StaffPainter.scale;
      final geometry = painter.measureLayout(measureIndex);
      var lowerX = measureLeft + geometry.startInset + 2;
      var upperX = measureLeft + painter.barWidth(measureIndex) - 20;

      NoteSelection? previousReference;
      NoteSelection? nextReference;
      final movingTick =
          measureStartTicks[measureIndex] +
          moving.musicalPosition.approximateTicks;
      for (final event in events) {
        if (event.tick < movingTick) {
          previousReference = event.reference;
        } else if (event.tick > movingTick) {
          nextReference = event.reference;
          break;
        }
      }

      final previousCenter = previousReference == null
          ? null
          : painter.noteCenterFor(previousReference);
      if (previousCenter != null) {
        final previousX = previousCenter.dx / StaffPainter.scale;
        // If the existing engraving is already denser than the preferred gap,
        // never make its spacing worse while still allowing the note to move.
        final availableGap = currentX - previousX;
        final gap = math.min(minimumGap, math.max(0.0, availableGap));
        lowerX = math.max(lowerX, previousX + gap);
      }
      final nextCenter = nextReference == null
          ? null
          : painter.noteCenterFor(nextReference);
      if (nextCenter != null) {
        final nextX = nextCenter.dx / StaffPainter.scale;
        final availableGap = nextX - currentX;
        final gap = math.min(minimumGap, math.max(0.0, availableGap));
        upperX = math.min(upperX, nextX - gap);
      }

      minDelta = math.max(minDelta, lowerX - currentX);
      maxDelta = math.min(maxDelta, upperX - currentX);
    }
    if (minDelta > maxDelta) return;
    delta = delta.clamp(minDelta, maxDelta).toDouble();
    if (delta.abs() < .01) return;

    setState(() {
      for (final reference in references) {
        widget.pageSettings.noteOffsets.update(
          reference.noteId,
          (value) => value + delta,
          ifAbsent: () => delta,
        );
      }
    });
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
      final double staffTop =
          (StaffPainter.staffLinesTop +
              StaffPainter.paddingFor(widget.pattern)) *
          StaffPainter.scale;
      final double staffBottom =
          (StaffPainter.staffLinesTop +
              StaffPainter.paddingFor(widget.pattern) +
              40) *
          StaffPainter.scale;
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

Map<NoteSelection, Offset> _rulerMarkerPositions(
  Map<NoteSelection, Offset> centers, {
  required double baselineY,
}) {
  final entries = centers.entries.toList()
    ..sort((a, b) {
      final horizontal = a.value.dx.compareTo(b.value.dx);
      return horizontal != 0 ? horizontal : a.value.dy.compareTo(b.value.dy);
    });
  final result = <NoteSelection, Offset>{};
  var start = 0;
  while (start < entries.length) {
    var end = start + 1;
    while (end < entries.length &&
        (entries[end].value.dx - entries[start].value.dx).abs() < 3) {
      end++;
    }
    final count = end - start;
    for (var i = 0; i < count; i++) {
      final entry = entries[start + i];
      final double y = baselineY + (i - (count - 1) / 2) * 5.0;
      result[entry.key] = Offset(entry.value.dx, y);
    }
    start = end;
  }
  return result;
}

class _NotePositionRulerPainter extends CustomPainter {
  const _NotePositionRulerPainter({
    required this.painter,
    required this.grid,
    required this.markers,
    required this.boundaries,
    required this.palette,
  });

  final StaffPainter painter;
  final GridSubdivision grid;
  final Map<NoteSelection, Offset> markers;
  final List<double> boundaries;
  final StudioPalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    final baselineY = size.height / 2;
    final baseline = Paint()
      ..color = palette.gridPrimary.withValues(alpha: .8)
      ..strokeWidth = 1;
    canvas.drawLine(
      Offset(0, baselineY),
      Offset(size.width, baselineY),
      baseline,
    );

    for (final x in boundaries) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(x, baselineY), width: 6, height: 32),
          const Radius.circular(3),
        ),
        Paint()..color = palette.accent,
      );
    }

    final markerXs = markers.values.map((marker) => marker.dx).toList()..sort();
    bool hasMarkerNear(double x) {
      var low = 0;
      var high = markerXs.length;
      while (low < high) {
        final middle = (low + high) >> 1;
        if (markerXs[middle] < x - 4) {
          low = middle + 1;
        } else {
          high = middle;
        }
      }
      return low < markerXs.length && markerXs[low] <= x + 4;
    }

    var measureLeft = 60.0;
    for (var i = 0; i < painter.pattern.measureCount; i++) {
      final measure = painter.pattern.measures[i];
      final geometry = painter.measureLayout(i);
      for (final tick in grid.points(measure.lengthTicks)) {
        final double x = (measureLeft + geometry.x(tick)) * StaffPainter.scale;
        if (x < 0 || x > size.width) continue;
        if (hasMarkerNear(x)) continue;
        final bool beat = tick % 960 == 0;
        canvas.drawLine(
          Offset(x, baselineY - (beat ? 8 : 4)),
          Offset(x, baselineY + 5),
          Paint()
            ..color = (beat ? palette.textSecondary : palette.gridPrimary)
                .withValues(alpha: beat ? .8 : .65)
            ..strokeWidth = 1,
        );
      }
      measureLeft += painter.barWidth(i);
    }

    for (final marker in markers.values) {
      final x = marker.dx;
      canvas.drawLine(
        Offset(x, marker.dy - 5),
        Offset(x, marker.dy + 5),
        Paint()
          ..color = palette.textPrimary.withValues(alpha: .82)
          ..strokeWidth = 1.2,
      );
      canvas.drawCircle(marker, 2.5, Paint()..color = palette.textPrimary);
    }
  }

  @override
  bool shouldRepaint(covariant _NotePositionRulerPainter oldDelegate) =>
      painter != oldDelegate.painter ||
      grid != oldDelegate.grid ||
      !mapEquals(markers, oldDelegate.markers) ||
      !listEquals(boundaries, oldDelegate.boundaries) ||
      palette != oldDelegate.palette;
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
