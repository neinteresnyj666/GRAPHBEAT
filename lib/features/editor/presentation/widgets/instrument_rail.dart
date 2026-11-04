import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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

List<Widget> _instrumentMenuChildren({
  required bool Function(DrumInstrument) isEnabled,
  required ValueChanged<DrumInstrument> onSelected,
  required ValueChanged<bool> onHover,
  Set<String> checkedInstrumentIds = const {},
}) => [
  for (final group in _instrumentGroups)
    if (group.direct)
      _instrumentMenuItem(
        DrumKit.requireById(group.instrumentIds.single),
        isEnabled: isEnabled,
        onSelected: onSelected,
        onHover: onHover,
        checkedInstrumentIds: checkedInstrumentIds,
      )
    else
      SubmenuButton(
        onHover: onHover,
        menuChildren: [
          for (final id in group.instrumentIds)
            _instrumentMenuItem(
              DrumKit.requireById(id),
              isEnabled: isEnabled,
              onSelected: onSelected,
              onHover: onHover,
              checkedInstrumentIds: checkedInstrumentIds,
            ),
        ],
        child: Text(group.name),
      ),
];

MenuItemButton _instrumentMenuItem(
  DrumInstrument instrument, {
  required bool Function(DrumInstrument) isEnabled,
  required ValueChanged<DrumInstrument> onSelected,
  required ValueChanged<bool> onHover,
  required Set<String> checkedInstrumentIds,
}) => MenuItemButton(
  onPressed: isEnabled(instrument) ? () => onSelected(instrument) : null,
  onHover: onHover,
  leadingIcon: checkedInstrumentIds.contains(instrument.id)
      ? const Icon(Icons.check_rounded, size: 16)
      : const SizedBox(width: 16),
  child: Text(instrument.name),
);

class _InstrumentMenuAnchor extends StatefulWidget {
  const _InstrumentMenuAnchor({
    required this.menuChildrenBuilder,
    required this.buttonBuilder,
  });

  final List<Widget> Function(ValueChanged<bool> onHover) menuChildrenBuilder;
  final Widget Function(VoidCallback onPressed) buttonBuilder;

  @override
  State<_InstrumentMenuAnchor> createState() => _InstrumentMenuAnchorState();
}

class _InstrumentMenuAnchorState extends State<_InstrumentMenuAnchor> {
  MenuController? _controller;
  Timer? _closeTimer;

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
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MenuAnchor(
    menuChildren: widget.menuChildrenBuilder(_onMenuHover),
    onClose: _closeTimer?.cancel,
    builder: (context, controller, _) {
      _controller = controller;
      return MouseRegion(
        onEnter: (_) => _onMenuHover(true),
        onExit: (_) => _onMenuHover(false),
        child: widget.buttonBuilder(
          () => controller.isOpen ? controller.close() : controller.open(),
        ),
      );
    },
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
    return SizedBox(
      width: geometry.rowLabelWidth,
      height: height ?? geometry.contentHeight,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: geometry.gridTop,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              child: Align(
                alignment: Alignment.bottomLeft,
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
                  child: Container(
                    height: 52,
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    decoration: BoxDecoration(
                      border: Border.all(color: palette.borderStrong),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          'VOICING',
                          style: TextStyle(
                            fontSize: 9,
                            letterSpacing: .8,
                            color: palette.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Expanded(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  state.voicing.label,
                                  style: const TextStyle(fontSize: 11),
                                ),
                              ),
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
          ),
          for (final instrument in geometry.instruments)
            SizedBox(
              height: geometry.rowHeight,
              child: GridDragHandle(
                group: 'instrument',
                id: instrument.id,
                label: instrument.name,
                onMove: controller.moveInstrument,
                child: _InstrumentMenuAnchor(
                  menuChildrenBuilder: (onHover) => _instrumentMenuChildren(
                    isEnabled: (candidate) => controller.canReplaceInstrument(
                      instrument.id,
                      candidate.id,
                    ),
                    onSelected: (target) =>
                        controller.replaceInstrument(instrument.id, target.id),
                    onHover: onHover,
                  ),
                  buttonBuilder: (onPressed) => InkWell(
                    onTap: onPressed,
                    child: Container(
                      margin: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 7,
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(AppRadii.sm),
                        border: Border.all(
                          color: palette.textSecondary,
                          width: 1,
                        ),
                      ),
                      child: Text(
                        instrument.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: geometry.isCompact ? 12 : 14,
                          fontWeight: FontWeight.w500,
                          color: palette.textPrimary,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          SizedBox(
            height: 56,
            child: Center(
              child: _InstrumentMenuAnchor(
                menuChildrenBuilder: (onHover) => _instrumentMenuChildren(
                  isEnabled: (candidate) =>
                      state.visibleInstrumentIds.length > 1 ||
                      !state.visibleInstrumentIds.contains(candidate.id),
                  checkedInstrumentIds: state.visibleInstrumentIds.toSet(),
                  onSelected: (instrument) =>
                      controller.toggleInstrument(instrument.id),
                  onHover: onHover,
                ),
                buttonBuilder: (onPressed) => IconButton(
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
