import '../../../../core/widgets/app_menu_anchor.dart';

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_dialog.dart';
import '../../domain/entities/instrument.dart';
import '../controllers/editor_controller.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../data/saved_drum_kit_store.dart';
import '../layout/notation_geometry.dart';
import 'grid_drag_handle.dart';
import 'studio_menu.dart';

class _InstrumentGroup {
  const _InstrumentGroup(this.name, this.instrumentIds, {this.direct = false});

  final String name;
  final List<String> instrumentIds;
  final bool direct;
}

const _instrumentGroups = <_InstrumentGroup>[
  _InstrumentGroup('Snare', ['snare'], direct: true),
  _InstrumentGroup('Kick', ['kick'], direct: true),
  _InstrumentGroup('Hi-Hat', ['hi-hat'], direct: true),
  _InstrumentGroup('Toms', ['high-tom'], direct: true),
  _InstrumentGroup('Cymbals', ['crash', 'ride', 'china', 'splash', 'stack']),
  _InstrumentGroup('Perc', ['cowbell']),
];

const double _instrumentMenuItemHeight = studioMenuItemHeight;
const double _instrumentMenuVerticalPadding = 12;
const Duration _instrumentMenuCloseDelay = Duration(milliseconds: 450);
const double _instrumentMainMenuHeight =
    6 * _instrumentMenuItemHeight + _instrumentMenuVerticalPadding;
const Color _addInstrumentAccent = studioMenuAccent;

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
        label: group.name,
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
  String? label,
}) => MenuItemButton(
  onPressed: isEnabled(instrument) ? () => onSelected(instrument) : null,
  onHover: onHover,
  style: _instrumentMenuButtonStyle(palette),
  leadingIcon: checkedInstrumentIds.contains(instrument.id)
      ? const Icon(Icons.check_rounded, size: 16)
      : const SizedBox(width: 16),
  child: Text(label ?? DrumKit.familyName(instrument.id)),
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
    if (group.direct)
      _instrumentMenuItem(
        DrumKit.requireById(group.instrumentIds.single),
        palette: palette,
        isEnabled: (candidate) => canReplace(sourceInstrumentId, candidate.id),
        onSelected: (candidate) => onSelected(candidate.id),
        onHover: onHover,
        checkedInstrumentIds: const {},
        label: group.name,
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
  required ValueChanged<int> onFill,
  required VoidCallback onClear,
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
      onApply: () => onFill(steps),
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
    onApply: onClear,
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
    required this.onHover,
    required this.onClose,
    this.destructive = false,
  });

  final StudioPalette palette;
  final String label;
  final IconData icon;
  final VoidCallback onApply;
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
        ],
      ),
    ),
  );
}

MenuStyle _instrumentMenuStyle(
  StudioPalette palette, {
  AlignmentGeometry alignment = AlignmentDirectional.topEnd,
  double? maximumHeight,
}) => studioMenuStyle(
  palette,
  alignment: alignment,
  maximumHeight: maximumHeight,
);

ButtonStyle _instrumentMenuButtonStyle(StudioPalette palette) =>
    studioMenuButtonStyle(palette);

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
  final Widget Function(
    VoidCallback onPressed,
    VoidCallback onSecondaryTap,
    VoidCallback closeMenu,
  )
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
    _closeTimer?.cancel();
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
    _closeTimer?.cancel();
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
      _closeTimer = Timer(_instrumentMenuCloseDelay, () {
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
    builder: (context, maxHeight, _) => AppMenuAnchor(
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
            _closeRootMenu,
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
    required this.highlighted,
    required this.onPressed,
    required this.onSecondaryTap,
    this.groupedChild = false,
    this.onToggleExpanded,
    this.expanded = false,
  });

  final DrumInstrument instrument;
  final StudioPalette palette;
  final bool compact;
  final bool highlighted;
  final VoidCallback onPressed;
  final VoidCallback onSecondaryTap;
  final bool groupedChild;
  final VoidCallback? onToggleExpanded;
  final bool expanded;

  @override
  State<_InstrumentRailButton> createState() => _InstrumentRailButtonState();
}

class _InstrumentRailButtonState extends State<_InstrumentRailButton> {
  bool _hovered = false;
  bool _arrowHovered = false;
  bool _arrowFocused = false;

  @override
  Widget build(BuildContext context) {
    final bool emphasized = _hovered || widget.highlighted;
    final family = DrumKit.familyId(widget.instrument.id);
    final double labelGutter = widget.groupedChild
        ? 0
        : widget.compact
        ? 16
        : 20;
    final double labelInset = widget.groupedChild ? 6 : 4;
    final label = switch (widget.instrument.id) {
      'hi-hat-summary' => 'Hi-Hat',
      'crash-summary' => 'Crash',
      'ride-summary' => 'Ride',
      'toms-summary' => 'Toms',
      'kick-summary' => 'Kick',
      'crash' when !widget.expanded => 'Crash',
      'crash' => 'Crash High',
      'kick' when widget.expanded => 'Kick R',
      'kick-f' => 'Kick L',
      'hi-hat' when widget.expanded => 'Closed',
      'closed-hi-hat' => 'Closed',
      'half-open-hi-hat' => 'Half-open',
      'open-hi-hat' => 'Open',
      'hi-hat-splash' => 'Splash',
      'ride' when widget.expanded => 'Ride',
      'snare-side-stick' => 'Side stick',
      'snare-rimshot' => 'Rimshot',
      'ride-bell' => 'Bell',
      'ride-choked' => 'Ride Choke',
      'ride-edge-choked' => 'Ride Edge Choke',
      'crash-choked' => 'Crash High Choke',
      'crash-2-choked' => 'Crash Medium Choke',
      'splash-choked' || 'china-choked' => 'Choke',
      'high-tom' => 'High',
      'mid-tom' => 'Mid',
      'low-tom' => 'Low',
      'very-low-tom' => 'Very Low',
      'pedal-hi-hat' => 'Pedal',
      _ => widget.instrument.name,
    };
    final text = Text(
      label,
      semanticsLabel: label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize:
            widget.groupedChild ||
                family != widget.instrument.id &&
                    !DrumKit.summaries.containsKey(widget.instrument.id)
            ? 12
            : widget.compact
            ? 12
            : widget.expanded &&
                  const {'crash', 'kick'}.contains(widget.instrument.id)
            ? 12
            : widget.instrument.id == 'pedal-hi-hat'
            ? 18
            : 20,
        letterSpacing: 0,
        fontWeight: emphasized ? FontWeight.w600 : FontWeight.w400,
        color: emphasized
            ? widget.palette.textPrimary
            : widget.palette.textSecondary,
      ),
    );
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onSecondaryTap: widget.onSecondaryTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          curve: Curves.easeOut,
          decoration: BoxDecoration(
            color: emphasized
                ? widget.palette.hoverOverlay
                : widget.groupedChild
                ? widget.palette.background.withValues(alpha: .32)
                : Colors.transparent,
          ),
          child: CustomPaint(
            painter: const _RailInsetShadow(opacity: .24, blur: 2.5),
            child: Row(
              children: [
                SizedBox(
                  width: labelGutter,
                  child: widget.onToggleExpanded == null
                      ? null
                      : Tooltip(
                          message:
                              '${widget.expanded ? 'Collapse' : 'Expand'} ${DrumKit.familyName(family)}',
                          child: InkWell(
                            key: ValueKey(
                              'instrument-expand-${widget.instrument.id}',
                            ),
                            onTap: widget.onToggleExpanded,
                            onHover: (v) => setState(() => _arrowHovered = v),
                            onFocusChange: (v) =>
                                setState(() => _arrowFocused = v),
                            mouseCursor: SystemMouseCursors.click,
                            splashFactory: NoSplash.splashFactory,
                            child: SizedBox.expand(
                              child: Center(
                                child: TweenAnimationBuilder<double>(
                                  tween: Tween(
                                    end: _arrowHovered || _arrowFocused ? 1 : 0,
                                  ),
                                  duration: const Duration(milliseconds: 110),
                                  curve: Curves.easeOut,
                                  builder: (_, glow, _) => Icon(
                                    widget.expanded
                                        ? Icons.keyboard_arrow_down_rounded
                                        : Icons.keyboard_arrow_right_rounded,
                                    size: 16,
                                    semanticLabel:
                                        '${widget.expanded ? 'Collapse' : 'Expand'} ${DrumKit.familyName(family)}',
                                    color: Color.lerp(
                                      widget.palette.textSecondary,
                                      widget.palette.textPrimary,
                                      glow,
                                    ),
                                    shadows: [
                                      Shadow(
                                        color: widget.palette.textPrimary
                                            .withValues(alpha: .28 * glow),
                                        blurRadius: 3,
                                      ),
                                      Shadow(
                                        color: widget.palette.textPrimary
                                            .withValues(alpha: .32 * glow),
                                        blurRadius: 1.3,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                ),
                Expanded(
                  child: InkWell(
                    key: ValueKey('instrument-actions-${widget.instrument.id}'),
                    onTap: widget.onPressed,
                    mouseCursor: SystemMouseCursors.click,
                    splashFactory: NoSplash.splashFactory,
                    child: SizedBox.expand(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Padding(
                          padding: EdgeInsets.only(left: labelInset),
                          child: text,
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
    );
  }
}

class _DrumKitMenu extends ConsumerStatefulWidget {
  const _DrumKitMenu({
    required this.palette,
    required this.compact,
    required this.instrumentIds,
  });

  final StudioPalette palette;
  final bool compact;
  final List<String> instrumentIds;

  @override
  ConsumerState<_DrumKitMenu> createState() => _DrumKitMenuState();
}

class _DrumKitMenuState extends ConsumerState<_DrumKitMenu> {
  final SavedDrumKitStore _store = SavedDrumKitStore();
  late List<SavedDrumKit> _kits = _store.load();

  Future<void> _saveCurrentKit() async {
    final TextEditingController input = TextEditingController(
      text: 'Drum set ${_kits.length + 1}',
    );
    final String? name = await showDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) => AppDialog(
        eyebrow: 'Drum kit',
        title: 'Save this drum set',
        description: 'Keep the current instrument order as a reusable preset.',
        maxWidth: 420,
        content: TextField(
          controller: input,
          autofocus: true,
          maxLength: 32,
          onSubmitted: (String value) => Navigator.of(dialogContext).pop(value),
          decoration: const InputDecoration(labelText: 'Set name'),
        ),
        actions: <Widget>[
          AppButton(
            label: 'Cancel',
            variant: AppButtonVariant.ghost,
            onPressed: () => Navigator.of(dialogContext).pop(),
          ),
          AppButton(
            label: 'Save set',
            variant: AppButtonVariant.primary,
            onPressed: () => Navigator.of(dialogContext).pop(input.text),
          ),
        ],
      ),
    );
    input.dispose();
    if (!mounted || name == null || name.trim().isEmpty) return;
    final SavedDrumKit kit = SavedDrumKit(
      name: name.trim(),
      instrumentIds: List<String>.of(widget.instrumentIds),
    );
    setState(() => _kits = _store.save(kit));
  }

  Future<void> _manageKits() async {
    await showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) => StatefulBuilder(
        builder: (BuildContext context, StateSetter setDialogState) =>
            AppDialog(
              eyebrow: 'Drum kits',
              title: 'Saved drum sets',
              maxWidth: 480,
              content: _kits.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: AppSpacing.md,
                      ),
                      child: Text(
                        'No saved sets yet.',
                        style: TextStyle(color: widget.palette.textSecondary),
                      ),
                    )
                  : ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 320),
                      child: SingleChildScrollView(
                        child: Column(
                          children: <Widget>[
                            for (final SavedDrumKit kit in _kits)
                              ListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                title: Text(kit.name),
                                subtitle: Text(
                                  '${kit.instrumentIds.length} instruments',
                                  style: TextStyle(
                                    color: widget.palette.textSecondary,
                                  ),
                                ),
                                trailing: IconButton(
                                  tooltip: 'Delete ${kit.name}',
                                  onPressed: () {
                                    setState(
                                      () => _kits = _store.delete(kit.name),
                                    );
                                    setDialogState(() {});
                                  },
                                  icon: Icon(
                                    Icons.delete_outline_rounded,
                                    color: widget.palette.error,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
              actions: <Widget>[
                AppButton(
                  label: 'Done',
                  variant: AppButtonVariant.primary,
                  onPressed: () => Navigator.of(dialogContext).pop(),
                ),
              ],
            ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    MenuController? menuController;
    final bool compact = widget.compact;
    return AppMenuAnchor(
      style: _instrumentMenuStyle(widget.palette, maximumHeight: 420),
      animated: true,
      menuChildren: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 7, 12, 5),
          child: Text(
            'DRUM SETS',
            style: TextStyle(
              color: widget.palette.textSecondary,
              fontSize: 9,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.1,
            ),
          ),
        ),
        MenuItemButton(
          style: _instrumentMenuButtonStyle(widget.palette),
          leadingIcon: const Icon(Icons.save_alt_rounded, size: 16),
          onPressed: _saveCurrentKit,
          child: const Text('Save current set…'),
        ),
        if (_kits.isNotEmpty) ...<Widget>[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Divider(
              height: 8,
              color: widget.palette.borderStrong.withValues(alpha: .45),
            ),
          ),
          for (final SavedDrumKit kit in _kits)
            MenuItemButton(
              style: _instrumentMenuButtonStyle(widget.palette),
              leadingIcon: Icon(
                _sameInstrumentSet(kit.instrumentIds, widget.instrumentIds)
                    ? Icons.check_rounded
                    : Icons.library_music_outlined,
                size: 16,
              ),
              onPressed: () {
                ref
                    .read(editorControllerProvider.notifier)
                    .applyInstrumentSet(kit.instrumentIds);
                menuController?.close();
              },
              child: Text(kit.name),
            ),
          MenuItemButton(
            style: _instrumentMenuButtonStyle(widget.palette),
            leadingIcon: const Icon(Icons.tune_rounded, size: 16),
            onPressed: _manageKits,
            child: const Text('Manage saved sets…'),
          ),
        ],
      ],
      builder:
          (BuildContext context, MenuController controller, Widget? child) {
            menuController = controller;
            return _DrumsHeaderButton(
              palette: widget.palette,
              compact: compact,
              menuOpen: controller.isOpen,
              onPressed: controller.isOpen
                  ? controller.close
                  : () => controller.open(),
            );
          },
    );
  }

  bool _sameInstrumentSet(List<String> first, List<String> second) {
    if (first.length != second.length) return false;
    for (var index = 0; index < first.length; index++) {
      if (first[index] != second[index]) return false;
    }
    return true;
  }
}

class _DrumsHeaderButton extends StatefulWidget {
  const _DrumsHeaderButton({
    required this.palette,
    required this.compact,
    required this.menuOpen,
    required this.onPressed,
  });

  final StudioPalette palette;
  final bool compact;
  final bool menuOpen;
  final VoidCallback onPressed;

  @override
  State<_DrumsHeaderButton> createState() => _DrumsHeaderButtonState();
}

class _DrumsHeaderButtonState extends State<_DrumsHeaderButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => setState(() => _hovered = true),
    onExit: (_) => setState(() => _hovered = false),
    child: Semantics(
      button: true,
      expanded: widget.menuOpen,
      label: 'Saved drum sets',
      child: Tooltip(
        message: 'Drums · Saved drum sets',
        excludeFromSemantics: true,
        child: InkWell(
          onTap: widget.onPressed,
          splashFactory: NoSplash.splashFactory,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 110),
            curve: Curves.easeOut,
            decoration: BoxDecoration(
              color: _hovered || widget.menuOpen
                  ? widget.palette.surfaceInteractive
                  : Color.lerp(
                      widget.palette.canvasRaised,
                      widget.palette.surfaceElevated,
                      .4,
                    ),
            ),
            child: CustomPaint(
              painter: const _RailInsetShadow(opacity: .58, blur: 3),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: widget.compact ? 4 : 7,
                ),
                child: ExcludeSemantics(
                  child: Row(
                    children: [
                      CustomPaint(
                        size: Size.square(widget.compact ? 12 : 16),
                        painter: _DrumKitGlyphPainter(
                          widget.palette.textSecondary,
                        ),
                      ),
                      SizedBox(width: widget.compact ? 3 : 5),
                      Expanded(
                        child: Text(
                          'Drums',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: widget.compact ? 11 : 17,
                            letterSpacing: 0,
                            color: _hovered || widget.menuOpen
                                ? widget.palette.textPrimary
                                : widget.palette.textSecondary,
                          ),
                        ),
                      ),
                      Icon(
                        widget.menuOpen
                            ? Icons.keyboard_arrow_up_rounded
                            : Icons.keyboard_arrow_down_rounded,
                        size: widget.compact ? 12 : 15,
                        color: widget.palette.textSecondary,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _DrumKitGlyphPainter extends CustomPainter {
  const _DrumKitGlyphPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 16, size.height / 16);
    final Paint stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawOval(const Rect.fromLTRB(2, 3, 14, 7.5), stroke);
    final shell = Path()
      ..moveTo(2, 5.25)
      ..lineTo(2, 11)
      ..cubicTo(2, 14, 14, 14, 14, 11)
      ..lineTo(14, 5.25);
    canvas.drawPath(shell, stroke);
    canvas.drawLine(const Offset(5.5, 8.9), const Offset(5.5, 11), stroke);
    canvas.drawLine(const Offset(10.5, 8.9), const Offset(10.5, 11), stroke);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_DrumKitGlyphPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _RailInsetShadow extends CustomPainter {
  const _RailInsetShadow({required this.opacity, required this.blur});

  final double opacity;
  final double blur;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final bounds = Offset.zero & size;
    final edge = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(bounds.inflate(blur * 4))
      ..addRect(bounds.deflate(1));
    canvas.save();
    canvas.clipRect(bounds);
    canvas.drawPath(
      edge,
      Paint()
        ..color = Colors.black.withValues(alpha: opacity)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RailInsetShadow oldDelegate) =>
      opacity != oldDelegate.opacity || blur != oldDelegate.blur;
}

class _RailRowGuides extends CustomPainter {
  const _RailRowGuides(this.geometry, this.color, this.devicePixelRatio);

  final NotationGeometry geometry;
  final Color color;
  final double devicePixelRatio;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1 / devicePixelRatio;
    for (var row = 0; row < geometry.instruments.length; row++) {
      final y = NotationMetrics.snapGuide(
        geometry.rowBoundary(row),
        devicePixelRatio,
      );
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(_RailRowGuides oldDelegate) =>
      color != oldDelegate.color ||
      devicePixelRatio != oldDelegate.devicePixelRatio ||
      geometry.gridTop != oldDelegate.geometry.gridTop ||
      geometry.rowHeight != oldDelegate.geometry.rowHeight ||
      geometry.instruments.length != oldDelegate.geometry.instruments.length;
}

/// Закреплённые подписи инструментов; высота каждой строки строго совпадает
/// с геометрией сетки. Рамка внутри строки не сдвигает центр относительно ромба.
class InstrumentRail extends ConsumerWidget {
  const InstrumentRail({
    super.key,
    required this.geometry,
    required this.palette,
    this.height,
    this.highlightedInstrumentId,
    this.headerOnly = false,
  });
  final NotationGeometry geometry;
  final StudioPalette palette;
  final double? height;
  final String? highlightedInstrumentId;
  final bool headerOnly;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(editorControllerProvider);
    final controller = ref.read(editorControllerProvider.notifier);

    if (headerOnly) {
      return Container(
        width: geometry.rowLabelWidth,
        height: geometry.gridTop,
        foregroundDecoration: BoxDecoration(
          border: Border(
            left: BorderSide(
              color: palette.borderStrong.withValues(alpha: .72),
            ),
            right: BorderSide(
              color: palette.borderStrong.withValues(alpha: .72),
            ),
          ),
        ),
        color: palette.canvas,
        child: _DrumKitMenu(
          palette: palette,
          compact: geometry.isCompact,
          instrumentIds: state.visibleInstrumentIds,
        ),
      );
    }

    Future<void> deleteInstrument(String id) async {
      final current = ref.read(editorControllerProvider);
      if (current.expandedInstrumentFamilies.contains(DrumKit.familyId(id))) {
        final confirmed = await showAppConfirmation(
          context: context,
          title: 'Clear ${DrumKit.requireById(id).name}?',
          description: 'Remove this variant’s notes from the project? You can undo this action.',
          confirmLabel: 'Clear variant',
          destructive: true,
        );
        if (confirmed) controller.clearInstrumentNotes(id);
        return;
      }
      if (!current.visibleInstrumentIds.contains(id) ||
          current.visibleInstrumentIds.length <= 1) {
        return;
      }
      final hitCount = current.pattern.measures.fold<int>(
        0,
        (count, measure) =>
            count +
            measure.notes
                .where(
                  (note) =>
                      DrumKit.rowGroupId(note.instrumentId) ==
                      DrumKit.rowGroupId(id),
                )
                .length,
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
      foregroundDecoration: BoxDecoration(
        border: Border(
          right: BorderSide(color: palette.borderStrong.withValues(alpha: .72)),
        ),
      ),
      color: palette.canvas,
      child: CustomPaint(
        foregroundPainter: _RailRowGuides(
          geometry,
          palette.textSecondary.withValues(
            alpha: NotationMetrics.rowGuideOpacity,
          ),
          MediaQuery.devicePixelRatioOf(context),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: geometry.gridTop,
              child: _DrumKitMenu(
                palette: palette,
                compact: geometry.isCompact,
                instrumentIds: state.visibleInstrumentIds,
              ),
            ),
            for (final (row, instrument) in geometry.instruments.indexed) ...[
              Builder(
                builder: (context) {
                  final group = DrumKit.rowGroupId(instrument.id);
                  final actionInstrumentId = DrumKit.instrumentIdForRow(
                    instrument.id,
                  );
                  final isSummary = DrumKit.summaries.containsKey(
                    instrument.id,
                  );
                  final summaryShown = state.visibleInstrumentIds.any(
                    (id) =>
                        DrumKit.summaries.containsKey(id) &&
                        DrumKit.rowGroupId(id) == group,
                  );
                  final isGroupedChild =
                      (summaryShown && !isSummary) ||
                      (state.expandedInstrumentFamilies.contains(group) &&
                          !isSummary &&
                          instrument.id != group);
                  final rowCommandId = isSummary
                      ? instrument.id
                      : actionInstrumentId;
                  final replacementSourceId = isSummary
                      ? instrument.id
                      : actionInstrumentId;
                  final canExpand =
                      isSummary ||
                      (!summaryShown &&
                          instrument.id == group &&
                          DrumKit.expandedRailRows(instrument.id).isNotEmpty);
                  final expanded = state.expandedInstrumentFamilies.contains(
                    group,
                  );
                  return SizedBox(
                    height: geometry.rowRect(row).height,
                    child: GridDragHandle(
                      group: 'instrument',
                      id: actionInstrumentId,
                      label: instrument.name,
                      onMove: controller.moveInstrument,
                      child: _InstrumentMenuAnchor(
                        buttonVerticalInset: math.min(
                          7,
                          geometry.rowRect(row).height * .14,
                        ),
                        preferBelow: true,
                        deleteMenuChildrenBuilder:
                            (
                              onHover,
                              onGroupHover,
                              openAboveGroup,
                              groupKey,
                            ) => [
                              SubmenuButton(
                                onHover: onHover,
                                style: _instrumentMenuButtonStyle(palette)
                                    .copyWith(
                                      foregroundColor: WidgetStatePropertyAll(
                                        palette.textPrimary,
                                      ),
                                    ),
                                menuStyle: _instrumentMenuStyle(palette),
                                alignmentOffset: const Offset(12, 0),
                                leadingIcon: const Icon(
                                  Icons.swap_horiz_rounded,
                                  size: 16,
                                ),
                                animated: true,
                                menuChildren:
                                    _instrumentReplacementMenuChildren(
                                      palette: palette,
                                      sourceInstrumentId: replacementSourceId,
                                      canReplace:
                                          controller.canReplaceInstrument,
                                      onSelected: (targetId) =>
                                          controller.replaceInstrument(
                                            replacementSourceId,
                                            targetId,
                                          ),
                                      onHover: onHover,
                                      onGroupHover: onGroupHover,
                                      openAboveGroup: openAboveGroup,
                                      groupKey: groupKey,
                                    ),
                                child: const Text('Replace instrument'),
                              ),
                              _addInstrumentMenuItem(
                                palette: palette,
                                isEnabled: (candidate) =>
                                    !state.visibleInstrumentIds.any(
                                      (visibleId) =>
                                          DrumKit.rowGroupId(visibleId) ==
                                          DrumKit.rowGroupId(candidate.id),
                                    ),
                                onSelected: (candidate) =>
                                    controller.toggleInstrument(candidate.id),
                                onHover: onHover,
                                onGroupHover: onGroupHover,
                                openAboveGroup: openAboveGroup,
                                groupKey: groupKey,
                              ),
                              MenuItemButton(
                                onPressed: state.visibleInstrumentIds.length > 1
                                    ? () => unawaited(
                                        deleteInstrument(
                                          isSummary
                                              ? instrument.id
                                              : actionInstrumentId,
                                        ),
                                      )
                                    : null,
                                onHover: onHover,
                                style: _instrumentMenuButtonStyle(palette)
                                    .copyWith(
                                      foregroundColor: WidgetStatePropertyAll(
                                        palette.error,
                                      ),
                                    ),
                                leadingIcon: const Icon(
                                  Icons.delete_outline_rounded,
                                  size: 16,
                                ),
                                child: Text(
                                  expanded
                                      ? 'Clear variant notes'
                                      : 'Delete instrument',
                                ),
                              ),
                            ],
                        menuChildrenBuilder: (onHover, _, _, _, closeMenu) =>
                            _instrumentFillMenuChildren(
                              palette: palette,
                              onFill: (steps) =>
                                  controller.fillInstrumentPattern(
                                    rowCommandId,
                                    gridSteps: steps,
                                    measureId: state.selectedMeasureId,
                                  ),
                              onClear: () => controller.clearInstrumentNotes(
                                rowCommandId,
                                measureId: state.selectedMeasureId,
                              ),
                              onHover: onHover,
                              onClose: closeMenu,
                            ),
                        buttonBuilder: (onPressed, onSecondaryTap, closeMenu) =>
                            _InstrumentRailButton(
                              instrument: instrument,
                              palette: palette,
                              compact: geometry.isCompact,
                              expanded: expanded,
                              highlighted:
                                  highlightedInstrumentId == instrument.id,
                              onPressed: onPressed,
                              onToggleExpanded: canExpand
                                  ? () {
                                      closeMenu();
                                      controller.toggleInstrumentFamily(
                                        instrument.id,
                                      );
                                    }
                                  : null,
                              onSecondaryTap: onSecondaryTap,
                              groupedChild: isGroupedChild,
                            ),
                      ),
                    ),
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}
