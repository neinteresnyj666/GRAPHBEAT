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
const Color _addInstrumentAccent = Color(0xFF65D6C5);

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

List<Widget> _instrumentReplacementMenuChildren({
  required StudioPalette palette,
  required String sourceInstrumentId,
  required bool Function(String source, String target) canReplace,
  required ValueChanged<String> onSelected,
  required ValueChanged<bool> onHover,
  required ValueChanged<String> onGroupHover,
  required ValueListenable<String?> openAboveGroup,
  required GlobalKey Function(String) groupKey,
}) => [
  for (final group in _instrumentGroups)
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
              isEnabled: (candidate) =>
                  canReplace(sourceInstrumentId, candidate.id),
              onSelected: (candidate) => onSelected(candidate.id),
              onHover: onHover,
              checkedInstrumentIds: const {},
            ),
        ],
        child: Text(group.name),
      ),
    ),
];

List<Widget> _instrumentFillMenuChildren({
  required StudioPalette palette,
  required void Function(int steps, bool allMeasures) onFill,
  required ValueChanged<bool> onClear,
  required ValueChanged<bool> onHover,
  required VoidCallback onClose,
}) => [
  for (final (steps, label) in const <(int, String)>[
    (1, 'Every step'),
    (2, 'Every 2 steps'),
    (4, 'Every 4 steps'),
    (8, 'Every 8 steps'),
  ])
    _InstrumentFillMenuItem(
      palette: palette,
      label: label,
      icon: steps == 1 ? Icons.grid_view_rounded : Icons.more_horiz_rounded,
      onApply: () => onFill(steps, false),
      onApplyAll: () => onFill(steps, true),
      onHover: onHover,
      onClose: onClose,
    ),
  Padding(
    padding: const EdgeInsets.symmetric(horizontal: 8),
    child: Divider(
      height: 9,
      thickness: 1,
      color: palette.borderStrong.withValues(alpha: .55),
    ),
  ),
  _InstrumentFillMenuItem(
    palette: palette,
    label: 'Clear instrument notes',
    icon: Icons.delete_sweep_outlined,
    destructive: true,
    onApply: () => onClear(false),
    onApplyAll: () => onClear(true),
    onHover: onHover,
    onClose: onClose,
  ),
];

Widget _addInstrumentMenuItem({
  required StudioPalette palette,
  required bool Function(DrumInstrument) isEnabled,
  required ValueChanged<DrumInstrument> onSelected,
  required ValueChanged<bool> onHover,
  required ValueChanged<String> onGroupHover,
  required ValueListenable<String?> openAboveGroup,
  required GlobalKey Function(String) groupKey,
}) => SubmenuButton(
  onHover: onHover,
  style: _instrumentMenuButtonStyle(palette).copyWith(
    foregroundColor: const WidgetStatePropertyAll(_addInstrumentAccent),
    backgroundColor: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.hovered) ||
          states.contains(WidgetState.focused)) {
        return _addInstrumentAccent.withValues(alpha: .12);
      }
      return Colors.transparent;
    }),
  ),
  menuStyle: _instrumentMenuStyle(palette),
  alignmentOffset: const Offset(12, 0),
  leadingIcon: const Icon(
    Icons.add_circle_outline_rounded,
    size: 16,
    color: _addInstrumentAccent,
  ),
  animated: true,
  menuChildren: _instrumentMenuChildren(
    palette: palette,
    isEnabled: isEnabled,
    onSelected: onSelected,
    onHover: onHover,
    onGroupHover: onGroupHover,
    openAboveGroup: openAboveGroup,
    groupKey: groupKey,
  ),
  child: const Text('Add instrument'),
);

class _InstrumentFillMenuItem extends StatefulWidget {
  const _InstrumentFillMenuItem({
    required this.palette,
    required this.label,
    required this.icon,
    required this.onApply,
    required this.onApplyAll,
    required this.onHover,
    required this.onClose,
    this.destructive = false,
  });

  final StudioPalette palette;
  final String label;
  final IconData icon;
  final VoidCallback onApply;
  final VoidCallback onApplyAll;
  final ValueChanged<bool> onHover;
  final VoidCallback onClose;
  final bool destructive;

  @override
  State<_InstrumentFillMenuItem> createState() =>
      _InstrumentFillMenuItemState();
}

class _InstrumentFillMenuItemState extends State<_InstrumentFillMenuItem> {
  bool _hovered = false;

  void _setHovered(bool hovered) {
    if (_hovered != hovered) setState(() => _hovered = hovered);
    widget.onHover(hovered);
  }

  void _activate(VoidCallback action) {
    action();
    widget.onClose();
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => _setHovered(true),
    onExit: (_) => _setHovered(false),
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      curve: Curves.easeOut,
      height: _instrumentMenuItemHeight,
      decoration: BoxDecoration(
        color: _hovered ? widget.palette.hoverOverlay : Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadii.sm),
      ),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: () => _activate(widget.onApply),
              borderRadius: BorderRadius.circular(AppRadii.sm),
              splashFactory: NoSplash.splashFactory,
              hoverColor: Colors.transparent,
              focusColor: Colors.transparent,
              highlightColor: Colors.transparent,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Row(
                  children: [
                    Icon(
                      widget.icon,
                      size: 16,
                      color: widget.destructive
                          ? widget.palette.error
                          : widget.palette.textPrimary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        widget.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: widget.destructive
                              ? widget.palette.error
                              : widget.palette.textPrimary,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          SizedBox(
            width: 34,
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 120),
              opacity: _hovered ? 1 : 0,
              child: IgnorePointer(
                ignoring: !_hovered,
                child: IconButton(
                  tooltip: 'Apply to all measures',
                  onPressed: () => _activate(widget.onApplyAll),
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  iconSize: 16,
                  icon: Icon(
                    Icons.all_inclusive_rounded,
                    color: widget.palette.textSecondary,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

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
    VoidCallback closeMenu,
  )
  menuChildrenBuilder;
  final List<Widget> Function(
    ValueChanged<bool> onHover,
    ValueChanged<String> onGroupHover,
    ValueListenable<String?> openAboveGroup,
    GlobalKey Function(String) groupKey,
  )?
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

  void _closeRootMenu() => _controller?.close();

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
          ? widget.deleteMenuChildrenBuilder!(
              _onMenuHover,
              _onGroupHover,
              _openAboveGroup,
              _groupKey,
            )
          : widget.menuChildrenBuilder(
              _onMenuHover,
              _onGroupHover,
              _openAboveGroup,
              _groupKey,
              _closeRootMenu,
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
    splashFactory: NoSplash.splashFactory,
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      curve: Curves.easeOut,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: _hovered
            ? Color.alphaBlend(
                Colors.white.withValues(alpha: .07),
                widget.palette.canvas,
              )
            : Colors.transparent,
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
                    deleteMenuChildrenBuilder:
                        (onHover, onGroupHover, openAboveGroup, groupKey) => [
                          _addInstrumentMenuItem(
                            palette: palette,
                            isEnabled: (candidate) => !state
                                .visibleInstrumentIds
                                .contains(candidate.id),
                            onSelected: (candidate) =>
                                controller.toggleInstrument(candidate.id),
                            onHover: onHover,
                            onGroupHover: onGroupHover,
                            openAboveGroup: openAboveGroup,
                            groupKey: groupKey,
                          ),
                          SubmenuButton(
                            onHover: onHover,
                            style: _instrumentMenuButtonStyle(palette),
                            menuStyle: _instrumentMenuStyle(palette),
                            alignmentOffset: const Offset(12, 0),
                            leadingIcon: const Icon(
                              Icons.swap_horiz_rounded,
                              size: 16,
                            ),
                            animated: true,
                            menuChildren: _instrumentReplacementMenuChildren(
                              palette: palette,
                              sourceInstrumentId: instrument.id,
                              canReplace: controller.canReplaceInstrument,
                              onSelected: (targetId) => controller
                                  .replaceInstrument(instrument.id, targetId),
                              onHover: onHover,
                              onGroupHover: onGroupHover,
                              openAboveGroup: openAboveGroup,
                              groupKey: groupKey,
                            ),
                            child: const Text('Replace instrument'),
                          ),
                          MenuItemButton(
                            onPressed: state.visibleInstrumentIds.length > 1
                                ? () =>
                                      unawaited(deleteInstrument(instrument.id))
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
                    menuChildrenBuilder: (onHover, _, __, ___, closeMenu) =>
                        _instrumentFillMenuChildren(
                          palette: palette,
                          onFill: (steps, allMeasures) =>
                              controller.fillInstrumentPattern(
                                instrument.id,
                                gridSteps: steps,
                                measureId: allMeasures
                                    ? null
                                    : state.selectedMeasureId,
                              ),
                          onClear: (allMeasures) =>
                              controller.clearInstrumentNotes(
                                instrument.id,
                                measureId: allMeasures
                                    ? null
                                    : state.selectedMeasureId,
                              ),
                          onHover: onHover,
                          onClose: closeMenu,
                        ),
                    buttonBuilder: (onPressed, onSecondaryTap) =>
                        _InstrumentRailButton(
                          instrument: instrument,
                          palette: palette,
                          compact: geometry.isCompact,
                          onPressed: onSecondaryTap,
                          onSecondaryTap: onPressed,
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
