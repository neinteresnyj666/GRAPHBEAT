import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/widgets/app_dialog.dart';
import '../../domain/entities/instrument.dart';
import '../../domain/entities/staff_voicing.dart';
import '../controllers/editor_controller.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../layout/notation_geometry.dart';
import 'grid_drag_handle.dart';

class _InstrumentGroup {
  const _InstrumentGroup(this.name, this.instrumentIds, {this.direct = false});

  final String name;
  final List<String> instrumentIds;
  final bool direct;
}

const _instrumentGroups = <_InstrumentGroup>[
  _InstrumentGroup('Snare', ['snare'], direct: true),
  _InstrumentGroup('Kick', ['kick'], direct: true),
  _InstrumentGroup('Hi-Hat', [
    'hi-hat',
    'closed-hi-hat',
    'open-hi-hat',
    'pedal-hi-hat',
  ]),
  _InstrumentGroup('Toms', ['high-tom', 'mid-tom', 'low-tom']),
  _InstrumentGroup('Cymbals', [
    'crash',
    'ride',
    'ride-bell',
    'china',
    'splash',
    'stack',
  ]),
  _InstrumentGroup('Perc', ['cowbell']),
];

const double _instrumentMenuItemHeight = 38;
const double _instrumentMenuVerticalPadding = 12;
const double _instrumentMainMenuHeight =
    6 * _instrumentMenuItemHeight + _instrumentMenuVerticalPadding;

double _instrumentSubmenuHeight(_InstrumentGroup group) =>
    group.instrumentIds.length * _instrumentMenuItemHeight +
    _instrumentMenuVerticalPadding;

List<Widget> _instrumentMenuChildren({
  required StudioPalette palette,
  required bool Function(DrumInstrument) isEnabled,
  required ValueChanged<DrumInstrument> onSelected,
  required ValueChanged<bool> onHover,
  required ValueChanged<String> onGroupHover,
  required ValueListenable<String?> openAboveGroup,
  required GlobalKey Function(String) groupKey,
  Set<String> checkedInstrumentIds = const {},
}) => [
  for (final group in _instrumentGroups)
    if (group.direct)
      _instrumentMenuItem(
        DrumKit.requireById(group.instrumentIds.single),
        palette: palette,
        isEnabled: isEnabled,
        onSelected: onSelected,
        onHover: onHover,
        checkedInstrumentIds: checkedInstrumentIds,
      )
    else
      ValueListenableBuilder<String?>(
        valueListenable: openAboveGroup,
        builder: (context, openAbove, _) => SubmenuButton(
          key: groupKey(group.name),
          onHover: (hovering) {
            onHover(hovering);
            if (hovering) onGroupHover(group.name);
          },
          style: _instrumentMenuButtonStyle(palette),
          menuStyle: _instrumentMenuStyle(
            palette,
            alignment: openAbove == group.name
                ? AlignmentDirectional.bottomEnd
                : AlignmentDirectional.topEnd,
          ),
          leadingIcon: const SizedBox(width: 16),
          alignmentOffset: Offset(
            12,
            openAbove == group.name ? -_instrumentSubmenuHeight(group) : 0,
          ),
          animated: true,
          menuChildren: [
            for (final id in group.instrumentIds)
              _instrumentMenuItem(
                DrumKit.requireById(id),
                palette: palette,
                isEnabled: isEnabled,
                onSelected: onSelected,
                onHover: onHover,
                checkedInstrumentIds: checkedInstrumentIds,
              ),
          ],
          child: Text(group.name),
        ),
      ),
];

MenuItemButton _instrumentMenuItem(
  DrumInstrument instrument, {
  required StudioPalette palette,
  required bool Function(DrumInstrument) isEnabled,
  required ValueChanged<DrumInstrument> onSelected,
  required ValueChanged<bool> onHover,
  required Set<String> checkedInstrumentIds,
}) => MenuItemButton(
  onPressed: isEnabled(instrument) ? () => onSelected(instrument) : null,
  onHover: onHover,
  style: _instrumentMenuButtonStyle(palette),
  leadingIcon: checkedInstrumentIds.contains(instrument.id)
      ? const Icon(Icons.check_rounded, size: 16)
      : const SizedBox(width: 16),
  child: Text(instrument.name),
);

MenuStyle _instrumentMenuStyle(
  StudioPalette palette, {
  AlignmentGeometry alignment = AlignmentDirectional.topEnd,
  double? maximumHeight,
}) => MenuStyle(
  backgroundColor: WidgetStatePropertyAll(palette.surfaceElevated),
  surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
  elevation: const WidgetStatePropertyAll(0),
  padding: const WidgetStatePropertyAll(
    EdgeInsets.symmetric(horizontal: 6, vertical: 6),
  ),
  minimumSize: const WidgetStatePropertyAll(Size(140, 0)),
  maximumSize: maximumHeight == null
      ? null
      : WidgetStatePropertyAll(Size(double.infinity, maximumHeight)),
  alignment: alignment,
  shape: WidgetStatePropertyAll(
    RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadii.md),
      side: BorderSide(color: palette.borderStrong),
    ),
  ),
);

ButtonStyle _instrumentMenuButtonStyle(StudioPalette palette) => ButtonStyle(
  minimumSize: const WidgetStatePropertyAll(
    Size(128, _instrumentMenuItemHeight),
  ),
  fixedSize: const WidgetStatePropertyAll(
    Size.fromHeight(_instrumentMenuItemHeight),
  ),
  padding: const WidgetStatePropertyAll(
    EdgeInsets.symmetric(horizontal: 10, vertical: 0),
  ),
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  alignment: Alignment.centerLeft,
  foregroundColor: WidgetStateProperty.resolveWith((states) {
    if (states.contains(WidgetState.disabled)) return palette.textDisabled;
    return palette.textPrimary;
  }),
  backgroundColor: WidgetStateProperty.resolveWith((states) {
    if (states.contains(WidgetState.hovered) ||
        states.contains(WidgetState.focused)) {
      return palette.hoverOverlay;
    }
    return Colors.transparent;
  }),
  overlayColor: const WidgetStatePropertyAll(Colors.transparent),
  shape: WidgetStatePropertyAll(
    RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadii.sm)),
  ),
);

class _InstrumentMenuAnchor extends StatefulWidget {
  const _InstrumentMenuAnchor({
    required this.menuChildrenBuilder,
    required this.buttonBuilder,
    this.deleteMenuChildrenBuilder,
    this.buttonVerticalInset = 0,
    this.preferBelow = false,
  });

  final List<Widget> Function(
    ValueChanged<bool> onHover,
    ValueChanged<String> onGroupHover,
    ValueListenable<String?> openAboveGroup,
    GlobalKey Function(String) groupKey,
  )
  menuChildrenBuilder;
  final List<Widget> Function(ValueChanged<bool> onHover)?
  deleteMenuChildrenBuilder;
  final Widget Function(VoidCallback onPressed, VoidCallback onSecondaryTap)
  buttonBuilder;
  final double buttonVerticalInset;
  final bool preferBelow;

  @override
  State<_InstrumentMenuAnchor> createState() => _InstrumentMenuAnchorState();
}

class _InstrumentMenuAnchorState extends State<_InstrumentMenuAnchor> {
  MenuController? _controller;
  Timer? _closeTimer;
  bool _deleteMenuMode = false;
  final ValueNotifier<String?> _openAboveGroup = ValueNotifier(null);
  final ValueNotifier<double?> _rootMenuMaxHeight = ValueNotifier(null);
  final Map<String, GlobalKey> _groupKeys = {};
  final GlobalKey _rootButtonKey = GlobalKey(
    debugLabel: 'instrument-menu-anchor',
  );

  GlobalKey _groupKey(String group) => _groupKeys.putIfAbsent(
    group,
    () => GlobalKey(debugLabel: 'instrument-menu-group-$group'),
  );

  void _onGroupHover(String group) {
    final RenderObject? renderObject = _groupKey(group).currentContext
        ?.findRenderObject();
    if (renderObject is! RenderBox || !renderObject.hasSize) return;

    _InstrumentGroup? definition;
    for (final candidate in _instrumentGroups) {
      if (candidate.name == group) {
        definition = candidate;
        break;
      }
    }
    if (definition == null) return;

    final double submenuHeight = _instrumentSubmenuHeight(definition);
    final double top = renderObject.localToGlobal(Offset.zero).dy;
    final double bottom = top + renderObject.size.height;
    final MediaQueryData media = MediaQuery.of(context);
    final double availableAbove = top - media.padding.top;
    final double availableBelow =
        media.size.height - media.padding.bottom - bottom;
    final bool openAbove =
        availableBelow < submenuHeight && availableAbove > availableBelow;
    _openAboveGroup.value = openAbove ? group : null;
  }

  void _onRootMenuClose() {
    _closeTimer?.cancel();
    _openAboveGroup.value = null;
    _rootMenuMaxHeight.value = null;
    _deleteMenuMode = false;
  }

  ({Offset position, double maxHeight})? _rootMenuPlacement() {
    final RenderObject? renderObject = _rootButtonKey.currentContext
        ?.findRenderObject();
    if (renderObject is! RenderBox || !renderObject.hasSize) return null;

    final double anchorTop =
        renderObject.localToGlobal(Offset.zero).dy + widget.buttonVerticalInset;
    final double anchorBottom =
        renderObject.localToGlobal(Offset.zero).dy +
        renderObject.size.height -
        widget.buttonVerticalInset;
    final MediaQueryData media = MediaQuery.of(context);
    final double safeTop = media.padding.top + 8;
    final double safeBottom = media.size.height - media.padding.bottom - 8;
    final double availableBelow = math.max(0, safeBottom - anchorTop);
    final double availableAbove = math.max(0, anchorBottom - safeTop);
    final bool openBelow =
        widget.preferBelow ||
        availableBelow >= _instrumentMainMenuHeight ||
        availableBelow >= availableAbove;
    final double maxHeight = math.min(
      _instrumentMainMenuHeight,
      openBelow ? availableBelow : availableAbove,
    );
    final double localTop = openBelow
        ? widget.buttonVerticalInset
        : renderObject.size.height - widget.buttonVerticalInset - maxHeight;
    return (
      position: Offset(renderObject.size.width + 12, localTop),
      maxHeight: maxHeight,
    );
  }

  void _toggleRootMenu(MenuController controller) {
    if (controller.isOpen) {
      controller.close();
      return;
    }
    final placement = _rootMenuPlacement();
    if (placement == null) {
      controller.open();
      return;
    }
    _rootMenuMaxHeight.value = placement.maxHeight;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !controller.isOpen) {
        controller.open(position: placement.position);
      }
    });
  }

  void _openDeleteMenu(MenuController controller) {
    if (widget.deleteMenuChildrenBuilder == null) return;
    _closeTimer?.cancel();
    final placement = _rootMenuPlacement();
    setState(() => _deleteMenuMode = true);
    _rootMenuMaxHeight.value = placement?.maxHeight;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !controller.isOpen) {
        controller.open(position: placement?.position);
      }
    });
  }

  void _onMenuHover(bool hovering) {
    _closeTimer?.cancel();
    if (!hovering) {
      _closeTimer = Timer(const Duration(milliseconds: 250), () {
        final controller = _controller;
        if (mounted && controller?.isOpen == true) controller!.close();
      });
    }
  }

  @override
  void dispose() {
    _closeTimer?.cancel();
    _openAboveGroup.dispose();
    _rootMenuMaxHeight.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<double?>(
    valueListenable: _rootMenuMaxHeight,
    builder: (context, maxHeight, _) => MenuAnchor(
      style: _instrumentMenuStyle(
        Theme.of(context).extension<StudioPalette>()!,
        maximumHeight: maxHeight,
      ),
      animated: true,
      menuChildren: _deleteMenuMode
          ? widget.deleteMenuChildrenBuilder!(_onMenuHover)
          : widget.menuChildrenBuilder(
              _onMenuHover,
              _onGroupHover,
              _openAboveGroup,
              _groupKey,
            ),
      onClose: _onRootMenuClose,
      builder: (context, controller, _) {
        _controller = controller;
        return MouseRegion(
          key: _rootButtonKey,
          onEnter: (_) => _onMenuHover(true),
          onExit: (_) => _onMenuHover(false),
          child: widget.buttonBuilder(
            () => _toggleRootMenu(controller),
            () => _openDeleteMenu(controller),
          ),
        );
      },
    ),
  );
}

class _InstrumentRailButton extends StatefulWidget {
  const _InstrumentRailButton({
    required this.instrument,
    required this.palette,
    required this.compact,
    required this.onPressed,
    required this.onSecondaryTap,
  });

  final DrumInstrument instrument;
  final StudioPalette palette;
  final bool compact;
  final VoidCallback onPressed;
  final VoidCallback onSecondaryTap;

  @override
  State<_InstrumentRailButton> createState() => _InstrumentRailButtonState();
}

class _InstrumentRailButtonState extends State<_InstrumentRailButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: widget.onPressed,
    onSecondaryTap: widget.onSecondaryTap,
    onHover: (hovered) {
      if (_hovered == hovered) return;
      setState(() => _hovered = hovered);
    },
    borderRadius: BorderRadius.circular(AppRadii.sm),
    splashFactory: NoSplash.splashFactory,
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      curve: Curves.easeOut,
      margin: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: _hovered ? widget.palette.hoverOverlay : Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadii.sm),
        border: Border.all(
          color: _hovered
              ? widget.palette.textPrimary.withValues(alpha: .78)
              : Colors.transparent,
          width: 1,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              widget.instrument.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: widget.compact ? 11 : 13,
                fontWeight: _hovered ? FontWeight.w600 : FontWeight.w500,
                color: widget.palette.textPrimary,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Закреплённые подписи инструментов; высота каждой строки строго совпадает
/// с геометрией сетки. Рамка внутри строки не сдвигает центр относительно ромба.
class InstrumentRail extends ConsumerWidget {
  const InstrumentRail({
    super.key,
    required this.geometry,
    required this.palette,
    this.height,
  });
  final NotationGeometry geometry;
  final StudioPalette palette;
  final double? height;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(editorControllerProvider);
    final controller = ref.read(editorControllerProvider.notifier);

    Future<void> deleteInstrument(String id) async {
      final current = ref.read(editorControllerProvider);
      if (!current.visibleInstrumentIds.contains(id) ||
          current.visibleInstrumentIds.length <= 1) {
        return;
      }
      final hitCount = current.pattern.measures.fold<int>(
        0,
        (count, measure) =>
            count +
            measure.notes.where((note) => note.instrumentId == id).length,
      );
      if (hitCount == 0) {
        controller.deleteInstrument(id);
        return;
      }
      final instrumentName = DrumKit.requireById(id).name;
      final confirmed = await showAppConfirmation(
        context: context,
        title: 'Delete $instrumentName?',
        description: 'Delete this instrument and all its notes? You can undo this action.',
        confirmLabel: 'Delete instrument',
        destructive: true,
      );
      if (!context.mounted || !confirmed) return;
      controller.deleteInstrument(id);
    }

    return Container(
      width: geometry.rowLabelWidth,
      height: height ?? geometry.contentHeight,
      decoration: BoxDecoration(
        border: Border(
          right: BorderSide(color: palette.borderStrong.withValues(alpha: .72)),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: geometry.gridTop,
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: palette.gridSecondary.withValues(alpha: .72),
                ),
              ),
            ),
            child: Center(
              child: PopupMenuButton<StaffVoicing>(
                tooltip: 'Score voicing',
                onSelected: controller.setVoicing,
                itemBuilder: (_) => [
                  for (final mode in StaffVoicing.values)
                    CheckedPopupMenuItem(
                      value: mode,
                      checked: state.voicing == mode,
                      child: Text(mode.label),
                    ),
                ],
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 5,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'VOICE',
                        style: TextStyle(
                          fontSize: 10,
                          letterSpacing: .9,
                          color: palette.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            state.voicing.label,
                            style: const TextStyle(fontSize: 10),
                          ),
                          const Icon(Icons.keyboard_arrow_down, size: 13),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          for (final instrument in geometry.instruments)
            SizedBox(
              height: geometry.rowHeight,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: palette.gridSecondary.withValues(alpha: .46),
                    ),
                  ),
                ),
                child: GridDragHandle(
                  group: 'instrument',
                  id: instrument.id,
                  label: instrument.name,
                  onMove: controller.moveInstrument,
                  child: _InstrumentMenuAnchor(
                    buttonVerticalInset: 7,
                    preferBelow: true,
                    deleteMenuChildrenBuilder: (onHover) => [
                      MenuItemButton(
                        onPressed:
                            state.pattern.measures.any(
                              (measure) => measure.notes.any(
                                (note) => note.instrumentId == instrument.id,
                              ),
                            )
                            ? () =>
                                  controller.clearInstrumentNotes(instrument.id)
                            : null,
                        onHover: onHover,
                        style: _instrumentMenuButtonStyle(palette),
                        leadingIcon: const Icon(
                          Icons.playlist_remove_rounded,
                          size: 16,
                        ),
                        child: const Text('Clear instrument notes'),
                      ),
                      MenuItemButton(
                        onPressed: state.visibleInstrumentIds.length > 1
                            ? () => unawaited(deleteInstrument(instrument.id))
                            : null,
                        onHover: onHover,
                        style: _instrumentMenuButtonStyle(palette).copyWith(
                          foregroundColor: WidgetStatePropertyAll(
                            palette.error,
                          ),
                        ),
                        leadingIcon: const Icon(
                          Icons.delete_outline_rounded,
                          size: 16,
                        ),
                        child: const Text('Delete instrument'),
                      ),
                    ],
                    menuChildrenBuilder:
                        (onHover, onGroupHover, openAboveGroup, groupKey) =>
                            _instrumentMenuChildren(
                              palette: palette,
                              isEnabled: (candidate) =>
                                  controller.canReplaceInstrument(
                                    instrument.id,
                                    candidate.id,
                                  ),
                              onSelected: (target) => controller
                                  .replaceInstrument(instrument.id, target.id),
                              onHover: onHover,
                              onGroupHover: onGroupHover,
                              openAboveGroup: openAboveGroup,
                              groupKey: groupKey,
                            ),
                    buttonBuilder: (onPressed, onSecondaryTap) =>
                        _InstrumentRailButton(
                          instrument: instrument,
                          palette: palette,
                          compact: geometry.isCompact,
                          onPressed: onPressed,
                          onSecondaryTap: onSecondaryTap,
                        ),
                  ),
                ),
              ),
            ),
          SizedBox(
            height: 56,
            child: Center(
              child: _InstrumentMenuAnchor(
                buttonVerticalInset: 4,
                menuChildrenBuilder:
                    (
                      onHover,
                      onGroupHover,
                      openAboveGroup,
                      groupKey,
                    ) => _instrumentMenuChildren(
                      palette: palette,
                      isEnabled: (candidate) =>
                          state.visibleInstrumentIds.length > 1 ||
                          !state.visibleInstrumentIds.contains(candidate.id),
                      checkedInstrumentIds: state.visibleInstrumentIds.toSet(),
                      onSelected: (instrument) =>
                          controller.toggleInstrument(instrument.id),
                      onHover: onHover,
                      onGroupHover: onGroupHover,
                      openAboveGroup: openAboveGroup,
                      groupKey: groupKey,
                    ),
                buttonBuilder: (onPressed, _) => IconButton(
                  tooltip: 'Visible instrument rows',
                  onPressed: onPressed,
                  icon: Icon(
                    Icons.add_rounded,
                    size: 32,
                    color: palette.textPrimary,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
